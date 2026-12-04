import XCTest
@testable import FishingGame

/// R5-A 回归用例：三档水域权重与选种边界、水文夹紧口径、咬口引擎倍率增量。
///
/// 全部断言不依赖随机数：引擎侧用固定单值区间参数把随机取样压成确定值，
/// 再通过可观测的进窝时刻 / 真口窗口耗尽时刻做时长断言。
final class WaterZoneTests: XCTestCase {

    private let dt = 1.0 / 120.0

    // MARK: - 权重归一

    func testSpeciesWeightsSumToOne() {
        for zone in WaterZone.allCases {
            let sum = zone.speciesWeights.reduce(0.0) { $0 + $1.weight }
            XCTAssertEqual(sum, 1.0, accuracy: 1e-9, "\(zone.rawValue) 权重和必须为 1")
        }
    }

    // MARK: - 选种边界（前缀累计，确定性）

    func testPondSpeciesBoundary() {
        let zone = WaterZone.pond
        XCTAssertEqual(zone.species(forUnit: 0.0),   .crucian)
        XCTAssertEqual(zone.species(forUnit: 0.69), .crucian)
        XCTAssertEqual(zone.species(forUnit: 0.70), .carp)
        XCTAssertEqual(zone.species(forUnit: 0.94), .carp)
        XCTAssertEqual(zone.species(forUnit: 0.95), .grass)
        XCTAssertEqual(zone.species(forUnit: 0.999), .grass)
    }

    func testReservoirSpeciesBoundary() {
        let zone = WaterZone.reservoir
        XCTAssertEqual(zone.species(forUnit: 0.0),   .crucian)
        XCTAssertEqual(zone.species(forUnit: 0.19), .crucian)
        XCTAssertEqual(zone.species(forUnit: 0.20), .carp)
        XCTAssertEqual(zone.species(forUnit: 0.64), .carp)
        XCTAssertEqual(zone.species(forUnit: 0.65), .grass)
        XCTAssertEqual(zone.species(forUnit: 0.94), .grass)
        XCTAssertEqual(zone.species(forUnit: 0.95), .black)
        XCTAssertEqual(zone.species(forUnit: 0.999), .black)
    }

    func testGiantSpeciesBoundary() {
        let zone = WaterZone.giant
        XCTAssertEqual(zone.species(forUnit: 0.0),   .carp)
        XCTAssertEqual(zone.species(forUnit: 0.19), .carp)
        XCTAssertEqual(zone.species(forUnit: 0.20), .grass)
        XCTAssertEqual(zone.species(forUnit: 0.49), .grass)
        XCTAssertEqual(zone.species(forUnit: 0.50), .black)
        XCTAssertEqual(zone.species(forUnit: 0.999), .black)
    }

    // MARK: - 水文夹紧与单调性

    func testFogAndLatencyWithinCaps() {
        for zone in WaterZone.allCases {
            XCTAssertLessThanOrEqual(zone.underwaterFogDensity, 0.25 + 1e-9)
            XCTAssertLessThanOrEqual(zone.floatLatencyMs, 80.0 + 1e-9)
            XCTAssertGreaterThanOrEqual(zone.floatLatencySec, 0)
        }
        let fogs = WaterZone.allCases.map { $0.underwaterFogDensity }
        let latencies = WaterZone.allCases.map { $0.floatLatencyMs }
        // 水越深，雾量与漂相延迟单调不减。
        XCTAssertLessThanOrEqual(fogs[0], fogs[1])
        XCTAssertLessThanOrEqual(fogs[1], fogs[2])
        XCTAssertLessThanOrEqual(latencies[0], latencies[1])
        XCTAssertLessThanOrEqual(latencies[1], latencies[2])
    }

