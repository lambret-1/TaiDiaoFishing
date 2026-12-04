import XCTest
@testable import FishingGame

/// R5 D 段：任务生成与经济曲线确定性单测。
///
/// 全部用例不依赖系统随机源与当前时间：日期由工厂日历显式构造，
/// 生成结果只由 `dayKey + seed` 决定。
final class EconomyTests: XCTestCase {

    // MARK: - 售价公式：三档鱼种 × 三档稀有度（1.0kg 基准）

    func testSellPriceMatrix() {
        // 期望值 = 1.0kg × 鱼种系数 × 稀有加成，向下取整。
        let expected: [(species: VisualSpec.FishSpecies, rarity: Rarity, price: Int)] = [
            (.crucian, .common, 30), (.crucian, .rare, 34), (.crucian, .epic, 40),
            (.carp, .common, 45),    (.carp, .rare, 51),    (.carp, .epic, 60),
            (.grass, .common, 60),   (.grass, .rare, 69),   (.grass, .epic, 81),
            (.black, .common, 90),    (.black, .rare, 103),  (.black, .epic, 121)
        ]
        for row in expected {
            let price = EconomyEngine.sellPrice(
                weightKg: 1.0,
                species: row.species,
                rarity: row.rarity
            )
            XCTAssertEqual(
                price,
                row.price,
                "\(row.species.rawValue) / \(row.rarity.rawValue) 售价不符"
            )
        }
    }

    func testSellPriceZeroWeightReturnsFloorOne() {
        for species in VisualSpec.FishSpecies.allCases {
            for rarity in Rarity.allCases {
                XCTAssertEqual(
                    EconomyEngine.sellPrice(weightKg: 0, species: species, rarity: rarity),
                    1
                )
                XCTAssertEqual(
                    EconomyEngine.sellPrice(weightKg: -0.5, species: species, rarity: rarity),
                    1
                )
            }
        }
    }

    // MARK: - 任务生成：幂等 / 跨日 / 数量 / 奖励区间

    func testGenerateIsIdempotentForSameDayAndSeed() {
        let first = DailyTaskFactory.generate(dayKey: "2026-12-04", seed: 42)
        let second = DailyTaskFactory.generate(dayKey: "2026-12-04", seed: 42)
        XCTAssertEqual(first, second)
    }

    func testGenerateDiffersAcrossDays() {
        let first = DailyTaskFactory.generate(dayKey: "2026-12-04", seed: 42)
        let second = DailyTaskFactory.generate(dayKey: "2026-12-05", seed: 42)
        XCTAssertNotEqual(first.map { $0.id }, second.map { $0.id })
    }

    func testGenerateExactlyThreeTasksWithRewardsInRange() {
        let tasks = DailyTaskFactory.generate(dayKey: "2026-12-04", seed: 7)
        XCTAssertEqual(tasks.count, ContentSpec.Task.dailyCount)

        for task in tasks {
            XCTAssertGreaterThanOrEqual(task.reward, ContentSpec.Economy.taskRewardMin)
            XCTAssertLessThanOrEqual(task.reward, ContentSpec.Economy.taskRewardMax)
        }

        let kinds = tasks.map { $0.kind }
        XCTAssertEqual(kinds, [.catchCount, .targetSpecies, .timedCatch])

        let catchTask = tasks[0]
        XCTAssertEqual(catchTask.target, ContentSpec.Task.catchCount)
        XCTAssertNil(catchTask.speciesKey)
        XCTAssertNil(catchTask.windowSeconds)

        let speciesTask = tasks[1]
        XCTAssertEqual(speciesTask.target, ContentSpec.Task.speciesCount)
        XCTAssertNotNil(speciesTask.speciesKey)

        let timedTask = tasks[2]
        XCTAssertEqual(timedTask.target, ContentSpec.Task.timedCount)
        XCTAssertEqual(timedTask.windowSeconds, ContentSpec.Task.timedSeconds)
    }

