import Foundation

/// 渲染偏好（去设备化）：固定默认值、首次启动幂等迁移、3D 技术异常的会话级回落与原因留痕。
///
/// 设计口径：
/// - 默认选择（3D + 中画质）与用户显式选择都只落在 UserDefaults，不按机型/芯片判定；
/// - 3D 起不来时只在本次会话内回落 2D，不回写用户持久偏好，下次启动重新评估；
/// - 回落原因仅作诊断遥测，不作为禁用 3D 的闸门。
enum RenderPreference {

    /// 渲染后端持久化键（与 `RendererMode.storageKey` 同一键，保持 @AppStorage 读写一致）
    static let rendererKey = RendererMode.storageKey
    /// 画质档持久化键（与 `QualityTier.storageKey` 同一键）
    static let qualityKey = QualityTier.storageKey
    /// 首次启动迁移完成标记：存在即说明默认值已落盘，后续绝不覆盖用户选择
    static let migratedKey = "taidiao.renderer.migrated"
    /// 3D 回落原因记录键：只写一次，仅供诊断留痕
    static let fallbackReasonKey = "taidiao.render3d.fallback.reason"
    /// 首启「画面风格」选择页闸门键：存在即不再弹出风格选择页
    static let styleOnboardingKey = "taidiao.style.onboarding.seen.v1"
    /// 旧版水面画质键：迁移期把 basic/standard/auto 映射到新画质档后不再写入
    private static let legacyWaterQualityKey = "taidiao.waterQuality"

    /// 全新安装且用户未选择时的默认渲染后端（固定 3D，不按机型判定）。
    static let defaultRenderer: RendererMode = .scene3d
    /// 全新安装且用户未选择时的默认画质档（固定中）。
    static let defaultQuality: QualityTier = .medium

    // MARK: - 会话级回落（内存态，不落盘）

    /// 本次会话内因技术异常回落到 2D；仅内存态，不写 `rendererKey`。
    private static var sessionFallbackTo2D = false

    /// 本次会话是否应以 2D 装配（持久偏好保持不变）。
    static var sessionPrefersSpriteKit: Bool { sessionFallbackTo2D }

    /// 有效后端：会话回落优先，否则读持久偏好。
    static var effectiveRenderer: RendererMode {
        sessionFallbackTo2D ? .spritekit : RendererMode.current
    }

    // MARK: - 首次启动迁移（幂等）

    /// 首次启动把默认渲染与默认画质写入 UserDefaults；已迁移过、或用户已显式选择则绝不覆盖。
    /// 旧偏好迁移：旧 `taidiao.waterQuality` 存在时 basic→low、standard→medium、auto→medium。
    static func migrateIfNeeded() {
        let defaults = UserDefaults.standard

        // 幂等闸门：迁移标记存在说明默认值早已落盘，直接返回，不碰任何既有偏好。
        if defaults.bool(forKey: migratedKey) { return }

        // 仅在键缺失时写默认值；用户手动选过的渲染后端原样保留。
        if defaults.string(forKey: rendererKey) == nil {
            defaults.set(defaultRenderer.rawValue, forKey: rendererKey)
        }

        // 画质档：旧水面档位优先承接（必须在写默认值之前判断，否则默认值会先把键占掉，
        // legacy 分支永远进不去），其次才落固定默认档（中）。
        if defaults.string(forKey: qualityKey) == nil {
            var quality = defaultQuality
            if let legacy = defaults.string(forKey: legacyWaterQualityKey) {
                switch WaterQualityChoice(rawValue: legacy) {
                case .basic:
                    quality = .low
                case .standard:
                    quality = .medium
                case .auto, .none:
                    // 去设备化后 auto 不再按机型分档，迁移期固定取中画质。
                    quality = .medium
                }
            }
            defaults.set(quality.rawValue, forKey: qualityKey)
        }

        defaults.set(true, forKey: migratedKey)
    }

    // MARK: - 3D 会话回落

    /// 记录一次 3D → 2D 会话回落：只置内存覆盖 + 留痕原因，不改写持久渲染偏好。
    /// 重复调用不冲刷首条原因；持久 `rendererKey` 保持用户原选择。
    static func recordSessionFallback(reason: String) {
        sessionFallbackTo2D = true

        let defaults = UserDefaults.standard
        // 原因只留第一条：后续再次回落不冲刷首因，诊断时能定位最早的失败模式。
        if defaults.string(forKey: fallbackReasonKey) == nil, !reason.isEmpty {
            defaults.set(reason, forKey: fallbackReasonKey)
        }
    }

    /// 本次安装是否留过 3D 回落原因（仅诊断遥测，不作为禁用 3D 的闸门）。
    static var hasFallenBack: Bool {
        UserDefaults.standard.string(forKey: fallbackReasonKey) != nil
    }

    /// 重置会话级回落覆盖（测试用；不影响持久偏好）。
    static func resetSessionFallback() {
        sessionFallbackTo2D = false
    }
}
