import SceneKit
import UIKit

/// 水面与光照（议题五）：SceneKit 侧的唯一参数出口。
/// 所有可调数值与 docs/PARAMS.json 同源；渲染层只读不写。
///
/// 折射口径（评审裁决）：不走 SCNTechnique COLOR/DEPTH 多通道（本地无 macOS，
/// 多通道一旦在 iOS 16 编译失败即黑屏/零输出）。等效实现 = 物理透明面 +
/// 视深颜色/透明度渐变 + 法线双速滚动扰动；反射走 scene.lightingEnvironment IBL，
/// PBR 自动出 Fresnel。详见 docs/WATER-SYSTEM.md「等效实现」一节。
enum WaterFactory {

    enum Quality: String {
        case basic      // 降级：单层色 + 顶点波，无折射/反射/焦散
        case standard   // 标准档：Gerstner + 法线 + 视深渐变 + IBL + 焦散
    }

    struct Tier {
        let segments: Int
        let reflection: Bool
        let caustics: Bool
        let hdr: Bool
    }

    /// A13–A15 及以上走标准档；更老机型走降级
    static func tier(for quality: Quality) -> Tier {
        switch quality {
        case .basic:
            return Tier(segments: VisualSpec.Water3D.segmentsLow,
                        reflection: false, caustics: false, hdr: false)
        case .standard:
            return Tier(segments: VisualSpec.Water3D.segmentsHigh,
                        reflection: true, caustics: true, hdr: true)
        }
    }

    // MARK: - 水面节点

    static func makeWater(quality: Quality, sizeMeters: CGFloat = CGFloat(VisualSpec.Water3D.sizeM)) -> SCNNode {
        let tier = tier(for: quality)
        let plane = SCNPlane(width: sizeMeters, height: sizeMeters)
        plane.widthSegmentCount = tier.segments
        plane.heightSegmentCount = tier.segments

        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        // 深度渐变直接烘进贴图：近岸浅水 → 远水深海（浅 #3E8FA8 → 深 #0B2434）。
        // 为什么不用片元着色器改 diffuse：没有 macOS 无法验证 shader modifier 的 uniform 传递，
        // 一旦编译失败整片水面变黑；贴图方案零运行时风险且观感等价。
        material.diffuse.contents = depthGradientTexture(shallow: VisualColor.ui(VisualSpec.Water3D.shallowColorHex),
                                                        deep: VisualColor.ui(VisualSpec.Water3D.deepColorHex))
        material.diffuse.wrapS = .clamp
        material.diffuse.wrapT = .clamp
        // 透明度同样按行渐变：近岸看穿水体，远水积深偏不透明（等效深度修正）。
        material.transparent.contents = alphaGradientTexture(shallow: CGFloat(VisualSpec.Water3D.alphaShallow),
                                                            deep: CGFloat(VisualSpec.Water3D.alphaDeep))
        material.transparent.wrapS = .clamp
        material.transparent.wrapT = .clamp
        material.roughness.contents = 0.08
        // 弱金属度：保留 IBL 的 Fresnel 反射，不做镜面硬反射。
        material.metalness.contents = 0.02
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true

        if quality == .standard {
            material.normal.contents = normalTexture()
            material.normal.intensity = 0.85
            // 平铺密度按 1.1m/格 折算：水面从 4m 铺到 44m 后，固定 6 格会糊成一块。
            let tiles = Float(max(sizeMeters / 1.1, 4))
            material.normal.contentsTransform = SCNMatrix4MakeScale(tiles, tiles, 1)
        }

        // 材质必须真正挂到几何体上：SCNPlane 自带默认材质是 Blinn 白面，
        // 漏挂则 PBR/透明度/法线全部失效，水面渲成一块白板（单测 testWaterNodeExistsWithGeometry 抓这个）。
        plane.materials = [material]

        let node = SCNNode(geometry: plane)
        node.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        node.name = "water"

        // 水体底色：给一点深青自发光，抵掉暖色主光把 PBR 水面染成土黄（快照已复现）。
        // 焦散不在这里做：40m 水下平面在掠射视角会露出八角形硬边，已移出到 ROADMAP。
        material.emission.contents = VisualColor.ui(0x08202C)
        material.emission.intensity = 0.35

        // 原「波纹叠加层」已移除：它与水面仅差 2mm，掠射视角下 z-fighting 出白色多边形斑，
        // 且 43m 平面边缘在快照里直接露矩形硬边。水面动感改为只依赖法线双速滚动。

        return node
    }

