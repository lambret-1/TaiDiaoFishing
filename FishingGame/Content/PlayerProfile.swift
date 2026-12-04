import Foundation
import Combine

// MARK: - 进度档案（R5「存档与迁移」，schema v2）
//
// 类型归属（并行开发期仅按契约名字引用，不在本文件重复定义）：
// - `CodexEntrySnapshot`：C 模块 `Content/Codex.swift`
// - `TaskRecord`：D 模块 `Content/DailyTasks.swift`
//
// 持久化键空间独立于旧统计档：
// - 主档 `taidiao.profile.v2`，备份 `taidiao.profile.v2.bak`，迁移标记 `taidiao.profile.migrated.v2`
// - 旧统计档 `taidiao.stats.v1` 由 `StatsStore` 独占；本文件全程不读、不写、不重置该键，
//   v1.8 时代已有的统计字节原样保留（这是「不丢已有统计」的实现方式）。

/// 当前档案 schema 版本号。旧档读入后统一补到 2。
let profileCurrentSchemaVersion: Int = 2

struct PlayerProfile: Codable, Equatable {

    // MARK: 持久化字段

    var schemaVersion: Int
    var coins: Int
    var unlockedZones: Set<String>
    var selectedZone: String
    var ownedGear: Set<String>
    var equippedRod: String
    var equippedLine: String
    var equippedBobber: String
    var codex: [String: CodexEntrySnapshot]
    var achievements: Set<String>
    var achievementDates: [String: Double]
    var tasks: [TaskRecord]
    var taskDayKey: String
    var totalRounds: Int
    var noBreakRounds: Int
    var biggestKg: Double
    var speciesCaught: Set<String>
    var nightCaught: Bool
    var midnightCaught: Bool
    var giantFishCaught: Bool

    // MARK: 初始装备 / 默认水域 ID
    // 与 `RodTier.itemID` / `LineTier.itemID` / `BobberTier.itemID`、`WaterZone.rawValue` 对齐。

    static let starterZoneID = "pond"
    static let starterRodID = "rod.entry"
    static let starterLineID = "line.light"
    static let starterBobberID = "bobber.small"

    static var `default`: PlayerProfile {
        PlayerProfile(
            schemaVersion: profileCurrentSchemaVersion,
            coins: 0,
            unlockedZones: [Self.starterZoneID],
            selectedZone: Self.starterZoneID,
            ownedGear: [Self.starterRodID, Self.starterLineID, Self.starterBobberID],
            equippedRod: Self.starterRodID,
            equippedLine: Self.starterLineID,
            equippedBobber: Self.starterBobberID,
            codex: [:],
            achievements: [],
            achievementDates: [:],
            tasks: [],
            taskDayKey: "",
            totalRounds: 0,
            noBreakRounds: 0,
            biggestKg: 0,
            speciesCaught: [],
            nightCaught: false,
            midnightCaught: false,
            giantFishCaught: false
        )
    }

    // MARK: 成员初始化

    init(schemaVersion: Int,
         coins: Int,
         unlockedZones: Set<String>,
         selectedZone: String,
         ownedGear: Set<String>,
         equippedRod: String,
         equippedLine: String,
         equippedBobber: String,
         codex: [String: CodexEntrySnapshot],
         achievements: Set<String>,
         achievementDates: [String: Double],
         tasks: [TaskRecord],
         taskDayKey: String,
         totalRounds: Int,
         noBreakRounds: Int,
         biggestKg: Double,
         speciesCaught: Set<String>,
         nightCaught: Bool,
         midnightCaught: Bool,
         giantFishCaught: Bool) {
        self.schemaVersion = schemaVersion
        self.coins = coins
        self.unlockedZones = unlockedZones
        self.selectedZone = selectedZone
        self.ownedGear = ownedGear
        self.equippedRod = equippedRod
        self.equippedLine = equippedLine
        self.equippedBobber = equippedBobber
        self.codex = codex
        self.achievements = achievements
        self.achievementDates = achievementDates
        self.tasks = tasks
        self.taskDayKey = taskDayKey
        self.totalRounds = totalRounds
        self.noBreakRounds = noBreakRounds
        self.biggestKg = biggestKg
        self.speciesCaught = speciesCaught
        self.nightCaught = nightCaught
        self.midnightCaught = midnightCaught
        self.giantFishCaught = giantFishCaught
    }

