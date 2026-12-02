import Foundation
import SwiftUI
import Combine

/// 桥接层：BiteEngine（逻辑真值） ↔ SpriteKit 场景 & SwiftUI HUD。
/// v1.2.0（会六决议）：弹簧升级为 MotionFilter（惯性+水阻+倾角），判定仍不经过此层。
final class GameViewModel: ObservableObject {

    enum ResultKind {
        case hooked
        case scared
        case empty
        case late
    }

    struct ResultCard: Equatable {
        let text: String
        let kind: ResultKind
    }

    enum SceneEvent {
        case ripple
        case splash(bigFish: Bool)
        case scareFlash
        case baitBite   // 饵被吸食（真口开始，RigNode 喂形变量）
        case fishFlee   // 受惊逃窜（会六 4.2：二段冲刺离窝，不产生新判定相位）
        case fishEntered // 目标鱼进窝（行为层进场）
        case fishLeft    // 目标鱼离窝（行为层隐藏）
    }

    // MARK: HUD 状态

    @Published private(set) var isFishing = false
    @Published private(set) var phase: FloatPhase = .still
    @Published private(set) var eyeCount = 2
    @Published private(set) var fishVisible = false
    @Published private(set) var caughtCount = 0
    @Published private(set) var streak = 0
    @Published private(set) var toast: String = ""
    @Published private(set) var resultCard: ResultCard?

    // MARK: 场景连续量（MotionFilter 平滑后的视觉真值）

    private(set) var displayOffset: Double = 0
    private(set) var displayDrift: Double = 0
    private(set) var displayTilt: Double = 0
    /// 饵被吸食形变（0–1）：真口窗口内随时间增长
    private(set) var baitBiteAmount: Double = 0
    /// 窝内鱼体格真值（会六 4.2：摆尾频率按体长分级）
    private(set) var fishIsBig: Bool = false
    /// 本局饵料形态（会五 4.6 P1：搓饵 / 红虫 / 玉米）
    private(set) var baitForm: VisualSpec.BaitForm = .knead

    let difficulty: Difficulty

    private let engine: BiteEngine
    private var filter = MotionFilter()
    private var elapsed: Double = 0
    private var sceneEvents: [SceneEvent] = []
    private var hideToken = UUID()
    private var biteEventFired = false
    /// 斜率上限缓存：漂相相位开始时取定一次，相位变化时重取（议题六①，消除每帧随机抖动）
    private var cachedSlopeCap: Double?
    private var slopeCapPhase: FloatPhase = .still

    init(difficulty: Difficulty) {
        self.difficulty = difficulty
        self.engine = BiteEngine(parameters: difficulty.parameters)
    }

    // MARK: - 生命周期

    func start() {
        guard !isFishing else { return }
        engine.reset()
        filter.reset()
        elapsed = 0
        displayOffset = 0
        displayDrift = 0
        displayTilt = 0
        baitBiteAmount = 0
        biteEventFired = false
        cachedSlopeCap = nil
        slopeCapPhase = .still
        baitForm = VisualSpec.BaitForm.all.randomElement() ?? .knead
        isFishing = true
        AudioEngine.shared.activate()
        toast = "已抛竿 · 静观漂相：真口果断，假口稳住"
    }

    func stop() {
        isFishing = false
        AudioEngine.shared.deactivate()
    }

    func tick(_ dt: Double) {
        guard isFishing else { return }
        elapsed += dt
        let events = engine.update(dt: dt)
        consume(events)
        if phase != engine.phase { phase = engine.phase }
        if fishVisible != engine.fishVisible { fishVisible = engine.fishVisible }
        if fishIsBig != engine.currentFishIsBig { fishIsBig = engine.currentFishIsBig }

        // 表示层动效滤镜（会六：惯性/水阻/倾角，帧率无关；四段斜率上限，相位开始时取定一次）
        if engine.phase != slopeCapPhase {
            slopeCapPhase = engine.phase
            cachedSlopeCap = Self.slopeCap(for: engine.phase)
        }
        filter.step(dt: dt, targetOffset: engine.offsetEyes, targetDrift: engine.driftX, slopeCapEyes: cachedSlopeCap)
        var jitter = 0.0
        if engine.phase == .panic {
            jitter = 0.3 * sin(elapsed * 26)
        }
        displayOffset = filter.offset + jitter
        displayDrift = filter.drift
        displayTilt = filter.tilt

        // 饵吸食形变：真口窗口内渐变
        if engine.phase.isTrueBite {
            if !biteEventFired {
                biteEventFired = true
                sceneEvents.append(.baitBite)
            }
            baitBiteAmount = min(1, baitBiteAmount + dt * 2.2)
        } else {
            baitBiteAmount = max(0, baitBiteAmount - dt * 3)
            biteEventFired = false
        }

        let shownEyes = max(0, min(7, 2 + Int(displayOffset.rounded())))
        if shownEyes != eyeCount { eyeCount = shownEyes }
    }

