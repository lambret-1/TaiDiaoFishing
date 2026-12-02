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

    let difficulty: Difficulty

    private let engine: BiteEngine
    private var filter = MotionFilter()
    private var elapsed: Double = 0
    private var sceneEvents: [SceneEvent] = []
    private var hideToken = UUID()
    private var biteEventFired = false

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

        // 表示层动效滤镜（会六：惯性/水阻/倾角，帧率无关）
        filter.step(dt: dt, targetOffset: engine.offsetEyes, targetDrift: engine.driftX)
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

    private func consume(_ events: [EngineEvent]) {
        for event in events {
            switch event {
            case .fishEntered, .fishLeft:
                break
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