    func testTaskIDsFollowDayKey() {
        let dayKey = "2026-12-04"
        let tasks = DailyTaskFactory.generate(dayKey: dayKey, seed: 1)
        for task in tasks {
            XCTAssertEqual(task.id, "\(task.kind.rawValue)-\(dayKey)")
        }
    }

    // MARK: - 换日口径：03:59 与 04:00 分属两天

    func testDayKeySwitchesAtFourAM() {
        guard let before = makeDate(year: 2026, month: 12, day: 4, hour: 3, minute: 59),
              let after = makeDate(year: 2026, month: 12, day: 4, hour: 4, minute: 0) else {
            XCTFail("日期构造失败")
            return
        }
        let beforeKey = DailyTaskFactory.dayKey(for: before)
        let afterKey = DailyTaskFactory.dayKey(for: after)

        // 03:59 回退 4 小时 → 前一天 23:59；04:00 → 当天 00:00。
        XCTAssertEqual(beforeKey, "2026-12-03")
        XCTAssertEqual(afterKey, "2026-12-04")
        XCTAssertNotEqual(beforeKey, afterKey)
    }

    // MARK: - 攒钱局数边界

    func testRoundsToAffordBoundary() {
        // 已达标 → 0 局。
        XCTAssertEqual(EconomyEngine.roundsToAfford(coins: 100, target: 100, coinsPerRound: 30), 0)
        XCTAssertEqual(EconomyEngine.roundsToAfford(coins: 120, target: 100, coinsPerRound: 30), 0)
        // 零 / 负每局收益 → Int.max 保护，不除零。
        XCTAssertEqual(EconomyEngine.roundsToAfford(coins: 0, target: 100, coinsPerRound: 0), .max)
        XCTAssertEqual(EconomyEngine.roundsToAfford(coins: 0, target: 100, coinsPerRound: -5), .max)
        // 正常向上取整：缺口 300、每局 100 → 3 局。
        XCTAssertEqual(EconomyEngine.roundsToAfford(coins: 100, target: 400, coinsPerRound: 100), 3)
    }

    // MARK: - 成长曲线红线（模型估算，非实测）

    /// 曲线红线假设（模型估算，非实测，不代表真实对局产出）：
    ///
    /// 每局收入 = 鱼获 99.0 ＋ 任务摊销 140.0 ＝ 239.0 金币/局。
    /// - 鱼获：6 尾鲫鱼 × 0.25kg × 30.00 × 1.00 ＝ 45.0；
    ///   1 尾鲤鱼 × 1.20kg × 45.00 × 1.00 ＝ 54.0；小计 99.0。
    /// - 任务摊销：日任务基础奖励 80 ＋ 140 ＋ 200 ＝ 420，按 3 局清完 → 140.0/局。
    ///
    /// 首件装备 600 金币：ceil(600 / 239.0) ＝ 3 局（红线 ≤3 局）。
    /// 全解锁 14600 金币：ceil(14600 / 239.0) ＝ 62 局（红线 ≥25 局）。
    func testCurveRedLinesAreModelEstimate() {
        XCTAssertEqual(EconomyModel.typicalRoundCatchCoins(), 99.0, accuracy: 0.001)
        XCTAssertEqual(EconomyModel.typicalRoundTaskCoins(), 140.0, accuracy: 0.001)
        XCTAssertEqual(EconomyModel.typicalRoundCoins, 239.0, accuracy: 0.001)

        XCTAssertEqual(EconomyModel.cheapestGearPrice, 600)
        XCTAssertEqual(EconomyModel.totalGearCost, 14600)

        XCTAssertEqual(EconomyModel.roundsToFirstGear, 3)
        XCTAssertLessThanOrEqual(EconomyModel.roundsToFirstGear, 3)

        XCTAssertEqual(EconomyModel.roundsToAllGear, 62)
        XCTAssertGreaterThanOrEqual(EconomyModel.roundsToAllGear, 25)
    }

    // MARK: - 工具

    private func makeDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date? {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        return DailyTaskFactory.calendar.date(from: comps)
    }
}
