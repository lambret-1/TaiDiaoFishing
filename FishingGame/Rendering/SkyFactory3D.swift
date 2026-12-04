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
        sphere.heightSegmentCount = 16
        let skyMaterial = SCNMaterial()
        skyMaterial.lightingModel = .constant
        skyMaterial.isDoubleSided = false
        skyMaterial.cullMode = .front
        skyMaterial.diffuse.contents = Self.zenithColor(preset: preset)
        skyMaterial.shaderModifiers = [.fragment: Self.gradientModifier]
        skyMaterial.setValue(Self.zenithColor(preset: preset).cgColor, forKey: "uZenith")
        skyMaterial.setValue(Self.horizonColor(preset: preset).cgColor, forKey: "uHorizon")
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

    private static let gradientModifier = """
    uniform vec3 uZenith;
    uniform vec3 uHorizon;

    #pragma body
    float h = clamp(_geometry.position.y / 60.0 * 0.5 + 0.5, 0.0, 1.0);
    _surface.diffuse.rgb = mix(uHorizon, uZenith, h);
    """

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
