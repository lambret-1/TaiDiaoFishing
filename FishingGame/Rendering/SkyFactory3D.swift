import SceneKit
import UIKit

/// 天穹节点：背面渲染的大半径球 + 太阳光晕面片。
/// 渐变在片元按局部法线高度插值；不依赖 clear color 纯色兜底。
enum SkyFactory3D {

    static let skyNodeName = "sky"

    /// 装配天穹：半球壳（半径 > 远景距离）+ 太阳光晕面片。
    static func makeSky(preset: LightingRig.Preset) -> SCNNode {
        let root = SCNNode()
        root.name = Self.skyNodeName

        let sphere = SCNSphere(radius: 60)
        sphere.segmentCount = 32
        let skyMaterial = SCNMaterial()
        skyMaterial.lightingModel = .constant
        skyMaterial.isDoubleSided = false
        skyMaterial.cullMode = .front
        // 天顶→地平线渐变烘进贴图：fragment 入口拿不到 _geometry，写 shader 会在运行时编译失败（已实测）。
        skyMaterial.diffuse.contents = Self.gradientImage(preset: preset)
        skyMaterial.diffuse.wrapS = .clamp
        skyMaterial.diffuse.wrapT = .clamp
        sphere.materials = [skyMaterial]

        let dome = SCNNode(geometry: sphere)
        root.addChildNode(dome)

        // 太阳光晕：高位侧逆光方向，柔边 additive 面片。
        let haloPlane = SCNPlane(width: 8, height: 8)
        let haloMaterial = SCNMaterial()
        haloMaterial.lightingModel = .constant
        haloMaterial.diffuse.contents = Self.haloImage()
        haloMaterial.blendMode = .add
        haloMaterial.writesToDepthBuffer = false
        haloPlane.materials = [haloMaterial]
        let halo = SCNNode(geometry: haloPlane)
        halo.position = SCNVector3(18, 26, -30)
        root.addChildNode(halo)

        return root
    }

    /// 天穹纵向渐变贴图（2×256）：顶端天顶色，底端地平线色。
    private static func gradientImage(preset: LightingRig.Preset) -> UIImage {
        let top = zenithColor(preset: preset)
        let bottom = horizonColor(preset: preset)
        var tr: CGFloat = 0, tg: CGFloat = 0, tb: CGFloat = 0, ta: CGFloat = 0
        top.getRed(&tr, green: &tg, blue: &tb, alpha: &ta)
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        bottom.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        let height = 256
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2, height: height))
        return renderer.image { context in
            let cg = context.cgContext
            for y in 0..<height {
                let t = CGFloat(y) / CGFloat(height - 1)
                let color = UIColor(red: tr + (br - tr) * t,
                                    green: tg + (bg - tg) * t,
                                    blue: tb + (bb - tb) * t,
                                    alpha: 1)
                cg.setFillColor(color.cgColor)
                cg.fill(CGRect(x: 0, y: y, width: 2, height: 1))
            }
        }
    }

    private static func zenithColor(preset: LightingRig.Preset) -> UIColor {
        switch preset {
        case .day: return VisualColor.ui(0x6FA9CC)
        case .dusk: return VisualColor.ui(0x3C3350)
        case .overcast: return VisualColor.ui(0x66707A)
        }
    }

    private static func horizonColor(preset: LightingRig.Preset) -> UIColor {
        switch preset {
        case .day: return VisualColor.ui(0xC6E0EC)
        case .dusk: return VisualColor.ui(0xE39A62)
        case .overcast: return VisualColor.ui(0xA8B4BC)
        }
    }

    private static func haloImage() -> UIImage {
        let size = CGSize(width: 128, height: 128)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            let cg = context.cgContext
            let center = CGPoint(x: 64, y: 64)
            let halo = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [UIColor(white: 1, alpha: 0.22).cgColor,
                                           UIColor.clear.cgColor] as CFArray,
                                  locations: [0.0, 1.0])!
            cg.drawRadialGradient(halo,
                                  startCenter: center, startRadius: 0,
                                  endCenter: center, endRadius: 64,
                                  options: [])
        }
    }
}
