import Foundation

// MARK: - 难度与参数

enum Difficulty: String, CaseIterable, Identifiable {
    case casual
    case standard
    case master

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .casual: return "休闲钓场"
        case .standard: return "标准鱼情"
        case .master: return "大师池"
        }
    }

    var subtitle: String {
        switch self {
        case .casual: return "口多 · 窗口宽 · 新手友好"
        case .standard: return "真口 250–450ms · 标准台钓节奏"
        case .master: return "假口多 · 窗口 200–300ms · 全凭眼力"
        }
    }

    var parameters: BiteParameters {
        switch self {
        case .casual:
            return BiteParameters(
                idleSeconds: 5...10,
                approachSeconds: 0.8...1.6,
                directBiteChance: 0.35,
                fakeCount: 0...1,
                fakeActionDuration: 0.10...0.15,
                fakeGapDuration: 0.25...0.50,
                smallWindow: 0.45...0.70,
                bigWindow: 0.70...0.90,
                bigFishChance: 0.12,
                scareCooldown: 2...3,
                afterCatchIdle: 3...6
            )
        case .standard:
            return BiteParameters(
                idleSeconds: 8...15,
                approachSeconds: 0.9...1.8,
                directBiteChance: 0.25,
                fakeCount: 1...3,
                fakeActionDuration: 0.10...0.15,
                fakeGapDuration: 0.25...0.60,
                smallWindow: 0.25...0.45,
                bigWindow: 0.50...0.70,
                bigFishChance: 0.20,
                scareCooldown: 3...5,
                afterCatchIdle: 4...8
            )
        case .master:
            return BiteParameters(
                idleSeconds: 10...18,
                approachSeconds: 1.0...2.0,
                directBiteChance: 0.15,
                fakeCount: 2...5,
                fakeActionDuration: 0.08...0.14,
                fakeGapDuration: 0.20...0.50,
                smallWindow: 0.20...0.30,
                bigWindow: 0.35...0.45,
                bigFishChance: 0.28,
                scareCooldown: 3...5,
                afterCatchIdle: 5...10
            )
        }
    }
}

struct BiteParameters {
    /// 咬口间隔（静止等待时长）
    let idleSeconds: ClosedRange<Double>
    /// 鱼进窝靠近时长
    let approachSeconds: ClosedRange<Double>
    /// 进窝直接咬口概率（不经试探）
    let directBiteChance: Double
    /// 假口试探次数区间
    let fakeCount: ClosedRange<Int>
    /// 单次假口动作时长（化绍新口径 100–150ms）
    let fakeActionDuration: ClosedRange<Double>
    /// 假口间隙
    let fakeGapDuration: ClosedRange<Double>
    /// 小鱼真口窗口（250–450ms）
    let smallWindow: ClosedRange<Double>
    /// 大鱼真口窗口（500–700ms）
    let bigWindow: ClosedRange<Double>
    /// 大鱼概率
    let bigFishChance: Double
    /// 惊鱼后窝子安静时长
    let scareCooldown: ClosedRange<Double>
    /// 中鱼后到下一口的间隔
    let afterCatchIdle: ClosedRange<Double>
}

// MARK: - 事件与结果

enum EngineEvent {
    case fishEntered
    case fishLeft
    case phaseStarted(FloatPhase)
    /// 真口窗口耗尽，鱼吐饵离场
    case missedWindow
}

enum LiftOutcome: Equatable {
    /// 空竿：没口就提
    case emptyHook
    /// 惊鱼：假口阶段提竿
    case scaredFish
    /// 正口
    case hooked(bigFish: Bool)
}

// MARK: - 咬口状态机

/// 纯逻辑咬口模拟（会一红线：判定与帧率无关，时间参数真值唯一）。
///
/// v1.1.0 起 `offsetEyes/driftX` 输出的是**阶跃逻辑目标**（真值），
/// 全部动画交由表示层弹簧（SpringSolver）承担；判定 `lift()` 只读状态机。
final class BiteEngine {

    private enum State {
        case idle, approach, fake, window, cooldown
    }