    // MARK: Codable（宽松解码：缺字段 / 类型不符逐字段补默认，不整档作废）

    enum CodingKeys: String, CodingKey {
        case schemaVersion
        case coins
        case unlockedZones
        case selectedZone
        case ownedGear
        case equippedRod
        case equippedLine
        case equippedBobber
        case codex
        case achievements
        case achievementDates
        case tasks
        case taskDayKey
        case totalRounds
        case noBreakRounds
        case biggestKg
        case speciesCaught
        case nightCaught
        case midnightCaught
        case giantFishCaught
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        // 旧 schema 版本号仅用于迁移判定；载入后版本号一律补到当前版本 2。
        let legacyVersion = try? container.decodeIfPresent(Int.self, forKey: .schemaVersion)
        _ = legacyVersion
        schemaVersion = profileCurrentSchemaVersion

        coins = (try? container.decodeIfPresent(Int.self, forKey: .coins)) ?? 0
        unlockedZones = (try? container.decodeIfPresent(Set<String>.self, forKey: .unlockedZones)) ?? [Self.starterZoneID]
        selectedZone = (try? container.decodeIfPresent(String.self, forKey: .selectedZone)) ?? Self.starterZoneID
        ownedGear = (try? container.decodeIfPresent(Set<String>.self, forKey: .ownedGear)) ?? [
            Self.starterRodID, Self.starterLineID, Self.starterBobberID
        ]
        equippedRod = (try? container.decodeIfPresent(String.self, forKey: .equippedRod)) ?? Self.starterRodID
        equippedLine = (try? container.decodeIfPresent(String.self, forKey: .equippedLine)) ?? Self.starterLineID
        equippedBobber = (try? container.decodeIfPresent(String.self, forKey: .equippedBobber)) ?? Self.starterBobberID
        codex = (try? container.decodeIfPresent([String: CodexEntrySnapshot].self, forKey: .codex)) ?? [:]
        achievements = (try? container.decodeIfPresent(Set<String>.self, forKey: .achievements)) ?? []
        achievementDates = (try? container.decodeIfPresent([String: Double].self, forKey: .achievementDates)) ?? [:]
        tasks = (try? container.decodeIfPresent([TaskRecord].self, forKey: .tasks)) ?? []
        taskDayKey = (try? container.decodeIfPresent(String.self, forKey: .taskDayKey)) ?? ""
        totalRounds = (try? container.decodeIfPresent(Int.self, forKey: .totalRounds)) ?? 0
        noBreakRounds = (try? container.decodeIfPresent(Int.self, forKey: .noBreakRounds)) ?? 0
        biggestKg = (try? container.decodeIfPresent(Double.self, forKey: .biggestKg)) ?? 0
        speciesCaught = (try? container.decodeIfPresent(Set<String>.self, forKey: .speciesCaught)) ?? []
        nightCaught = (try? container.decodeIfPresent(Bool.self, forKey: .nightCaught)) ?? false
        midnightCaught = (try? container.decodeIfPresent(Bool.self, forKey: .midnightCaught)) ?? false
        giantFishCaught = (try? container.decodeIfPresent(Bool.self, forKey: .giantFishCaught)) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(coins, forKey: .coins)
        try container.encode(unlockedZones, forKey: .unlockedZones)
        try container.encode(selectedZone, forKey: .selectedZone)
        try container.encode(ownedGear, forKey: .ownedGear)
        try container.encode(equippedRod, forKey: .equippedRod)
        try container.encode(equippedLine, forKey: .equippedLine)
        try container.encode(equippedBobber, forKey: .equippedBobber)
        try container.encode(codex, forKey: .codex)
        try container.encode(achievements, forKey: .achievements)
        try container.encode(achievementDates, forKey: .achievementDates)
        try container.encode(tasks, forKey: .tasks)
        try container.encode(taskDayKey, forKey: .taskDayKey)
        try container.encode(totalRounds, forKey: .totalRounds)
        try container.encode(noBreakRounds, forKey: .noBreakRounds)
        try container.encode(biggestKg, forKey: .biggestKg)
        try container.encode(speciesCaught, forKey: .speciesCaught)
        try container.encode(nightCaught, forKey: .nightCaught)
        try container.encode(midnightCaught, forKey: .midnightCaught)
        try container.encode(giantFishCaught, forKey: .giantFishCaught)
    }
}

