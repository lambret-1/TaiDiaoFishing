import Foundation

/// R5「内容与长线」数值总表（唯一数值源）。
///
/// 每条常量行尾带 `// PARAM:<id>` 标记，与 `docs/PARAMS.json` 同源，
/// `tools/check_docs.py` 会逐条比对数值，漂移即 CI 失败。
/// 分组：水域 → 鱼种权重 → 装备（竿/线/漂）→ 经济 → 每日任务 → 成就阈值。
enum ContentSpec {

    // MARK: - 水域（三档钓场）

    enum Zone {
        /// 水深（米）：影响水下雾浓度、漂相传导延迟与底质色深。
        static let pondDepthM: Double = 1.2            // PARAM:zone.pond.depthM
        static let reservoirDepthM: Double = 3.0       // PARAM:zone.reservoir.depthM
        static let giantDepthM: Double = 4.0           // PARAM:zone.giant.depthM

        /// 水下雾浓度（与既有 fish.fog.maxBlend 0.25 上限同口径，不得越界）。
        static let pondFog: Double = 0.10              // PARAM:zone.pond.fogDensity
        static let reservoirFog: Double = 0.18         // PARAM:zone.reservoir.fogDensity
        static let giantFog: Double = 0.25             // PARAM:zone.giant.fogDensity

        /// 漂相传导延迟（毫秒）：水越深，信号越晚到漂尾；硬上限 80ms。
        static let pondLatencyMs: Double = 40          // PARAM:zone.pond.latencyMs
        static let reservoirLatencyMs: Double = 60     // PARAM:zone.reservoir.latencyMs
        static let giantLatencyMs: Double = 80         // PARAM:zone.giant.latencyMs

        /// 真口窗口系数：浅水窗口最宽、巨物塘最窄（与装备系数相乘）。
        static let pondWindowScale: Double = 1.15      // PARAM:zone.pond.windowScale
        static let reservoirWindowScale: Double = 1.00 // PARAM:zone.reservoir.windowScale
        static let giantWindowScale: Double = 0.85     // PARAM:zone.giant.windowScale

        /// 鱼口密度系数：>1 表示窝子更活（等待时长除以该系数）。
        static let pondBiteRate: Double = 1.20         // PARAM:zone.pond.biteRateScale
        static let reservoirBiteRate: Double = 1.00    // PARAM:zone.reservoir.biteRateScale
        static let giantBiteRate: Double = 0.80        // PARAM:zone.giant.biteRateScale

        /// 水库必须打窝：未打窝时等待时长放大，打窝后按该系数收敛。
        static let reservoirChumIdleScale: Double = 0.70 // PARAM:zone.reservoir.chumIdleScale
    }

    // MARK: - 鱼种权重（每档水域独立归一，和为 1）

    enum ZoneWeights {
        static let pondCrucian: Double = 0.70          // PARAM:zone.pond.species.crucian
        static let pondCarp: Double = 0.25             // PARAM:zone.pond.species.carp
        static let pondGrass: Double = 0.05            // PARAM:zone.pond.species.grass
        static let pondBlack: Double = 0.00            // PARAM:zone.pond.species.black

        static let reservoirCrucian: Double = 0.20     // PARAM:zone.reservoir.species.crucian
        static let reservoirCarp: Double = 0.45        // PARAM:zone.reservoir.species.carp
        static let reservoirGrass: Double = 0.30       // PARAM:zone.reservoir.species.grass
        static let reservoirBlack: Double = 0.05       // PARAM:zone.reservoir.species.black

        static let giantCrucian: Double = 0.00         // PARAM:zone.giant.species.crucian
        static let giantCarp: Double = 0.20            // PARAM:zone.giant.species.carp
        static let giantGrass: Double = 0.30           // PARAM:zone.giant.species.grass
        static let giantBlack: Double = 0.50           // PARAM:zone.giant.species.black
    }

    // MARK: - 装备（三线各三档）

    enum Gear {

        /// 竿：3.6m/37 调 → 4.5m/28 调 → 5.4m/19 调。抛距越远但控鱼越硬，
        /// 断线阈值同步抬高（真正决定拉力的是线组，见 Gear.Line）。
        enum Rod {
            static let entryCastM: Double = 8.0        // PARAM:gear.rod.entry.castM
            static let entryPower: Double = 0.80       // PARAM:gear.rod.entry.power
            static let entryBreakKg: Double = 5.0      // PARAM:gear.rod.entry.breakKg
            static let entryPrice: Int = 600           // PARAM:gear.rod.entry.price

            static let midCastM: Double = 11.0         // PARAM:gear.rod.mid.castM
            static let midPower: Double = 1.00         // PARAM:gear.rod.mid.power
            static let midBreakKg: Double = 6.5        // PARAM:gear.rod.mid.breakKg
            static let midPrice: Int = 1600            // PARAM:gear.rod.mid.price

