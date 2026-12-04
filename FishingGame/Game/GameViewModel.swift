import Foundation
import SwiftUI
import Combine

/// 桥接层：BiteEngine（逻辑真值） ↔ SpriteKit 场景 & SwiftUI HUD。
///
/// 议题一：S-01 连续露目 / S-02 无文字报点 / S-03 版本单源 / S-05 固定步长墙钟 / S-06 遮挡挂起。
/// 议题二：V-02 中鱼露鱼与遛鱼鱼影 / V-04 点水面提竿 + 120ms 去抖 + 按下即反馈 /
///        V-05 提示统一走顶部横幅（≤1.6s 自动淡出）/ V-06 调目·钓目参与判定。
/// R5：水域 / 装备 / 断线判定 / 图鉴·任务·成就长线收口，选种走 `WaterZone.species(forUnit:)`。
final class GameViewModel: ObservableObject {

    enum ResultKind {
        case hooked
        case scared
        case empty
        case late
        case notice
        /// 切线：鱼重超过线组阈值，不计入渔护。
        case lineBreak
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

    // MARK: R5 水域 / 装备

    /// 当前钓场水域；难度档由水域派生，不再独立选择。
    private(set) var zone: WaterZone
    /// 当前穿戴的竿 / 线 / 漂组合（读档失败回落新手套）。
    private(set) var loadout: GearLoadout
    /// 水库是否已打窝；其它水域恒为 false。
    private(set) var hasChummed = false

    /// 难度档：由当前水域一一映射（pond→casual / reservoir→standard / giant→master）。
    var difficulty: Difficulty { zone.difficulty }

    /// HUD：水域展示名。
    var zoneDisplayName: String { zone.displayName }
    /// HUD：水深文案（米，保留一位小数）。
    var depthText: String { String(format: "%.1f m", zone.depthM) }
    /// HUD：三件套展示名。
    var rodName: String { loadout.rod.displayName }
    var lineName: String { loadout.line.displayName }
    var bobberName: String { loadout.bobber.displayName }

    private var engine: BiteEngine
    private var filter = MotionFilter()
    private var elapsed: Double = 0
    private var sceneEvents: [SceneEvent] = []
    private var bannerToken = UUID()
    private var catchFishToken = UUID()
    private var biteEventFired = false
    private var cachedSlopeCap: Double?
    private var slopeCapPhase: FloatPhase = .still
    /// 本局是否发生过切线：结算时决定 `noBreakRounds` 是否累加。
    private var thisRoundBroke = false

    // MARK: 固定步长（S-05）

    private let fixedStep: Double = 1.0 / 120.0
    private let maxCatchUp: Double = 0.25
    private var accumulator: Double = 0
    private var pendingClockReset = false

    // MARK: 输入去抖（V-04）

    private let liftDebounce: CFTimeInterval = 0.12
    private var lastLiftTime: CFTimeInterval = -1

    // MARK: 漂相延迟队列（R5：只延迟显示，不改判定真值）

    /// 延迟采样点：墙钟累计时间 + 该时刻的偏移 / 漂移 / 倾角真值。
    private struct DelayedSample {
        let t: Double
        let offset: Double
        let drift: Double
        let tilt: Double
    }
    private var delayQueue: [DelayedSample] = []

    // MARK: 水域解锁阈值（非内容数值，本地命名常量）

    /// 解锁「水库」所需累计入护尾数（休闲塘默认开放）。
    private static let reservoirZoneUnlockThreshold = 5
    /// 解锁「巨物塘」所需累计入护尾数。
    private static let giantZoneUnlockThreshold = 20

    // MARK: - 初始化

    /// 兼容旧入口：难度档反向映射到默认水域（casual→pond / standard→reservoir / master→giant）。
    convenience init(difficulty: Difficulty) {
        let zone: WaterZone
        switch difficulty {
        case .casual: zone = .pond
        case .standard: zone = .reservoir
        case .master: zone = .giant
        }
        self.init(zone: zone)
    }

