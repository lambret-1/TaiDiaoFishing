import Foundation
import SwiftUI
import Combine

/// 桥接层：BiteEngine（逻辑真值） ↔ SpriteKit 场景 & SwiftUI HUD。
///
/// 议题一：S-01 连续露目 / S-02 无文字报点 / S-03 版本单源 / S-05 固定步长墙钟 / S-06 遮挡挂起。
/// 议题二：V-02 中鱼露鱼与遛鱼鱼影 / V-04 点水面提竿 + 120ms 去抖 + 按下即反馈 /
///        V-05 提示统一走顶部横幅（≤1.6s 自动淡出）/ V-06 调目·钓目参与判定。
final class GameViewModel: ObservableObject {

    enum ResultKind {
        case hooked
        case scared
        case empty
        case late
        case notice
    }

    struct ResultCard: Equatable {
        let text: String
        let kind: ResultKind
        /// 中鱼时展示的写实鱼贴图（Assets 资源名），其它类型为 nil
        var fishImage: String?
    }

    enum SceneEvent {
        case ripple
        case splash(bigFish: Bool)
        case scareFlash
        case baitBite
        case fishFlee
        case fishEntered
        case fishLeft
        /// V-04：按下水面的即时反馈（竿稍抖 + 水花 + 漂身高亮）
        case press
        /// V-02：中鱼出水（写实贴图跃水）
        case hookedShow(speciesKey: String, big: Bool)
    }

    // MARK: HUD 状态

    @Published private(set) var isFishing = false
    @Published private(set) var phase: FloatPhase = .still
    /// 露出水面的目数（连续量，0–7，S-01）
    @Published private(set) var visibleEyes: Double = 2
    @Published private(set) var fishVisible = false
    @Published private(set) var caughtCount = 0
    @Published private(set) var streak = 0
    /// 顶部横幅（V-05：所有提示/结果统一出口，1.6s 自动淡出）
    @Published private(set) var banner: ResultCard?
    /// 遮挡态（引导/说明页）挂起中（S-06）
    @Published private(set) var isSuspended = false

    // MARK: 场景连续量

    private(set) var displayOffset: Double = 0
    private(set) var displayDrift: Double = 0
    private(set) var displayTilt: Double = 0
    private(set) var baitBiteAmount: Double = 0
    private(set) var fishIsBig: Bool = false
    private(set) var baitForm: VisualSpec.BaitForm = .knead

    /// 调钓（V-06）
    private(set) var tuning: TuningSetup
    /// 本口中鱼鱼种与真实体长（米），供场景出水/遛鱼展示（V-02/V-03）
    private(set) var catchSpecies: VisualSpec.FishSpecies = .crucian
    private(set) var catchLengthMeters: Double = 0.2
    /// 遛鱼阶段水面下鱼影可见（V-02）
    private(set) var isShowingCatchFish = false

    let difficulty: Difficulty

    private let engine: BiteEngine
    private var filter = MotionFilter()
    private var elapsed: Double = 0
    private var sceneEvents: [SceneEvent] = []
    private var bannerToken = UUID()
    private var catchFishToken = UUID()
    private var biteEventFired = false
    private var cachedSlopeCap: Double?
    private var slopeCapPhase: FloatPhase = .still

    // MARK: 固定步长（S-05）

    private let fixedStep: Double = 1.0 / 120.0
    private let maxCatchUp: Double = 0.25
    private var accumulator: Double = 0
    private var pendingClockReset = false

    // MARK: 输入去抖（V-04）

    private let liftDebounce: CFTimeInterval = 0.12
    private var lastLiftTime: CFTimeInterval = -1

    init(difficulty: Difficulty) {
        self.difficulty = difficulty
        self.tuning = TuningSetup.load()
        self.engine = BiteEngine(parameters: difficulty.parameters, tuning: tuning)
        AudioEngine.shared.onStartupFailure = { [weak self] message in
            DispatchQueue.main.async {
                guard let self else { return }
                self.showBanner(text: message, kind: .notice)
            }
        }
    }

    // MARK: - 生命周期

    func start() {
        guard !isFishing else { return }
        tuning = TuningSetup.load()
        engine.apply(tuning: tuning)
        engine.reset()
        filter.reset()
        elapsed = 0
        accumulator = 0
        displayOffset = 0
        displayDrift = 0
        displayTilt = 0
        baitBiteAmount = 0
        biteEventFired = false
        cachedSlopeCap = nil
        slopeCapPhase = .still
        visibleEyes = Double(tuning.restEyes)
        baitForm = VisualSpec.BaitForm.all.randomElement() ?? .knead
        isSuspended = false
        isShowingCatchFish = false
        isFishing = true
        pendingClockReset = true
        lastLiftTime = -1
        AudioEngine.shared.activate()
        Haptics.prepare()
        showBanner(text: "已抛竿 · 见真口点水面提竿", kind: .notice)
    }

    func stop() {
        isFishing = false
        isSuspended = false
        accumulator = 0
        bannerToken = UUID()
        catchFishToken = UUID()
        banner = nil
        isShowingCatchFish = false
        AudioEngine.shared.deactivate()
    }

    func suspend() {
        guard isFishing, !isSuspended else { return }
        isSuspended = true
        accumulator = 0
    }

    func resume() {
        guard isFishing, isSuspended else { return }
        isSuspended = false
        accumulator = 0
        pendingClockReset = true
    }

    func consumeClockReset() -> Bool {
        guard pendingClockReset else { return false }
        pendingClockReset = false
        return true
    }

    // MARK: - 主循环

