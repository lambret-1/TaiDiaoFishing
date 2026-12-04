import Foundation
import SceneKit
import UIKit

/// R4 氛围导演：三套光照预设联动水面染色 / 雾 / 环境光 / 远景剪影 / 雨丝。
/// 切换一律走 `Lighting3D.transitionSec`（1.2s）事务过渡，禁止闪白闪黑；
/// 预设未变化时直接返回，不重复写属性。
final class AtmosphereDirector {

    private weak var scene: SCNScene?
    private weak var sunLight: SCNLight?
    private weak var ambientLight: SCNLight?
    private weak var waterMaterial: SCNMaterial?
    private weak var backdropNode: SCNNode?
    private let rainNode: RainNode?

    private var lastPreset: LightingRig.Preset?

    init(scene: SCNScene,
         sunLight: SCNLight?,
         ambientLight: SCNLight?,
         waterMaterial: SCNMaterial?,
         backdropNode: SCNNode?,
         rainNode: RainNode?) {
        self.scene = scene
        self.sunLight = sunLight
        self.ambientLight = ambientLight
        self.waterMaterial = waterMaterial
        self.backdropNode = backdropNode
        self.rainNode = rainNode
    }

    /// 每帧由场景调用：预设未变直接返回；变化时在 1.2s 事务内同步切换全部联动项。
    func refresh(preset: LightingRig.Preset) {
        guard preset != lastPreset else { return }
        lastPreset = preset

        let sunColor = LightingRig.color(kelvin: preset.kelvin)
        let sunIntensity = LightingRig.intensity(lux: preset.lux)

        SCNTransaction.begin()
        SCNTransaction.animationDuration = VisualSpec.Lighting3D.transitionSec

        // 主光色温 / 强度 + 环境光颜色 / 强度（环境光按预设分级：日 0.45 / 昏 0.30 / 阴 0.70）。
        sunLight?.color = sunColor
        sunLight?.intensity = sunIntensity
        ambientLight?.color = preset.skyColor
        ambientLight?.intensity = sunIntensity * Self.ambientRatio(for: preset)

        // 水面颜色由视深渐变 shader 自有，氛围导演不再整幅覆写 diffuse，避免压掉渐变与 IBL 反射。
        _ = waterMaterial

        // 雾：颜色随天光，衰减曲线按预设档位——阴雨最厚、黄昏次之、日光最薄；
        // 只做远景空气透视，不压住浮漂与近鱼。SceneKit 没有「浓度」字段，
        // 厚度由 fogDensityExponent（雾随距离增长的曲线指数）表达：指数越小雾越早变浓。
        scene?.fogColor = preset.skyColor
        scene?.fogDensityExponent = Self.fogExponent(for: preset)
        scene?.fogStartDistance = Self.fogStartDistance
        scene?.fogEndDistance = Self.fogEndDistance

        // 远景剪影换色（1.2s 过渡由本事务控制）。
        if let backdrop = backdropNode {
            BackdropFactory3D.applyPreset(preset, to: backdrop)
        }

        // 雨丝仅阴雨预设开启；其余预设整层隐藏，不留 draw call。
        rainNode?.setEnabled(preset == .overcast)

        SCNTransaction.commit()
    }

    // MARK: - 雾浓度档位

    /// 雾的起 / 止距离（米）：近景（漂、鱼）在起雾距离之内，远景在止雾距离处被雾吃满。
    private static let fogStartDistance: CGFloat = 6.0
    private static let fogEndDistance: CGFloat = 30.0

    private static func ambientRatio(for preset: LightingRig.Preset) -> CGFloat {
        switch preset {
        case .day: return 0.45
        case .dusk: return 0.30
        case .overcast: return 0.70
        }
    }

    private static func fogExponent(for preset: LightingRig.Preset) -> CGFloat {
        switch preset {
        case .day: return 2.0        // 曲线平缓：雾只吃住 20m 外的远景，天色通透
        case .dusk: return 1.4       // 中等：中景开始发灰，黄昏空气感
        case .overcast: return 0.8   // 曲线陡：6m 后迅速积雾，阴雨压抑感
        }
    }
}
