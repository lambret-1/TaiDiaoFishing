import XCTest
import Foundation
@testable import FishingGame

/// R5「存档与迁移」回归（契约 §2 E）。
///
/// 覆盖六条确定性链路：
/// ① 空盘首次 load → 默认档（金币 0、仅解锁 pond、初始三件、图鉴空）并写迁移标记；
/// ② 旧档兼容：只含部分字段的 JSON 解码成功，缺字段补默认、已有字段保留；
/// ③ 坏字节：主档写垃圾不崩溃，回退 `.bak` / 默认档，旧 `taidiao.stats.v1` 字节逐字节未变；
/// ④ schemaVersion 提升：老 schema 档读入后版本号补到 2；
/// ⑤ 保存 / 重载往返：改金币与图鉴后落盘，新建 store 重载字段一致；
/// ⑥ 备份链路：连续两次 save 后 `.bak` 是上一份主档快照。
///
/// setUp / tearDown 只清理本模块自己的三个键，不触碰其它测试的 UserDefaults 全局态。
final class ProfileMigrationTests: XCTestCase {

    private let mainKey = "taidiao.profile.v2"
    private let backupKey = "taidiao.profile.v2.bak"
    private let migratedKey = "taidiao.profile.migrated.v2"
    private let legacyStatsKey = "taidiao.stats.v1"

    override func setUp() {
        super.setUp()
        wipeProfileKeys()
    }

    override func tearDown() {
        wipeProfileKeys()
        UserDefaults.standard.removeObject(forKey: legacyStatsKey)
        super.tearDown()
    }

