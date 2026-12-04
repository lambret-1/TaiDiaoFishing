import Foundation

// MARK: - 学习资料分类

/// 知识库四大分类；rawValue 即持久化与检索 id，displayName 给中文展示名。
enum LearningCategory: String, CaseIterable, Identifiable, Codable {
    case floatBasics = "floatBasics"
    case tuning
    case gear
    case field

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .floatBasics: return "漂相篇"
        case .tuning: return "调漂篇"
        case .gear: return "装备篇"
        case .field: return "实战篇"
        }
    }
}

// MARK: - 图解标识

/// 文章配图标识：UI 层按该标识用 SF Symbols 或矢量绘制图解，不依赖位图资源。
enum LearningDiagram: String, CaseIterable, Identifiable, Codable {
    case floatOverview
    case dunKou
    case dingPiao
    case yiPiao
    case heiPiao
    case fakeTrio
    case tuneFourTwo
    case tuneVsFishEyes
    case leadVsSensitivity
    case lineRig
    case rodStiffness
    case baitChum
    case speciesHabits
    case strikeTiming
    case fightLine

    var id: String { rawValue }
}

// MARK: - 关联跳转

/// 详情页「去设置 / 开一局」入口标识；nil 表示该篇不挂跳转。
enum LearningRelated: String, CaseIterable, Identifiable, Codable {
    case tuningSettings
    case qualitySettings
    case startFishing

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .tuningSettings: return "去调漂设置"
        case .qualitySettings: return "去画质设置"
        case .startFishing: return "开一局"
        }
    }
}

// MARK: - 文章模型

/// 学习资料文章：目录出厂固定，正文与要点为纯文案，不参与游戏判定。
struct LearningArticle: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let category: LearningCategory
    /// 一句话结论。
    let conclusion: String
    /// 正文，200…400 个汉字。
    let body: String
    /// 要点，3…5 条。
    let points: [String]
    /// 常见错误，2…3 条。
    let mistakes: [String]
    let diagram: LearningDiagram
    let related: LearningRelated?
    let keywords: [String]
}

// MARK: - 目录

enum LearningCatalog {

