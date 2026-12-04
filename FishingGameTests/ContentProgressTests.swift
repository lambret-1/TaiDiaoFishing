import XCTest
@testable import FishingGame

/// R5「图鉴 + 成就」确定性单测：目录固定性、登记语义、稀有度降档、成就边界判定。
final class ContentProgressTests: XCTestCase {

    // MARK: - 图鉴目录

    func testCatalogKeysFixedOrderAndUnique() {
        let keys = CodexCatalog.all
        XCTAssertEqual(keys.count, 8)

        let expectedIDs = [
            "crucian.adult", "crucian.juvenile",
            "carp.adult", "carp.juvenile",
            "grass.adult", "grass.juvenile",
            "black.adult", "black.juvenile"
        ]
        XCTAssertEqual(keys.map { $0.id }, expectedIDs)
        XCTAssertEqual(Set(keys.map { $0.id }).count, 8, "图鉴键必须唯一")
    }

    func testCatalogKeysUnrevealedByDefault() {
        for key in CodexCatalog.all {
            XCTAssertFalse(key.isRevealed, "未捕获条目不得剧透外观与详情")
        }
    }

    func testKeyDisplayNames() {
        XCTAssertEqual(CodexCatalog.key(species: .crucian, isBig: true).displayName, "鲫鱼 · 成体")
        XCTAssertEqual(CodexCatalog.key(species: .crucian, isBig: false).displayName, "鲫鱼 · 幼体")
        XCTAssertEqual(CodexCatalog.key(species: .carp, isBig: true).displayName, "鲤鱼 · 成体")
        XCTAssertEqual(CodexCatalog.key(species: .grass, isBig: false).displayName, "草鱼 · 幼体")
        XCTAssertEqual(CodexCatalog.key(species: .black, isBig: false).displayName, "青鱼 · 幼体")
    }

    // MARK: - 登记规则

    func testRegisterFirstCaptureCreatesEntry() {
        let entry = CodexRules.register(entry: nil, lengthM: 0.20, now: 1_000)
        XCTAssertEqual(entry.firstCaughtAt, 1_000)
        XCTAssertEqual(entry.maxLengthM, 0.20, accuracy: 0.0001)
        XCTAssertEqual(entry.count, 1)
    }

    func testRegisterKeepsFirstCatchTime() {
        let first = CodexRules.register(entry: nil, lengthM: 0.20, now: 1_000)
        let second = CodexRules.register(entry: first, lengthM: 0.25, now: 2_000)
        XCTAssertEqual(second.firstCaughtAt, 1_000, "首次捕获时间不得被后续记录覆盖")
    }

    func testRegisterTakesMaxLengthAndAccumulatesCount() {
        var entry = CodexRules.register(entry: nil, lengthM: 0.30, now: 10)
        entry = CodexRules.register(entry: entry, lengthM: 0.18, now: 20)
        entry = CodexRules.register(entry: entry, lengthM: 0.42, now: 30)
        XCTAssertEqual(entry.maxLengthM, 0.42, accuracy: 0.0001)
        XCTAssertEqual(entry.count, 3)
    }

    // MARK: - 稀有度

    func testAdultRarity() {
        XCTAssertEqual(CodexCatalog.rarity(species: .crucian, isBig: true), .common)
        XCTAssertEqual(CodexCatalog.rarity(species: .carp, isBig: true), .common)
        XCTAssertEqual(CodexCatalog.rarity(species: .grass, isBig: true), .rare)
        XCTAssertEqual(CodexCatalog.rarity(species: .black, isBig: true), .epic)
    }

    func testJuvenileRarityDowngrades() {
        XCTAssertEqual(CodexCatalog.rarity(species: .crucian, isBig: false), .common)
        XCTAssertEqual(CodexCatalog.rarity(species: .carp, isBig: false), .common)
        XCTAssertEqual(CodexCatalog.rarity(species: .grass, isBig: false), .common)
        XCTAssertEqual(CodexCatalog.rarity(species: .black, isBig: false), .rare)
    }

    func testRarityMultipliersReferenceSpec() {
        XCTAssertEqual(Rarity.common.multiplier, ContentSpec.Economy.rarityNormal, accuracy: 0.0001)
        XCTAssertEqual(Rarity.rare.multiplier, ContentSpec.Economy.rarityRare, accuracy: 0.0001)
        XCTAssertEqual(Rarity.epic.multiplier, ContentSpec.Economy.rarityEpic, accuracy: 0.0001)
    }

    // MARK: - 成就目录

    func testAchievementIDsUniqueAndMandatoryPresent() {
        let ids = AchievementCatalog.all.map { $0.id }
        XCTAssertEqual(ids.count, 14)
        XCTAssertEqual(Set(ids).count, 14)

        let mandatory: Set<AchievementID> = [
            .firstFish, .streak3, .big5kg, .allSpecies,
            .nightFish, .noBreak5, .codex8
        ]
        XCTAssertTrue(mandatory.isSubset(of: Set(ids)), "七项必含成就必须全部在册")
    }

