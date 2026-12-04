import XCTest
import Foundation
@testable import FishingGame

/// 首启「画面风格」选择页：闸门键、选择结果持久化、去门槛后 3D 始终可选。
final class StyleChoiceOnboardingTests: XCTestCase {

    private var cleanupKeys: [String] {
        [RendererMode.storageKey,
         QualityTier.storageKey,
         RenderPreference.migratedKey,
         RenderPreference.styleOnboardingKey]
    }

    override func setUp() {
        super.setUp()
        cleanupKeys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        RenderPreference.resetSessionFallback()
    }

    override func tearDown() {
        cleanupKeys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        RenderPreference.resetSessionFallback()
        super.tearDown()
    }

    func testStyleGateAbsentIsNotOnboarded() {
        XCTAssertFalse(UserDefaults.standard.bool(forKey: RenderPreference.styleOnboardingKey))
    }

    func testPersistSelectionWritesRendererAndGate() {
        let defaults = UserDefaults.standard

        // 模拟选择 2D 经典：后端落盘，闸门置位。
        defaults.set(RendererMode.spritekit.rawValue, forKey: RendererMode.storageKey)
        defaults.set(true, forKey: RenderPreference.styleOnboardingKey)
        XCTAssertEqual(RendererMode.current, .spritekit)
        XCTAssertTrue(defaults.bool(forKey: RenderPreference.styleOnboardingKey))

        // 模拟改选 3D 沉浸 + 高画质：重启读回保持。
        defaults.set(RendererMode.scene3d.rawValue, forKey: RendererMode.storageKey)
        defaults.set(QualityTier.high.rawValue, forKey: QualityTier.storageKey)
        XCTAssertEqual(RendererMode.current, .scene3d)
        XCTAssertEqual(QualityTier.current, .high)
    }

    func testScene3dAlwaysSelectableWithoutHardwareGate() {
        XCTAssertEqual(RendererMode.allCases.count, 2)
        XCTAssertTrue(RendererMode.allCases.contains(.scene3d))
        // 固定默认即 3D + 中画质，不存在按机型串返回 2D 的分支。
        XCTAssertEqual(RenderPreference.defaultRenderer, .scene3d)
        XCTAssertEqual(RenderPreference.defaultQuality, .medium)
    }
}