// MARK: - 进度档案持久化（主档 → 备份档 → 默认档）

/// 存档链路沿用 `StatsStore` 的稳妥思路：写盘前先把旧主档复制为 `.bak`，
/// 任一时刻至少保留一份完整可解码快照；主档损坏时回退备份，备份亦不可用才落默认档。
/// 本 store 独立键空间，不触碰旧统计档。
final class ProfileStore: ObservableObject {

    static let shared = ProfileStore()

    static let storageKey = "taidiao.profile.v2"
    static let backupKey = "taidiao.profile.v2.bak"
    static let migratedKey = "taidiao.profile.migrated.v2"

    /// 旧统计档键：R5 起进度与统计分库。本 store 全程不读、不写、不重置该键；
    /// v1.8 已有统计由 `StatsStore` 自行管理，迁移进度时原样保留。
    static let legacyStatsKey = "taidiao.stats.v1"

    @Published private(set) var profile: PlayerProfile

    init() {
        profile = .default
        load()
    }

    // MARK: - 载入

    func load() {
        let defaults = UserDefaults.standard

        // 1) 主档
        if let data = defaults.data(forKey: Self.storageKey),
           let decoded = Self.decode(data) {
            profile = decoded
            if decoded.schemaVersion < profileCurrentSchemaVersion {
                markMigrated()
                save()
            }
            return
        }

        // 2) 备份档（上一份有效快照）
        if let data = defaults.data(forKey: Self.backupKey),
           let decoded = Self.decode(data) {
            profile = decoded
            save()
            return
        }

        // 3) 全部不可用：默认档，并补写迁移标记
        profile = .default
        markMigrated()
    }

    // MARK: - 写入

    func save() {
        guard let data = try? JSONEncoder().encode(profile) else { return }
        let defaults = UserDefaults.standard

        // 写盘前先把旧主档复制为备份副本；旧主档不可解码时清掉已损坏的备份，避免下次误回退。
        if let current = defaults.data(forKey: Self.storageKey),
           Self.decode(current) != nil {
            defaults.set(current, forKey: Self.backupKey)
        } else if let backup = defaults.data(forKey: Self.backupKey),
                  Self.decode(backup) == nil {
            defaults.removeObject(forKey: Self.backupKey)
        }
        defaults.set(data, forKey: Self.storageKey)
    }

    /// 清空进度回到默认档；旧统计档 `legacyStatsKey` 不在本 store 管辖范围，刻意不触碰。
    func resetProgress() {
        profile = .default
        save()
    }

    /// 以给定档案替换内存态并落盘（业务层在内存中改完字段后统一回写的唯一入口）。
    func apply(_ profile: PlayerProfile) {
        self.profile = profile
        save()
    }

    // MARK: - 解码

    /// 宽松解码：缺字段逐字段补默认；坏字节 / 类型整体不可解时返回 nil，不抛到上层。
    static func decode(_ data: Data) -> PlayerProfile? {
        try? JSONDecoder().decode(PlayerProfile.self, from: data)
    }

    // MARK: - 迁移标记

    private func markMigrated() {
        UserDefaults.standard.set(true, forKey: Self.migratedKey)
    }
}
