import Foundation
import SwiftUI
import Combine

/// 桥接层：BiteEngine（逻辑） ↔ SpriteKit 场景 & SwiftUI HUD。
/// 不标注 @MainActor：所有访问都发生在主线程（SKView 渲染循环与 SwiftUI 均在主线程）。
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
    }

    // MARK: HUD 状态（离散量，变化才触发刷新）

    @Published private(set) var isFishing = false
    @Published private(set) var phase: FloatPhase = .still
    @Published private(set) var eyeCount = 2
    @Published private(set) var fishVisible = false
    @Published private(set) var caughtCount = 0
    @Published private(set) var streak = 0
    @Published private(set) var toast: String = ""
    @Published private(set) var resultCard: ResultCard?

    // MARK: 场景连续量（每帧由场景直接拉取，不发布避免 60fps 刷新 HUD）

    var displayOffset: Double { engine.offsetEyes }
    var displayDrift: Double { engine.driftX }

    let difficulty: Difficulty

    private let engine: BiteEngine
    private var sceneEvents: [SceneEvent] = []
    private var hideToken = UUID()

    init(difficulty: Difficulty) {
        self.difficulty = difficulty
        self.engine = BiteEngine(parameters: difficulty.parameters)
    }

    // MARK: - 生命周期

    func start() {
        guard !isFishing else { return }
        engine.reset()
        isFishing = true
        toast = "已抛竿 · 静观漂相：真口果断，假口稳住"
    }

    func tick(_ dt: Double) {
        guard isFishing else { return }
        let events = engine.update(dt: dt)
        consume(events)
        if phase != engine.phase { phase = engine.phase }
        if eyeCount != engine.eyeCount { eyeCount = engine.eyeCount }
        if fishVisible != engine.fishVisible { fishVisible = engine.fishVisible }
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
            SFX.splash()
            sceneEvents.append(.splash(bigFish: big))
            resultCard = ResultCard(text: "中鱼 · \(fish.name)（\(fish.weightText)）正口", kind: .hooked)
            toast = "正口！\(fish.name) \(fish.weightText)"
        case .scaredFish:
            streak = 0
            Haptics.scare()
            SFX.scare()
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
                    Haptics.biteTick()
                    SFX.tick()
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