    /// 水域染色：只换浅水端颜色并重生成深度渐变，保留「近浅远深」结构。
    static func applyShallowTint(_ color: UIColor, to material: SCNMaterial) {
        material.diffuse.contents = depthGradientTexture(shallow: color,
                                                        deep: VisualColor.ui(VisualSpec.Water3D.deepColorHex))
        material.diffuse.wrapS = .clamp
        material.diffuse.wrapT = .clamp
    }

    // MARK: - 着色器

    /// 顶点：3 组 Gerstner（GLSL，SceneKit shader modifier）
    ///
    /// **当前停用**：geometry 入口改写 `_geometry.position` 后，44m 水面在离屏快照里被
    /// 拉成一个悬空多边形块（low 档无 shader 一向正常，正好对照定位），模拟器与快照两条
    /// 渲染路径都复现。波形改由法线双速滚动承载（观感损失远小于水面变形），
    /// 待真机验证 geometry modifier 行为后再开。
    private static let geometryModifier = """
    uniform float uTime;
    uniform float uAmp0;
    uniform float uAmp1;
    uniform float uAmp2;
    uniform float uLen0;
    uniform float uLen1;
    uniform float uLen2;
    uniform float uDirX0;
    uniform float uDirZ0;
    uniform float uDirX1;
    uniform float uDirZ1;
    uniform float uDirX2;
    uniform float uDirZ2;

    #pragma body
    // SCNPlane 在对象空间是 XY 面、法线为 +Z；节点绕 X 轴 -90° 后对象 +Z 才是世界 +Y。
    // 原实现写的是 .y（沿水面平移）且除零保护缺失，快照里整片水面被拉成多边形浮块。
    vec3 p = _geometry.position.xyz;
    float k0 = 6.2831853 / max(uLen0, 0.1);
    float k1 = 6.2831853 / max(uLen1, 0.1);
    float k2 = 6.2831853 / max(uLen2, 0.1);
    float h = 0.0;
    h += uAmp0 * sin(dot(vec2(uDirX0, uDirZ0), p.xy) * k0 - uTime * sqrt(9.81 * k0));
    h += uAmp1 * sin(dot(vec2(uDirX1, uDirZ1), p.xy) * k1 - uTime * sqrt(9.81 * k1));
    h += uAmp2 * sin(dot(vec2(uDirX2, uDirZ2), p.xy) * k2 - uTime * sqrt(9.81 * k2));
    _geometry.position.z += h;
    """

    // MARK: - 程序化贴图（无 DCC 资产时的可替换槽位）

    /// 深度渐变贴图（4×256）：纵向由浅水色过渡到深水色。
    /// 贴图 v 轴与水面的纵深轴对齐，因此「近岸浅、远水深」不需要任何着色器。
    static func depthGradientTexture(shallow: UIColor, deep: UIColor) -> UIImage {
        if let cached = TextureCache.depthGradient,
           TextureCache.depthShallow == shallow,
           TextureCache.depthDeep == deep {
            return cached
        }
        var sr: CGFloat = 0, sg: CGFloat = 0, sb: CGFloat = 0, sa: CGFloat = 0
        shallow.getRed(&sr, green: &sg, blue: &sb, alpha: &sa)
        var dr: CGFloat = 0, dg: CGFloat = 0, db: CGFloat = 0, da: CGFloat = 0
        deep.getRed(&dr, green: &dg, blue: &db, alpha: &da)

        let h = 256
        let image = PixelMetrics(size: CGSize(width: 4, height: h)).image { c, w, height in
            for y in 0..<height {
                // y=0（贴图顶端）映射远端深海，y=height-1 映射近岸浅水。
                let t = CGFloat(y) / CGFloat(max(height - 1, 1))
                let color = UIColor(red: dr + (sr - dr) * t,
                                    green: dg + (sg - dg) * t,
                                    blue: db + (sb - db) * t,
                                    alpha: 1)
                c.setFillColor(color.cgColor)
                c.fill(CGRect(x: 0, y: y, width: w, height: 1))
            }
        }
        TextureCache.depthGradient = image
        TextureCache.depthShallow = shallow
        TextureCache.depthDeep = deep
        return image
    }

