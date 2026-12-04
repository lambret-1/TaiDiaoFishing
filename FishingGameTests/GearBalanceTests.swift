import XCTest
@testable import FishingGame

/// R5 装备成长三线三档：数值锁定、断线概率与两条平衡红线回归用例。
/// 全部确定性：不使用随机数，期望值由 ContentSpec 常量与契约公式手算得出。
final class GearBalanceTests: XCTestCase {

    // MARK: - 竿档数值与 ContentSpec 全等

    func testRodTierValuesMatchContentSpec() {
        XCTAssertEqual(RodTier.entry.castM, ContentSpec.Gear.Rod.entryCastM, accuracy: 1e-9)
        XCTAssertEqual(RodTier.entry.power, ContentSpec.Gear.Rod.entryPower, accuracy: 1e-9)
        XCTAssertEqual(RodTier.entry.breakKg, ContentSpec.Gear.Rod.entryBreakKg, accuracy: 1e-9)
        XCTAssertEqual(RodTier.entry.price, ContentSpec.Gear.Rod.entryPrice)
        XCTAssertEqual(RodTier.entry.itemID, "rod.entry")

        XCTAssertEqual(RodTier.mid.castM, ContentSpec.Gear.Rod.midCastM, accuracy: 1e-9)
        XCTAssertEqual(RodTier.mid.power, ContentSpec.Gear.Rod.midPower, accuracy: 1e-9)
        XCTAssertEqual(RodTier.mid.breakKg, ContentSpec.Gear.Rod.midBreakKg, accuracy: 1e-9)
        XCTAssertEqual(RodTier.mid.price, ContentSpec.Gear.Rod.midPrice)
        XCTAssertEqual(RodTier.mid.itemID, "rod.mid")

        XCTAssertEqual(RodTier.top.castM, ContentSpec.Gear.Rod.topCastM, accuracy: 1e-9)
        XCTAssertEqual(RodTier.top.power, ContentSpec.Gear.Rod.topPower, accuracy: 1e-9)
        XCTAssertEqual(RodTier.top.breakKg, ContentSpec.Gear.Rod.topBreakKg, accuracy: 1e-9)
        XCTAssertEqual(RodTier.top.price, ContentSpec.Gear.Rod.topPrice)
        XCTAssertEqual(RodTier.top.itemID, "rod.top")
    }

    // MARK: - 线档数值与 ContentSpec 全等

    func testLineTierValuesMatchContentSpec() {
        XCTAssertEqual(LineTier.light.tensionKg, ContentSpec.Gear.Line.lightTensionKg, accuracy: 1e-9)
        XCTAssertEqual(LineTier.light.windowScale, ContentSpec.Gear.Line.lightWindow, accuracy: 1e-9)
        XCTAssertEqual(LineTier.light.price, ContentSpec.Gear.Line.lightPrice)
        XCTAssertEqual(LineTier.light.itemID, "line.light")

        XCTAssertEqual(LineTier.normal.tensionKg, ContentSpec.Gear.Line.normalTensionKg, accuracy: 1e-9)
        XCTAssertEqual(LineTier.normal.windowScale, ContentSpec.Gear.Line.normalWindow, accuracy: 1e-9)
        XCTAssertEqual(LineTier.normal.price, ContentSpec.Gear.Line.normalPrice)
        XCTAssertEqual(LineTier.normal.itemID, "line.normal")

        XCTAssertEqual(LineTier.heavy.tensionKg, ContentSpec.Gear.Line.heavyTensionKg, accuracy: 1e-9)
        XCTAssertEqual(LineTier.heavy.windowScale, ContentSpec.Gear.Line.heavyWindow, accuracy: 1e-9)
        XCTAssertEqual(LineTier.heavy.price, ContentSpec.Gear.Line.heavyPrice)
        XCTAssertEqual(LineTier.heavy.itemID, "line.heavy")
    }

    // MARK: - 漂档数值与 ContentSpec 全等

    func testBobberTierValuesMatchContentSpec() {
        XCTAssertEqual(BobberTier.small.leadG, ContentSpec.Gear.Bobber.smallLeadG, accuracy: 1e-9)
        XCTAssertEqual(BobberTier.small.sensitivity, ContentSpec.Gear.Bobber.smallSens, accuracy: 1e-9)
        XCTAssertEqual(BobberTier.small.windResist, ContentSpec.Gear.Bobber.smallWind, accuracy: 1e-9)
        XCTAssertEqual(BobberTier.small.price, ContentSpec.Gear.Bobber.smallPrice)
        XCTAssertEqual(BobberTier.small.itemID, "bobber.small")

        XCTAssertEqual(BobberTier.mid.leadG, ContentSpec.Gear.Bobber.midLeadG, accuracy: 1e-9)
        XCTAssertEqual(BobberTier.mid.sensitivity, ContentSpec.Gear.Bobber.midSens, accuracy: 1e-9)
        XCTAssertEqual(BobberTier.mid.windResist, ContentSpec.Gear.Bobber.midWind, accuracy: 1e-9)
        XCTAssertEqual(BobberTier.mid.price, ContentSpec.Gear.Bobber.midPrice)
        XCTAssertEqual(BobberTier.mid.itemID, "bobber.mid")

        XCTAssertEqual(BobberTier.large.leadG, ContentSpec.Gear.Bobber.largeLeadG, accuracy: 1e-9)
        XCTAssertEqual(BobberTier.large.sensitivity, ContentSpec.Gear.Bobber.largeSens, accuracy: 1e-9)
        XCTAssertEqual(BobberTier.large.windResist, ContentSpec.Gear.Bobber.largeWind, accuracy: 1e-9)
        XCTAssertEqual(BobberTier.large.price, ContentSpec.Gear.Bobber.largePrice)
        XCTAssertEqual(BobberTier.large.itemID, "bobber.large")
    }

