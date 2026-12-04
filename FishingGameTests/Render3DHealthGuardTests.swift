import XCTest
import Foundation
@testable import FishingGame

/// 3D 健康守卫：初始无回落；持久选择 2D 时不探测、不回落；首帧令牌可撤销。
final class Render3DHealthGuardTests: XCTestCase {

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: RendererMode.storageKey)
        RenderPreference.resetSessionFallback()
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: RendererMode.storageKey)
        RenderPreference.resetSessionFallback()
        super.tearDown()
    }

    func testGuardStartsWithoutFallback() {
        let sut = Render3DHealthGuard()
        XCTAssertFalse(sut.fallbackThisSession)
    }

    func testEvaluateSkipsWhenPersistedSpriteKit() {
        UserDefaults.standard.set(RendererMode.spritekit.rawValue, forKey: RendererMode.storageKey)
        let sut = Render3DHealthGuard()
        sut.evaluate()
        // 2D 路径不探测 Metal、不产生会话回落。
        XCTAssertFalse(sut.fallbackThisSession)
        sut.markAlive()
    }

    func testMarkAliveIsSafeToCall() {
        let sut = Render3DHealthGuard()
        sut.markAlive()
        XCTAssertFalse(sut.fallbackThisSession)
    }
}