    init(zone: WaterZone) {
        self.zone = zone
        self.tuning = TuningSetup.load()
        self.loadout = Self.loadLoadout()
        self.engine = BiteEngine(parameters: zone.difficulty.parameters, tuning: tuning)
        Self.applyGearAndZoneDiagnostics(zone: zone, loadout: loadout)
        applyModifiers()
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
        // 开局从档案重读装备：商店换件后下一杆生效。
        loadout = Self.loadLoadout()
        engine.apply(tuning: tuning)
        applyModifiers()
        engine.reset()
        filter.reset()
        elapsed = 0
        accumulator = 0
        delayQueue.removeAll()
        displayOffset = 0
        displayDrift = 0
        displayTilt = 0
        baitBiteAmount = 0
        biteEventFired = false
        cachedSlopeCap = nil
        slopeCapPhase = .still
        thisRoundBroke = false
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
        settleRound()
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

    // MARK: - 切水域（R5）

    /// 切换钓场：清当前局（停表 + 引擎复位 + 清 HUD 计数），
    /// 图鉴 / 成就 / 金币 / 任务 / 渔护等长线进度全部保留在 `StatsStore` / `ProfileStore`。
    func switchZone(_ newZone: WaterZone) {
        isFishing = false
        isSuspended = false
        accumulator = 0
        streak = 0
        caughtCount = 0
        thisRoundBroke = false
        hasChummed = false
        sceneEvents.removeAll()
        delayQueue.removeAll()
        engine.reset()
        filter.reset()
        elapsed = 0
        displayOffset = 0
        displayDrift = 0
        displayTilt = 0
        baitBiteAmount = 0
        biteEventFired = false

        zone = newZone
        tuning = TuningSetup.load()
        loadout = Self.loadLoadout()
        engine = BiteEngine(parameters: newZone.difficulty.parameters, tuning: tuning)
        applyModifiers()
        Self.applyGearAndZoneDiagnostics(zone: newZone, loadout: loadout)

        var profile = ProfileStore.shared.profile
        profile.selectedZone = newZone.rawValue
        ProfileStore.shared.apply(profile)
    }

    /// 打窝（仅水库）：打窝后等待时长按 `chumIdleScale` 收敛，下一杆生效。
    func chum() {
        guard zone.requiresChum, !hasChummed else { return }
        hasChummed = true
        applyModifiers()
        showBanner(text: "已打窝 · 鱼口转密", kind: .notice)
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
        let rawOffset = filter.offset + jitter
        let rawDrift = filter.drift
        let rawTilt = filter.tilt

        // R5：漂相显示延迟只包住表现量，判定真值仍读引擎阶跃输出；
        // 队列内按时间线性插值，不改变窗口 / 露目判定。
        pushDelayedSample(t: elapsed, offset: rawOffset, drift: rawDrift, tilt: rawTilt)
        let delayed = sampleDelayed(at: elapsed - zone.floatLatencySec)
        displayOffset = delayed.offset
        displayDrift = delayed.drift
        displayTilt = delayed.tilt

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
            handleHooked(big: big)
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

    // MARK: - 中鱼收口（R5：选种 / 断线 / 入护 / 长线进度）

    private func handleHooked(big: Bool) {
        streak += 1
        // 选种：按水域权重前缀累计取种，unit 随机但纯函数映射，不再用「大鱼=鲤草青」旧规则。
        let species = zone.species(forUnit: Double.random(in: 0..<1))
        let range = ProportionTable.shared.fish[species.rawValue]?.range(adult: big) ?? (0.2...0.25)
        let meters = Double.random(in: range)
        catchSpecies = species
        catchLengthMeters = meters

        let cm = max(5, meters * 100)
        let grams = Self.weightGrams(species: species, cm: cm)
        let weightKg = grams / 1000.0
        let fish = CaughtFish.generate(species: species, lengthMeters: meters, isBig: big)

        // 断线判定：阈值内保留基础风险，超出后按超出比例线性放大（口径见 GearMath）。
        let breakChance = GearMath.breakChance(fishWeightKg: weightKg, thresholdKg: loadout.breakThresholdKg)
        let broke = Double.random(in: 0..<1) < breakChance
        if broke {
            recordLineBreak()
            Haptics.miss()
            sceneEvents.append(.fishLeft)
            showBanner(text: "切线 · \(String(format: "%.2f", weightKg))kg 超过线组", kind: .lineBreak)
            return
        }

        caughtCount += 1
        recordCatch(fish: fish, species: species, lengthMeters: meters,
                    weightKg: weightKg, isBig: big)
    }

    /// 正常入护：渔护记档 → 金币 → 图鉴 / 物种 / 最大体重 → 任务推进 → 成就评估 → 落盘。
    private func recordCatch(fish: CaughtFish,
                              species: VisualSpec.FishSpecies,
                              lengthMeters: Double,
                              weightKg: Double,
                              isBig: Bool) {
        StatsStore.shared.record(fish: fish, streak: streak)

        let rarity = CodexCatalog.rarity(species: species, isBig: isBig)
        let price = EconomyEngine.sellPrice(weightKg: weightKg, species: species, rarity: rarity)
        let now = Date().timeIntervalSince1970

        var profile = ProfileStore.shared.profile
        profile.coins += price

        // 图鉴登记：保留首次时间，体长取历史最大，计数累加 1。
        let codexKey = CodexCatalog.key(species: species, isBig: isBig)
        let previousEntry = profile.codex[codexKey.id]
        profile.codex[codexKey.id] = CodexRules.register(
            entry: previousEntry, lengthM: lengthMeters, now: now)
        profile.speciesCaught.insert(species.rawValue)
        if weightKg > profile.biggestKg { profile.biggestKg = weightKg }
        if zone == .giant { profile.giantFishCaught = true }

        // 夜钓 / 午夜标记：时段判定在上层完成，引擎只看结果标记。
        let hour = Calendar.current.component(.hour, from: Date())
        if hour >= ContentSpec.Achievement.nightStartHour || hour < ContentSpec.Achievement.nightEndHour {
            profile.nightCaught = true
        }
        if hour < ContentSpec.Task.resetHour {
            profile.midnightCaught = true
        }

        // 每日任务推进：限时窗口锚点由任务页管理，这里首钓视作窗口开启。
        var tasks = profile.tasks.map { $0.asTask }
        DailyTaskFactory.advance(&tasks,
                                 caughtSpeciesKey: species.rawValue,
                                 now: now,
                                 timedWindowAnchor: nil)
        profile.tasks = tasks.map { TaskRecord(task: $0) }

        // 成就评估：新解锁立即发金币并写解锁时间。
        let snapshot = Self.makeSnapshot(from: profile)
        let alreadyUnlocked = Set(profile.achievements.compactMap { AchievementID(rawValue: $0) })
        let newlyUnlocked = AchievementEngine.evaluate(snapshot, alreadyUnlocked: alreadyUnlocked)
        for achievement in newlyUnlocked {
            if let definition = AchievementCatalog.all.first(where: { $0.id == achievement }) {
                profile.coins += definition.coins
            }
            profile.achievements.insert(achievement.rawValue)
            profile.achievementDates[achievement.rawValue] = now
        }

        ProfileStore.shared.apply(profile)

        Haptics.hooked()
        AudioEngine.shared.playSplash(big: isBig)
        sceneEvents.append(.splash(bigFish: isBig))
        sceneEvents.append(.hookedShow(speciesKey: species.assetKey, big: isBig))
        showCatchFish(for: 2.6)
        showBanner(text: "中鱼 · \(fish.name) \(fish.lengthText) \(fish.weightText)  +\(price) 金币",
                   kind: .hooked,
                   fishImage: fish.imageName)
    }

    /// 切线：不计渔护、不计图鉴；连竿与连续无断线局数归零，鱼离场。
    private func recordLineBreak() {
        thisRoundBroke = true
        streak = 0
        var profile = ProfileStore.shared.profile
        profile.noBreakRounds = 0
        ProfileStore.shared.apply(profile)
    }

    // MARK: - 结算（R5：局数 / 无断线 / 水域解锁）

    private func settleRound() {
        var profile = ProfileStore.shared.profile
        profile.totalRounds += 1
        if !thisRoundBroke {
            profile.noBreakRounds += 1
        }

        // 水域解锁：休闲塘默认开放；累计入护尾数达标后解锁水库 / 巨物塘。
        let totalFish = StatsStore.shared.totalFish
        if totalFish >= Self.giantZoneUnlockThreshold {
            profile.unlockedZones.insert(WaterZone.giant.rawValue)
        } else if totalFish >= Self.reservoirZoneUnlockThreshold {
            profile.unlockedZones.insert(WaterZone.reservoir.rawValue)
        }
        ProfileStore.shared.apply(profile)
    }

    // MARK: - 私有

    /// 从档案读三件套；未知归档 id 回落新手套。
    private static func loadLoadout() -> GearLoadout {
        let profile = ProfileStore.shared.profile
        let rod = RodTier.allCases.first { $0.itemID == profile.equippedRod } ?? GearLoadout.newbie.rod
        let line = LineTier.allCases.first { $0.itemID == profile.equippedLine } ?? GearLoadout.newbie.line
        let bobber = BobberTier.allCases.first { $0.itemID == profile.equippedBobber } ?? GearLoadout.newbie.bobber
        return GearLoadout(rod: rod, line: line, bobber: bobber)
    }

    /// 窗口倍率 = 水域窗口系数 × 装备窗口系数；等待系数按水域 / 打窝状态派生，下一杆生效。
    private func applyModifiers() {
        let windowMultiplier = zone.windowScale * loadout.windowScale
        engine.applyModifiers(windowMultiplier: windowMultiplier, idleScale: effectiveIdleScale())
    }

    private func effectiveIdleScale() -> Double {
        var scale = zone.biteRateScale
        guard zone.requiresChum else { return scale }
        // 未打窝：等待时长放大到 1/chumIdleScale（口稀）；打窝后：等待时长收敛到 chumIdleScale（口密）。
        scale = hasChummed ? scale / zone.chumIdleScale : scale * zone.chumIdleScale
        return scale
    }

    /// 体重系数表（与 `CaughtFish.generate` 同一口径）：grams = factor × cm³。
    private static func weightGrams(species: VisualSpec.FishSpecies, cm: Double) -> Double {
        let factor: Double
        switch species {
        case .crucian: factor = 0.022
        case .carp: factor = 0.020
        case .grass: factor = 0.016
        case .black: factor = 0.018
        }
        return factor * pow(cm, 3)
    }

    private static func makeSnapshot(from profile: PlayerProfile) -> ProgressSnapshot {
        let dailyTasksDone = profile.tasks.filter { $0.completedAt != nil }.count
        let topGearOwned = profile.ownedGear.contains(RodTier.top.itemID)
            && profile.ownedGear.contains(LineTier.heavy.itemID)
            && profile.ownedGear.contains(BobberTier.large.itemID)
        return ProgressSnapshot(
            totalFish: StatsStore.shared.totalFish,
            bestStreak: StatsStore.shared.bestStreak,
            biggestKg: profile.biggestKg,
            speciesCaught: profile.speciesCaught,
            codexCount: profile.codex.count,
            nightCaught: profile.nightCaught,
            noBreakRounds: profile.noBreakRounds,
            zoneCount: profile.unlockedZones.count,
            topGearOwned: topGearOwned,
            dailyTasksDone: dailyTasksDone,
            giantFishCaught: profile.giantFishCaught,
            midnightCaught: profile.midnightCaught)
    }

    private static func applyGearAndZoneDiagnostics(zone: WaterZone, loadout: GearLoadout) {
        RenderDiagnostics.shared.setZone(zone)
        RenderDiagnostics.shared.setGear(rod: loadout.rod, line: loadout.line, bobber: loadout.bobber)
    }

    // MARK: 漂相延迟队列

    private func pushDelayedSample(t: Double, offset: Double, drift: Double, tilt: Double) {
        delayQueue.append(DelayedSample(t: t, offset: offset, drift: drift, tilt: tilt))
        let retention = zone.floatLatencySec + 0.1
        while let first = delayQueue.first, t - first.t > retention {
            delayQueue.removeFirst()
        }
    }

    /// 在延迟后的时刻取值；队列不足时回落最新采样，两点之间线性插值。
    private func sampleDelayed(at target: Double) -> DelayedSample {
        guard let latest = delayQueue.last else {
            return DelayedSample(t: target, offset: 0, drift: 0, tilt: 0)
        }
        guard let first = delayQueue.first, target > first.t else {
            return delayQueue[0]
        }
        if target >= latest.t { return latest }
        for index in delayQueue.indices.dropFirst() {
            let previous = delayQueue[index - 1]
            let current = delayQueue[index]
            guard target <= current.t else { continue }
            let span = current.t - previous.t
            let fraction = span > 0 ? (target - previous.t) / span : 0
            return DelayedSample(
                t: target,
                offset: previous.offset + (current.offset - previous.offset) * fraction,
                drift: previous.drift + (current.drift - previous.drift) * fraction,
                tilt: previous.tilt + (current.tilt - previous.tilt) * fraction)
        }
        return latest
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