            static let topCastM: Double = 14.0         // PARAM:gear.rod.top.castM
            static let topPower: Double = 1.25         // PARAM:gear.rod.top.power
            static let topBreakKg: Double = 8.0        // PARAM:gear.rod.top.breakKg
            static let topPrice: Int = 3200            // PARAM:gear.rod.top.price
        }

        /// 线组：号数越大拉力越强，但细线真口更清楚（窗口更长）。
        enum Line {
            static let lightTensionKg: Double = 2.2    // PARAM:gear.line.light.tensionKg
            static let lightWindow: Double = 1.08      // PARAM:gear.line.light.windowScale
            static let lightPrice: Int = 600           // PARAM:gear.line.light.price

            static let normalTensionKg: Double = 3.4   // PARAM:gear.line.normal.tensionKg
            static let normalWindow: Double = 1.00     // PARAM:gear.line.normal.windowScale
            static let normalPrice: Int = 1200         // PARAM:gear.line.normal.price

            static let heavyTensionKg: Double = 4.6    // PARAM:gear.line.heavy.tensionKg
            static let heavyWindow: Double = 0.94      // PARAM:gear.line.heavy.windowScale
            static let heavyPrice: Int = 2400          // PARAM:gear.line.heavy.price
        }

        /// 浮漂：吃铅越大越稳（抗风强）但越钝（灵敏度低）。
        enum Bobber {
            static let smallLeadG: Double = 1.2        // PARAM:gear.bobber.small.leadG
            static let smallSens: Double = 1.15        // PARAM:gear.bobber.small.sensitivity
            static let smallWind: Double = 0.60        // PARAM:gear.bobber.small.windResist
            static let smallPrice: Int = 700           // PARAM:gear.bobber.small.price

            static let midLeadG: Double = 1.8          // PARAM:gear.bobber.mid.leadG
            static let midSens: Double = 1.00          // PARAM:gear.bobber.mid.sensitivity
            static let midWind: Double = 0.80          // PARAM:gear.bobber.mid.windResist
            static let midPrice: Int = 1500            // PARAM:gear.bobber.mid.price

            static let largeLeadG: Double = 2.5        // PARAM:gear.bobber.large.leadG
            static let largeSens: Double = 0.85        // PARAM:gear.bobber.large.sensitivity
            static let largeWind: Double = 1.00        // PARAM:gear.bobber.large.windResist
            static let largePrice: Int = 2800          // PARAM:gear.bobber.large.price
        }
    }

    // MARK: - 经济

    enum Economy {
        /// 鱼获售价 = 重量(kg) × 鱼种系数 × 稀有加成。
        static let priceCrucian: Double = 30.0         // PARAM:econ.price.crucian
        static let priceCarp: Double = 45.0            // PARAM:econ.price.carp
        static let priceGrass: Double = 60.0           // PARAM:econ.price.grass
        static let priceBlack: Double = 90.0           // PARAM:econ.price.black

        /// 稀有度加成：成体普通 / 稀有（≥3kg 草、青）/ 史诗（≥5kg 青）。
        static let rarityNormal: Double = 1.00         // PARAM:econ.rarity.normal
        static let rarityRare: Double = 1.15           // PARAM:econ.rarity.rare
        static let rarityEpic: Double = 1.35           // PARAM:econ.rarity.epic

        /// 每日任务奖励下限 / 上限。
        static let taskRewardMin: Int = 80             // PARAM:econ.task.rewardMin
        static let taskRewardMax: Int = 200            // PARAM:econ.task.rewardMax

        /// 平衡红线：巨物塘 5kg 以上、顶级套装仍须保留的一次断线概率下限。
        static let balanceTopBreakChance: Double = 0.08 // PARAM:econ.balance.topBreakChance
        /// 平衡红线：新手套装在休闲塘 10 分钟至少上鱼尾数。
        static let balanceNewbieCatches: Int = 3        // PARAM:econ.balance.newbieCatches
    }

    // MARK: - 每日任务

    enum Task {
        static let dailyCount: Int = 3                  // PARAM:task.daily.count
        /// 每日刷新时刻（本地时间整点，凌晨 4 点换日，避免跨零点结算争议）。
        static let resetHour: Int = 4                   // PARAM:task.daily.resetHour
        static let catchCount: Int = 5                  // PARAM:task.catch.count
        static let speciesCount: Int = 1                // PARAM:task.species.count
        static let timedSeconds: Int = 90               // PARAM:task.timed.seconds
        static let timedCount: Int = 3                  // PARAM:task.timed.count
    }

    // MARK: - 成就阈值

    enum Achievement {
        /// 连竿 3 尾。
        static let streakTarget: Int = 3                // PARAM:ach.streak.target
        /// 单尾 5kg。
        static let bigFishKg: Double = 5.0              // PARAM:ach.bigFish.kg
        /// 夜钓时段：20:00–05:00（含跨零点）。
        static let nightStartHour: Int = 20             // PARAM:ach.night.startHour
        static let nightEndHour: Int = 5                // PARAM:ach.night.endHour
        /// 无断线通关：连续若干局不切线。
        static let noBreakRounds: Int = 5               // PARAM:ach.noBreak.rounds
    }
}