    /// 透明度渐变贴图（4×256，灰度=不透明度）：远端更不透明，近岸看得穿。
    static func alphaGradientTexture(shallow: CGFloat, deep: CGFloat) -> UIImage {
        if let cached = TextureCache.alphaGradient,
           TextureCache.alphaShallow == shallow,
           TextureCache.alphaDeep == deep {
            return cached
        }
        let h = 256
        let image = PixelMetrics(size: CGSize(width: 4, height: h)).image { c, w, height in
            for y in 0..<height {
                let t = CGFloat(y) / CGFloat(max(height - 1, 1))
                let value = deep + (shallow - deep) * t
                c.setFillColor(UIColor(white: value, alpha: 1).cgColor)
                c.fill(CGRect(x: 0, y: y, width: w, height: 1))
            }
        }
        TextureCache.alphaGradient = image
        TextureCache.alphaShallow = shallow
        TextureCache.alphaDeep = deep
        return image
    }

    /// 波纹高光层（256×256，可平铺）：两频干涉的正弦纹理，配合 additive 出第二速度的水光流动。
    static func rippleTexture(size: Int = 256) -> UIImage {
        if let cached = TextureCache.ripple { return cached }
        let image = PixelMetrics(size: CGSize(width: size, height: size)).image { c, w, h in
            c.setFillColor(UIColor.clear.cgColor)
            c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            for y in 0..<h {
                for x in 0..<w {
                    let u = CGFloat(x) / CGFloat(w) * .pi * 2
                    let v = CGFloat(y) / CGFloat(h) * .pi * 2
                    let n = (sin(u * 3 + v * 2) + sin(v * 5 - u * 4) + sin((u + v) * 6)) / 3
                    let a = max(0, n) * 0.35
                    guard a > 0.02 else { continue }
                    c.setFillColor(UIColor(white: 1, alpha: a).cgColor)
                    c.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        TextureCache.ripple = image
        return image
    }

    static func normalTexture(size: Int = VisualSpec.Water3D.normalSizePx) -> UIImage {
        if let cached = TextureCache.normal { return cached }
        let metrics = PixelMetrics(size: CGSize(width: size, height: size))
        let image = metrics.image { c, w, h in
            for y in 0..<h {
                for x in 0..<w {
                    let u = CGFloat(x) / CGFloat(w) * .pi * 2
                    let v = CGFloat(y) / CGFloat(h) * .pi * 2
                    // 两层不同频率的正弦叠加出可平铺法线
                    let dx = 0.5 * sin(u * 3) * cos(v * 2) + 0.5 * sin(u * 7 + v * 3)
                    let dy = 0.5 * cos(v * 3) * sin(u * 2) + 0.5 * cos(v * 6 - u * 2)
                    let nx = dx * 0.5 + 0.5
                    let ny = dy * 0.5 + 0.5
                    c.setFillColor(UIColor(red: nx, green: ny, blue: 1.0, alpha: 1).cgColor)
                    c.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        TextureCache.normal = image
        return image
    }

    static func causticTexture(size: Int = 256) -> UIImage {
        if let cached = TextureCache.caustic { return cached }
        let metrics = PixelMetrics(size: CGSize(width: size, height: size))
        let image = metrics.image { c, w, h in
            c.setFillColor(UIColor.clear.cgColor)
            c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            for y in 0..<h {
                for x in 0..<w {
                    let u = CGFloat(x) / CGFloat(w) * .pi * 2
                    let v = CGFloat(y) / CGFloat(h) * .pi * 2
                    let n = (sin(u * 5 + v * 2) + sin(v * 6 - u * 3) + sin((u + v) * 4)) / 3
                    let a = max(0, n) * 0.5
                    guard a > 0.02 else { continue }
                    c.setFillColor(UIColor(white: 1, alpha: a).cgColor)
                    c.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        TextureCache.caustic = image
        return image
    }

    private enum TextureCache {
        static var normal: UIImage?
        static var caustic: UIImage?
        static var ripple: UIImage?
        static var depthGradient: UIImage?
        static var depthShallow: UIColor?
        static var depthDeep: UIColor?
        static var alphaGradient: UIImage?
        static var alphaShallow: CGFloat?
        static var alphaDeep: CGFloat?
    }
}

/// 逐像素绘制的轻量封装（避免 UIGraphicsImageRenderer 的默认 sRGB 处理差异）
private struct PixelMetrics {
    let size: CGSize
    init(size: CGSize) { self.size = size }
    func image(_ draw: (CGContext, Int, Int) -> Void) -> UIImage {
        let w = Int(size.width)
        let h = Int(size.height)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: w, height: h))
        return renderer.image { ctx in
            draw(ctx.cgContext, w, h)
        }
    }
}

/// R2 三套光照（日光 / 黄昏 / 阴雨），切换 1.2s 过渡
enum LightingRig {

    enum Preset: String, CaseIterable, Identifiable {
        case day, dusk, overcast
        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .day: return "日光"
            case .dusk: return "黄昏"
            case .overcast: return "阴雨"
            }
        }

        var kelvin: CGFloat {
            switch self {
            case .day: return VisualSpec.Lighting3D.dayK
            case .dusk: return VisualSpec.Lighting3D.duskK
            case .overcast: return VisualSpec.Lighting3D.overcastK
            }
        }

        var lux: CGFloat {
            switch self {
            case .day: return VisualSpec.Lighting3D.dayLux
            case .dusk: return VisualSpec.Lighting3D.duskLux
            case .overcast: return VisualSpec.Lighting3D.overcastLux
            }
        }

        var skyColor: UIColor {
            switch self {
            case .day: return VisualColor.ui(0xBFE0F2)
            case .dusk: return VisualColor.ui(0xE9B98A)
            case .overcast: return VisualColor.ui(0xA8B4BC)
            }
        }

        var waterTint: UIColor {
            switch self {
            case .day: return VisualColor.ui(VisualSpec.Light.anchors["waterShallow"] ?? 0x2C6E9E)
            case .dusk: return VisualColor.ui(0x4A5E7A)
            case .overcast: return VisualColor.ui(0x4E6873)
            }
        }
    }

    /// 色温 K → 近似 RGB（Tanner Helland 近似，误差 <5%）
    static func color(kelvin: CGFloat) -> UIColor {
        let t = kelvin / 100
        var r: CGFloat
        var g: CGFloat
        var b: CGFloat
        if t <= 66 {
            r = 255
            g = 99.4708025861 * log(t) - 161.1195681661
            b = t <= 19 ? 0 : 138.5177312231 * log(t - 10) - 305.0447927307
        } else {
            r = 329.698727446 * pow(t - 60, -0.1332047592)
            g = 288.1221695283 * pow(t - 60, -0.0755148492)
            b = 255
        }
        func clamp(_ x: CGFloat) -> CGFloat { Swift.min(255, Swift.max(0, x)) }
        return UIColor(red: clamp(r) / 255, green: clamp(g) / 255, blue: clamp(b) / 255, alpha: 1)
    }

    /// lux → SCNLight.intensity（SceneKit 用 lumen，1 lx 按 0.1 lm 近似）
    static func intensity(lux: CGFloat) -> CGFloat { lux * 0.1 }
}