    func testAchievementCoinsWithinRangeAndCopyReadable() {
        for definition in AchievementCatalog.all {
            XCTAssertGreaterThanOrEqual(definition.coins, 50)
            XCTAssertLessThanOrEqual(definition.coins, 300)
            XCTAssertFalse(definition.title.isEmpty)
            XCTAssertFalse(definition.detail.isEmpty)
            XCTAssertFalse(definition.badge.isEmpty)
        }
    }

    // MARK: - 判定边界

    private func makeBaselineSnapshot() -> ProgressSnapshot {
        ProgressSnapshot(
            totalFish: 0,
            bestStreak: 0,
            biggestKg: 0,
            speciesCaught: [],
            codexCount: 0,
            nightCaught: false,
            noBreakRounds: 0,
            zoneCount: 0,
            topGearOwned: false,
            dailyTasksDone: 0,
            giantFishCaught: false,
            midnightCaught: false
        )
    }

    func testEvaluateTotalFishBoundary() {
        var snapshot = makeBaselineSnapshot()

        snapshot.totalFish = 0
        XCTAssertEqual(AchievementEngine.evaluate(snapshot, alreadyUnlocked: []), [])

        snapshot.totalFish = 1
        XCTAssertEqual(AchievementEngine.evaluate(snapshot, alreadyUnlocked: []), [.firstFish])

        snapshot.totalFish = 10
        XCTAssertEqual(AchievementEngine.evaluate(snapshot, alreadyUnlocked: []), [.firstFish, .total10])

        snapshot.totalFish = 50
        XCTAssertEqual(
            AchievementEngine.evaluate(snapshot, alreadyUnlocked: []),
            [.firstFish, .total10, .total50]
        )
    }

    func testEvaluateStreakBoundary() {
        var snapshot = makeBaselineSnapshot()

        snapshot.bestStreak = ContentSpec.Achievement.streakTarget - 1
        XCTAssertFalse(AchievementEngine.evaluate(snapshot, alreadyUnlocked: []).contains(.streak3))

        snapshot.bestStreak = ContentSpec.Achievement.streakTarget
        XCTAssertEqual(AchievementEngine.evaluate(snapshot, alreadyUnlocked: []), [.streak3])
    }

    func testEvaluateBigFishBoundary() {
        var snapshot = makeBaselineSnapshot()

        snapshot.biggestKg = ContentSpec.Achievement.bigFishKg - 0.1
        XCTAssertFalse(AchievementEngine.evaluate(snapshot, alreadyUnlocked: []).contains(.big5kg))

        snapshot.biggestKg = ContentSpec.Achievement.bigFishKg
        XCTAssertEqual(AchievementEngine.evaluate(snapshot, alreadyUnlocked: []), [.big5kg])
    }

    func testEvaluateCodexBoundary() {
        var snapshot = makeBaselineSnapshot()

        snapshot.codexCount = CodexCatalog.all.count - 1
        XCTAssertFalse(AchievementEngine.evaluate(snapshot, alreadyUnlocked: []).contains(.codex8))

        snapshot.codexCount = CodexCatalog.all.count
        XCTAssertEqual(AchievementEngine.evaluate(snapshot, alreadyUnlocked: []), [.codex8])
    }

    func testEvaluateNoBreakBoundary() {
        var snapshot = makeBaselineSnapshot()

        snapshot.noBreakRounds = ContentSpec.Achievement.noBreakRounds - 1
        XCTAssertFalse(AchievementEngine.evaluate(snapshot, alreadyUnlocked: []).contains(.noBreak5))

        snapshot.noBreakRounds = ContentSpec.Achievement.noBreakRounds
        XCTAssertEqual(AchievementEngine.evaluate(snapshot, alreadyUnlocked: []), [.noBreak5])
    }

    func testAlreadyUnlockedAchievementsAreNotReturnedAgain() {
        var snapshot = makeBaselineSnapshot()
        snapshot.totalFish = 50

        let result = AchievementEngine.evaluate(
            snapshot,
            alreadyUnlocked: [.firstFish, .total10]
        )
        XCTAssertEqual(result, [.total50])
        XCTAssertFalse(result.contains(.firstFish))
        XCTAssertFalse(result.contains(.total10))
    }

    func testEvaluatePreservesCatalogOrder() {
        var snapshot = makeBaselineSnapshot()
        snapshot.totalFish = 50
        snapshot.bestStreak = ContentSpec.Achievement.streakTarget
        snapshot.noBreakRounds = ContentSpec.Achievement.noBreakRounds

        let result = AchievementEngine.evaluate(snapshot, alreadyUnlocked: [])
        let expected = AchievementCatalog.all
            .filter { [.firstFish, .total10, .total50, .streak3, .noBreak5].contains($0.id) }
            .map { $0.id }
        XCTAssertEqual(result, expected)
    }
}
