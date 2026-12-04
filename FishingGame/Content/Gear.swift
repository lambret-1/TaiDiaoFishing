import Foundation

// MARK: - 竿（Rod）

/// 手竿三档：3.6m/37 调（入门）→ 4.5m/28 调（中档）→ 5.4m/19 调（顶级）。
/// 调性数字越小竿身越硬（19 调最挺、37 调最软）：硬竿回鱼快、抛距远，
/// 但线组承受的瞬时冲量更大，因此真正的拉力安全阈值由线组决定（见 `LineTier`），
/// 竿的 `breakKg` 只是杆身参考值，最终阈值取竿/线两者较小者。
enum RodTier: Int, CaseIterable, Identifiable {
    case entry = 0, mid, top

    var id: Int { rawValue }

    /// 展示名，长度与调性为固定钓法描述文案，不参与数值计算。
    var displayName: String {
        switch self {
        case .entry: return "3.6 m / 37 调"
        case .mid:   return "4.5 m / 28 调"
        case .top:   return "5.4 m / 19 调"
        }
    }

    /// 抛投距离（米）：竿越长越远，代价是调性变硬、控鱼变钝。
    var castM: Double {
        switch self {
        case .entry: return ContentSpec.Gear.Rod.entryCastM
        case .mid:   return ContentSpec.Gear.Rod.midCastM
        case .top:   return ContentSpec.Gear.Rod.topCastM
        }
    }

    /// 控鱼力量系数：硬竿回鱼更快，1.0 为基准手感。
    var power: Double {
        switch self {
        case .entry: return ContentSpec.Gear.Rod.entryPower
        case .mid:   return ContentSpec.Gear.Rod.midPower
        case .top:   return ContentSpec.Gear.Rod.topPower
        }
    }

    /// 竿身参考断竿拉力（kg）；与线组拉力取小者作为整组阈值。
    var breakKg: Double {
        switch self {
        case .entry: return ContentSpec.Gear.Rod.entryBreakKg
        case .mid:   return ContentSpec.Gear.Rod.midBreakKg
        case .top:   return ContentSpec.Gear.Rod.topBreakKg
        }
    }

    /// 商店售价（金币）。
    var price: Int {
        switch self {
        case .entry: return ContentSpec.Gear.Rod.entryPrice
        case .mid:   return ContentSpec.Gear.Rod.midPrice
        case .top:   return ContentSpec.Gear.Rod.topPrice
        }
    }

    /// 存档与商店统一归档 id，前缀 `rod.`。
    var itemID: String {
        switch self {
        case .entry: return "rod.entry"
        case .mid:   return "rod.mid"
        case .top:   return "rod.top"
        }
    }
}

// MARK: - 线组（Line）

/// 鱼线三档：细线（1.0 号）真口更清楚、真口窗口更长；
/// 粗线（2.0 号）拉力强但会滤掉轻微动作，窗口相应收窄。
/// 这是"细线灵、粗线稳"的物理直觉：线径越细，鱼吸饵时线对浮漂的阻力越小，
/// 漂相动作越完整，留给玩家的提竿窗口也就越长。
enum LineTier: Int, CaseIterable, Identifiable {
    case light = 0, normal, heavy

    var id: Int { rawValue }

    /// 展示名，号数为固定钓法描述文案。
    var displayName: String {
        switch self {
        case .light:  return "1.0 号"
        case .normal: return "1.5 号"
        case .heavy:  return "2.0 号"
        }
    }

    /// 线组静拉力（kg）：整组断线阈值以它与竿身参考值的较小者为准。
    var tensionKg: Double {
        switch self {
        case .light:  return ContentSpec.Gear.Line.lightTensionKg
        case .normal: return ContentSpec.Gear.Line.normalTensionKg
        case .heavy:  return ContentSpec.Gear.Line.heavyTensionKg
        }
    }

