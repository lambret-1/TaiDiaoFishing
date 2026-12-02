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

/// 纯逻辑咬口模拟，可独立单测。渲染层按 frame 拉取 offsetEyes/driftX。
final class BiteEngine {

    private enum State {
        case idle, approach, fake, window, cooldown
    }

    // MARK: 输出（场景/HUD 读取）

    private(set) var phase: FloatPhase = .still
    /// 漂尾位移（目），正=上浮，负=下沉
    private(set) var offsetEyes: Double = 0
    /// 横向漂移（pt）
    private(set) var driftX: Double = 0
    /// 当前露目数（基准钓 2 目）
    private(set) var eyeCount: Int = 2
    private(set) var fishVisible: Bool = false

    // MARK: 内部状态

    private var state: State = .idle
    private var stateTime: Double = 0
    private var stateDuration: Double = 1

    private var actionTime: Double = 0
    private var actionDuration: Double = 0.1
    private var actionFromOffset: Double = 0
    private var actionToOffset: Double = 0
    private var actionToDrift: Double = 0
    private var inFakeGap = false
    private var fakeRemaining = 0
    private var isBigFish = false

    private let params: BiteParameters

    init(parameters: BiteParameters) {
        self.params = parameters
        resetToIdle(delay: params.idleSeconds)
    }

    func reset() {
        resetToIdle(delay: params.idleSeconds)
        offsetEyes = 0
        driftX = 0
        eyeCount = 2
        phase = .still
    }

    // MARK: - 主循环

    func update(dt: Double) -> [EngineEvent] {
        stateTime += dt
        actionTime += dt
        var events: [EngineEvent] = []

        switch state {
        case .idle:
            relax(dt)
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
            let progress = min(1, actionTime / max(actionDuration, 0.001))
            offsetEyes = actionFromOffset + (actionToOffset - actionFromOffset) * progress
            if phase == .panic && !inFakeGap {
                offsetEyes = sin(actionTime * 32) * 0.35
            }
            driftX = 0
            if actionTime >= actionDuration {
                if inFakeGap {
                    if fakeRemaining > 0 {
                        beginFakeAction()
                        events.append(.phaseStarted(phase))
                    } else {
                        enterWindow()
                        events.append(.phaseStarted(phase))
                    }
                } else {
                    // 转入假口间隙，漂回位
                    inFakeGap = true
                    actionTime = 0
                    actionDuration = Double.random(in: params.fakeGapDuration)
                    actionFromOffset = offsetEyes
                    actionToOffset = 0
                    actionToDrift = 0
                }
            }

        case .window:
            let progress = min(1, actionTime / max(actionDuration, 0.001))
            offsetEyes = actionFromOffset + (actionToOffset - actionFromOffset) * progress
            driftX = actionToDrift * progress
            if stateTime >= stateDuration {
                events.append(.missedWindow)
                events.append(.fishLeft)
                resetToIdle(delay: params.afterCatchIdle)
            }

        case .cooldown:
            relax(dt)
            if stateTime >= stateDuration {
                resetToIdle(delay: params.idleSeconds)
            }
        }

        syncOutputs()
        return events
    }

    // MARK: - 提竿判定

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
            return .scaredFish
        case .idle, .cooldown:
            return .emptyHook
        }
    }

    // MARK: - 私有

    private func resetToIdle(delay: ClosedRange<Double>) {
        state = .idle
        stateTime = 0
        stateDuration = Double.random(in: delay)
        fishVisible = false
        phase = .still
        isBigFish = false
        inFakeGap = false
    }

    private func beginFakeAction() {
        fakeRemaining -= 1
        phase = [FloatPhase.lightTouch, .nod, .panic].randomElement() ?? .nod
        state = .fake
        stateTime = 0
        inFakeGap = false
        actionTime = 0
        actionDuration = Double.random(in: params.fakeActionDuration)
        actionFromOffset = offsetEyes
        switch phase {
        case .nod: actionToOffset = -0.35
        default: actionToOffset = -0.25
        }
        actionToDrift = 0
    }

    private func enterWindow() {
        isBigFish = Double.random(in: 0...1) < params.bigFishChance
        let window = isBigFish
            ? Double.random(in: params.bigWindow)
            : Double.random(in: params.smallWindow)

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
        actionFromOffset = offsetEyes
        actionToOffset = phase.targetOffset(isBig: isBigFish)
        actionToDrift = phase == .drift
            ? Double.random(in: 24...60) * (Bool.random() ? 1 : -1)
            : 0
        inFakeGap = false
    }

    private func relax(_ dt: Double) {
        offsetEyes *= max(0, 1 - dt * 5)
        driftX *= max(0, 1 - dt * 3)
        if abs(offsetEyes) < 0.02 { offsetEyes = 0 }
        if abs(driftX) < 0.5 { driftX = 0 }
    }

    private func syncOutputs() {
        eyeCount = max(0, min(6, 2 + Int(offsetEyes.rounded())))
    }
}