    // MARK: - 阈值随档位单调递增（入门 → 中档 → 顶级）

    func testBreakThresholdMonotonic() {
        let newbie = GearLoadout.newbie
        let mid = GearLoadout(rod: .mid, line: .normal, bobber: .mid)
        let top = GearLoadout(rod: .top, line: .heavy, bobber: .large)

        // 手算期望：min(5.0, 2.2)=2.2；min(6.5, 3.4)=3.4；min(8.0, 4.6)=4.6
        XCTAssertEqual(newbie.breakThresholdKg, 2.2, accuracy: 1e-9)
        XCTAssertEqual(mid.breakThresholdKg, 3.4, accuracy: 1e-9)
        XCTAssertEqual(top.breakThresholdKg, 4.6, accuracy: 1e-9)

        XCTAssertLessThan(newbie.breakThresholdKg, mid.breakThresholdKg)
        XCTAssertLessThan(mid.breakThresholdKg, top.breakThresholdKg)
    }

    // MARK: - 平衡红线 1：顶级套装对 5.0kg / 6.0kg 鱼仍保留 ≥8% 断线概率

    func testTopLoadoutKeepsBreakChanceFloor() {
        let top = GearLoadout(rod: .top, line: .heavy, bobber: .large)
        let threshold = top.breakThresholdKg
        XCTAssertEqual(threshold, 4.6, accuracy: 1e-9)

        // 5.0kg：excess 0.4 → 0.02 + 0.4/4.6×1.5 ≈ 0.15043
        let chance5 = GearMath.breakChance(fishWeightKg: 5.0, thresholdKg: threshold)
        XCTAssertEqual(chance5, 0.02 + 0.4 / 4.6 * 1.5, accuracy: 1e-9)
        XCTAssertGreaterThanOrEqual(chance5, ContentSpec.Economy.balanceTopBreakChance)

        // 6.0kg：excess 1.4 → 0.02 + 1.4/4.6×1.5 ≈ 0.47652
        let chance6 = GearMath.breakChance(fishWeightKg: 6.0, thresholdKg: threshold)
        XCTAssertEqual(chance6, 0.02 + 1.4 / 4.6 * 1.5, accuracy: 1e-9)
        XCTAssertGreaterThanOrEqual(chance6, ContentSpec.Economy.balanceTopBreakChance)
    }

    // MARK: - 平衡红线 2：新手套装在休闲塘 0.25–0.9kg 鲫鱼上稳定上鱼

