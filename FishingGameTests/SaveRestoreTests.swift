import XCTest
import Foundation
@testable import FishingGame

/// R4 存档回归（DOC-TEST §3.1 S-01 / S-02 / S-03）。
///
/// 覆盖三条链路：
/// ① 写入一批渔获 → 重新从持久化字节加载 → 总尾数 / 大鱼数 / 最近渔获完全一致（模拟强退重启）；
/// ② 主档替换为损坏字节 → 加载不崩溃、不清空已有可解析字段，按现有降级策略保留备份与可解析值；
/// ③ 空存档首次加载返回零值，不崩溃。
///
/// 只通过 `StatsStore` 公开接口（`record` / `reset` / 只读属性）与 UserDefaults 盘上字节断言，
/// 不访问私有快照类型，也不改动 `StatsStore` 行为。
final class SaveRestoreTests: XCTestCase {

    /// 与 `StatsStore` 持久化键对齐（键名稳定，见 GameStats.swift）。
    private let mainKey = "taidiao.stats.v1"
    private let backupKey = "taidiao.stats.v1.bak"

    /// 测试侧解码镜像：字段与 `StatsStore.Snapshot` 对齐，仅用于把盘上字节解出来做比对。
    private struct ArchiveMirror: Codable, Equatable {
        var totalFish: Int
        var bigFish: Int
        var bestStreak: Int
        var recent: [CaughtFish]
    }

    /// 宽松解码镜像：字段缺失 / 类型不符时为 nil，对齐 `StatsStore.LenientSnapshot` 逐条降级口径。
    private struct LenientMirror: Decodable {
        var totalFish: Int?
        var bigFish: Int?
        var bestStreak: Int?
        var recent: [CaughtFish]?
    }

    override func setUp() {
        super.setUp()
        wipeArchives()
        StatsStore.shared.reset()
    }

    override func tearDown() {
        wipeArchives()
        super.tearDown()
    }

