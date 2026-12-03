import Foundation

/// R3 出场演出阶段：未中鱼隐藏 → 跃水 → 水下鱼影 → 入护前完整鱼体展示 → 结束。
///
/// 为什么把时间轴放在纯值类型里：阶段推进不依赖 SCNNode，单测可以固定 dt 序列逐帧核对；
/// 渲染层（FishingScene3DView）只读取 `phase / fogBlend / shadowAlpha` 把姿态写到 rig 上。
enum FishPresentationPhase: Equatable {
    /// 未中鱼 / 演出尚未开始：场景里鱼节点数必须为 0。
    case hidden
    /// 跃水段：0 … breachTotal（上升 + 滞空 + 落水）。
    case breach(elapsed: Double)
    /// 水下鱼影段：独立剪影层，鱼体本身不透明，只做深度雾混色。
    case underwater(elapsed: Double)
    /// 入护前完整鱼体展示段：浮出水面、LOD 切近、慢速偏航示人。
    case showcase(elapsed: Double)
    /// 演出结束：隐藏并归位 rig。
    case finished
}

/// 出场闸门：未中鱼时场景里不允许出现任何鱼体节点；只允许鱼星 / 水纹暗示（沿用既有 ripple 事件）。
enum FishPresenceGate {

    /// 未中鱼恒返回 0；中鱼后在 `VisualSpec.FishRender.catchRevealSeconds`（0.3s）可见时限内必须 ≥1。
    /// - Parameters:
    ///   - isHooked: 本口是否已中鱼（来自 GameViewModel）。
    ///   - secondsSinceHook: 距提竿命中的秒数；负值 / 非有限值按未中鱼处理。
    static func visibleFishNodeCount(isHooked: Bool, secondsSinceHook: Double) -> Int {
        guard isHooked else { return 0 }
        guard secondsSinceHook.isFinite, secondsSinceHook >= 0 else { return 0 }
        return 1
    }
}

/// 出场演出导演：按 `isShowingCatchFish`（窗口时长与 `showCatchFish(for: 2.6)` 对齐）推进阶段机，
/// 产出渲染层需要的雾混色、剪影 alpha、跃水高度与水花触发信号。
struct FishAppearanceDirector {

    // MARK: - 时间轴（边界由 VisualSpec.Fish3D 的 breach 三段常量相加得出）

    /// 跃水总时长 = 上升 + 滞空 + 落水，避免三段时长在两处口径漂移。
    private static let breachTotal = VisualSpec.Fish3D.breachRiseSec
        + VisualSpec.Fish3D.breachHangSec
        + VisualSpec.Fish3D.breachFallSec

    /// 水下鱼影窗口（R3 时间轴 0.94→1.40s）：跃水结束到入护前展示开始之间的剪影逗留段。
    /// 该窗口未单列 PARAM，取时间轴锚点相减；左右边界分别由 `breachTotal` 与 `showcaseSeconds` 收口。
    private static let underwaterSeconds: Double = 0.46

    /// 展示段起点：跃水结束 + 水下鱼影窗口。
    private static let showcaseStart = breachTotal + underwaterSeconds

    /// 整场演出总时长：跃水 + 鱼影 + 展示，与 GameViewModel 的展示窗口对齐。
    private static let presentationTotal = showcaseStart + VisualSpec.Fish3D.showcaseSeconds

    // MARK: - 跃水分档（契约 §4：按体长分档跃高）

    /// 体长分档阈值（m）：≤ 该值按小鱼档跃高，超过按大鱼档。
    private static let smallFishLengthMeters: Double = 0.30
    private static let smallBreachHeight: Double = 0.14
    private static let bigBreachHeight: Double = 0.20

    private var elapsed: Double = 0
    private var active: Bool = false

    /// 当前阶段（渲染层每帧读取）。
    private(set) var phase: FishPresentationPhase = .hidden

    init() {}

    // MARK: - 推进

    /// 每帧推进；`isShowingCatchFish` 来自 GameViewModel。
    /// dt 由渲染层用 `CACurrentMediaTime` 差值给出并夹紧到 0…0.1，这里再兜一层边界。
    mutating func update(dt: Double, isShowingCatchFish: Bool) {
        let clamped = min(max(dt.isFinite ? dt : 0, 0), 0.1)

        // 窗口关闭（提竿后 2.6s 到时 / 一局结束）：回到隐藏态，由渲染层 reset rig。
        guard isShowingCatchFish else {
            reset()
            return
        }

        if !active {
            // 命中当帧进入跃水：不等待 reveal 延迟，保证 0.3s 可见时限内出场。
            active = true
            elapsed = 0
        } else {
            elapsed += clamped
        }

        if elapsed >= Self.presentationTotal {
            phase = .finished
            return
        }
        if elapsed < Self.breachTotal {
            phase = .breach(elapsed: elapsed)
        } else if elapsed < Self.showcaseStart {
            phase = .underwater(elapsed: elapsed - Self.breachTotal)
        } else {
            phase = .showcase(elapsed: elapsed - Self.showcaseStart)
        }
    }

    /// 隐藏 + 状态归位（一局结束 / 窗口关闭时调用）。
    mutating func reset() {
        active = false
        elapsed = 0
        phase = .hidden
    }

    // MARK: - 渲染参数

    /// 深度雾混色 0…0.25：只调色相，不改鱼体 alpha；水下段从 0 线性走到 `depthFogMaxBlend`。
    var fogBlend: Double {
        guard case .underwater(let e) = phase else { return 0 }
        let t = Self.clampUnit(e / Self.underwaterSeconds)
        return Double(VisualSpec.FishRender.depthFogMaxBlend) * t
    }

    /// 水下鱼影剪影层 alpha 0…0.62；鱼体本身不挂这个透明度，剪影是独立节点。
    var shadowAlpha: Double {
        guard case .underwater(let e) = phase else { return 0 }
        let t = Self.clampUnit(e / Self.underwaterSeconds)
        return Double(VisualSpec.Fish3D.shadowMinAlpha) * t
    }

    /// 跃水顶点高度（米，世界系 y）：小鱼档 / 大鱼档两档，避免大鱼跃出画框。
    func breachHeight(lengthMeters: Double) -> Double {
        lengthMeters <= Self.smallFishLengthMeters
            ? Self.smallBreachHeight
            : Self.bigBreachHeight
    }

    /// 是否在该帧触发水花：跃出瞬间（hidden→breach）与落水瞬间（breach→underwater）各一次。
    func splashShouldFire(previous: FishPresentationPhase, current: FishPresentationPhase) -> Bool {
        switch (previous, current) {
        case (.hidden, .breach): return true
        case (.breach, .underwater): return true
        default: return false
        }
    }

    // MARK: - 私有

    private static func clampUnit(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}
