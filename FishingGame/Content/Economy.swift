import Foundation

// MARK: - R5 D 段：经济纯逻辑层
//
// 售价 / 任务奖励 / 负担能力 / 攒钱局数均为纯函数，不读存档、不依赖当前时间。
// 数值唯一来源：`ContentSpec.Economy.*` 与 `ContentSpec.Gear.*`；装备总价引用
// B 段 `GearMath.totalGearCost`（九件价格仍全部取自 ContentSpec.Gear）。

/// 鱼获出售与任务奖励的确定性计算引擎。
enum EconomyEngine {

    // MARK: - 售价

    /// 鱼获售价 = 重量(kg) × 鱼种系数 × 稀有加成，向下取整，最低 1 金币。
    /// 重量 ≤ 0 时按兜底价 1 返回，避免零重量 / 负重量产出 0 或负值。
    static func sellPrice(
        weightKg: Double,
        species: VisualSpec.FishSpecies,
        rarity: Rarity
    ) -> Int {
        guard weightKg > 0 else { return 1 }
        let raw = weightKg * speciesCoefficient(species) * rarity.multiplier
        let floored = Int(raw.rounded(.down))
        return max(1, floored)
    }

    /// 鱼种每公斤售价系数（来自 `ContentSpec.Economy`）。
    private static func speciesCoefficient(_ species: VisualSpec.FishSpecies) -> Double {
        switch species {
        case .crucian: ContentSpec.Economy.priceCrucian
        case .carp: ContentSpec.Economy.priceCarp
        case .grass: ContentSpec.Economy.priceGrass
        case .black: ContentSpec.Economy.priceBlack
        }
    }

    // MARK: - 任务奖励

    /// 任务基础奖励：按难度档位在 `[taskRewardMin, taskRewardMax]` 内确定性递增。
    /// 档位顺序与 `DailyTaskKind.allCases` 一致：累计 → 指定鱼种 → 限时。
    static func taskReward(kind: DailyTaskKind, index: Int) -> Int {
        // 注意：不要用 min / max 作局部变量名，否则会遮蔽 Swift 的同名函数。
        let lowBound = ContentSpec.Economy.taskRewardMin
        let highBound = ContentSpec.Economy.taskRewardMax
        let count = DailyTaskKind.allCases.count
        let tier = Swift.max(0, Swift.min(index, count - 1))
        let fraction = Double(tier) / Double(Swift.max(1, count - 1))
        let value = lowBound + Int((Double(highBound - lowBound) * fraction).rounded())
        return Swift.min(highBound, Swift.max(lowBound, value))
    }

    // MARK: - 负担能力

    /// 现有金币是否够买指定价格。
    static func canAfford(coins: Int, price: Int) -> Bool {
        coins >= price
    }

    /// 从当前金币 `coins` 攒到目标 `target` 需要的局数（向上取整估算）。
    /// - 已达标：返回 0；
    /// - 每局收益 `coinsPerRound ≤ 0`：无法靠对局积累，返回 `Int.max` 作保护，
    ///   避免除零或负收益被误判为「一局即可」。
    static func roundsToAfford(coins: Int, target: Int, coinsPerRound: Double) -> Int {
        let remaining = target - coins
        guard remaining > 0 else { return 0 }
        guard coinsPerRound > 0 else { return .max }
        let rounds = ceil(Double(remaining) / coinsPerRound)
        return Int(rounds)
    }
}

/// 长线经济曲线估算模型。
///
/// 注意：以下收入与局数均为**模型估算，非实测**——基于固定的典型钓获假设推导，
/// 用于校验成长曲线红线（首件装备 ≤3 局、全解锁 ≥25 局），不代表真实对局产出。
enum EconomyModel {

    // MARK: 典型一局钓获假设（休闲塘，普通稀有度）

    /// 一局鲫鱼尾数。
    static let typicalCrucianCount = 6
    /// 单尾鲫鱼重量（kg）。
    static let typicalCrucianWeightKg = 0.25
    /// 一局鲤鱼尾数。
    static let typicalCarpCount = 1
    /// 单尾鲤鱼重量（kg）。
    static let typicalCarpWeightKg = 1.20

    /// 清完当日 3 条任务所需局数（任务奖励按此摊销到每局）。
    static let taskRoundsPerDay = 3

    /// 鱼获售金 / 局（确定性估算）。
    ///
    /// 算式：6 × 0.25kg × 30.00 × 1.00（鲫）＋ 1 × 1.20kg × 45.00 × 1.00（鲤）
    /// ＝ 45.0 ＋ 54.0 ＝ 99.0 金币/局。
    static func typicalRoundCatchCoins() -> Double {
        let crucian = Double(typicalCrucianCount) * typicalCrucianWeightKg
            * ContentSpec.Economy.priceCrucian * ContentSpec.Economy.rarityNormal
        let carp = Double(typicalCarpCount) * typicalCarpWeightKg
            * ContentSpec.Economy.priceCarp * ContentSpec.Economy.rarityNormal
        return crucian + carp
    }

    /// 任务奖励摊销 / 局（确定性估算）。
    ///
    /// 算式：日任务基础奖励 80 ＋ 140 ＋ 200 ＝ 420，按 `taskRoundsPerDay` 局清完
    /// 摊销 → 140.0 金币/局。
    static func typicalRoundTaskCoins() -> Double {
        let dailyTotal = EconomyEngine.taskReward(kind: .catchCount, index: 0)
            + EconomyEngine.taskReward(kind: .targetSpecies, index: 1)
            + EconomyEngine.taskReward(kind: .timedCatch, index: 2)
        return Double(dailyTotal) / Double(taskRoundsPerDay)
    }

    /// 典型一局总收入（模型估算，非实测）：99.0 ＋ 140.0 ＝ 239.0 金币/局。
    static var typicalRoundCoins: Double {
        typicalRoundCatchCoins() + typicalRoundTaskCoins()
    }

    // MARK: 装备成本（引用 B 段；价格全部来自 ContentSpec.Gear）

    /// 九件装备中最便宜一档价格（竿 / 线 / 漂各三档，逐项取最小）。
    static var cheapestGearPrice: Int {
        let prices = [
            ContentSpec.Gear.Rod.entryPrice,
            ContentSpec.Gear.Rod.midPrice,
            ContentSpec.Gear.Rod.topPrice,
            ContentSpec.Gear.Line.lightPrice,
            ContentSpec.Gear.Line.normalPrice,
            ContentSpec.Gear.Line.heavyPrice,
            ContentSpec.Gear.Bobber.smallPrice,
            ContentSpec.Gear.Bobber.midPrice,
            ContentSpec.Gear.Bobber.largePrice
        ]
        return prices.min() ?? 0
    }

    /// 全装备总价（九件）。
    ///
    /// 引用 B 段 `GearMath.totalGearCost`；若 B 未就绪，等价本地求和为
    /// 竿 600＋1600＋3200 ＋ 线 600＋1200＋2400 ＋ 漂 700＋1500＋2800 ＝ 14600。
    static var totalGearCost: Int {
        GearMath.totalGearCost
    }

    /// 攒到首件装备需要的局数（模型估算，非实测）。
    static var roundsToFirstGear: Int {
        EconomyEngine.roundsToAfford(
            coins: 0,
            target: cheapestGearPrice,
            coinsPerRound: typicalRoundCoins
        )
    }

    /// 攒完全部九件装备需要的局数（模型估算，非实测）。
    static var roundsToAllGear: Int {
        EconomyEngine.roundsToAfford(
            coins: 0,
            target: totalGearCost,
            coinsPerRound: typicalRoundCoins
        )
    }
}
