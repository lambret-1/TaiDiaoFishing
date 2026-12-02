import XCTest
@testable import FishingGame

/// 核心判定与手感回归用例（M-09）。
/// 覆盖：状态机主流程、提竿判定分支、窗口超时、复位、参数区间、
/// 滤镜峰值可达性（S-01）与回弹过冲规格（S-04）、弹簧安定时间。
final class BiteEngineTests: XCTestCase {

    // MARK: - 工具

    private func makeEngine(_ difficulty: Difficulty = .standard) -> BiteEngine {
        BiteEngine(parameters: difficulty.parameters)
    }

    @discardableResult
    private func advance(
        _ engine: BiteEngine,
        until condition: () -> Bool,
        maxSeconds: Double = 60,
        dt: Double = 1.0 / 60.0
    ) -> Bool {
        var elapsed = 0.0
        while elapsed < maxSeconds {
            _ = engine.update(dt: dt)
            elapsed += dt
            if condition() { return true }
        }
        return false
    }

    // MARK: - 初始态

    func testInitialStateIsStill() {
        let engine = makeEngine()
        XCTAssertEqual(engine.phase, .still)
        XCTAssertEqual(engine.offsetEyes, 0, accuracy: 0.0001)
        XCTAssertFalse(engine.fishVisible)
        XCTAssertFalse(engine.currentFishIsBig)
        XCTAssertEqual(engine.eyeCount, 2)
    }

    // MARK: - 进窝与真口

    func testFishEntersAfterIdle() {
        let engine = makeEngine(.casual)
        XCTAssertTrue(advance(engine, until: { engine.fishVisible }, maxSeconds: 40), "休闲池应在 40s 内进窝")
    }

    func testTrueWindowLiftHooks() {
        let engine = makeEngine(.casual)
        XCTAssertTrue(advance(engine, until: { engine.phase.isTrueBite }, maxSeconds: 60))
        let wasBig = engine.currentFishIsBig
        XCTAssertEqual(engine.lift(), .hooked(bigFish: wasBig))
    }

    func testWindowTimeoutEmitsMissedWindowAndFishLeaves() {
        let engine = makeEngine(.casual)
        XCTAssertTrue(advance(engine, until: { engine.phase.isTrueBite }, maxSeconds: 60))

        var sawMissed = false
        var elapsed = 0.0
        while elapsed < 3.0 {
            let events = engine.update(dt: 1.0 / 60.0)
            elapsed += 1.0 / 60.0
            for event in events {
                if case .missedWindow = event { sawMissed = true }
            }
            if sawMissed { break }
        }
        XCTAssertTrue(sawMissed, "真口窗口耗尽必须给出 missedWindow")
        XCTAssertFalse(engine.fishVisible)
    }

    func testLiftOnFakeScaresFish() {
        let engine = makeEngine(.standard)
        var sawFake = false
        var elapsed = 0.0
        while elapsed < 120 && !sawFake {
            _ = engine.update(dt: 1.0 / 60.0)
            elapsed += 1.0 / 60.0
            switch engine.phase {
            case .lightTouch, .nod, .panic: sawFake = true
            case .still, .dip, .rise, .drift, .blackSlip: break
            }
        }
        XCTAssertTrue(sawFake, "标准池应在若干次进窝内出现假口试探")
        XCTAssertEqual(engine.lift(), .scaredFish)
        XCTAssertFalse(engine.fishVisible)
    }

    func testLiftWhenIdleIsEmptyHook() {
        let engine = makeEngine()
        XCTAssertEqual(engine.lift(), .emptyHook)
    }

    func testScareCooldownReturnsToIdle() {
        let engine = makeEngine(.casual)
        XCTAssertTrue(advance(engine, until: { engine.fishVisible }, maxSeconds: 40))
        _ = engine.lift()
        var elapsed = 0.0
        while elapsed < 3.8 {
            _ = engine.update(dt: 1.0 / 60.0)
            elapsed += 1.0 / 60.0
        }
        XCTAssertEqual(engine.phase, .still)
        XCTAssertFalse(engine.fishVisible)
    }

    // MARK: - 复位（S-01 附带修正）

    func testResetClearsBigFishFlag() {
        let engine = makeEngine(.master)
        XCTAssertTrue(advance(engine, until: { engine.currentFishIsBig }, maxSeconds: 200), "大师池应出现大鱼")
        engine.reset()
        XCTAssertFalse(engine.currentFishIsBig, "复位后不得残留上一口的体格真值")
        XCTAssertEqual(engine.phase, .still)
        XCTAssertEqual(engine.offsetEyes, 0, accuracy: 0.0001)
    }

