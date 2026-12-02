import Foundation

/// 台钓漂相 —— 命名与真假口判定参考化绍新教学口径（17 种漂相、正口六条）。
/// 设计稿详见 docs/GAME-DESIGN.md。
enum FloatPhase: String, CaseIterable, Identifiable {
    case still        // 静止
    case lightTouch   // 轻点轻触：试探，假口
    case nod          // 连续点动：试探加深，假口
    case panic        // 乱口：杂鱼闹窝，假口
    case dip          // 顿口：短促有力下沉，真口
    case rise         // 顶漂：上送，真口（大鱼多送标）
    case drift        // 移漂：横向走，真口
    case blackSlip    // 黑漂：拉入水下，真口（多为小鱼抢食）

    var id: String { rawValue }

    var isTrueBite: Bool {
        switch self {
        case .dip, .rise, .drift, .blackSlip: return true
        default: return false
        }
    }

    var displayName: String {
        switch self {
        case .still: return "静止"
        case .lightTouch: return "轻点轻触"
        case .nod: return "连续点动"
        case .panic: return "乱口"
        case .dip: return "顿口"
        case .rise: return "顶漂"
        case .drift: return "移漂"
        case .blackSlip: return "黑漂"
        }
    }

    var action: String {
        switch self {
        case .still: return "静观"
        case .lightTouch, .nod, .panic: return "假口 · 稳住别提"
        case .dip, .rise, .drift, .blackSlip: return "真口 · 果断提竿"
        }
    }

    /// 漂尾目标位移（单位：目），负值=下沉，正值=上浮。
    func targetOffset(isBig: Bool) -> Double {
        switch self {
        case .still, .panic: return 0
        case .lightTouch: return -0.25
        case .nod: return -0.35
        case .dip: return isBig ? -1.0 : -1.25
        case .rise: return isBig ? 1.8 : 1.2
        case .drift: return -0.3
        case .blackSlip: return -3.0
        }
    }

    /// 表示层叠加的正弦抖动幅度（目）。乱口 ±0.35（docs/GAME-DESIGN.md:13 唯一口径），
    /// 其余相位为 0。M-03：抖动幅度只在此处定义，表示层不得自建常量。
    var jitterAmplitude: Double {
        self == .panic ? 0.35 : 0
    }
}