    func testZoneProfileMatchesContract() {
        XCTAssertEqual(WaterZone.pond.depthM, 1.2, accuracy: 1e-9)
        XCTAssertEqual(WaterZone.reservoir.depthM, 3.0, accuracy: 1e-9)
        XCTAssertEqual(WaterZone.giant.depthM, 4.0, accuracy: 1e-9)

        XCTAssertEqual(WaterZone.pond.windowScale, 1.15, accuracy: 1e-9)
        XCTAssertEqual(WaterZone.reservoir.windowScale, 1.00, accuracy: 1e-9)
        XCTAssertEqual(WaterZone.giant.windowScale, 0.85, accuracy: 1e-9)

        XCTAssertEqual(WaterZone.pond.biteRateScale, 1.20, accuracy: 1e-9)
        XCTAssertEqual(WaterZone.reservoir.biteRateScale, 1.00, accuracy: 1e-9)
        XCTAssertEqual(WaterZone.giant.biteRateScale, 0.80, accuracy: 1e-9)

        XCTAssertFalse(WaterZone.pond.requiresChum)
        XCTAssertTrue(WaterZone.reservoir.requiresChum)
        XCTAssertFalse(WaterZone.giant.requiresChum)
        XCTAssertEqual(WaterZone.reservoir.chumIdleScale, 0.70, accuracy: 1e-9)

        XCTAssertEqual(WaterZone.pond.vegetationDensity, 1.0, accuracy: 1e-9)
        XCTAssertEqual(WaterZone.reservoir.vegetationDensity, 0.8, accuracy: 1e-9)
        XCTAssertEqual(WaterZone.giant.vegetationDensity, 0.55, accuracy: 1e-9)

        XCTAssertEqual(WaterZone.pond.difficulty, .casual)
        XCTAssertEqual(WaterZone.reservoir.difficulty, .standard)
        XCTAssertEqual(WaterZone.giant.difficulty, .master)
    }

    func testEnvironmentMirrorsZone() {
        for zone in WaterZone.allCases {
            let env = zone.environment
            XCTAssertEqual(env.depthM, zone.depthM, accuracy: 1e-9)
            XCTAssertEqual(env.fogAlpha, zone.underwaterFogDensity, accuracy: 1e-9)
            XCTAssertEqual(env.latencySec, zone.floatLatencySec, accuracy: 1e-9)
            XCTAssertEqual(env.vegetationDensity, zone.vegetationDensity, accuracy: 1e-9)
        }
    }

    // MARK: - 咬口引擎倍率增量

    /// 固定单值区间参数：随机取样被压成常数，窗口 / 等待时长可被确定性断言。
    private func fixedParameters(idle: Double, window: Double) -> BiteParameters {
        BiteParameters(
            idleSeconds: idle...idle,
            approachSeconds: 0.1...0.1,
            directBiteChance: 1.0,
            fakeCount: 0...0,
            fakeActionDuration: 0.1...0.1,
            fakeGapDuration: 0.1...0.1,
            smallWindow: window...window,
            bigWindow: window...window,
            bigFishChance: 0.0,
            scareCooldown: 1.0...1.0,
            afterCatchIdle: idle...idle
        )
    }

    /// 推进到真口，再计到窗口耗尽，返回真口窗口实际持续秒数。
    private func observedWindow(parameters: BiteParameters,
                                windowMultiplier: Double,
                                idleScale: Double) -> Double {
        let engine = BiteEngine(parameters: parameters,
                                windowMultiplier: windowMultiplier,
                                idleScale: idleScale)
        var elapsed = 0.0
        while !engine.phase.isTrueBite {
            _ = engine.update(dt: dt)
            elapsed += dt
            XCTAssertLessThan(elapsed, 30, "应在 30s 内进入真口")
        }
        var windowElapsed = 0.0
        var missed = false
        while !missed {
            let events = engine.update(dt: dt)
            windowElapsed += dt
            for event in events {
                if case .missedWindow = event { missed = true }
            }
        }
        return windowElapsed
    }