    func tick(_ rawDt: Double) {
        guard isFishing else { return }
        let dt = min(max(rawDt.isFinite ? rawDt : 0, 0), 0.25)
        guard dt > 0 else { return }
        guard !isSuspended else { return }

        elapsed += dt

        accumulator = min(accumulator + dt, maxCatchUp)
        var events: [EngineEvent] = []
        var steps = 0
        while accumulator >= fixedStep && steps < 64 {
            events.append(contentsOf: engine.update(dt: fixedStep))
            accumulator -= fixedStep
            steps += 1
        }
        consume(events)

        if phase != engine.phase { phase = engine.phase }
        if fishVisible != engine.fishVisible { fishVisible = engine.fishVisible }
        if fishIsBig != engine.currentFishIsBig { fishIsBig = engine.currentFishIsBig }

        if engine.phase != slopeCapPhase {
            slopeCapPhase = engine.phase
            cachedSlopeCap = Self.slopeCap(for: engine.phase, tuning: tuning)
        }
        filter.step(dt: dt, targetOffset: engine.offsetEyes, targetDrift: engine.driftX, slopeCapEyes: cachedSlopeCap)

        var jitter = 0.0
        if engine.phase.jitterAmplitude > 0 {
            jitter = engine.phase.jitterAmplitude * sin(elapsed * 26)
        }
        displayOffset = filter.offset + jitter
        displayDrift = filter.drift
        displayTilt = filter.tilt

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

        let eyes = min(Double(VisualSpec.Float.eyeSegments),
                       max(0, Double(tuning.restEyes) + displayOffset))
        if abs(eyes - visibleEyes) > 0.001 { visibleEyes = eyes }
    }

    // MARK: - 玩家操作（V-04：点水面即提竿）

    /// 按下水面的即时反馈：与判定同帧发生（<50ms），不含判定
    func pressFeedback() {
        guard isFishing, !isSuspended else { return }
        sceneEvents.append(.press)
    }

    func lift() {
        guard isFishing, !isSuspended else { return }
        // V-04 连点去抖 120ms：不影响真口窗口（窗口最短 200ms）
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastLiftTime >= liftDebounce else { return }
        lastLiftTime = now

        switch engine.lift() {
        case .hooked(let big):
            streak += 1
            caughtCount += 1
            let species = Self.species(big: big)
            let range = ProportionTable.shared.fish[species.rawValue]?.range(adult: true) ?? (0.2...0.25)
            let meters = Double.random(in: range)
            catchSpecies = species
            catchLengthMeters = meters
            let fish = CaughtFish.generate(species: species, lengthMeters: meters, isBig: big)
            StatsStore.shared.record(fish: fish, streak: streak)
            Haptics.hooked()
            AudioEngine.shared.playSplash(big: big)
            sceneEvents.append(.splash(bigFish: big))
            sceneEvents.append(.hookedShow(speciesKey: species.assetKey, big: big))
            showCatchFish(for: 2.6)
            showBanner(text: "中鱼 · \(fish.name) \(fish.lengthText) \(fish.weightText)",
                       kind: .hooked,
                       fishImage: fish.imageName)
        case .scaredFish:
            streak = 0
            Haptics.scare()
            AudioEngine.shared.playScare()
            sceneEvents.append(.scareFlash)
            sceneEvents.append(.fishFlee)
            showBanner(text: "惊鱼 · 窝里安静几秒", kind: .scared)
        case .emptyHook:
            Haptics.miss()
            showBanner(text: "空竿 · 还没口", kind: .empty)
        }
    }

    func drainSceneEvents() -> [SceneEvent] {
        let events = sceneEvents
        sceneEvents.removeAll()
        return events
    }

    // MARK: - 私有

    private static func species(big: Bool) -> VisualSpec.FishSpecies {
        if big {
            return [.carp, .grass, .black].randomElement() ?? .carp
        }
        return .crucian
    }

    private static func slopeCap(for phase: FloatPhase, tuning: TuningSetup) -> Double? {
        switch phase {
        case .lightTouch, .nod, .panic:
            return Double.random(in: VisualSpec.Motion.slopeProbe)
        case .dip:
            return Double.random(in: VisualSpec.Motion.slopeDip)
        case .rise:
            return Double.random(in: VisualSpec.Motion.slopeRise)
        case .blackSlip, .drift:
            // V-06：钓目差越大，黑漂拉漂速度越慢
            return Double.random(in: VisualSpec.Motion.slopeBlack) * tuning.blackSlipScale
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
                // S-02：真口只给震动 + 涟漪，绝不出文字
                if p.isTrueBite {
                    Haptics.biteTick()
                    sceneEvents.append(.ripple)
                }
            case .missedWindow:
                streak = 0
                Haptics.miss()
                sceneEvents.append(.fishFlee)
                showBanner(text: "吐饵 · 提竿晚了一步", kind: .late)
            }
        }
    }

    /// 统一横幅出口（V-05）：同类合并、1.6s 自动淡出
    private func showBanner(text: String, kind: ResultKind, fishImage: String? = nil) {
        bannerToken = UUID()
        let token = bannerToken
        banner = ResultCard(text: text, kind: kind, fishImage: fishImage)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self, token] in
            guard let self, self.bannerToken == token, self.isFishing else { return }
            self.banner = nil
        }
    }

    private func showCatchFish(for seconds: Double) {
        catchFishToken = UUID()
        let token = catchFishToken
        isShowingCatchFish = true
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self, token] in
            guard let self, self.catchFishToken == token else { return }
            self.isShowingCatchFish = false
        }
    }
}
