import UIKit

/// R5-A：三档钓场水域（休闲塘 / 水库 / 巨物塘）。
///
/// 数值唯一来源是 `ContentSpec.Zone` / `ContentSpec.ZoneWeights`（统筹已锁定，禁止改值）；
/// 本文件只做分档映射、上限夹紧与表现参数汇总，不持有随机数。
/// 选种由 `species(forUnit:)` 纯函数按权重前缀累计完成，同一份 unit 永远得到同一鱼种，
/// 以便确定性单测覆盖边界。
enum WaterZone: String, CaseIterable, Identifiable {
    case pond
    case reservoir
    case giant

    var id: String { rawValue }

    // MARK: - 文案（固定钓法描述，不参与数值计算）

    var displayName: String {
        switch self {
        case .pond:      return "休闲塘"
        case .reservoir: return "水库"
        case .giant:     return "巨物塘"
        }
    }

    var subtitle: String {
        switch self {
        case .pond:
            return "水深 \(String(format: "%.1f", depthM)) m · 鲫鱼为主 · 口快"
        case .reservoir:
            return "水深 \(String(format: "%.1f", depthM)) m · 鲤草为主 · 需打窝"
        case .giant:
            return "水深 \(String(format: "%.1f", depthM)) m · 青鱼为主 · 口滑"
        }
    }

    // MARK: - 水文参数（取值自 ContentSpec，上限在本层夹紧）

    /// 水深（米）：同时驱动水下雾浓度、漂相传导延迟与底质色深。
    var depthM: Double {
        switch self {
        case .pond:      return ContentSpec.Zone.pondDepthM
        case .reservoir: return ContentSpec.Zone.reservoirDepthM
        case .giant:     return ContentSpec.Zone.giantDepthM
        }
    }

    /// 水下雾浓度：与既有 `VisualSpec.FishRender.depthFogMaxBlend` 0.25 上限同口径，
    /// 超出部分夹紧，避免深水雾量越过渲染层已验收的混色边界。
    var underwaterFogDensity: Double {
        let raw: Double
        switch self {
        case .pond:      raw = ContentSpec.Zone.pondFog
        case .reservoir: raw = ContentSpec.Zone.reservoirFog
        case .giant:     raw = ContentSpec.Zone.giantFog
        }
        return Swift.min(raw, Double(VisualSpec.FishRender.depthFogMaxBlend))
    }

    /// 漂相传导延迟（毫秒）：水越深，信号越晚到漂尾；硬上限 80ms（与巨物塘同档）。
    var floatLatencyMs: Double {
        let raw: Double
        switch self {
        case .pond:      raw = ContentSpec.Zone.pondLatencyMs
        case .reservoir: raw = ContentSpec.Zone.reservoirLatencyMs
        case .giant:     raw = ContentSpec.Zone.giantLatencyMs
        }
        return Swift.min(raw, ContentSpec.Zone.giantLatencyMs)
    }

    /// 延迟换算为秒，供 2D / 3D 表现层直接取用。
    var floatLatencySec: Double {
        floatLatencyMs / 1000.0
    }

    /// 真口窗口系数：浅水窗口最宽、巨物塘最窄，后续与装备/调钓系数相乘。
    var windowScale: Double {
        switch self {
        case .pond:      return ContentSpec.Zone.pondWindowScale
        case .reservoir: return ContentSpec.Zone.reservoirWindowScale
        case .giant:     return ContentSpec.Zone.giantWindowScale
        }
    }

    /// 鱼口密度系数：>1 表示窝子更活（等待时长除以该系数），由咬口引擎消费。
    var biteRateScale: Double {
        switch self {
        case .pond:      return ContentSpec.Zone.pondBiteRate
        case .reservoir: return ContentSpec.Zone.reservoirBiteRate
        case .giant:     return ContentSpec.Zone.giantBiteRate
        }
    }

    /// 仅水库需要打窝：未打窝时鱼口稀疏，打窝后等待时长按 `chumIdleScale` 收敛。
    var requiresChum: Bool {
        self == .reservoir
    }

    /// 打窝后的等待时长系数；非水库无打窝概念，取中性基线 1.0。
    var chumIdleScale: Double {
        switch self {
        case .reservoir: return ContentSpec.Zone.reservoirChumIdleScale
        case .pond, .giant: return 1.0
        }
    }

    // MARK: - 底质与水色（表现层配色，随水深加深变暗）

    /// 底质色十六进制：浅水透光好、泥底偏暖褐；深水底泥更暗更冷。
    var bottomHex: UInt32 {
        switch self {
        case .pond:      return 0x6E5C3F
        case .reservoir: return 0x493C2B
        case .giant:     return 0x2A2117
        }
    }

