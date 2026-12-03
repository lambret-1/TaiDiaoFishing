import Foundation

/// R4 默认渲染偏好：按机型分档给出默认渲染后端与默认画质档，负责首次启动幂等迁移，
/// 以及 3D 不可用时回落 2D 的持久化与原因记录。
///
/// 为什么单独拆一层：机型判定 / 旧偏好迁移 / 回落记录都属于「偏好」而不是渲染场景本身，
/// 场景与设置页只读取这里的结论，避免把分档规则散落到 View 里。
enum RenderPreference {

    /// 渲染后端持久化键（与 `RendererMode.storageKey` 同一键，保持 @AppStorage 读写一致）
    static let rendererKey = RendererMode.storageKey
    /// 画质档持久化键（与 `QualityTier.storageKey` 同一键）
    static let qualityKey = QualityTier.storageKey
    /// 首次启动迁移完成标记：存在即说明默认值已落盘，后续绝不覆盖用户选择
    static let migratedKey = "taidiao.renderer.migrated"
    /// 3D 回落原因记录键：只写一次，供诊断与「同一会话只提示一次」判断
    static let fallbackReasonKey = "taidiao.render3d.fallback.reason"
    /// 旧版水面画质键（R2）：迁移期把 basic/standard 映射到新画质档后不再写入
    private static let legacyWaterQualityKey = "taidiao.waterQuality"

    // MARK: - 机型分档

    /// A15 及以上（iPhone14,x 起，含 iPhone SE 3）→ 3D；A14 及以下 / iPad / 未知串 → 2D；
    /// 模拟器统一按 3D 处理，方便在 CI 与本地验收 3D 路径。
    static func defaultRenderer(forHardware model: String) -> RendererMode {
        if model.contains("Simulator") { return .scene3d }
        guard model.hasPrefix("iPhone") else { return .spritekit }
        let body = model.dropFirst("iPhone".count)
        guard let major = majorVersion(from: body) else { return .spritekit }
        return major >= 14 ? .scene3d : .spritekit
    }

    /// 3D 默认中画质；2D 路径用不到后处理，默认低画质以保证低端机型流畅。
    static func defaultQuality(forHardware model: String) -> QualityTier {
        defaultRenderer(forHardware: model) == .scene3d ? .medium : .low
    }

    /// 机型大类文案：设置页「默认渲染策略」只读行展示用。
    static func hardwareClass(forHardware model: String) -> String {
        if model.contains("Simulator") { return "模拟器" }
        guard model.hasPrefix("iPhone") else { return "未知机型" }
        let body = model.dropFirst("iPhone".count)
        guard let major = majorVersion(from: body) else { return "未知机型" }
        return major >= 14 ? "A15 及以上" : "A14 及以下"
    }

    /// 解析硬件标识逗号前的主版本号（如 "iPhone14,5" → 14）；非数字前缀返回 nil。
    private static func majorVersion(from body: Substring) -> Int? {
        let digits = body.prefix(while: { $0.isNumber })
        guard let major = Int(digits) else { return nil }
        return major
    }

    // MARK: - 首次启动迁移（幂等）

    /// 首次启动把默认渲染与默认画质写入 UserDefaults；已迁移过、或用户已显式选择则绝不覆盖。
    /// 旧偏好迁移：旧 `taidiao.waterQuality` 存在且当时选了 3D 时，basic→low、standard→medium。
    static func migrateIfNeeded() {
        let defaults = UserDefaults.standard

        // 幂等闸门：迁移标记存在说明默认值早已落盘，直接返回，不碰任何既有偏好。
        if defaults.bool(forKey: migratedKey) { return }

        let model = DeviceTier.hardwareModel
        let preferredRenderer = defaultRenderer(forHardware: model)
        let preferredQuality = defaultQuality(forHardware: model)

        // 仅在键缺失时写默认值；用户手动选过的渲染后端 / 画质档原样保留。
        if defaults.string(forKey: rendererKey) == nil {
            defaults.set(preferredRenderer.rawValue, forKey: rendererKey)
        }

        // 画质档：旧水面档位优先承接（必须在写默认值之前判断，否则默认值会先把键占掉，
        // legacy 分支永远进不去），其次才落机型默认档。
        if defaults.string(forKey: qualityKey) == nil {
            var quality = preferredQuality
            if let legacy = defaults.string(forKey: legacyWaterQualityKey),
               defaults.string(forKey: rendererKey) == RendererMode.scene3d.rawValue {
                switch WaterQualityChoice(rawValue: legacy) {
                case .basic:
                    quality = .low
                case .standard:
                    quality = .medium
                case .auto, .none:
                    // auto 本就是按机型自动分档，迁移期直接采用当前机型默认档，不做映射。
                    break
                }
            }
            defaults.set(quality.rawValue, forKey: qualityKey)
        }

        defaults.set(true, forKey: migratedKey)
    }

    // MARK: - 3D 回落 2D

    /// 3D 不可用时把渲染后端写成 2D，并记录一次回落原因；重复调用不覆盖首次原因。
    static func fallbackToSpriteKit(reason: String) {
        let defaults = UserDefaults.standard
        defaults.set(RendererMode.spritekit.rawValue, forKey: rendererKey)

        // 原因只留第一条：后续再次回落不冲刷首因，诊断时能定位最早的失败模式。
        if defaults.string(forKey: fallbackReasonKey) == nil, !reason.isEmpty {
            defaults.set(reason, forKey: fallbackReasonKey)
        }
    }

    /// 本次安装是否发生过 3D → 2D 回落（依据持久化原因判断，跨启动保留）。
    static var hasFallenBack: Bool {
        UserDefaults.standard.string(forKey: fallbackReasonKey) != nil
    }
}