    // MARK: - 参数与漂相幅度

    func testDifficultyParametersAreSane() {
        for difficulty in Difficulty.allCases {
            let p = difficulty.parameters
            XCTAssertLessThanOrEqual(p.smallWindow.lowerBound, p.smallWindow.upperBound)
            XCTAssertLessThanOrEqual(p.bigWindow.lowerBound, p.bigWindow.upperBound)
            XCTAssertGreaterThanOrEqual(p.smallWindow.lowerBound, 0.15)
            XCTAssertLessThanOrEqual(p.bigWindow.upperBound, 1.0)
            XCTAssertGreaterThanOrEqual(p.fakeCount.lowerBound, 0)
            XCTAssertLessThanOrEqual(p.fakeCount.upperBound, 6)
            XCTAssertGreaterThan(p.directBiteChance, 0)
            XCTAssertLessThan(p.directBiteChance, 1)
        }
    }

    func testOffsetStaysWithinDesignedRange() {
        let engine = makeEngine(.standard)
        var minOffset = 0.0
        var maxOffset = 0.0
        var elapsed = 0.0
        while elapsed < 60 {
            _ = engine.update(dt: 1.0 / 60.0)
            elapsed += 1.0 / 60.0
            minOffset = min(minOffset, engine.offsetEyes)
            maxOffset = max(maxOffset, engine.offsetEyes)
        }
        XCTAssertGreaterThanOrEqual(minOffset, -3.0)
        XCTAssertLessThanOrEqual(maxOffset, 1.8)
        XCTAssertLessThan(minOffset, -0.5, "60s 内至少出现一次可见的下沉漂相")
    }

    // MARK: - 表示层滤镜（S-01 / S-04）

    func testFilterReachesBlackSlipPeak() {
        let filter = MotionFilter()
        var minValue = 0.0
        for _ in 0..<180 {
            filter.step(dt: 1.0 / 60.0, targetOffset: -3.0, targetDrift: 0, slopeCapEyes: 10)
            minValue = min(minValue, filter.offset)
        }
        XCTAssertLessThan(minValue, -2.9, "黑漂必须能看到接近 -3.0 目的下沉（原实现被裁到 -0.45）")
        XCTAssertGreaterThanOrEqual(minValue, -3.0 - 0.165, "越过目标的量不得超过 0.15 目 ±10%")
    }

    func testFilterReturnOvershootWithinSpec() {
        let filter = MotionFilter()
        for _ in 0..<120 {
            filter.step(dt: 1.0 / 60.0, targetOffset: -1.25, targetDrift: 0, slopeCapEyes: 8)
        }
        var maxValue = -10.0
        for _ in 0..<120 {
            filter.step(dt: 1.0 / 60.0, targetOffset: 0, targetDrift: 0, slopeCapEyes: nil)
            maxValue = max(maxValue, filter.offset)
        }
        XCTAssertLessThanOrEqual(maxValue, 0.165 + 0.0001, "回弹过冲须 ≤0.15 目 ±10%")
    }

    func testFilterResetClearsState() {
        let filter = MotionFilter()
        for _ in 0..<60 {
            filter.step(dt: 1.0 / 60.0, targetOffset: -3.0, targetDrift: 40, slopeCapEyes: 10)
        }
        filter.reset()
        XCTAssertEqual(filter.offset, 0, accuracy: 0.0001)
        XCTAssertEqual(filter.drift, 0, accuracy: 0.0001)
        XCTAssertEqual(filter.tilt, 0, accuracy: 0.0001)
    }

    // MARK: - 弹簧（S-04）

    func testSpringSettlesWithinSpec() {
        var spring = SpringSolver()
        var elapsed = 0.0
        while elapsed < 0.22 {
            spring.step(1.0 / 120.0, target: 1.0)
            elapsed += 1.0 / 120.0
        }
        XCTAssertEqual(spring.value, 1.0, accuracy: 0.05, "安定时间须 ≤220ms")
    }

    func testSpringHandlesInvalidDelta() {
        var spring = SpringSolver()
        spring.step(0, target: 1.0)
        spring.step(.nan, target: 1.0)
        spring.step(-1, target: 1.0)
        XCTAssertEqual(spring.value, 0, accuracy: 0.0001)
    }
}
