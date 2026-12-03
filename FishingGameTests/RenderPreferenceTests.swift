import XCTest
import Foundation
@testable import FishingGame

/// R4：默认渲染分档、首次启动幂等迁移、旧水面档位映射、3D 回落 2D 的持久化与原因记录。
/// 用例前后清理相关键，避免污染标准 UserDefaults。
final class RenderPreferenceTests: XCTestCase {

    private var cleanupKeys: [String] {
        [RendererMode.storageKey,
         QualityTier.storageKey,
         RenderPreference.migratedKey,
         RenderPreference.fallbackReasonKey,
         "taidiao.waterQuality"]
    }

    override func setUp() {
        super.setUp()
        cleanupKeys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
    }

    override func tearDown() {
        cleanupKeys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        super.tearDown()
    }

    // MARK: - 机型分档

    func testDefaultRendererByHardwareModel() {
        // A14（iPhone13,x 即 iPhone 12 系列）→ 2D
        XCTAssertEqual(RenderPreference.defaultRenderer(forHardware: "iPhone13,2"), .spritekit)
        // A15（iPhone14,x 即 iPhone 13 系列，含 SE3）起 → 3D
        XCTAssertEqual(RenderPreference.defaultRenderer(forHardware: "iPhone14,5"), .scene3d)
        XCTAssertEqual(RenderPreference.defaultRenderer(forHardware: "iPhone16,1"), .scene3d)
        // 未知架构串 / 无法识别的机型 → 保守回落 2D
        XCTAssertEqual(RenderPreference.defaultRenderer(forHardware: "x86_64"), .spritekit)
        XCTAssertEqual(RenderPreference.defaultRenderer(forHardware: "UnknownDevice"), .spritekit)
        // 模拟器按 3D 处理，方便验收 3D 路径
        XCTAssertEqual(RenderPreference.defaultRenderer(forHardware: "iPhone Simulator"), .scene3d)
    }

    func testDefaultQualityFollowsRenderer() {
        XCTAssertEqual(RenderPreference.defaultQuality(forHardware: "iPhone14,5"), .medium)
        XCTAssertEqual(RenderPreference.defaultQuality(forHardware: "iPhone16,1"), .medium)
        XCTAssertEqual(RenderPreference.defaultQuality(forHardware: "iPhone Simulator"), .medium)
        XCTAssertEqual(RenderPreference.defaultQuality(forHardware: "iPhone13,2"), .low)
        XCTAssertEqual(RenderPreference.defaultQuality(forHardware: "x86_64"), .low)
    }

    // MARK: - 持久化与迁移幂等

    func testMigrationWritesDefaultsAndIsIdempotent() {
        RenderPreference.migrateIfNeeded()
        guard let renderer = UserDefaults.standard.string(forKey: RendererMode.storageKey),
              let quality = UserDefaults.standard.string(forKey: QualityTier.storageKey) else {
            XCTFail("迁移后渲染后端与画质档必须落盘")
            return
        }
        XCTAssertFalse(renderer.isEmpty)
        XCTAssertFalse(quality.isEmpty)
        XCTAssertTrue(UserDefaults.standard.bool(forKey: RenderPreference.migratedKey))

        // 二次调用：已落盘的值不被覆盖，迁移标记保持。
        RenderPreference.migrateIfNeeded()
        XCTAssertEqual(UserDefaults.standard.string(forKey: RendererMode.storageKey), renderer)
        XCTAssertEqual(UserDefaults.standard.string(forKey: QualityTier.storageKey), quality)
    }

    func testExplicitUserChoiceSurvivesMigration() {
        UserDefaults.standard.set(RendererMode.spritekit.rawValue, forKey: RendererMode.storageKey)
        UserDefaults.standard.set(QualityTier.high.rawValue, forKey: QualityTier.storageKey)
        RenderPreference.migrateIfNeeded()
        XCTAssertEqual(RendererMode.current, .spritekit)
        XCTAssertEqual(QualityTier.current, .high)
    }

    func testLegacyBasicMapsToLow() {
        UserDefaults.standard.set(RendererMode.scene3d.rawValue, forKey: RendererMode.storageKey)
        UserDefaults.standard.set("basic", forKey: "taidiao.waterQuality")
        RenderPreference.migrateIfNeeded()
        let tier = QualityTier(rawValue: UserDefaults.standard.string(forKey: QualityTier.storageKey) ?? "")
        XCTAssertEqual(tier, .low)
    }

    func testLegacyStandardMapsToMedium() {
        UserDefaults.standard.set(RendererMode.scene3d.rawValue, forKey: RendererMode.storageKey)
        UserDefaults.standard.set("standard", forKey: "taidiao.waterQuality")
        RenderPreference.migrateIfNeeded()
        let tier = QualityTier(rawValue: UserDefaults.standard.string(forKey: QualityTier.storageKey) ?? "")
        XCTAssertEqual(tier, .medium)
    }

    // MARK: - 画质档枚举（设置页 Picker 数据源）

    func testQualityTierCasesAndDisplayName() {
        XCTAssertEqual(QualityTier.allCases.count, 3)
        XCTAssertEqual(QualityTier.low.displayName, "低")
        XCTAssertEqual(QualityTier.medium.displayName, "中")
        XCTAssertEqual(QualityTier.high.displayName, "高")
    }

    // MARK: - 回落 2D

    func testFallbackRecordsReasonOnce() {
        RenderPreference.fallbackToSpriteKit(reason: "first-frame-timeout")
        XCTAssertEqual(RendererMode.current, .spritekit)
        XCTAssertTrue(RenderPreference.hasFallenBack)
        guard let firstReason = UserDefaults.standard.string(forKey: RenderPreference.fallbackReasonKey),
              !firstReason.isEmpty else {
            XCTFail("回落原因必须非空")
            return
        }
        // 重复回落：渲染后端保持 2D，原因保留首条，不被第二次调用覆盖。
        RenderPreference.fallbackToSpriteKit(reason: "no-metal-device")
        XCTAssertEqual(UserDefaults.standard.string(forKey: RenderPreference.fallbackReasonKey), firstReason)
        XCTAssertEqual(RendererMode.current, .spritekit)
    }
}