    // MARK: 输出（场景/HUD 读取）

    private(set) var phase: FloatPhase = .still
    /// 漂尾目标位移（目）：阶跃真值，正=上浮，负=下沉；动画由表示层弹簧跟踪
    private(set) var offsetEyes: Double = 0
    /// 横向漂移目标（pt）
    private(set) var driftX: Double = 0
    /// 露目数（按逻辑目标取整）
    private(set) var eyeCount: Int = 2
    private(set) var fishVisible: Bool = false
    /// 当前窝内鱼的体格真值（只读；表示层据此分档摆尾频率，会六 4.2）
    private(set) var currentFishIsBig: Bool = false

    // MARK: 内部状态

    private var state: State = .idle
    private var stateTime: Double = 0
    private var stateDuration: Double = 1

    private var actionTime: Double = 0
    private var actionDuration: Double = 0.1
    private var inFakeGap = false
    private var fakeRemaining = 0
    private var isBigFish = false

    private let params: BiteParameters
    /// 调钓参数（V-06）：参与窗口时长、真口幅度与黑漂速度，不只是显示
    private(set) var tuning: TuningSetup

    /// R5-A：水域窗口倍率（1.0 为中性基线），只作用于真口窗口时长。
    private var windowMultiplier: Double = 1.0
    /// R5-A：水域 / 打窝等待系数（1.0 为中性基线）；>1 等待更短、口更密。
    private var idleScale: Double = 1.0

    init(parameters: BiteParameters, tuning: TuningSetup = .default,
         windowMultiplier: Double = 1.0, idleScale: Double = 1.0) {
        self.params = parameters
        self.tuning = tuning
        self.windowMultiplier = windowMultiplier
        self.idleScale = idleScale
        resetToIdle(delay: params.idleSeconds)
        eyeCount = tuning.restEyes
    }

    /// 设置页改调钓后，下一杆生效（不改动进行中的真口窗口，避免中途松紧不一致）
    func apply(tuning: TuningSetup) {
        self.tuning = tuning
        syncOutputs()
    }

    /// R5-A：注入水域窗口倍率与等待系数，下一杆生效（不改动进行中的真口窗口）。
    /// 默认 1.0 / 1.0 与既有手感完全一致，既有数值回归用例不受影响。
    func applyModifiers(windowMultiplier: Double, idleScale: Double) {
        self.windowMultiplier = windowMultiplier
        self.idleScale = idleScale
    }

    func reset() {
        resetToIdle(delay: params.idleSeconds)
        offsetEyes = 0
        driftX = 0
        eyeCount = tuning.restEyes
        phase = .still
    }

    // MARK: - 主循环（时间推进唯一入口）

    func update(dt: Double) -> [EngineEvent] {
        stateTime += dt
        actionTime += dt
        var events: [EngineEvent] = []

        switch state {
        case .idle:
            if stateTime >= stateDuration {
                state = .approach
                stateTime = 0
                stateDuration = Double.random(in: params.approachSeconds)
                fishVisible = true
                events.append(.fishEntered)
            }

        case .approach:
            if stateTime >= stateDuration {
                if Double.random(in: 0...1) < params.directBiteChance {
                    enterWindow()
                } else {
                    fakeRemaining = Int.random(in: params.fakeCount)
                    if fakeRemaining > 0 {
                        beginFakeAction()
                    } else {
                        enterWindow()
                    }
                }
                events.append(.phaseStarted(phase))
            }

        case .fake:
            // 间隙期漂回逻辑归位（动画由弹簧回弹）
            if inFakeGap {
                offsetEyes = 0
                driftX = 0
            }
            if actionTime >= actionDuration {
                if inFakeGap {
                    if fakeRemaining > 0 {
                        beginFakeAction()
                    } else {
                        enterWindow()
                    }
                    events.append(.phaseStarted(phase))
                } else {
                    // 转入假口间隙
                    inFakeGap = true
                    actionTime = 0
                    actionDuration = Double.random(in: params.fakeGapDuration)
                }
            }

        case .window:
            if stateTime >= stateDuration {
                events.append(.missedWindow)
                events.append(.fishLeft)
                resetToIdle(delay: params.afterCatchIdle)
            }

        case .cooldown:
            if stateTime >= stateDuration {
                resetToIdle(delay: params.idleSeconds)
            }
        }

        syncOutputs()
        return events
    }

