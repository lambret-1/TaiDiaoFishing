import XCTest
import Foundation
@testable import FishingGame

/// 去设备化后的偏好层：固定默认值、首次启动幂等迁移、旧水面档位映射、
/// 3D 会话回落 2D（持久偏好不被改写）、画质档持久化往返。
/// 用例前后清理相关键，避免污染标准 UserDefaults。
final class RenderPreferenceTests: XCTestCase {

    private var cleanupKeys: [String] {
        [RendererMode.storageKey,
         QualityTier.storageKey,
         RenderPreference.migratedKey,
         RenderPreference.fallbackReasonKey,
         RenderPreference.styleOnboardingKey,
         "taidiao.waterQuality"]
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

    // MARK: - 固定默认值（无机型参数）

    func testDefaultIsFixedScene3dAndMedium() {
        XCTAssertEqual(RenderPreference.defaultRenderer, .scene3d)
        XCTAssertEqual(RenderPreference.defaultQuality, .medium)
    }

    // MARK: - 持久化与迁移幂等

    func testMigrationWritesDefaultsAndIsIdempotent() {
        RenderPreference.migrateIfNeeded()

        XCTAssertEqual(RendererMode.current, .scene3d)
        XCTAssertEqual(QualityTier.current, .medium)
        XCTAssertTrue(UserDefaults.standard.bool(forKey: RenderPreference.migratedKey))

        // 二次调用：已落盘的值不被覆盖，迁移标记保持。
        let renderer = UserDefaults.standard.string(forKey: RendererMode.storageKey)
        let quality = UserDefaults.standard.string(forKey: QualityTier.storageKey)
        RenderPreference.migrateIfNeeded()
        XCTAssertEqual(UserDefaults.standard.string(forKey: RendererMode.storageKey), renderer)
        XCTAssertEqual(UserDefaults.standard.string(forKey: QualityTier.storageKey), quality)
    }

    func testExplicitRendererChoiceSurvivesMigration() {
        // 显式 2D + 高画质：迁移后原样保留。
        UserDefaults.standard.set(RendererMode.spritekit.rawValue, forKey: RendererMode.storageKey)
        UserDefaults.standard.set(QualityTier.high.rawValue, forKey: QualityTier.storageKey)
        RenderPreference.migrateIfNeeded()
        XCTAssertEqual(RendererMode.current, .spritekit)
        XCTAssertEqual(QualityTier.current, .high)

        // 显式 3D + 低画质：同样保留，不被固定默认冲刷。
        UserDefaults.standard.removeObject(forKey: RendererMode.storageKey)
        UserDefaults.standard.removeObject(forKey: QualityTier.storageKey)
        UserDefaults.standard.removeObject(forKey: RenderPreference.migratedKey)
        UserDefaults.standard.set(RendererMode.scene3d.rawValue, forKey: RendererMode.storageKey)
        UserDefaults.standard.set(QualityTier.low.rawValue, forKey: QualityTier.storageKey)
        RenderPreference.migrateIfNeeded()
        XCTAssertEqual(RendererMode.current, .scene3d)
        XCTAssertEqual(QualityTier.current, .low)
    }

    // MARK: - 旧水面档位映射

    func testLegacyBasicMapsToLow() {
        UserDefaults.standard.set(RendererMode.scene3d.rawValue, forKey: RendererMode.storageKey)
        UserDefaults.standard.set("basic", forKey: "taidiao.waterQuality")
        RenderPreference.migrateIfNeeded()
        XCTAssertEqual(QualityTier.current, .low)
    }

    func testLegacyStandardMapsToMedium() {
        UserDefaults.standard.set(RendererMode.scene3d.rawValue, forKey: RendererMode.storageKey)
        UserDefaults.standard.set("standard", forKey: "taidiao.waterQuality")
        RenderPreference.migrateIfNeeded()
        XCTAssertEqual(QualityTier.current, .medium)
    }

    func testLegacyAutoMapsToMedium() {
        // 去设备化后 auto 不再按机型分档，迁移期固定取中画质。
        UserDefaults.standard.set(RendererMode.scene3d.rawValue, forKey: RendererMode.storageKey)
        UserDefaults.standard.set("auto", forKey: "taidiao.waterQuality")
        RenderPreference.migrateIfNeeded()
        XCTAssertEqual(QualityTier.current, .medium)
    }

    func testMigrationDoesNotTouchStyleGate() {
        RenderPreference.migrateIfNeeded()
        XCTAssertFalse(UserDefaults.standard.bool(forKey: RenderPreference.styleOnboardingKey))
    }

    // MARK: - 画质档枚举与持久化往返

    func testQualityTierCasesAndDisplayName() {
        XCTAssertEqual(QualityTier.allCases.count, 3)
        XCTAssertEqual(QualityTier.low.displayName, "低")
        XCTAssertEqual(QualityTier.medium.displayName, "中")
        XCTAssertEqual(QualityTier.high.displayName, "高")
    }

    func testQualityTierPersistsRoundTrip() {
        UserDefaults.standard.set(QualityTier.low.rawValue, forKey: QualityTier.storageKey)
        XCTAssertEqual(QualityTier.current, .low)

        UserDefaults.standard.set(QualityTier.high.rawValue, forKey: QualityTier.storageKey)
        XCTAssertEqual(QualityTier.current, .high)

        // 非法字符串回落 medium。
        UserDefaults.standard.set("not-a-tier", forKey: QualityTier.storageKey)
        XCTAssertEqual(QualityTier.current, .medium)
    }

    // MARK: - 3D 会话回落：不改写持久偏好

    func testFallbackRecordsReasonWithoutRewritingPersistedPreference() {
        // 用户持久选择 3D。
        UserDefaults.standard.set(RendererMode.scene3d.rawValue, forKey: RendererMode.storageKey)

        RenderPreference.recordSessionFallback(reason: "first-frame-timeout")

        // 会话内以 2D 装配，但持久 rendererKey 仍是 3D，不被回落改写。
        XCTAssertTrue(RenderPreference.sessionPrefersSpriteKit)
        XCTAssertEqual(RendererMode.current, .scene3d)
        XCTAssertEqual(UserDefaults.standard.string(forKey: RendererMode.storageKey),
                       RendererMode.scene3d.rawValue)
        XCTAssertTrue(RenderPreference.hasFallenBack)

        guard let firstReason = UserDefaults.standard.string(forKey: RenderPreference.fallbackReasonKey),
              !firstReason.isEmpty else {
            XCTFail("回落原因必须非空")
            return
        }

        // 重复回落：持久偏好保持 3D，原因保留首条，不被第二次调用覆盖。
        RenderPreference.recordSessionFallback(reason: "no-metal-device")
        XCTAssertEqual(UserDefaults.standard.string(forKey: RenderPreference.fallbackReasonKey), firstReason)
        XCTAssertEqual(RendererMode.current, .scene3d)

        // 重置会话覆盖后，有效后端回到持久偏好。
        RenderPreference.resetSessionFallback()
        XCTAssertFalse(RenderPreference.sessionPrefersSpriteKit)
        XCTAssertEqual(RenderPreference.effectiveRenderer, .scene3d)
    }
}
