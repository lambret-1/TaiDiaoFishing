import UIKit
import CoreGraphics

/// 程序化环境贴图出口：渐变天空 + 太阳光晕，赋给 `SCNScene.lightingEnvironment.contents`。
/// 不依赖任何 DCC 资产；三预设分别出图，PBR 材质据此自动出 Fresnel 反射。
enum EnvironmentTextureFactory {

    /// 环境贴图边长（立方体贴图的单面带，512×256 渐变足够收敛高光）。
    private static let envWidth = 512
    private static let envHeight = 256

    /// 按光照预设生成环境天空图：上半天顶色 → 下半天际色，右侧叠加太阳光晕。
    static func skyImage(preset: LightingRig.Preset) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: envWidth, height: envHeight))
        return renderer.image { context in
            let cg = context.cgContext
            let bounds = CGRect(x: 0, y: 0, width: envWidth, height: envHeight)

            // 垂直渐变：顶部天顶，底部天际。
            let zenith = Self.zenithColor(preset: preset)
            let horizon = Self.horizonColor(preset: preset)
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: [horizon.cgColor, zenith.cgColor] as CFArray,
                                      locations: [0.0, 1.0])!
            cg.drawLinearGradient(gradient,
                                  start: CGPoint(x: 0, y: 0),
                                  end: CGPoint(x: 0, y: envHeight),
                                  options: [])

            // 太阳光晕：径向柔边圆，强度 ≤0.22，不压近景高光判断。
            let sunCenter = CGPoint(x: CGFloat(envWidth) * 0.72, y: CGFloat(envHeight) * 0.30)
            let sunRadius = CGFloat(envWidth) * 0.18
            let halo = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [UIColor(white: 1, alpha: 0.22).cgColor,
                                           UIColor.clear.cgColor] as CFArray,
                                  locations: [0.0, 1.0])!
            cg.drawRadialGradient(halo,
                                   startCenter: sunCenter, startRadius: 0,
                                   endCenter: sunCenter, endRadius: sunRadius,
                                   options: [])
            cg.setFillColor(UIColor(white: 1, alpha: 0.35).cgColor)
            cg.fillEllipse(in: CGRect(x: sunCenter.x - 6, y: sunCenter.y - 6, width: 12, height: 12))
            _ = bounds
        }
    }

    private static func zenithColor(preset: LightingRig.Preset) -> UIColor {
        switch preset {
        case .day: return VisualColor.ui(0xBFE0F2)
        case .dusk: return VisualColor.ui(0x6E5A7A)
        case .overcast: return VisualColor.ui(0x8B969C)
        }
    }

    private static func horizonColor(preset: LightingRig.Preset) -> UIColor {
        switch preset {
        case .day: return VisualColor.ui(0xD8ECF4)
        case .dusk: return VisualColor.ui(0xE9B98A)
        case .overcast: return VisualColor.ui(0xA8B4BC)
        }
    }
}