    func testWindowMultiplierScalesTrueWindow() {
        let params = fixedParameters(idle: 1.0, window: 0.5)
        // 默认调钓 windowScale = 1.0，基准窗口 0.5s；×1.15 后应为 0.575s。
        let observed = observedWindow(parameters: params,
                                      windowMultiplier: 1.15,
                                      idleScale: 1.0)
        let expected = 0.5 * TuningSetup.default.windowScale * 1.15
        XCTAssertGreaterThanOrEqual(observed, expected - 1e-4)
        XCTAssertLessThanOrEqual(observed, expected + dt + 1e-4)

        let baseline = observedWindow(parameters: params,
                                      windowMultiplier: 1.0,
                                      idleScale: 1.0)
        XCTAssertGreaterThan(observed, baseline, "倍率 1.15 的窗口必须长于基线窗口")
    }

    func testIdleScaleCompressesFirstWait() {
        let params = fixedParameters(idle: 10.0, window: 0.5)

        // idleScale = 2.0：首口等待 = 10 / 2 = 5s（含一帧 dt 的取整误差）。
        let scaledEngine = BiteEngine(parameters: params, idleScale: 2.0)
        var scaledElapsed = 0.0
        while !scaledEngine.fishVisible {
            _ = scaledEngine.update(dt: dt)
            scaledElapsed += dt
            XCTAssertLessThan(scaledElapsed, 12, "应在 12s 内进窝")
        }
        XCTAssertLessThanOrEqual(scaledElapsed, 5.0 + dt + 1e-4)
        XCTAssertGreaterThanOrEqual(scaledElapsed, 5.0 - 1e-4)

        // 基线 1.0：首口等待仍为 10s，证明默认路径未被改动。
        let baselineEngine = BiteEngine(parameters: params)
        var baselineElapsed = 0.0
        while !baselineEngine.fishVisible {
            _ = baselineEngine.update(dt: dt)
            baselineElapsed += dt
            XCTAssertLessThan(baselineElapsed, 14, "应在 14s 内进窝")
        }
        XCTAssertEqual(baselineElapsed, 10.0, accuracy: dt + 1e-4)
    }

    func testNonPositiveIdleScaleTreatedAsOne() {
        let params = fixedParameters(idle: 10.0, window: 0.5)
        for badScale in [0.0, -1.0, -3.0] {
            let engine = BiteEngine(parameters: params, idleScale: badScale)
            var elapsed = 0.0
            while !engine.fishVisible {
                _ = engine.update(dt: dt)
                elapsed += dt
                XCTAssertLessThan(elapsed, 14)
            }
            // 非正系数视作 1.0：等待仍为 10s，不得出现除零或负时长。
            XCTAssertEqual(elapsed, 10.0, accuracy: dt + 1e-4)
        }
    }

    func testApplyModifiersTakesEffectNextBite() {
        let params = fixedParameters(idle: 1.0, window: 0.5)
        let engine = BiteEngine(parameters: params)
        engine.applyModifiers(windowMultiplier: 1.15, idleScale: 2.0)

        var elapsed = 0.0
        while !engine.phase.isTrueBite {
            _ = engine.update(dt: dt)
            elapsed += dt
            XCTAssertLessThan(elapsed, 30)
        }
        var windowElapsed = 0.0
        var missed = false
        while !missed {
            let events = engine.update(dt: dt)
            windowElapsed += dt
            for event in events {
                if case .missedWindow = event { missed = true }
            }
        }
        let expected = 0.5 * TuningSetup.default.windowScale * 1.15
        XCTAssertEqual(windowElapsed, expected, accuracy: dt + 1e-4)
    }

    func testDefaultModifiersKeepOriginalWindowBehavior() {
        let params = fixedParameters(idle: 1.0, window: 0.5)
        let observed = observedWindow(parameters: params,
                                      windowMultiplier: 1.0,
                                      idleScale: 1.0)
        let expected = 0.5 * TuningSetup.default.windowScale
        XCTAssertEqual(observed, expected, accuracy: dt + 1e-4)
    }
}
