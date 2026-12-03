import XCTest
@testable import FishingGame

/// R3 出场规则纯逻辑校验：不依赖真机 / SCNView，固定 dt 序列逐帧核对阶段机与出场闸门。
final class FishPresenceTests: XCTestCase {

    // MARK: - 出场闸门

    /// 未中鱼：任意距命中秒数（含 0 / 0.2 / 5 / 99）可见鱼节点数恒为 0。
    func testNotHookedFishNodeCountAlwaysZero() {
        for seconds in [0.0, 0.2, 5.0, 99.0] {
            XCTAssertEqual(
                FishPresenceGate.visibleFishNodeCount(isHooked: false, secondsSinceHook: seconds),
                0,
                "未中鱼 seconds=\(seconds) 不允许出现鱼体节点"
            )
        }
    }

    /// 中鱼 0.3s 可见时限内：0.0 / 0.1 / 0.29s 都必须 ≥1 个可见节点。
    func testHookedVisibleWithinRevealWindow() {
        for seconds in [0.0, 0.1, 0.29] {
            XCTAssertGreaterThanOrEqual(
                FishPresenceGate.visibleFishNodeCount(isHooked: true, secondsSinceHook: seconds),
                1,
                "中鱼 seconds=\(seconds) 必须在 0.3s 可见时限内出场"
            )
        }
    }

    // MARK: - 演出时间轴

    /// isShowingCatchFish=true：按 breach → underwater → showcase → finished 依次推进，
    /// breach 总时长 ≈ 三段相加（±0.05s），showcase 时长 ≈ showcaseSeconds（±0.05s）。
    func testDirectorTimelineBreachUnderwaterShowcaseFinished() {
        var director = FishAppearanceDirector()
        let dt = 1.0 / 60.0

        var breachFrames = 0
        var showcaseFrames = 0
        var firstBreach: Int?
        var firstUnderwater: Int?
        var firstShowcase: Int?
        var firstFinished: Int?

        // 推进到整场演出结束之后，留足收尾帧。
        let totalFrames = Int(ceil(3.0 / dt)) + 5
        for frame in 0..<totalFrames {
            director.update(dt: dt, isShowingCatchFish: true)
            switch director.phase {
            case .breach:
                breachFrames += 1
                if firstBreach == nil { firstBreach = frame }
            case .underwater:
                if firstUnderwater == nil { firstUnderwater = frame }
            case .showcase:
                showcaseFrames += 1
                if firstShowcase == nil { firstShowcase = frame }
            case .finished:
                if firstFinished == nil { firstFinished = frame }
            case .hidden:
                break
            }
        }

        XCTAssertNotNil(firstBreach, "必须进入 breach 跃水段")
        XCTAssertNotNil(firstUnderwater, "必须进入 underwater 鱼影段")
        XCTAssertNotNil(firstShowcase, "必须进入 showcase 展示段")
        XCTAssertNotNil(firstFinished, "必须进入 finished 结束态")

        // 阶段顺序：breach → underwater → showcase → finished，不得回退或跳段。
        XCTAssertLessThan(firstBreach ?? 0, firstUnderwater ?? Int.max)
        XCTAssertLessThan(firstUnderwater ?? 0, firstShowcase ?? Int.max)
        XCTAssertLessThan(firstShowcase ?? 0, firstFinished ?? Int.max)

        let breachExpected = VisualSpec.Fish3D.breachRiseSec
            + VisualSpec.Fish3D.breachHangSec
            + VisualSpec.Fish3D.breachFallSec
        let breachDuration = Double(breachFrames) * dt
        XCTAssertEqual(breachDuration, breachExpected, accuracy: 0.05,
                       "breach 总时长应等于上升+滞空+落水")

        let showcaseDuration = Double(showcaseFrames) * dt
        XCTAssertEqual(showcaseDuration, VisualSpec.Fish3D.showcaseSeconds, accuracy: 0.05,
                       "showcase 展示段时长应取 showcaseSeconds")
    }

    /// isShowingCatchFish=false：全程 hidden，雾混色与剪影 alpha 均为 0。
    func testDirectorStaysHiddenWhenNotShowing() {
        var director = FishAppearanceDirector()
        let dt = 1.0 / 60.0
        let totalFrames = Int(ceil(3.0 / dt))
        for _ in 0..<totalFrames {
            director.update(dt: dt, isShowingCatchFish: false)
            XCTAssertEqual(director.phase, .hidden)
        }
        XCTAssertEqual(director.fogBlend, 0, accuracy: 1e-6)
        XCTAssertEqual(director.shadowAlpha, 0, accuracy: 1e-6)
    }

    /// 窗口中途关闭：导演回到 hidden，渲染层据此 reset rig。
    func testDirectorResetAfterWindowCloses() {
        var director = FishAppearanceDirector()
        let dt = 1.0 / 60.0
        for _ in 0..<Int(ceil(1.0 / dt)) {
            director.update(dt: dt, isShowingCatchFish: true)
        }
        XCTAssertNotEqual(director.phase, .hidden)
        director.update(dt: dt, isShowingCatchFish: false)
        XCTAssertEqual(director.phase, .hidden)
        XCTAssertEqual(director.fogBlend, 0, accuracy: 1e-6)
        XCTAssertEqual(director.shadowAlpha, 0, accuracy: 1e-6)
    }
}
