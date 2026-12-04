import Foundation

// MARK: - 稀有度

/// 鱼获三档稀有度；倍率取自 `ContentSpec.Economy.rarity*`，业务代码不得散落魔法数字。
enum Rarity: String, Codable, CaseIterable {
    case common, rare, epic

    var displayName: String {
        switch self {
        case .common: return "普通"
        case .rare: return "稀有"
        case .epic: return "史诗"
        }
    }

    var multiplier: Double {
        switch self {
        case .common: return ContentSpec.Economy.rarityNormal
        case .rare: return ContentSpec.Economy.rarityRare
        case .epic: return ContentSpec.Economy.rarityEpic
        }
    }
}

// MARK: - 图鉴键

/// 图鉴条目键：鱼种键 + 阶段键；持久化 id 为 `"crucian.adult"` 这种「种.阶段」格式。
struct CodexKey: Hashable, Codable {

    static let stageAdult = "adult"
    static let stageJuvenile = "juvenile"

    let speciesKey: String
    let stageKey: String
    /// 是否已捕获解锁；目录出厂默认未解锁，未捕获时不剧透外观与详情。
    let isRevealed: Bool

    init(speciesKey: String, stageKey: String, isRevealed: Bool = false) {
        self.speciesKey = speciesKey
        self.stageKey = stageKey
        self.isRevealed = isRevealed
    }

    /// 存档字典键：`"<speciesKey>.<stageKey>"`。
    var id: String {
        "\(speciesKey).\(stageKey)"
    }

    var displayName: String {
        let speciesName = VisualSpec.FishSpecies(rawValue: speciesKey)?.displayName ?? speciesKey
        let stageName = stageKey == CodexKey.stageAdult ? "成体" : "幼体"
        return "\(speciesName) · \(stageName)"
    }
}

// MARK: - 图鉴目录

enum CodexCatalog {

    /// 固定 8 条，顺序：鲫成 / 鲫幼 / 鲤成 / 鲤幼 / 草成 / 草幼 / 青成 / 青幼。
    static let all: [CodexKey] = [
        CodexKey(speciesKey: VisualSpec.FishSpecies.crucian.rawValue, stageKey: CodexKey.stageAdult),
        CodexKey(speciesKey: VisualSpec.FishSpecies.crucian.rawValue, stageKey: CodexKey.stageJuvenile),
        CodexKey(speciesKey: VisualSpec.FishSpecies.carp.rawValue, stageKey: CodexKey.stageAdult),
        CodexKey(speciesKey: VisualSpec.FishSpecies.carp.rawValue, stageKey: CodexKey.stageJuvenile),
        CodexKey(speciesKey: VisualSpec.FishSpecies.grass.rawValue, stageKey: CodexKey.stageAdult),
        CodexKey(speciesKey: VisualSpec.FishSpecies.grass.rawValue, stageKey: CodexKey.stageJuvenile),
        CodexKey(speciesKey: VisualSpec.FishSpecies.black.rawValue, stageKey: CodexKey.stageAdult),
        CodexKey(speciesKey: VisualSpec.FishSpecies.black.rawValue, stageKey: CodexKey.stageJuvenile)
    ]

    /// 按鱼种与体型取键：`isBig == true` → 成体，否则幼体。
    static func key(species: VisualSpec.FishSpecies, isBig: Bool) -> CodexKey {
        CodexKey(
            speciesKey: species.rawValue,
            stageKey: isBig ? CodexKey.stageAdult : CodexKey.stageJuvenile
        )
    }

    /// 成体基准：鲫 / 鲤 普通，草 稀有，青 史诗；幼体降一档（史诗→稀有，稀有→普通，普通仍普通）。
    static func rarity(species: VisualSpec.FishSpecies, isBig: Bool) -> Rarity {
        let base: Rarity
        switch species {
        case .crucian, .carp: base = .common
        case .grass: base = .rare
        case .black: base = .epic
        }
        guard !isBig else { return base }
        return downgraded(base)
    }

    private static func downgraded(_ rarity: Rarity) -> Rarity {
        switch rarity {
        case .epic: return .rare
        case .rare: return .common
        case .common: return .common
        }
    }
}

// MARK: - 图鉴条目快照（E 的 PlayerProfile.codex 字典直接引用）

struct CodexEntrySnapshot: Codable, Equatable {
    /// 首次捕获时间戳（秒），登记后不再被后续记录覆盖。
    var firstCaughtAt: Double
    /// 历史最大体长（米）。
    var maxLengthM: Double
    /// 该条目累计捕获尾数。
    var count: Int
}

// MARK: - 登记规则（纯函数，无随机数、无副作用）

enum CodexRules {

    /// 登记一次捕获：entry 为 nil 时新建（落首次时间、计数 1）；
    /// 否则保留首次时间、体长取历史最大、计数累加 1。
    static func register(entry: CodexEntrySnapshot?, lengthM: Double, now: Double) -> CodexEntrySnapshot {
        guard let entry else {
            return CodexEntrySnapshot(firstCaughtAt: now, maxLengthM: lengthM, count: 1)
        }
        return CodexEntrySnapshot(
            firstCaughtAt: entry.firstCaughtAt,
            maxLengthM: max(entry.maxLengthM, lengthM),
            count: entry.count + 1
        )
    }
}