    /// 真口窗口系数：>1 窗口拉长（线细信号清晰），<1 窗口收窄（线粗信号被滤掉）。
    var windowScale: Double {
        switch self {
        case .light:  return ContentSpec.Gear.Line.lightWindow
        case .normal: return ContentSpec.Gear.Line.normalWindow
        case .heavy:  return ContentSpec.Gear.Line.heavyWindow
        }
    }

    /// 商店售价（金币）。
    var price: Int {
        switch self {
        case .light:  return ContentSpec.Gear.Line.lightPrice
        case .normal: return ContentSpec.Gear.Line.normalPrice
        case .heavy:  return ContentSpec.Gear.Line.heavyPrice
        }
    }

    /// 存档与商店统一归档 id，前缀 `line.`。
    var itemID: String {
        switch self {
        case .light:  return "line.light"
        case .normal: return "line.normal"
        case .heavy:  return "line.heavy"
        }
    }
}

// MARK: - 浮漂（Bobber）

/// 浮漂三档：小漂吃铅小、动作灵敏；大漂吃铅大、压风抗走水，但漂相偏钝。
/// 灵敏度与抗风性互为取舍——小漂在风里容易被带偏（windResist 低），
/// 大漂靠吃铅把漂身压稳（windResist 高），代价是鱼的轻口动作传不到漂尾。
enum BobberTier: Int, CaseIterable, Identifiable {
    case small = 0, mid, large

    var id: Int { rawValue }

    /// 展示名，吃铅量为固定钓法描述文案。
    var displayName: String {
        switch self {
        case .small: return "吃铅 1.2 g"
        case .mid:   return "吃铅 1.8 g"
        case .large: return "吃铅 2.5 g"
        }
    }

    /// 吃铅量（g）：决定浮漂吃铅配比与坠重表现，不直接参与断线判定。
    var leadG: Double {
        switch self {
        case .small: return ContentSpec.Gear.Bobber.smallLeadG
        case .mid:   return ContentSpec.Gear.Bobber.midLeadG
        case .large: return ContentSpec.Gear.Bobber.largeLeadG
        }
    }

    /// 灵敏度系数：>1 漂相放大约束提竿窗口；<1 动作被大漂吃铅压住。
    var sensitivity: Double {
        switch self {
        case .small: return ContentSpec.Gear.Bobber.smallSens
        case .mid:   return ContentSpec.Gear.Bobber.midSens
        case .large: return ContentSpec.Gear.Bobber.largeSens
        }
    }

    /// 抗风系数：越大越能压住风浪与走水，0.60 小风适用、1.00 大风稳漂。
    var windResist: Double {
        switch self {
        case .small: return ContentSpec.Gear.Bobber.smallWind
        case .mid:   return ContentSpec.Gear.Bobber.midWind
        case .large: return ContentSpec.Gear.Bobber.largeWind
        }
    }

    /// 商店售价（金币）。
    var price: Int {
        switch self {
        case .small: return ContentSpec.Gear.Bobber.smallPrice
        case .mid:   return ContentSpec.Gear.Bobber.midPrice
        case .large: return ContentSpec.Gear.Bobber.largePrice
        }
    }

    /// 存档与商店统一归档 id，前缀 `bobber.`。
    var itemID: String {
        switch self {
        case .small: return "bobber.small"
        case .mid:   return "bobber.mid"
        case .large: return "bobber.large"
        }
    }
}

// MARK: - 当前装备组合

/// 玩家身上同时穿戴的竿/线/漂三件套。纯值类型，不持有存档状态。
struct GearLoadout: Equatable {
    var rod: RodTier
    var line: LineTier
    var bobber: BobberTier

    /// 新手初始套装：入门竿 + 细线 + 小漂，休闲塘稳定上鱼的基准配置。
    static let newbie = GearLoadout(rod: .entry, line: .light, bobber: .small)