    // MARK: - 玩家操作

    func lift() {
        guard isFishing else { return }
        switch engine.lift() {
        case .hooked(let big):
            streak += 1
            caughtCount += 1
            let fish = CaughtFish.generate(big: big)
            StatsStore.shared.record(fish: fish, streak: streak)
            Haptics.hooked()
            AudioEngine.shared.playSplash(big: big)
            sceneEvents.append(.splash(bigFish: big))
            resultCard = ResultCard(text: "中鱼 · \(fish.name)（\(fish.weightText)）正口", kind: .hooked)
            toast = "正口！\(fish.name) \(fish.weightText)"
        case .scaredFish:
            streak = 0
            Haptics.scare()
            AudioEngine.shared.playScare()
            sceneEvents.append(.scareFlash)
            sceneEvents.append(.fishFlee)   // 会六 4.2：惊鱼二段冲刺离窝
            resultCard = ResultCard(text: "惊鱼 · 假口莫提，窝里安静几秒", kind: .scared)
            toast = "惊鱼了 · 稳住"
        case .emptyHook:
            Haptics.miss()
            resultCard = ResultCard(text: "空竿 · 还没口，急什么", kind: .empty)
            toast = "空竿"
        }
        scheduleResultHide()
    }

    func drainSceneEvents() -> [SceneEvent] {
        let events = sceneEvents
        sceneEvents.removeAll()
        return events
    }

    // MARK: - 私有

    /// 会六 4.1.2 视觉速度斜率上限（目/s）：试探 2–3.5 / 下顿 8–12 / 送漂 4–6 / 黑漂 10–14。
    /// 只约束表示层跟随速度；引擎 offsetEyes 真值与窗口时长不受影响。
    private static func slopeCap(for phase: FloatPhase) -> Double? {
        switch phase {
        case .lightTouch, .nod, .panic:
            return Double.random(in: VisualSpec.Motion.slopeProbe)
        case .dip:
            return Double.random(in: VisualSpec.Motion.slopeDip)
        case .rise:
            return Double.random(in: VisualSpec.Motion.slopeRise)
        case .blackSlip:
            return Double.random(in: VisualSpec.Motion.slopeBlack)
        case .drift:
            return Double.random(in: VisualSpec.Motion.slopeBlack)
        case .still:
            return nil
        }
    }

    private func consume(_ events: [EngineEvent]) {
        for event in events {
            switch event {
            case .fishEntered:
                sceneEvents.append(.fishEntered)
            case .fishLeft:
                sceneEvents.append(.fishLeft)
            case .phaseStarted(let p):
                if p.isTrueBite {
                    // 会七决议：真口提示 = 下压动画（滤镜自动）+ 轻震动 + 涟漪；零声音
                    Haptics.biteTick()
                    sceneEvents.append(.ripple)
                    toast = "真口 · \(p.displayName)——果断提竿"
                } else {
                    toast = "假口 · \(p.displayName)——稳住别提"
                }
            case .missedWindow:
                streak = 0
                Haptics.miss()
                sceneEvents.append(.fishFlee)   // 会六 4.2：吐饵后受惊离窝（游戏化口径）
                resultCard = ResultCard(text: "吐饵 · 真口窗口没抓住，提竿晚一步", kind: .late)
                scheduleResultHide()
                toast = "吐饵了"
            }
        }
    }

    private func scheduleResultHide() {
        hideToken = UUID()
        let token = hideToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self, token] in
            guard let self, self.hideToken == token else { return }
            self.resultCard = nil
        }
    }
}