    var bottomUIColor: UIColor {
        VisualColor.ui(bottomHex)
    }

    /// 水色：随水深加深而压暗、偏冷，供水体染色与景深叠加复用。
    private var waterTintHex: UInt32 {
        switch self {
        case .pond:      return 0x4FA3C7
        case .reservoir: return 0x28688F
        case .giant:     return 0x123E60
        }
    }

    var waterTintUIColor: UIColor {
        VisualColor.ui(waterTintHex)
    }

    // MARK: - 鱼种权重与选种

    /// 各档水域的鱼种概率权重（顺序固定：鲫 / 鲤 / 草 / 青），和为 1。
    var speciesWeights: [(species: VisualSpec.FishSpecies, weight: Double)] {
        switch self {
        case .pond:
            return [
                (.crucian, ContentSpec.ZoneWeights.pondCrucian),
                (.carp,    ContentSpec.ZoneWeights.pondCarp),
                (.grass,   ContentSpec.ZoneWeights.pondGrass),
                (.black,   ContentSpec.ZoneWeights.pondBlack),
            ]
        case .reservoir:
            return [
                (.crucian, ContentSpec.ZoneWeights.reservoirCrucian),
                (.carp,    ContentSpec.ZoneWeights.reservoirCarp),
                (.grass,   ContentSpec.ZoneWeights.reservoirGrass),
                (.black,   ContentSpec.ZoneWeights.reservoirBlack),
            ]
        case .giant:
            return [
                (.crucian, ContentSpec.ZoneWeights.giantCrucian),
                (.carp,    ContentSpec.ZoneWeights.giantCarp),
                (.grass,   ContentSpec.ZoneWeights.giantGrass),
                (.black,   ContentSpec.ZoneWeights.giantBlack),
            ]
        }
    }

    /// 权重最高的主力鱼种，用于选场展示与默认推荐。
    var mainSpecies: VisualSpec.FishSpecies {
        switch self {
        case .pond:      return .crucian
        case .reservoir: return .carp
        case .giant:     return .black
        }
    }

    /// 对应难度档：休闲塘新手友好，水库标准节奏，巨物塘大师池。
    var difficulty: Difficulty {
        switch self {
        case .pond:      return .casual
        case .reservoir: return .standard
        case .giant:     return .master
        }
    }

    /// 岸线植被密度（0…1）：浅水浅滩水草丰茂，深水巨物塘植被稀疏，供场景布景取用。
    var vegetationDensity: Double {
        switch self {
        case .pond:      return 1.0
        case .reservoir: return 0.8
        case .giant:     return 0.55
        }
    }

    /// 按权重前缀累计选种的纯函数：`unit ∈ [0,1)` 落在哪段返回哪一档；
    /// 不使用随机数，调用方传入确定性 unit（如装备评分 / 随机种子派生值）即可复现。
    ///
    /// 边界口径：
    /// - 某档权重为 0 时其区间为空，unit 不会落入该档；
    /// - `unit ≥ 累计和`（浮点误差或越界）时回落到最后一个非零权重档；
    /// - 全部权重为 0 时回落 `.crucian`，保证永远有合法鱼种返回。
    func species(forUnit unit: Double) -> VisualSpec.FishSpecies {
        let weights = speciesWeights
        let total = weights.reduce(0.0) { $0 + $1.weight }
        guard total > 0 else { return .crucian }

        var accumulated = 0.0
        for entry in weights {
            accumulated += entry.weight
            if unit < accumulated {
                return entry.species
            }
        }

        // 浮点误差或 unit 越过累计和：取最后一个非零权重档，避免返回零权重鱼种。
        for entry in weights.reversed() where entry.weight > 0 {
            return entry.species
        }
        return .crucian
    }
}

/// 供 2D / 3D 场景复用的水域表现参数（不依赖 SpriteKit / SceneKit），
/// 由 `WaterZone.environment` 汇总，渲染层只读本结构体。
struct ZoneEnvironment: Equatable {
    /// 水下雾浓度（已按 0.25 上限夹紧）
    let fogAlpha: Double
    /// 漂相传导延迟（秒）
    let latencySec: Double
    /// 底质色
    let bottomColor: UIColor
    /// 水体染色
    let waterTint: UIColor
    /// 岸线植被密度（0…1）
    let vegetationDensity: Double
    /// 水深（米）
    let depthM: Double
}

extension WaterZone {
    /// 当前水域对应的表现参数快照，场景初始化与切场时各取一份。
    var environment: ZoneEnvironment {
        ZoneEnvironment(
            fogAlpha: underwaterFogDensity,
            latencySec: floatLatencySec,
            bottomColor: bottomUIColor,
            waterTint: waterTintUIColor,
            vegetationDensity: vegetationDensity,
            depthM: depthM
        )
    }
}