    /// 固定 14 篇；顺序即列表展示顺序。
    static let all: [LearningArticle] = [
        // MARK: 漂相篇

        LearningArticle(
            id: "learn.float.overview",
            title: "漂相总览：真口与假口",
            category: .floatBasics,
            conclusion: "真口四种果断提竿，假口三种稳住不提。",
            body: """
            浮漂动作分成真口与假口两类。真口是鱼把饵吸进嘴之后带动线组产生的动作，在真口窗口内提竿才有中鱼机会；试探性动作是鱼在饵外试探、蹭线或杂鱼闹窝造成的动作，此时提竿只会空竿。

            真口共有四种：顿口短促有力下沉，顶漂向上送标，移漂横向走漂，黑漂整体没入水下。

            试探性动作共有三种：轻点轻触试探，连点反复啄食，乱口上下乱窜。看漂的顺序是先分清类别，再对照真口窗口决定提竿时机。动作幅度、持续时间和漂尾走向是判断依据，不要见到漂动就抬竿。试探动作两次之间留有回位间隙，真口动作一次到位且有分量，稳住竿饵等待下一轮清晰信号。
            """,
            points: [
                "真口四种：顿口、顶漂、移漂、黑漂",
                "试探性动作三种：轻点、连点、乱口",
                "先分真假类别，再看真口窗口提竿",
                "试探动作之间留有漂尾回位间隙"
            ],
            mistakes: [
                "见到漂动就抬竿",
                "把连点当作真口提竿",
                "黑漂一定代表中大物"
            ],
            diagram: .floatOverview,
            related: nil,
            keywords: ["真口", "假口", "顿口", "顶漂", "移漂", "黑漂", "轻点", "连点", "乱口"]
        ),

        LearningArticle(
            id: "learn.float.dip",
            title: "顿口：最干脆的正口",
            category: .floatBasics,
            conclusion: "短促有力的下沉就是顿口，是最标准的正口信号。",
            body: """
            顿口是鱼吸饵入口瞬间漂尾出现的短促下沉，也是最标准的正口信号。鱼把饵吸进嘴的一刹那，线组向下一坠，漂尾一顿即收，动作干脆、方向明确，没有反复起伏。

            幅度口径与游戏判定一致：小鱼口下沉约 1.25 目，大鱼口下沉约 1.0 目。顿口出现后，提竿窗口以真口窗口为准，窗口内抖腕刺鱼即可，迟疑会错过入口时机。

            区分顿口与轻点：轻点幅度更小、动作轻触即回，并且会反复出现；顿口一次下沉到位，力量感足。见到顿口不要犹豫，也不要抡臂猛提，短促抖腕把钩刺牢即可，发力过猛容易劈线或拉豁鱼嘴。
            """,
            points: [
                "顿口下沉短促有力，一次到位",
                "小鱼口下沉约 1.25 目，大鱼口约 1.0 目",
                "窗口内抖腕刺鱼，不迟疑",
                "轻点轻触即回，与顿口分量不同"
            ],
            mistakes: [
                "顿口出现后迟疑错过窗口",
                "把轻点误判成顿口",
                "抡臂猛提导致劈线"
            ],
            diagram: .dunKou,
            related: nil,
            keywords: ["顿口", "正口", "下沉", "提竿窗口", "刺鱼"]
        ),

        LearningArticle(
            id: "learn.float.rise",
            title: "顶漂：大鱼送标",
            category: .floatBasics,
            conclusion: "漂尾向上送标多为大鱼就饵，送起后及时提竿。",
            body: """
            顶漂是漂尾被鱼向上托起的信号，多由吞饵后抬头离底的大鱼送出。鱼把饵吃进嘴后抬头起身，铅坠与线组被放松，漂尾失去下压重量便缓缓上送，动作连续且有分量。

            幅度口径：小鱼口上送约 1.2 目，大鱼口上送约 1.8 目。送标过程中漂身角度平稳，没有左右乱晃。顶漂出现后应及时提竿，不要继续等待黑漂；送标到位的阶段就是鱼含饵最稳的阶段，错过后鱼吐饵离场，漂相会回落到静止。

            区分顶漂与轻点：顶漂是整支漂身持续上送，方向单一向上；轻点只是小幅起伏，轻触即回。提竿时顺势向上带线，保持竿身角度，把鱼牵出窝子再慢慢遛控。
            """,
            points: [
                "顶漂为向上送标，大鱼抬头离底送出",
                "小鱼口上送约 1.2 目，大鱼口约 1.8 目",
                "送标到位即提竿，不等黑漂",
                "顶漂连续上送，轻点小幅起伏即回"
            ],
            mistakes: [
                "见到顶漂继续死等黑漂",
                "把轻点起伏误判为顶漂",
                "提竿后松线导致鱼脱钩"
            ],
            diagram: .dingPiao,
            related: nil,
            keywords: ["顶漂", "送标", "大鱼", "上送", "提竿"]
        ),

        LearningArticle(
            id: "learn.float.drift",
            title: "移漂：走漂与斜拉",
            category: .floatBasics,
            conclusion: "漂身横向移动是鱼含饵游开，斜拉走漂要及时跟线提竿。",
            body: """
            移漂是漂身横向移动的信号，对应鱼含饵之后向侧方游动。鱼吸饵入口没有原地停留，而是叼着饵游向旁边，线组被横向带动，漂尾一边小幅下沉一边斜向走漂。

            幅度口径：横向位移约 24 至 60 pt，伴随约 0.3 目下沉。见到移漂要及时跟线提竿，提竿方向顺着漂走的方向带，避免线组松垮造成空竿。

            需要区分走水与移漂：走水是风浪或水流推动漂身匀速平移，方向稳定、没有加速；移漂是鱼带动的斜拉，起步后有明显加速和拐弯。横移途中若漂身突然停顿回位，多为试探动作，先稳住竿身，观察下一轮信号再决定是否提竿。
            """,
            points: [
                "移漂为横向斜拉，鱼含饵游向侧方",
                "横向位移约 24 至 60 pt，伴随约 0.3 目下沉",
                "提竿顺着漂向带线，防止线组松垮",
                "走水匀速平移，移漂起步后加速拐弯"
            ],
            mistakes: [
                "把水流走水误当成移漂提竿",
                "移漂时线组放松导致空竿",
                "停顿回位的试探动作也跟着抬竿"
            ],
            diagram: .yiPiao,
            related: nil,
            keywords: ["移漂", "走漂", "斜拉", "横移", "跟线"]
        ),

        LearningArticle(
            id: "learn.float.black",
            title: "黑漂：最猛也最险",
            category: .floatBasics,
            conclusion: "漂尾整体没入水下即为黑漂，提竿要快，同时防范杂鱼抢食。",
            body: """
            黑漂是漂尾整体没入水下的信号，下沉幅度约 3.0 目，动作最猛、视觉冲击最强。鱼深吸大饵或抢食逃窜时把漂身直接拖入水中，提竿要快，窗口内果断刺鱼。

            黑漂并不只属于大鱼，小杂鱼抢食同样会拉出黑漂；钓目越大，黑漂拉漂速度越慢，动作到来的节奏也随之放缓。见到黑漂后不要等漂再次浮起，漂没入水面的当下就是提竿时机。

            中鱼之后先立竿保持角度，凭竿身弹力卸去冲力，再牵线遛鱼。若鱼体偏大，不要硬拔，跟随鱼的游向逐步消耗体力；抄网到位前保持线组绷紧，避免鱼在岸边翻肚脱钩。
            """,
            points: [
                "黑漂整体没入水下，下沉约 3.0 目",
                "漂没入水面当下即提竿，不等浮起",
                "钓目越大，黑漂拉漂速度越慢",
                "中鱼后立竿卸力，牵线遛鱼不硬拔"
            ],
            mistakes: [
                "黑漂后等待漂身再次浮起",
                "认定黑漂必中大物而放松遛鱼",
                "大鱼中钩后硬拔导致断线"
            ],
            diagram: .heiPiao,
            related: nil,
            keywords: ["黑漂", "没入水下", "提竿", "遛鱼", "钓目"]
        ),

        LearningArticle(
            id: "learn.float.fake",
            title: "假口三兄弟：轻点·连点·乱口",
            category: .floatBasics,
            conclusion: "轻点、连点、乱口都是试探性假口，稳住不提，等真口出现。",
            body: """
            轻点、连点、乱口合称假口三兄弟，都是试探性动作，稳住不提，等待真口出现。

            轻点是鱼在饵外轻触试探，下沉约 0.25 目，动作轻触即回；连点是啄食加深，下沉约 0.35 目，反复点动；乱口是杂鱼闹窝，漂尾上下乱窜，叠加约 0.35 目的抖动幅度，方向杂乱没有规律。

            假口单次动作时长在 0.10 至 0.15 秒之间，两次动作之间留 0.25 至 0.60 秒间隙，漂尾回位后再出现下一次动作。调钓偏钝时假口幅度同样被压小，更要耐住性子。

            遇到假口不要抬竿、不要抖饵惊窝，保持竿饵稳定，等真口动作出现后再提竿。连续乱口说明窝子杂鱼密集，可调整饵料状态或换钓位避开闹窝时段。
            """,
            points: [
                "轻点下沉约 0.25 目，轻触即回",
                "连点下沉约 0.35 目，反复点动",
                "乱口叠加约 0.35 目抖动，杂鱼闹窝",
                "假口单次 0.10 至 0.15 秒，间隙 0.25 至 0.60 秒"
            ],
            mistakes: [
                "见到轻点连点就抬竿",
                "乱口阶段频繁抖饵惊窝",
                "把试探动作当成入口信号"
            ],
            diagram: .fakeTrio,
            related: nil,
            keywords: ["轻点", "连点", "乱口", "假口", "杂鱼闹窝"]
        ),

        // MARK: 调漂篇

        LearningArticle(
            id: "learn.tuning.fourTwo",
            title: "调四钓二入门",
            category: .tuning,
            conclusion: "空钩调四目、挂饵钓二目，是休闲塘上手的标准调钓基线。",
            body: """
            调四钓二是台钓入门的标准调钓基线：空钩半水调漂露出四目，挂饵找底之后静止露出二目。默认档位下调目、钓目两项系数均为 1.0，手感与幅度都处于基准状态，适合休闲塘上手练习。

            调目取值区间为 1 至 8 目，钓目取值区间为 0 至 8 目。露目指静止时漂尾露出水面的目数，静止露目即钓目对应的目数，平水时钓目为 0。

            先空钩半水修剪铅皮调出调目，再挂双饵上推漂座找到底，使静止露目落到钓目。新手从调四钓二起步，鱼口轻就往灵处微调，杂鱼闹窝就往钝处微调，每次只改一目，对照漂相变化熟悉手感。
            """,
            points: [
                "空钩半水调四目，挂饵找底钓二目",
                "调目区间 1 至 8 目，钓目区间 0 至 8 目",
                "静止露目即钓目对应的目数",
                "每次只改一目，对照漂相熟悉手感"
            ],
            mistakes: [
                "挂着饵找底就定调目",
                "一次连调多目导致灵钝失控",
                "不看露目只凭感觉调漂"
            ],
            diagram: .tuneFourTwo,
            related: .tuningSettings,
            keywords: ["调四钓二", "调目", "钓目", "露目", "找底"]
        ),

        LearningArticle(
            id: "learn.tuning.eyes",
            title: "调目与钓目的关系",
            category: .tuning,
            conclusion: "调目越高越钝、窗口越短；钓目相对调目越大越钝，真口幅度变小、黑漂更慢。",
            body: """
            调目与钓目共同决定整套线组的灵钝。调目越高越钝：单目承载浮力变大，鱼吸饵需要更大吸力才动漂，真口窗口随之变短，窗口系数区间为 0.80 至 1.16。

            钓目相对调目越大越钝：子线在水底弯曲增多，真口幅度变小，黑漂拉漂速度变慢，幅度系数区间为 0.65 至 1.20，黑漂速度系数区间为 0.85 至 1.20。露目随钓目静止显示，钓目越高，静止露出的目数越多。

            调钓偏灵时信号快、轻口可见，但假口也更容易传到漂尾；调钓偏钝时抗小鱼能力强，真口动作被压小，需要留更多提竿余量。抓轻口往灵处调，守大鱼抗杂鱼往钝处调，调整后连续观察若干竿再决定是否继续改动。
            """,
            points: [
                "调目越高越钝，真口窗口越短",
                "钓目相对调目越大越钝，真口幅度变小",
                "钓目越大，黑漂拉漂速度越慢",
                "露目随钓目静止显示，抓轻口调灵、守大鱼调钝"
            ],
            mistakes: [
                "以为调高目更灵敏",
                "钓目越大越灵",
                "调钝之后仍按灵档节奏抢提竿"
            ],
            diagram: .tuneVsFishEyes,
            related: .tuningSettings,
            keywords: ["调目", "钓目", "露目", "灵敏度", "窗口", "钝感"]
        ),

        LearningArticle(
            id: "learn.tuning.lead",
            title: "吃铅与灵敏度",
            category: .tuning,
            conclusion: "吃铅越大浮漂越稳、抗风越强，但灵敏度越低、动作越钝。",
            body: """
            吃铅是浮漂平衡铅坠所需的重量，它与灵敏度互为取舍：吃铅越大，漂身压得越稳、抗风抗走水越强，但灵敏度越低，轻口动作被大铅压在水下传不到漂尾，漂相偏钝。

            三档浮漂口径与装备表一致：小漂吃铅 1.2 g，灵敏度 1.15，抗风系数 0.60；中漂吃铅 1.8 g，灵敏度 1.00，抗风系数 0.80；大漂吃铅 2.5 g，灵敏度 0.85，抗风系数 1.00。

            静水、轻口、小鱼为主的钓场选小漂，动作放大、窗口更长；起风、走水、守大鱼选大漂，稳漂优先。轻口鱼吸饵力度小，小漂能把微弱吸口放大成可见动作；大漂压风的代价是这些轻口被滤掉，选漂先看当天风浪与目标鱼口轻重。换漂之后调目要重新匹配，吃铅改变会改变铅坠配比，原有调目不能直接沿用。
            """,
            points: [
                "吃铅越大越稳、抗风越强，灵敏度越低",
                "小漂 1.2 g / 灵敏度 1.15，中漂 1.8 g / 1.00，大漂 2.5 g / 0.85",
                "静水轻口选小漂，风大走水选大漂",
                "换漂后重新匹配调目"
            ],
            mistakes: [
                "风大走水仍用小漂导致漂身被带偏",
                "轻口钓场用大漂压掉动作",
                "换漂后沿用旧调目不重新找底"
            ],
            diagram: .leadVsSensitivity,
            related: .tuningSettings,
            keywords: ["吃铅", "灵敏度", "抗风", "浮漂", "调目"]
        ),

        // MARK: 装备篇

        LearningArticle(
            id: "learn.gear.rig",
            title: "线组搭配：主线·子线·钩",
            category: .gear,
            conclusion: "主线承力、子线隐蔽切细、鱼钩对口选号，整组拉力以线档为准。",
            body: """
            线组由主线、子线和鱼钩组成。主线负责承力与抛投，子线负责隐蔽与缓冲，鱼钩按鱼种嘴型选号；整组拉力安全阈值以线组拉力为主，竿身断力只作参考。

            三档线组静拉力口径：细线 2.2 kg，窗口系数 1.08，信号清晰；中线 3.4 kg，窗口系数 1.00；粗线 4.6 kg，窗口系数 0.94，拉力强但会滤掉轻微动作。主线号数略粗于子线，子线留长一些形成缓冲，中大鱼时先断子线保护主线与竿身。

            鱼钩搭配：鲫鱼嘴小用细条窄钩门，鲤鱼、草鱼嘴宽用宽钩门钩。断线阈值取竿断力与线拉力两者较小者，线档通常先到极限，高档竿配细线依然有断线风险，选线要对照目标鱼体重量。
            """,
            points: [
                "主线承力，子线隐蔽缓冲，鱼钩按嘴型选号",
                "细线 2.2 kg / 窗口 1.08，中线 3.4 kg / 1.00，粗线 4.6 kg / 0.94",
                "主线粗于子线，中大鱼先断子线护主线",
                "断线阈值取竿断力与线拉力较小者"
            ],
            mistakes: [
                "以为高档竿配细线就不会断线",
                "子线与主线同号甚至更粗",
                "钩门大小与鱼种嘴型不匹配"
            ],
            diagram: .lineRig,
            related: nil,
            keywords: ["主线", "子线", "鱼钩", "拉力", "线组", "阈值"]
        ),

        LearningArticle(
            id: "learn.gear.rod",
            title: "竿的硬度与控鱼",
            category: .gear,
            conclusion: "硬竿回鱼快抛距远，但瞬时冲量更大；控鱼靠溜牵，不靠硬拔。",
            body: """
            竿的硬度由调性决定：调性数字越小竿身越硬，19 调最挺，28 调居中，37 调最软。硬竿回鱼快、抛投距离远，但中鱼时线组承受的瞬时冲量更大；软竿护线缓冲好，回鱼节奏偏慢。

            三档竿口径：入门竿抛距 8 m，断竿参考 5.0 kg；中档竿抛距 11 m，断竿参考 6.5 kg；顶级竿抛距 14 m，断竿参考 8.0 kg。竿身越长抛投落点越远，竿体自重与腰力要求也随之提高。抛距只取决于竿长，真正决定拉力安全的是线组。

            中鱼后立竿牵线，借助竿身弹力卸去冲力，不要把竿子弓成死直。硬竿顶鱼时注意线组角度，冲量集中时适当放竿缓冲；软竿顺着鱼游向遛控，等鱼体力耗尽再领向岸边。控鱼核心是牵与耗，不是硬拔。
            """,
            points: [
                "19 调最硬，28 调居中，37 调最软",
                "抛距 8 / 11 / 14 m，断竿参考 5.0 / 6.5 / 8.0 kg",
                "硬竿回鱼快但瞬时冲量更大，软竿护线",
                "中鱼立竿牵线，靠弹力卸力遛控"
            ],
            mistakes: [
                "中鱼后把竿弓成死直硬顶",
                "只看竿身断力忽视线组拉力",
                "硬竿配细线仍硬碰硬拔鱼"
            ],
            diagram: .rodStiffness,
            related: nil,
            keywords: ["竿", "硬度", "调性", "控鱼", "抛距", "遛鱼"]
        ),

        // MARK: 实战篇

        LearningArticle(
            id: "learn.field.bait",
            title: "饵料与打窝（水库必打窝）",
            category: .field,
            conclusion: "塘口可抽窝诱鱼，水库必须打窝聚鱼，窝料投放到钓点后再下竿。",
            body: """
            饵料挂钩对口、窝料聚鱼留鱼。休闲塘鱼口密度高，可抽窝诱鱼；水库水深鱼分散，必须打窝聚鱼，窝料投放到钓点之后再下竿，未打窝时等待时长明显放大，打窝后等待时长按 0.70 系数收敛。

            三水域水深口径：休闲塘 1.2 m，水库 3.0 m，巨物塘 4.0 m。饵料味型按鱼种搭配：鲫鱼腥香兼顾，鲤草偏谷物薯香，青鱼偏螺荤。打窝少量多次，一次投太多会把鱼喂饱，窝里有口之后补窝量逐次递减。

            窝点要与钓点一致，抛竿落点稳定在窝料范围内。杂鱼闹窝频繁时，减少雾化类饵料，改用黏饵硬饵，把饵团做小做实，降低中途截口概率；窝子发起来之后保持节奏，不要频繁换饵惊散鱼群。
            """,
            points: [
                "水库必须打窝，打窝后等待时长按 0.70 系数收敛",
                "三水域水深：休闲塘 1.2 m、水库 3.0 m、巨物塘 4.0 m",
                "味型对口：鲫腥香、鲤草谷物薯香、青鱼螺荤",
                "打窝少量多次，补窝量逐次递减"
            ],
            mistakes: [
                "水库不打窝干等鱼进窝",
                "一次打窝过量把鱼喂饱",
                "杂鱼闹窝时仍用高雾化饵团"
            ],
            diagram: .baitChum,
            related: nil,
            keywords: ["饵料", "打窝", "水库", "窝料", "味型", "诱鱼"]
        ),

        LearningArticle(
            id: "learn.field.species",
            title: "四种鱼习性（鲫/鲤/草/青）",
            category: .field,
            conclusion: "鲫口轻聚群、鲤谨慎贴底、草中上层吃草、青力大沉底，按习性配饵配线。",
            body: """
            游戏内四种鱼各有习性，配饵、配线与看漂思路都要跟着习性走。鲫鱼口轻、聚群活动，吸饵动作幅度小，适合细线小钩抓轻口；鲤鱼谨慎贴底拱食，就饵前反复试探，漂相偏墨迹；草鱼多在中上层追逐草饵，截口活跃；青鱼力大沉底，中钩之后冲劲足，需要预留遛鱼空间。

            鲫鱼喜聚在近岸草边与坎位，鲤鱼贴底巡游找食，草鱼追着草层活动，青鱼多在深水底栖。鱼种权重按水域独立归一：休闲塘鲫 0.70、鲤 0.25、草 0.05；水库鲤 0.45、草 0.30、鲫 0.20、青 0.05；巨物塘青 0.50、草 0.30、鲤 0.20。

            对应策略：休闲塘抓轻口快频率，水库守鲤草，巨物塘提前把线组拉力与遛鱼空间留足。识别目标鱼之后再调整饵料味型与线组粗细，避免一套配置钓全水域。
            """,
            points: [
                "鲫口轻聚群，细线小钩抓轻口",
                "鲤谨慎贴底反复试探，草中上层截口，青力大沉底",
                "权重：休闲塘鲫 0.70，水库鲤 0.45，巨物塘青 0.50",
                "按水域目标鱼调整味型与线组粗细"
            ],
            mistakes: [
                "一套线组饵料钓遍四种鱼",
                "钓青鱼不预留遛鱼空间与拉力余量",
                "把鲤鱼试探墨迹当成无口放弃"
            ],
            diagram: .speciesHabits,
            related: nil,
            keywords: ["鲫鱼", "鲤鱼", "草鱼", "青鱼", "习性", "权重"]
        ),

        LearningArticle(
            id: "learn.field.strike",
            title: "提竿时机与力度 · 遛鱼与断线预防",
            category: .field,
            conclusion: "真口窗口内抖腕提竿刺鱼，中鱼后牵线遛鱼，超阈值风险随超出量线性上升。",
            body: """
            提竿时机卡在真口窗口之内：真口动作出现后，腕部短促抖刺把鱼钩扎牢，不靠抡臂发力。提竿过早鱼未入口，提竿过晚鱼已吐饵，窗口以游戏判定的真口窗口为准。

            中鱼之后进入遛鱼阶段：先立竿保持竿身角度，线组始终绷紧，跟随鱼的游向牵线消耗体力，鱼冲则缓、鱼停则引，逐步把鱼领到岸边。

            断线阈值等于竿断力与线拉力两者的较小者。鱼重未超阈值时保留 2% 基础风险；超出阈值之后，断线概率按超出量占阈值的比例线性放大，概率上限 0.90，给遛鱼手法留出空间。大鱼不硬拔，子线预留缓冲，体力耗尽再抄网；出现持续冲窜时先卸力，不与鱼硬碰。
            """,
            points: [
                "真口窗口内腕部抖刺，不抡臂发力",
                "中鱼立竿绷线，跟随游向牵线耗力",
                "断线阈值 = min（竿断力，线拉力）",
                "超阈值后风险按超出比例线性放大，上限 0.90"
            ],
            mistakes: [
                "提竿过早或过晚错过入口",
                "中鱼后松线让鱼脱钩",
                "大鱼持续冲窜时硬拔硬碰"
            ],
            diagram: .strikeTiming,
            related: .startFishing,
            keywords: ["提竿", "遛鱼", "断线", "力度", "阈值", "刺鱼"]
        )
    ]

    // MARK: - 查询

    /// 按分类过滤，保持目录原有顺序。
    static func articles(in category: LearningCategory) -> [LearningArticle] {
        all.filter { $0.category == category }
    }

    /// 标题 / 结论 / 关键词 / 正文包含即命中；忽略大小写与空白。空串返回全部。
    static func search(_ query: String) -> [LearningArticle] {
        // 局部变量不能与同名函数同形，否则后续调用会被判定为「调用非函数类型」。
        let needle = Self.normalized(query)
        guard !needle.isEmpty else { return all }
        return all.filter { article in
            let haystack = Self.normalized(article.title)
                + Self.normalized(article.conclusion)
                + article.keywords.map { Self.normalized($0) }.joined()
                + Self.normalized(article.body)
            return haystack.contains(needle)
        }
    }

    /// 各分类篇目数。
    static let categoryCounts: [LearningCategory: Int] = {
        var counts: [LearningCategory: Int] = [:]
        for category in LearningCategory.allCases {
            counts[category] = articles(in: category).count
        }
        return counts
    }()

    /// 总篇目数。
    static var totalCount: Int { all.count }

    // MARK: - 归一化

    private static func normalized(_ text: String) -> String {
        text.lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .joined()
    }
}