    func testNewbieLoadoutStableOnPondCrucian() {
        let newbie = GearLoadout.newbie
        XCTAssertEqual(newbie.breakThresholdKg, 2.2, accuracy: 1e-9)

        // 0.25kg 与 0.9kg 均在阈值内 → 基础风险 2%，红线要求 ≤3%。
        let chanceLow = GearMath.breakChance(fishWeightKg: 0.25, thresholdKg: newbie.breakThresholdKg)
        let chanceHigh = GearMath.breakChance(fishWeightKg: 0.9, thresholdKg: newbie.breakThresholdKg)
        XCTAssertEqual(chanceLow, 0.02, accuracy: 1e-9)
        XCTAssertEqual(chanceHigh, 0.02, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(chanceLow, 0.03)
        XCTAssertLessThanOrEqual(chanceHigh, 0.03)

        // 窗口系数 = 细线 1.08 × 小漂 1.15 = 1.242，不低于 1.15×1.0 的稳定上鱼基准。
        let expectedWindow = ContentSpec.Gear.Line.lightWindow * ContentSpec.Gear.Bobber.smallSens
        XCTAssertEqual(newbie.windowScale, expectedWindow, accuracy: 1e-9)
        XCTAssertGreaterThanOrEqual(newbie.windowScale, 1.15 * 1.0)
    }

    // MARK: - 窗口系数三档组合单调（线越细、漂越小，窗口越清晰）

    func testWindowScaleMonotonicAcrossCombos() {
        let newbie = GearLoadout.newbie
        let mid = GearLoadout(rod: .mid, line: .normal, bobber: .mid)
        let top = GearLoadout(rod: .top, line: .heavy, bobber: .large)

        // 手算期望：1.08×1.15=1.242；1.00×1.00=1.000；0.94×0.85=0.799
        XCTAssertEqual(newbie.windowScale, 1.08 * 1.15, accuracy: 1e-9)
        XCTAssertEqual(mid.windowScale, 1.00 * 1.00, accuracy: 1e-9)
        XCTAssertEqual(top.windowScale, 0.94 * 0.85, accuracy: 1e-9)

        XCTAssertGreaterThan(newbie.windowScale, mid.windowScale)
        XCTAssertGreaterThan(mid.windowScale, top.windowScale)
    }

    // MARK: - 价格区间与全装备总价

    func testPricesAndTotalGearCost() {
        let all = RodTier.allCases.map { $0.price }
            + LineTier.allCases.map { $0.price }
            + BobberTier.allCases.map { $0.price }

        XCTAssertEqual(all.count, 9)
        for price in all {
            XCTAssertGreaterThanOrEqual(price, 600)
            XCTAssertLessThanOrEqual(price, 4000)
        }

        // 逐件相加：600+1600+3200+600+1200+2400+700+1500+2800 = 14600
        let manualSum = all.reduce(0, +)
        XCTAssertEqual(GearMath.totalGearCost, manualSum)
        XCTAssertEqual(GearMath.totalGearCost, 14600)
    }

    // MARK: - 目录：9 条归档 id 与各档位一一对应

    func testCatalogAllItemIDs() {
        XCTAssertEqual(GearCatalog.allItemIDs.count, 9)
        let expected = Set(
            RodTier.allCases.map { $0.itemID }
            + LineTier.allCases.map { $0.itemID }
            + BobberTier.allCases.map { $0.itemID }
        )
        XCTAssertEqual(Set(GearCatalog.allItemIDs), expected)
    }

    // MARK: - replacing：已知 id 替换对应档位，未知 id 返回 nil

    func testReplacingGearByItemID() {
        let newbie = GearLoadout.newbie

        let swappedRod = newbie.replacing(itemID: "rod.top")
        XCTAssertEqual(swappedRod?.rod, .top)
        XCTAssertEqual(swappedRod?.line, .light)
        XCTAssertEqual(swappedRod?.bobber, .small)

        let swappedLine = newbie.replacing(itemID: "line.heavy")
        XCTAssertEqual(swappedLine?.line, .heavy)

        let swappedBobber = newbie.replacing(itemID: "bobber.large")
        XCTAssertEqual(swappedBobber?.bobber, .large)

        XCTAssertNil(newbie.replacing(itemID: "rod.bogus"))
        XCTAssertNil(newbie.replacing(itemID: "line.none"))
        XCTAssertNil(newbie.replacing(itemID: "bobber.ghost"))
        XCTAssertNil(newbie.replacing(itemID: ""))
    }

    // MARK: - 断线概率公式：阈值内 2%，超限线性放大，上限 0.90

    func testBreakChanceFormulaAndCap() {
        // 阈值内：无论多轻的鱼，基础风险固定 2%。
        XCTAssertEqual(GearMath.breakChance(fishWeightKg: 0.0, thresholdKg: 2.2), 0.02, accuracy: 1e-9)
        XCTAssertEqual(GearMath.breakChance(fishWeightKg: 2.2, thresholdKg: 2.2), 0.02, accuracy: 1e-9)

        // 超限一半：0.02 + (1.1/2.2)×1.5 = 0.77。
        let halfOver = GearMath.breakChance(fishWeightKg: 3.3, thresholdKg: 2.2)
        XCTAssertEqual(halfOver, 0.02 + 1.1 / 2.2 * 1.5, accuracy: 1e-9)

        // 远超阈值：概率夹到上限 0.90。
        let huge = GearMath.breakChance(fishWeightKg: 20.0, thresholdKg: 4.6)
        XCTAssertEqual(huge, 0.90, accuracy: 1e-9)
    }

    // MARK: - 攒够金币所需局数：向上取整、已达标 0、零收益保护

    func testRoundsToAfford() {
        XCTAssertEqual(GearMath.roundsToAfford(coins: 0, target: 100, coinsPerRound: 30), 4)
        XCTAssertEqual(GearMath.roundsToAfford(coins: 80, target: 100, coinsPerRound: 30), 1)
        XCTAssertEqual(GearMath.roundsToAfford(coins: 100, target: 100, coinsPerRound: 30), 0)
        XCTAssertEqual(GearMath.roundsToAfford(coins: 120, target: 100, coinsPerRound: 30), 0)
        XCTAssertEqual(GearMath.roundsToAfford(coins: 0, target: 100, coinsPerRound: 0), Int.max)
        XCTAssertEqual(GearMath.roundsToAfford(coins: 0, target: 100, coinsPerRound: -5), Int.max)
    }
}