    /// 组合真口窗口系数：线径决定信号清晰度，浮漂决定动作放大，
    /// 两者相乘后再与水域窗口系数、调参窗口系数共同作用于提竿窗口。
    var windowScale: Double { line.windowScale * bobber.sensitivity }

    /// 抛投距离（米），只取决于竿。
    var castDistanceM: Double { rod.castM }

    /// 控鱼力量系数，只取决于竿。
    var fightPower: Double { rod.power }

    /// 断线阈值（kg）：竿身与线组拉力取小者。线组通常先到极限，
    /// 所以阈值主要由线档决定，竿身高拉力不代表粗线也安全。
    var breakThresholdKg: Double { min(rod.breakKg, line.tensionKg) }

    /// 抗风系数，只取决于浮漂。
    var windResistance: Double { bobber.windResist }

    /// 三件套合计售价（金币）。
    var totalPrice: Int { rod.price + line.price + bobber.price }

    /// 商店预览：按归档 id 替换对应档位，返回新组合；
    /// 未知 id（不属于本三线九件）返回 `nil`，由调用方提示无效商品。
    func replacing(itemID: String) -> GearLoadout? {
        if let tier = RodTier.allCases.first(where: { $0.itemID == itemID }) {
            var copy = self
            copy.rod = tier
            return copy
        }
        if let tier = LineTier.allCases.first(where: { $0.itemID == itemID }) {
            var copy = self
            copy.line = tier
            return copy
        }
        if let tier = BobberTier.allCases.first(where: { $0.itemID == itemID }) {
            var copy = self
            copy.bobber = tier
            return copy
        }
        return nil
    }
}

// MARK: - 纯数值计算

/// 装备相关的纯函数计算，不持有状态、不读取随机数，便于确定性单测。
enum GearMath {

    /// 断线概率（0…1）。
    ///
    /// 公式（契约唯一口径）：
    /// - 鱼重未超阈值（`excess ≤ 0`）：保留 2% 基础风险（自然切线、挂底等不可控因素）；
    /// - 超出阈值后：按超出量占阈值的比例线性放大，放大倍率 1.5，概率上限 0.90，
    ///   避免出现"必死"的绝望档位，给遛鱼手法留出空间。
    static func breakChance(fishWeightKg: Double, thresholdKg: Double) -> Double {
        let excess = fishWeightKg - thresholdKg
        guard excess > 0 else { return 0.02 }
        let scaled = 0.02 + (excess / thresholdKg) * 1.5
        return min(0.90, scaled)
    }

    /// 全装备总价（9 件：竿 3 + 线 3 + 漂 3），供商店与存档做资产估值校验。
    static var totalGearCost: Int {
        RodTier.allCases.reduce(0) { $0 + $1.price }
        + LineTier.allCases.reduce(0) { $0 + $1.price }
        + BobberTier.allCases.reduce(0) { $0 + $1.price }
    }

    /// 从当前金币 `coins` 攒到目标 `target` 需要的局数（向上取整估算）。
    /// - 已达标：返回 0；
    /// - 每局收益 `coinsPerRound ≤ 0`：无法靠对局积累，返回 `Int.max` 作保护，
    ///   避免除零或负收益被误判为"一局即可"。
    static func roundsToAfford(coins: Int, target: Int, coinsPerRound: Double) -> Int {
        let remaining = target - coins
        guard remaining > 0 else { return 0 }
        guard coinsPerRound > 0 else { return Int.max }
        let rounds = ceil(Double(remaining) / coinsPerRound)
        return Int(rounds)
    }
}

// MARK: - 装备目录

/// 九件装备的归档 id 目录，供商店清单、存档校验与 `replacing` 反查使用。
enum GearCatalog {
    /// 顺序：竿三档 → 线三档 → 漂三档，共 9 条。
    static let allItemIDs: [String] =
        RodTier.allCases.map { $0.itemID }
        + LineTier.allCases.map { $0.itemID }
        + BobberTier.allCases.map { $0.itemID }
}
