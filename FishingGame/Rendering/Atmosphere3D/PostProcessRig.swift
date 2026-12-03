import Foundation
import SceneKit

/// R4 后处理定稿：直接把参数写在 `SCNCamera` 上，不重建 `SCNView`、不挂 `SCNTechnique`；
/// `apply(_:)` 幂等、即时生效，Tonemap / Bloom / DOF 三项可各自独立开关。
final class PostProcessRig {

    private let camera: SCNCamera

    /// 当前已生效的后处理组合（与相机实际参数一致，供场景与单测回读）。
    private(set) var applied: PostProcessSettings

    /// DOF 保守光圈 f/8（DOC-RENDER §3.3：f/8 近似）：窄光圈虚化最弱，
    /// 配合区间中值焦点，屏幕空间模糊半径不超过 `dofMaxBlurPt`（3pt）预算。
    private static let conservativeFStop: CGFloat = 8.0
    /// 光圈叶片 6 片：bokeh 圆顺，不出尖角；属于保守取值，不随档位变化。
    private static let conservativeBladeCount = 6
    /// Bloom 柔化半径（pt）：保守取值，避免水线 / 漂尾高光糊成一片。
    private static let bloomBlurRadiusPt: CGFloat = 8.0
    /// 曝光补偿 EV，镜像 render.tonemap.exposure（1.0 EV，允许区间 0.8–1.2；
    /// VisualSpec.PostProcess3D 未单列该 EV 值，此处与 PARAMS 保持同一口径）。
    private static let tonemapExposureEV: CGFloat = 1.0

    init(camera: SCNCamera) {
        self.camera = camera
        self.applied = PostProcessSettings(tonemap: false, bloom: false, dof: false)
        // 先落到无后处理基线：清掉相机默认的 HDR / Bloom / 景深残留，再按初始配置写入。
        apply(PostProcessSettings(tonemap: false, bloom: false, dof: false))
    }

    /// 即时生效：三项各自独立开关；重复调用同一组合不会产生叠加或残留。
    func apply(_ settings: PostProcessSettings) {
        applyTonemap(settings.tonemap)
        applyBloom(settings.bloom)
        applyDOF(settings.dof)
        applied = settings
    }

    // MARK: - Tonemap

    private func applyTonemap(_ enabled: Bool) {
        camera.wantsHDR = enabled
        // 关闭自动曝光适配：单场景曝光只由 exposureOffset 决定，避免画面自适应来回漂移。
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = enabled ? Self.tonemapExposureEV : 0
    }

    // MARK: - Bloom

    private func applyBloom(_ enabled: Bool) {
        camera.bloomThreshold = CGFloat(VisualSpec.Lighting3D.bloomThreshold)
        camera.bloomBlurRadius = Self.bloomBlurRadiusPt
        // 关 Bloom 只把强度归零；阈值 / 半径保留不影响画面（强度为 0 即无高光叠加）。
        camera.bloomIntensity = enabled ? CGFloat(VisualSpec.Lighting3D.bloomIntensity) : 0
    }

    // MARK: - DOF

    private func applyDOF(_ enabled: Bool) {
        if enabled {
            // 轻 DOF 只压远景：焦点取近焦 8m / 远焦 20m 的区间中值 14m——
            // 浮漂与近鱼（≤3m）自然落在焦内，20m 外远景轻微虚化，近景不被误伤。
            let midFocus = (CGFloat(VisualSpec.PostProcess3D.dofNearM) +
                            CGFloat(VisualSpec.PostProcess3D.dofFarM)) / 2
            camera.focusDistance = midFocus
            camera.fStop = Self.conservativeFStop
            camera.apertureBladeCount = Self.conservativeBladeCount
        } else {
            // 关 DOF 必须复位全部景深参数：焦点回 0、光圈与叶片归零，
            // SCNCamera 以 fStop = 0 表示关闭景深，绝不能留下残留模糊。
            camera.focusDistance = 0
            camera.fStop = 0
            camera.apertureBladeCount = 0
        }
    }
}
