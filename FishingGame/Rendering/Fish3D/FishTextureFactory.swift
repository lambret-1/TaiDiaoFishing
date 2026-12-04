import Foundation
import SceneKit
import UIKit

/// R3 鱼体贴图出口：漫反射贴图按鱼种取 Assets 既有成鱼贴图；
/// 法线贴图为程序化正弦鳞片高度场，静态缓存避免每帧重绘；贴图缺失时材质退化为纯色，不崩。
enum FishTextureFactory {

    /// 粗糙度常量：鱼鳞介于哑光皮肤与湿滑反光之间，固定 0.42。
    static let roughnessConstant: CGFloat = 0.42

    /// 鳞片法线贴图在 UV 上的平铺次数（体轴方向 × 截面方向）。
    static let normalTileX: CGFloat = 8
    static let normalTileY: CGFloat = 6

    /// 法线贴图强度：过大会让鳞片凸起像硬壳，0.6 保留 PBR 柔光下的细微起伏。
    static let normalIntensity: CGFloat = 0.6

    /// 程序化法线贴图边长（px），256 足够覆盖鳞片尺度且显存占用可控。
    private static let normalSizePx = 256

    /// 鱼种漫反射贴图：fish_<assetKey>_adult；缺失返回 nil，由调用方降级纯色。
    static func bodyDiffuseImage(species: VisualSpec.FishSpecies) -> UIImage? {
        UIImage(named: "fish_\(species.assetKey)_adult")
    }

    /// 程序化鳞片法线贴图：两层不同频率正弦叠加成可平铺高度场，解析梯度转法线，静态缓存。
    static func scaleNormalTexture() -> UIImage {
        if let cached = TextureCache.normal { return cached }
        let size = normalSizePx
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let image = renderer.image { context in
            let cg = context.cgContext
            let freqU = 10.0
            let freqV = 7.0
            let freqMix = 5.0
            for y in 0..<size {
                for x in 0..<size {
                    let u = CGFloat(x) / CGFloat(size) * 2.0 * .pi
                    let v = CGFloat(y) / CGFloat(size) * 2.0 * .pi
                    // 高度场 h = sin(u·a)·cos(v·b) + 0.5·sin(u·c + v·d)，
                    // 对 u/v 求偏导得到梯度，再换算成切线空间法线。
                    let dhdu = cos(u * freqU) * cos(v * freqV) * freqU
                             + 0.5 * cos(u * freqMix + v * freqV) * freqMix
                    let dhdv = -sin(u * freqU) * sin(v * freqV) * freqV
                             + 0.5 * cos(u * freqMix + v * freqV) * freqV
                    let nx = -dhdu * 0.16
                    let ny = -dhdv * 0.16
                    let nz = 1.0
                    let len = sqrt(nx * nx + ny * ny + nz * nz)
                    let red = CGFloat(nx / len) * 0.5 + 0.5
                    let green = CGFloat(ny / len) * 0.5 + 0.5
                    cg.setFillColor(UIColor(red: red, green: green, blue: 0.5, alpha: 1).cgColor)
                    cg.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        TextureCache.normal = image
        return image
    }

    /// 法线贴图平铺变换：8×6 重复，配合上面的解析高度场形成连续鳞片。
    static func normalContentsTransform() -> SCNMatrix4 {
        SCNMatrix4MakeScale(Float(normalTileX), Float(normalTileY), 1.0)
    }

    /// 程序化粗糙度贴图：鳞区 / 腹部 / 鳍根三档灰度（白=粗糙，黑=光滑）。
    /// 128×128 平铺；无贴图槽位时调用方回退 `roughnessConstant`。
    static func roughnessTexture() -> UIImage {
        if let cached = TextureCache.roughness { return cached }
        let size = 128
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let image = renderer.image { context in
            let cg = context.cgContext
            for y in 0..<size {
                for x in 0..<size {
                    let u = CGFloat(x) / CGFloat(size)
                    let v = CGFloat(y) / CGFloat(size)
                    // 三档：腹部（v 低）偏粗糙 0.70；鳞区中段 0.55；鳍根（u 高，近头）偏光滑 0.35。
                    var roughness: CGFloat = 0.55
                    if v < 0.35 { roughness = 0.70 }
                    if u > 0.78 { roughness = 0.35 }
                    // 细微波纹扰动，避免大面积平整色块。
                    let noise = 0.04 * sin(u * 12.0 * .pi) * cos(v * 9.0 * .pi)
                    roughness = Swift.min(0.9, Swift.max(0.2, roughness + noise))
                    let gray = roughness * 255
                    cg.setFillColor(UIColor(white: gray / 255, alpha: 1).cgColor)
                    cg.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        TextureCache.roughness = image
        return image
    }

    /// 贴图缺失时的兜底纯色（水下染色基准色），保证 PBR 材质仍有合法漫反射。
    static func fallbackBodyColor() -> UIColor {
        VisualColor.ui(VisualSpec.Light.anchors["submerged"] ?? 0x123F63)
    }

    private enum TextureCache {
        static var normal: UIImage?
        static var roughness: UIImage?
    }
}