    private func wipeProfileKeys() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: mainKey)
        defaults.removeObject(forKey: backupKey)
        defaults.removeObject(forKey: migratedKey)
    }

    // MARK: - ① 空盘首次加载：默认档 + 迁移标记

    func testEmptyDiskLoadsDefaultAndMarksMigrated() {
        let store = ProfileStore()
        let profile = store.profile

        XCTAssertEqual(profile.schemaVersion, 2)
        XCTAssertEqual(profile.coins, 0)
        XCTAssertEqual(profile.unlockedZones, ["pond"])
        XCTAssertEqual(profile.selectedZone, "pond")
        XCTAssertEqual(profile.ownedGear, ["rod.entry", "line.light", "bobber.small"])
        XCTAssertEqual(profile.equippedRod, "rod.entry")
        XCTAssertEqual(profile.equippedLine, "line.light")
        XCTAssertEqual(profile.equippedBobber, "bobber.small")
        XCTAssertTrue(profile.codex.isEmpty)
        XCTAssertTrue(profile.achievements.isEmpty)
        XCTAssertTrue(profile.achievementDates.isEmpty)
        XCTAssertTrue(profile.tasks.isEmpty)
        XCTAssertEqual(profile.totalRounds, 0)
        XCTAssertEqual(profile.noBreakRounds, 0)
        XCTAssertEqual(profile.biggestKg, 0)
        XCTAssertTrue(profile.speciesCaught.isEmpty)
        XCTAssertFalse(profile.nightCaught)
        XCTAssertFalse(profile.midnightCaught)
        XCTAssertFalse(profile.giantFishCaught)

        XCTAssertTrue(UserDefaults.standard.bool(forKey: migratedKey),
                      "首次从默认档起来必须写入迁移标记")
    }

    // MARK: - ② 旧档兼容：部分字段 JSON，缺省补默认、已有值保留

    func testPartialLegacyArchiveKeepsKnownFieldsAndDefaultsMissing() throws {
        let partial: [String: Any] = [
            "coins": 120,
            "selectedZone": "reservoir",
            "biggestKg": 4.5,
            "nightCaught": true,
            "totalRounds": 12
        ]
        let data = try JSONSerialization.data(withJSONObject: partial)
        let profile = try XCTUnwrap(ProfileStore.decode(data),
                                    "部分字段旧档必须宽松解码成功")

        // 已有字段值保留
        XCTAssertEqual(profile.coins, 120)
        XCTAssertEqual(profile.selectedZone, "reservoir")
        XCTAssertEqual(profile.biggestKg, 4.5)
        XCTAssertTrue(profile.nightCaught)
        XCTAssertEqual(profile.totalRounds, 12)

        // 缺字段补默认
        XCTAssertEqual(profile.unlockedZones, ["pond"])
        XCTAssertEqual(profile.ownedGear, ["rod.entry", "line.light", "bobber.small"])
        XCTAssertEqual(profile.equippedRod, "rod.entry")
        XCTAssertEqual(profile.equippedLine, "line.light")
        XCTAssertEqual(profile.equippedBobber, "bobber.small")
        XCTAssertEqual(profile.selectedZone, "reservoir")
        XCTAssertTrue(profile.codex.isEmpty)
        XCTAssertTrue(profile.achievements.isEmpty)
        XCTAssertTrue(profile.achievementDates.isEmpty)
        XCTAssertTrue(profile.tasks.isEmpty)
        XCTAssertEqual(profile.taskDayKey, "")
        XCTAssertEqual(profile.noBreakRounds, 0)
        XCTAssertTrue(profile.speciesCaught.isEmpty)
        XCTAssertFalse(profile.midnightCaught)
        XCTAssertFalse(profile.giantFishCaught)
        XCTAssertEqual(profile.schemaVersion, 2)
    }

    // MARK: - ③ 坏字节：回退备份 / 默认档，旧统计字节逐字节未变

    func testCorruptedMainFallsBackWithoutTouchingLegacyStats() throws {
        // 先落一份旧统计档字节，迁移全过程不得改动它。
        let statsBytes = Data([0xDE, 0xAD, 0xBE, 0xEF, 0x01, 0x02, 0x03])
        UserDefaults.standard.set(statsBytes, forKey: legacyStatsKey)

        // 连续两次保存：第二次保存前，上一份有效主档（coins 77）被复制为备份。
        let first = ProfileStore()
        var snapshotA = first.profile
        snapshotA.coins = 77
        first.apply(snapshotA)

        var snapshotB = first.profile
        snapshotB.coins = 88
        first.apply(snapshotB)

        // 主档替换为非 JSON 损坏字节。
        let garbage = Data([0xFF, 0x00, 0x13, 0x37, 0xDE, 0xAD, 0x00, 0xFF])
        UserDefaults.standard.set(garbage, forKey: mainKey)

        // 链路 2：主档坏 → 备份档恢复，不崩溃。
        let second = ProfileStore()
        XCTAssertEqual(second.profile.coins, 77, "备份档必须是上一份有效快照")

        var statsAfter = try XCTUnwrap(UserDefaults.standard.data(forKey: legacyStatsKey))
        XCTAssertEqual(statsAfter, statsBytes, "坏档回退过程中旧统计字节必须逐字节未变")

        // 链路 3：备份恢复时主档会被就地自愈（写回 77），所以先把主档再次打成坏字节、
        // 再清掉备份，才能逼出默认档分支；旧统计字节依旧逐字节未变。
        UserDefaults.standard.set(garbage, forKey: mainKey)
        UserDefaults.standard.removeObject(forKey: backupKey)
        let third = ProfileStore()
        XCTAssertEqual(third.profile.coins, 0)

        statsAfter = try XCTUnwrap(UserDefaults.standard.data(forKey: legacyStatsKey))
        XCTAssertEqual(statsAfter, statsBytes, "默认档回退过程中旧统计字节必须逐字节未变")
    }

    // MARK: - ④ schemaVersion 提升：老版本号读入后补到 2

    func testOldSchemaVersionIsUpgradedToTwo() throws {
        let legacy: [String: Any] = [
            "schemaVersion": 1,
            "coins": 30,
            "selectedZone": "pond"
        ]
        let data = try JSONSerialization.data(withJSONObject: legacy)
        let profile = try XCTUnwrap(ProfileStore.decode(data))

        XCTAssertEqual(profile.schemaVersion, 2, "老 schema 档版本号必须补到当前版本 2")
        XCTAssertEqual(profile.coins, 30)
    }

    // MARK: - ⑤ 保存 / 重载往返：金币与图鉴等字段完全一致

    func testSaveReloadRoundTripPreservesFields() throws {
        let entry = CodexEntrySnapshot(firstCaughtAt: 1_700_000_000,
                                       maxLengthM: 0.24,
                                       count: 4)
        let expected = PlayerProfile(
            schemaVersion: 2,
            coins: 258,
            unlockedZones: ["pond", "reservoir"],
            selectedZone: "reservoir",
            ownedGear: ["rod.entry", "rod.mid", "line.light", "bobber.small"],
            equippedRod: "rod.mid",
            equippedLine: "line.light",
            equippedBobber: "bobber.small",
            codex: ["crucian.adult": entry],
            achievements: ["firstFish", "nightFish"],
            achievementDates: ["firstFish": 1_700_000_001],
            tasks: [],
            taskDayKey: "2026-12-04",
            totalRounds: 16,
            noBreakRounds: 3,
            biggestKg: 5.2,
            speciesCaught: ["crucian", "carp"],
            nightCaught: true,
            midnightCaught: false,
            giantFishCaught: false
        )

        let first = ProfileStore()
        first.apply(expected)

        // 模拟强退重启：新建 store，只从盘上字节装载。
        let second = ProfileStore()
        XCTAssertEqual(second.profile, expected, "重载后档案必须与落盘前完全一致")
    }

    // MARK: - ⑥ 备份链路：连续两次 save，.bak 为上一份主档快照

    func testBackupHoldsPreviousSnapshotAfterSecondSave() throws {
        let store = ProfileStore()

        var firstSnapshot = store.profile
        firstSnapshot.coins = 10
        store.apply(firstSnapshot)

        let firstMain = try XCTUnwrap(UserDefaults.standard.data(forKey: mainKey),
                                      "首次保存后主档必须落盘")

        var secondSnapshot = store.profile
        secondSnapshot.coins = 20
        store.apply(secondSnapshot)

        let backup = try XCTUnwrap(UserDefaults.standard.data(forKey: backupKey),
                                   "第二次保存前必须把旧主档复制为备份")
        XCTAssertEqual(backup, firstMain, "备份必须是上一份主档的原始字节")

        let restored = try XCTUnwrap(ProfileStore.decode(backup))
        XCTAssertEqual(restored.coins, 10, "备份快照对应第一次保存时的金币")
    }
}
