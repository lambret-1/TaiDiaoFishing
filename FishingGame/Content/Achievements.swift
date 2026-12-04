import Foundation

// MARK: - 成就标识

/// rawValue 即持久化 id，与 PlayerProfile.achievements 字典键直接对应。
enum AchievementID: String, CaseIterable, Identifiable {
    case firstFish
    case streak3
    case big5kg
    case allSpecies
    case nightFish
    case noBreak5
    case codex8
    case total10
    case total50
    case zone3
    case gearTop
    case task3
    case giantFish
    case midnightFish

    var id: String { rawValue }
}

// MARK: - 成就定义

struct AchievementDefinition: Identifiable {
    let id: AchievementID
    let title: String
    let detail: String
    let coins: Int
    let badge: String
}

enum AchievementCatalog {

    /// 14 条成就；顺序即 `AchievementEngine.evaluate` 的输出顺序。
    static let all: [AchievementDefinition] = [
        AchievementDefinition(
            id: .firstFish,
            title: "初入护",
            detail: "钓获第 1 尾鱼",
            coins: 50,
            badge: "🎣"
        ),
        AchievementDefinition(
            id: .streak3,
            title: "连竿能手",
            detail: "单次连竿达到 3 尾",
            coins: 80,
            badge: "🔥"
        ),
        AchievementDefinition(
            id: .big5kg,
            title: "公斤级",
            detail: "单尾达到 5.0 kg",
            coins: 150,
            badge: "⚖️"
        ),
        AchievementDefinition(
            id: .allSpecies,
            title: "四鱼集齐",
            detail: "钓到全部四种鱼",
            coins: 200,
            badge: "📖"
        ),
        AchievementDefinition(
            id: .nightFish,
            title: "夜钓行者",
            detail: "在夜间时段钓获一尾",
            coins: 80,
            badge: "🌙"
        ),
        AchievementDefinition(
            id: .noBreak5,
            title: "稳如磐石",
            detail: "连续 5 局无断线",
            coins: 100,
            badge: "🛡️"
        ),
        AchievementDefinition(
            id: .codex8,
            title: "图鉴大成",
            detail: "解锁图鉴 8/8",
            coins: 150,
            badge: "📚"
        ),
        AchievementDefinition(
            id: .total10,
            title: "十尾入护",
            detail: "累计钓获 10 尾",
            coins: 60,
            badge: "🐟"
        ),
        AchievementDefinition(
            id: .total50,
            title: "五十尾达人",
            detail: "累计钓获 50 尾",
            coins: 120,
            badge: "🐠"
        ),
        AchievementDefinition(
            id: .zone3,
            title: "走遍三塘",
            detail: "解锁全部三处钓场",
            coins: 150,
            badge: "🗺️"
        ),
        AchievementDefinition(
            id: .gearTop,
            title: "顶级装备",
            detail: "拥有一套顶级装备",
            coins: 200,
            badge: "🏆"
        ),
        AchievementDefinition(
            id: .task3,
            title: "勤勉钓手",
            detail: "当日完成 3 条任务",
            coins: 100,
            badge: "✅"
        ),
        AchievementDefinition(
            id: .giantFish,
            title: "巨物邂逅",
            detail: "在巨物塘钓获一尾",
            coins: 250,
            badge: "🐋"
        ),
        AchievementDefinition(
            id: .midnightFish,
            title: "午夜守钓",
            detail: "在 00:00–04:00 钓获一尾",
            coins: 300,
            badge: "🌌"
        )
    ]
}

// MARK: - 进度快照

/// 成就引擎只读的进度镜像；布尔字段由上层在对应事件发生后置真，引擎只做判定。
struct ProgressSnapshot: Equatable {
    var totalFish: Int
    var bestStreak: Int
    var biggestKg: Double
    var speciesCaught: Set<String>
    var codexCount: Int
    var nightCaught: Bool
    var noBreakRounds: Int
    var zoneCount: Int
    var topGearOwned: Bool
    var dailyTasksDone: Int
    var giantFishCaught: Bool
    var midnightCaught: Bool
}

// MARK: - 成就引擎（纯函数，无持久化、无随机数）

enum AchievementEngine {

    /// 按目录顺序评估快照，返回「本次新解锁」的成就；已在 `alreadyUnlocked` 中的不重复返回。
    static func evaluate(_ snapshot: ProgressSnapshot, alreadyUnlocked: Set<AchievementID>) -> [AchievementID] {
        AchievementCatalog.all.compactMap { definition in
            guard !alreadyUnlocked.contains(definition.id) else { return nil }
            return meets(snapshot, definition.id) ? definition.id : nil
        }
    }

    private static func meets(_ s: ProgressSnapshot, _ id: AchievementID) -> Bool {
        switch id {
        // 首鱼：累计钓获 ≥ 1 尾。
        case .firstFish:
            return s.totalFish >= 1
        // 连竿：历史最佳连竿达到阈值（ContentSpec.Achievement.streakTarget）。
        case .streak3:
            return s.bestStreak >= ContentSpec.Achievement.streakTarget
        // 大物：单尾最大体重达到阈值 kg（ContentSpec.Achievement.bigFishKg），含临界值。
        case .big5kg:
            return s.biggestKg >= ContentSpec.Achievement.bigFishKg
        // 集齐：已钓到的不同 speciesKey 数量覆盖 VisualSpec.FishSpecies 全部鱼种。
        case .allSpecies:
            return s.speciesCaught.count >= VisualSpec.FishSpecies.allCases.count
        // 夜钓：曾在 20:00–05:00 夜钓时段上鱼（时段判定由上层完成，此处只看结果标记）。
        case .nightFish:
            return s.nightCaught
        // 无断线：连续无断线局数达到阈值（ContentSpec.Achievement.noBreakRounds），含临界值。
        case .noBreak5:
            return s.noBreakRounds >= ContentSpec.Achievement.noBreakRounds
        // 图鉴：已解锁条目数达到图鉴目录总数。
        case .codex8:
            return s.codexCount >= CodexCatalog.all.count
        // 累计 10 尾。
        case .total10:
            return s.totalFish >= 10
        // 累计 50 尾。
        case .total50:
            return s.totalFish >= 50
        // 水域：已解锁钓场数达到三处。
        case .zone3:
            return s.zoneCount >= 3
        // 装备：已拥有顶级装备（判定由装备档案层完成，此处只看结果标记）。
        case .gearTop:
            return s.topGearOwned
        // 任务：当日已完成任务数达到每日任务条数（ContentSpec.Task.dailyCount）。
        case .task3:
            return s.dailyTasksDone >= ContentSpec.Task.dailyCount
        // 巨物：曾在巨物塘钓获任意一尾（水域归属判定由上层完成）。
        case .giantFish:
            return s.giantFishCaught
        // 午夜：曾在 00:00–04:00 时段上鱼（时段判定由上层完成，此处只看结果标记）。
        case .midnightFish:
            return s.midnightCaught
        }
    }
}