    // MARK: - 提竿判定（唯一真值：只看状态机，不读任何渲染量）

    func lift() -> LiftOutcome {
        switch state {
        case .window:
            let big = isBigFish
            resetToIdle(delay: params.afterCatchIdle)
            return .hooked(bigFish: big)
        case .fake, .approach:
            state = .cooldown
            stateTime = 0
            stateDuration = Double.random(in: params.scareCooldown)
            fishVisible = false
            phase = .still
            offsetEyes = 0
            driftX = 0
            return .scaredFish
        case .idle, .cooldown:
            return .emptyHook
        }
    }

    // MARK: - 私有

    private func resetToIdle(delay: ClosedRange<Double>) {
        state = .idle
        stateTime = 0
        // R5-A：等待时长在随机取样后除以 idleScale；系数 ≤0 按 1.0 处理，
        // 下限夹紧 0.5，避免窝子被压到无限快口而失去台钓节奏。
        let rawScale = idleScale > 0 ? idleScale : 1.0
        let scale = Swift.max(rawScale, 0.5)
        stateDuration = Double.random(in: delay) / scale
        fishVisible = false
        phase = .still
        isBigFish = false
        // 体格真值一并复位：否则上一口的大鱼体格会残留到下一口进窝前（S-01 附带修正）
        currentFishIsBig = false
        inFakeGap = false
        offsetEyes = 0
        driftX = 0
    }

    private func beginFakeAction() {
        fakeRemaining -= 1
        phase = [FloatPhase.lightTouch, .nod, .panic].randomElement() ?? .nod
        state = .fake
        stateTime = 0
        inFakeGap = false
        actionTime = 0
        actionDuration = Double.random(in: params.fakeActionDuration)
        // V-06：钓目越大越钝，假口试探的目差同步收窄（不是只改显示）
        let amp = tuning.amplitudeScale
        switch phase {
        case .lightTouch: offsetEyes = -0.25 * amp
        case .nod: offsetEyes = -0.35 * amp
        case .panic: offsetEyes = -0.15 * amp
        default: offsetEyes = -0.25 * amp
        }
        driftX = 0
    }

    private func enterWindow() {
        isBigFish = Double.random(in: 0...1) < params.bigFishChance
        currentFishIsBig = isBigFish
        let baseWindow = isBigFish
            ? Double.random(in: params.bigWindow)
            : Double.random(in: params.smallWindow)
        // V-06：调目越高越钝 → 真口窗口按 windowScale 收窄/放宽（0.80–1.16）
        // R5-A：再叠加水域窗口倍率（默认 1.0，不改变既有窗口数值）
        let window = baseWindow * tuning.windowScale * windowMultiplier

        if isBigFish {
            // 化绍新口径：大鱼多送标或缓沉
            phase = [.rise, .rise, .dip].randomElement() ?? .rise
        } else {
            phase = [.dip, .dip, .blackSlip, .drift].randomElement() ?? .dip
        }

        state = .window
        stateTime = 0
        stateDuration = window
        actionTime = 0
        actionDuration = isBigFish ? 0.18 : 0.12
        // V-06：真口幅度按调钓系数缩放（默认 1.0，钓钝变小、钓灵变大）
        offsetEyes = phase.targetOffset(isBig: isBigFish) * tuning.amplitudeScale
        driftX = phase == .drift
            ? Double.random(in: 24...60) * (Bool.random() ? 1 : -1) * tuning.amplitudeScale
            : 0
        inFakeGap = false
    }

    private func syncOutputs() {
        eyeCount = max(0, min(VisualSpec.Float.eyeSegments,
                              tuning.restEyes + Int(offsetEyes.rounded())))
    }
}
