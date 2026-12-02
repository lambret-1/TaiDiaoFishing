import XCTest
import SpriteKit
@testable import FishingGame

/// 议题二回归用例（V-01 米制比例 / V-03 写实贴图 / V-06 调钓目）。
final class ProportionAndTuningTests: XCTestCase {

    // MARK: - V-01 米制基准

    func testProportionTableLoadsFromBundle() {
        let table = ProportionTable.load()
        XCTAssertEqual(table.float.lengthM, 0.35, accuracy: 0.001, "浮漂全长必须来自配置表")
        XCTAssertEqual(table.ppu.base, 600, accuracy: 0.001)
        XCTAssertEqual(table.float.eyeSegments, 7)
        XCTAssertEqual(table.fish.count, 4, "鲫/鲤/草/青四种鱼必须都在表里")
    }

    func testScaleModelConvertsMetersToPoints() {
        let scale = ScaleModel(size: CGSize(width: 390, height: 844))
        XCTAssertEqual(scale.ppu, 600, accuracy: 0.5)
        // 0.35m 浮漂 → 210pt
        XCTAssertEqual(scale.floatLengthPt, 210, accuracy: 1)
        // 12mm 漂身直径 → 7.2pt
        XCTAssertEqual(scale.floatBodyDiameterPt, 7.2, accuracy: 0.2)
    }

    func testScaleModelClampsOnSmallScreens() {
        let small = ScaleModel(size: CGSize(width: 320, height: 568))
        XCTAssertGreaterThanOrEqual(small.ppu, CGFloat(small.table.ppu.min))
        let huge = ScaleModel(size: CGSize(width: 1024, height: 1366))
        XCTAssertLessThanOrEqual(huge.ppu, CGFloat(huge.table.ppu.max))
    }

    func testEyeUnitStaysReadable() {
        for width in [320.0, 375.0, 390.0, 430.0] {
            let scale = ScaleModel(size: CGSize(width: width, height: 844))
            XCTAssertGreaterThanOrEqual(scale.floatEyeUnit, VisualSpec.Readability.minEyeUnit)
            XCTAssertLessThanOrEqual(scale.floatEyeUnit, VisualSpec.Readability.maxEyeUnit)
        }
    }

    func testFishLengthMeetsOnScreenMinimum() {
        let scale = ScaleModel(size: CGSize(width: 390, height: 844))
        for species in VisualSpec.FishSpecies.allCases {
            let adult = scale.fishLength(species: species, adult: true, random: false)
            XCTAssertGreaterThanOrEqual(scale.fishLengthPt(meters: adult),
                                        CGFloat(scale.table.scene.minFishOnScreenPt))
        }
    }

    func testWaterOccupiesDesignedShare() {
        let scale = ScaleModel(size: CGSize(width: 390, height: 844))
        let waterY = scale.waterHeight(in: 844)
        let share = waterY / 844
        XCTAssertGreaterThanOrEqual(Double(share), 0.55)
        XCTAssertLessThanOrEqual(Double(share), 0.65)
    }

    // MARK: - V-03 写实贴图资产齐备

    func testRealisticFishTexturesExist() {
        for species in VisualSpec.FishSpecies.allCases {
            for stage in ["adult", "juvenile", "breach"] {
                let name = "fish_\(species.assetKey)_\(stage)"
                XCTAssertNotNil(SKTexture(imageNamed: name).size().width > 0 ? name : nil,
                                "缺少写实贴图资源 \(name)")
            }
        }
    }

    // MARK: - V-06 调目 / 钓目

    func testDefaultTuningIsNeutral() {
        let tuning = TuningSetup.default
        XCTAssertEqual(tuning.floatEyes, 4)
        XCTAssertEqual(tuning.fishEyes, 2)
        XCTAssertEqual(tuning.restEyes, 2)
        XCTAssertEqual(tuning.amplitudeScale, 1.0, accuracy: 0.0001)
        XCTAssertEqual(tuning.windowScale, 1.0, accuracy: 0.0001)
        XCTAssertEqual(tuning.blackSlipScale, 1.0, accuracy: 0.0001)
    }

    func testHigherFloatEyesShortensWindow() {
        let blunt = TuningSetup(floatEyes: 8, fishEyes: 2)
        let sensitive = TuningSetup(floatEyes: 1, fishEyes: 2)
        XCTAssertLessThan(blunt.windowScale, 1.0)
        XCTAssertGreaterThan(sensitive.windowScale, 1.0)
        XCTAssertLessThanOrEqual(blunt.windowScale, 0.80 + 0.0001)
    }

    func testHigherFishEyesReducesAmplitude() {
        let dull = TuningSetup(floatEyes: 4, fishEyes: 8)
        XCTAssertLessThan(dull.amplitudeScale, 1.0)
        XCTAssertGreaterThanOrEqual(dull.amplitudeScale, 0.65 - 0.0001)
    }

    func testTuningClampsInputRange() {
        let outOfRange = TuningSetup(floatEyes: 99, fishEyes: -5)
        XCTAssertEqual(outOfRange.floatEyes, 8)
        XCTAssertEqual(outOfRange.fishEyes, 0)
    }

    func testEngineRespectsTuningWindow() {
        let engine = BiteEngine(parameters: Difficulty.standard.parameters,
                                tuning: TuningSetup(floatEyes: 8, fishEyes: 2))
        XCTAssertEqual(engine.eyeCount, 2)
        XCTAssertEqual(engine.tuning.floatEyes, 8)
    }

    // MARK: - S-01 连续露目

    func testVisibleEyesIsContinuous() {
        let filter = MotionFilter()
        var sawFractional = false
        for _ in 0..<60 {
            filter.step(dt: 1.0 / 60.0, targetOffset: -3.0, targetDrift: 0, slopeCapEyes: 12)
            let eyes = 2 + filter.offset
            if abs(eyes - eyes.rounded()) > 0.05 { sawFractional = true }
        }
        XCTAssertTrue(sawFractional, "黑漂过程露目必须是连续量，不能恒为整数")
    }
}
