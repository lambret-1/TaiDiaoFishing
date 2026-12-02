import Foundation

/// 调目 / 钓目（议题二 V-06）：真实的浮漂调钓参数，直接参与漂相计算，不是显示数字。
///
/// 口径（docs/PROPORTION-TABLE.md §4 有同表）：
/// - 调目 1–8：调目越高越钝 → 单目承载浮力大，鱼吸饵需要更大吸力才动漂。
///   `windowScale = 1 − (调目 − 4) × 0.04`，区间 0.80…1.16（调 8 窗口最短、调 1 最长）。
/// - 钓目 0–8：钓目越大越钝（子线弯曲多）→ 真口幅度变小、黑漂速度变慢。
///   `amplitudeScale = 1 − (钓目 − 2) × 0.06 − (调目 − 4) × 0.03`，区间 0.65…1.20。
///   `blackSlipScale = 1 + (钓目 − 2) × 0.05 − (调目 − 4) × 0.02`，区间 0.85…1.20。
/// - 默认 调 4 钓 2：三档系数均为 1.0（标准档手感基线，不改变已验收的漂相数值）。
/// - 静止露目 = 钓目（0 目为平水，上限 7 目）。
struct TuningSetup: Equatable {

    /// 调目 1…8
    var floatEyes: Int
    /// 钓目 0…8
    var fishEyes: Int

    static let floatEyesRange: ClosedRange<Int> = 1...8
    static let fishEyesRange: ClosedRange<Int> = 0...8

    static let `default` = TuningSetup(floatEyes: 4, fishEyes: 2)

    init(floatEyes: Int, fishEyes: Int) {
        self.floatEyes = Swift.min(Swift.max(floatEyes, Self.floatEyesRange.lowerBound),
                                   Self.floatEyesRange.upperBound)
        self.fishEyes = Swift.min(Swift.max(fishEyes, Self.fishEyesRange.lowerBound),
                                  Self.fishEyesRange.upperBound)
    }

    // MARK: - 派生口径

    /// 静止时露出水面的目数（HUD 基准，漂尾实际下沉量 = 7 − restEyes）
    var restEyes: Int {
        Swift.min(VisualSpec.Float.eyeSegments, Swift.max(0, fishEyes))
    }

    /// 真口幅度系数（钓目越大越钝）
    var amplitudeScale: Double {
        let raw = 1.0
            - Double(fishEyes - 2) * 0.06
            - Double(floatEyes - 4) * 0.03
        return Swift.min(1.20, Swift.max(0.65, raw))
    }

    /// 真口窗口系数（调目越高越钝，窗口越短）
    var windowScale: Double {
        let raw = 1.0 - Double(floatEyes - 4) * 0.04
        return Swift.min(1.16, Swift.max(0.80, raw))
    }

    /// 黑漂速度系数（钓目差越大，拉漂越慢）
    var blackSlipScale: Double {
        let raw = 1.0
            + Double(fishEyes - 2) * 0.05
            - Double(floatEyes - 4) * 0.02
        return Swift.min(1.20, Swift.max(0.85, raw))
    }

    /// 调钓档位描述，供 HUD / 设置页展示
    var label: String { "调 \(floatEyes) 钓 \(fishEyes)" }

    /// 钝感描述（钓目相对调目越高越钝）
    var bluntnessText: String {
        let delta = fishEyes - floatEyes
        switch delta {
        case ..<(-2): return "极灵 · 口快但假信号多"
        case -2 ... -1: return "偏灵 · 抓轻口"
        case 0: return "标准 · 调钓同目"
        case 1 ... 2: return "偏钝 · 抗小鱼"
        default: return "很钝 · 等死口与黑漂"
        }
    }

    /// 三档钓场推荐值（设置页展示，不强制）
    static func recommended(for difficulty: Difficulty) -> TuningSetup {
        switch difficulty {
        case .casual: return TuningSetup(floatEyes: 4, fishEyes: 3)
        case .standard: return .default
        case .master: return TuningSetup(floatEyes: 5, fishEyes: 2)
        }
    }

    // MARK: - 持久化（UserDefaults，键名稳定，删档不影响）

    private enum Keys {
        static let floatEyes = "taidiao.tuning.floatEyes"
        static let fishEyes = "taidiao.tuning.fishEyes"
    }

    static func load(from defaults: UserDefaults = .standard) -> TuningSetup {
        let floatEyes = defaults.object(forKey: Keys.floatEyes) as? Int ?? TuningSetup.default.floatEyes
        let fishEyes = defaults.object(forKey: Keys.fishEyes) as? Int ?? TuningSetup.default.fishEyes
        return TuningSetup(floatEyes: floatEyes, fishEyes: fishEyes)
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(floatEyes, forKey: Keys.floatEyes)
        defaults.set(fishEyes, forKey: Keys.fishEyes)
    }
}