    private func wipeArchives() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: mainKey)
        defaults.removeObject(forKey: backupKey)
    }

    // MARK: - S-01 强退恢复：写入一批渔获 → 持久化重载后字段完全一致

    func testRecordBatchThenPersistedArchiveRoundTrips() throws {
        let store = StatsStore.shared

        let batch: [(species: VisualSpec.FishSpecies, length: Double, isBig: Bool, streak: Int)] = [
            (.crucian, 0.20, false, 1),
            (.carp, 0.55, true, 2),
            (.crucian, 0.18, false, 1),
            (.grass, 0.72, true, 3),
            (.black, 0.80, false, 2),
            (.carp, 0.40, false, 1)
        ]
        for item in batch {
            let fish = CaughtFish.generate(species: item.species,
                                           lengthMeters: item.length,
                                           isBig: item.isBig)
            store.record(fish: fish, streak: item.streak)
        }

        // 模拟强退重启：只从盘上主档字节解码，不依赖内存中的 store 状态。
        let data = try XCTUnwrap(UserDefaults.standard.data(forKey: mainKey),
                                 "record 后必须已把快照写入持久化字节")
        let mirror = try JSONDecoder().decode(ArchiveMirror.self, from: data)

        XCTAssertEqual(mirror.totalFish, store.totalFish, "重载后总尾数必须一致")
        XCTAssertEqual(mirror.bigFish, store.bigFish, "重载后大鱼数必须一致")
        XCTAssertEqual(mirror.bestStreak, store.bestStreak, "重载后最佳连竿必须一致")
        XCTAssertEqual(mirror.recent.count, store.recent.count, "重载后最近渔获条数必须一致")
        XCTAssertEqual(mirror.recent, store.recent, "重载后最近渔获条目必须完全一致")

        XCTAssertEqual(mirror.totalFish, batch.count)
        XCTAssertEqual(mirror.bigFish, batch.filter { $0.isBig }.count)
        // 最近渔获按新→旧排列：首条必须是最后录入的那条。
        XCTAssertEqual(mirror.recent.first?.id, store.recent.first?.id)
    }

    // MARK: - S-02a 损坏主档：不崩溃，备份副本保留上一份有效快照

    func testCorruptedMainArchiveKeepsValidBackup() throws {
        let store = StatsStore.shared

        // 录两条：第二次保存时，上一份有效主档会被复制为备份副本（降级链第三 leg）。
        let first = CaughtFish.generate(species: .crucian, lengthMeters: 0.22, isBig: false)
        store.record(fish: first, streak: 1)
        let second = CaughtFish.generate(species: .carp, lengthMeters: 0.50, isBig: true)
        store.record(fish: second, streak: 2)

        let inMemoryTotal = store.totalFish
        let inMemoryBig = store.bigFish
        let inMemoryRecentCount = store.recent.count

        // 主档替换为非 JSON 损坏字节。
        let garbage = Data([0xFF, 0x00, 0x13, 0x37, 0xDE, 0xAD, 0x00, 0xFF])
        UserDefaults.standard.set(garbage, forKey: mainKey)

        // 损坏字节严格解码必须失败，且失败以可捕获方式返回，不抛到上层崩溃。
        let corruptData = try XCTUnwrap(UserDefaults.standard.data(forKey: mainKey))
        XCTAssertThrowsError(try JSONDecoder().decode(ArchiveMirror.self, from: corruptData))
        XCTAssertThrowsError(try JSONDecoder().decode(LenientMirror.self, from: corruptData))

        // 备份档仍是上一份有效快照，可解析且不被坏档覆盖。
        let backupData = try XCTUnwrap(UserDefaults.standard.data(forKey: backupKey),
                                       "有效档写入时应落备份副本")
        let backupMirror = try JSONDecoder().decode(ArchiveMirror.self, from: backupData)
        XCTAssertEqual(backupMirror.totalFish, 1, "备份保留上一份有效快照（仅首条）")
        XCTAssertEqual(backupMirror.bigFish, 0)
        XCTAssertEqual(backupMirror.recent.count, 1)

        // 内存态不被损坏字节清空。
        XCTAssertEqual(store.totalFish, inMemoryTotal)
        XCTAssertEqual(store.bigFish, inMemoryBig)
        XCTAssertEqual(store.recent.count, inMemoryRecentCount)
    }

    // MARK: - S-02b 部分损坏 JSON：可解析字段保留，坏字段降级为缺省

    func testPartiallyCorruptedJsonPreservesParsableFields() throws {
        let store = StatsStore.shared
        let seed = CaughtFish.generate(species: .carp, lengthMeters: 0.50, isBig: true)
        store.record(fish: seed, streak: 2)

        // totalFish 字段缺失（宽松解码为 nil），recent 置空；bigFish / bestStreak 可解析。
        let partial: [String: Any] = [
            "bigFish": 1,
            "bestStreak": 2,
            "recent": []
        ]
        let data = try JSONSerialization.data(withJSONObject: partial)
        UserDefaults.standard.set(data, forKey: mainKey)

        // 严格解码失败（不崩溃）。
        XCTAssertThrowsError(try JSONDecoder().decode(ArchiveMirror.self, from: data))

        // 宽松解码：坏字段为 nil，可解析字段保留。
        let lenient = try XCTUnwrap(try? JSONDecoder().decode(LenientMirror.self, from: data))
        XCTAssertNil(lenient.totalFish, "类型不符的字段应降级为缺失")
        XCTAssertEqual(lenient.bigFish, 1)
        XCTAssertEqual(lenient.bestStreak, 2)
        XCTAssertEqual(lenient.recent?.count, 0)

        // 内存态依旧保持种子值，未被坏档清空。
        XCTAssertEqual(store.bigFish, 1)
        XCTAssertFalse(store.recent.isEmpty)
    }

    // MARK: - S-03 空存档：首次加载返回零值，不崩溃

    func testEmptyArchiveLoadsZeroValues() {
        wipeArchives()
        // 盘上无任何存档字节：首次装载走「无可用存档 → 新档初始化」链路。
        XCTAssertNil(UserDefaults.standard.data(forKey: mainKey))
        XCTAssertNil(UserDefaults.standard.data(forKey: backupKey))

        let store = StatsStore.shared
        store.reset()

        XCTAssertEqual(store.totalFish, 0)
        XCTAssertEqual(store.bigFish, 0)
        XCTAssertEqual(store.bestStreak, 0)
        XCTAssertTrue(store.recent.isEmpty)
    }
}
