import Foundation
import CoreGraphics

/// 唯一「米制坐标」基准（议题二 V-01）：真实尺寸 → 屏幕点数只走这一条换算路径。
///
/// 规则：
/// 1. 所有节点的物理尺寸从 `Resources/proportion.json` 读取（真实米/毫米），代码不再各写一套 pt 常量。
/// 2. 点换算只由 `ScaleModel` 完成：`pt = 米 × PPU`，线径等细小件有最小可见像素下限。
/// 3. 纵向「水深」受屏幕物理限制按压缩系数呈现（见 docs/PROPORTION-TABLE.md），
///    压缩只作用于水深方向的距离，不改变物体自身尺寸。
///
/// 用户可验证：改 JSON 里的 `lengthM`，浮漂、鱼、线组尺寸同步变化，不需要改 Swift。
struct ProportionTable: Decodable {

    struct PPU: Decodable {
        let base: Double
        let min: Double
        let max: Double
    }

    struct SceneSpec: Decodable {
        /// 水面占屏幕高度比例（镜头口径 0.55–0.65）
        let waterHeightRatio: Double
        /// 浮漂静止时距屏幕底边的高度比例（镜头口径 0.60–0.70）
        let floatRestHeightRatio: Double
        /// 鱼体入画最小可辨长度（pt）
        let minFishOnScreenPt: Double
        /// 线径最小可见像素（pt）
        let minLinePt: Double
    }

    struct FloatSpec: Decodable {
        let lengthM: Double
        let bodyDiameterM: Double
        let eyeWidthM: Double
        let tailRatio: Double
        let bodyRatio: Double
        let footRatio: Double
        let eyeSegments: Int
    }

    struct LineSpec: Decodable {
        let mainMm: [Double]
        let subMm: [Double]

        var mainRepresentativeMm: Double { (mainMm.first ?? 0.15) }
        var subRepresentativeMm: Double { (subMm.first ?? 0.10) }
    }

    struct RodSpec: Decodable {
        let lengthM: Double
        let buttDiameterM: Double
        let tipDiameterM: Double
    }

    struct FishSpec: Decodable {
        let name: String
        /// 幼体体长区间（米）
        let juvenile: [Double]
        /// 成体体长区间（米）
        let adult: [Double]

        func range(adult: Bool) -> ClosedRange<Double> {
            let raw = adult ? self.adult : juvenile
            guard raw.count >= 2 else { return 0.15...0.25 }
            let lower = Swift.min(raw[0], raw[1])
            let upper = Swift.max(raw[0], raw[1])
            return lower...upper
        }
    }

    let ppu: PPU
    let scene: SceneSpec
    let float: FloatSpec
    let line: LineSpec
    let rod: RodSpec
    let fish: [String: FishSpec]

    /// 运行时从 App Bundle 读取；读不到（测试宿主/资源丢失）时退回内置同值表，绝不崩。
    static let shared: ProportionTable = load()

    static func load(bundle: Bundle = .main) -> ProportionTable {
        guard let url = bundle.url(forResource: "proportion", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode(ProportionTable.self, from: data) else {
            return fallback
        }
        return table
    }

    /// 与 proportion.json 完全一致的兜底值（资源缺失时行为可预测，不静默变形）
    static let fallback = ProportionTable(
        ppu: PPU(base: 600, min: 520, max: 680),
        scene: SceneSpec(waterHeightRatio: 0.62,
                         floatRestHeightRatio: 0.62,
                         minFishOnScreenPt: 60,
                         minLinePt: 1),
        float: FloatSpec(lengthM: 0.35,
                         bodyDiameterM: 0.012,
                         eyeWidthM: 0.009,
                         tailRatio: 0.40,
                         bodyRatio: 0.35,
                         footRatio: 0.25,
                         eyeSegments: 7),
        line: LineSpec(mainMm: [0.10, 0.20], subMm: [0.06, 0.14]),
        rod: RodSpec(lengthM: 4.5, buttDiameterM: 0.018, tipDiameterM: 0.004),
        fish: [
            "crucian": FishSpec(name: "鲫鱼", juvenile: [0.08, 0.12], adult: [0.15, 0.25]),
            "carp": FishSpec(name: "鲤鱼", juvenile: [0.15, 0.25], adult: [0.40, 0.70]),
            "grass": FishSpec(name: "草鱼", juvenile: [0.25, 0.40], adult: [0.60, 0.85]),
            "black": FishSpec(name: "青鱼", juvenile: [0.30, 0.45], adult: [0.60, 1.00])
        ]
    )
}

/// 一次布局内的换算器：PPU（点/米）随屏幕宽度轻微缩放，保证比例而不是像素一致。
struct ScaleModel {

    let ppu: CGFloat
    let table: ProportionTable

    init(size: CGSize, table: ProportionTable = .shared) {
        let width = Double(max(size.width, 1))
        // 以 390pt 宽为 1.0 基准；大屏等比放大，小屏等比缩小后夹在区间内
        let raw = table.ppu.base * (width / 390.0)
        let clamped = Swift.min(Swift.max(raw, table.ppu.min), table.ppu.max)
        self.ppu = CGFloat(clamped)
        self.table = table
    }

    init(ppu: CGFloat, table: ProportionTable = .shared) {
        self.ppu = ppu
        self.table = table
    }

    // MARK: - 换算

    /// 米 → 点
    func pt(meters: Double) -> CGFloat { CGFloat(meters) * ppu }

    /// 毫米 → 点
    func pt(mm: Double) -> CGFloat { CGFloat(mm) / 1000 * ppu }

    /// 线径：按真实毫米换算，并保证最小可见像素（细线不消失）
    func linePt(mm: Double) -> CGFloat {
        Swift.max(CGFloat(table.scene.minLinePt), pt(mm: mm))
    }

    /// 鱼体入画长度：按真实体长换算，且不小于可辨识下限
    func fishLengthPt(meters: Double) -> CGFloat {
        Swift.max(CGFloat(table.scene.minFishOnScreenPt), pt(meters: meters))
    }

    // MARK: - 派生尺寸

    /// 浮漂全长（pt）
    var floatLengthPt: CGFloat { pt(meters: table.float.lengthM) }

    /// 单目高度（pt）：漂尾段高 / 目数，夹在可读性区间（可读性优先于绝对真实）
    var floatEyeUnit: CGFloat {
        let tailPt = floatLengthPt * CGFloat(table.float.tailRatio)
        let raw = tailPt / CGFloat(Swift.max(1, table.float.eyeSegments))
        return Swift.min(Swift.max(raw, VisualSpec.Readability.minEyeUnit),
                         VisualSpec.Readability.maxEyeUnit)
    }

    /// 漂身最大直径（pt）
    var floatBodyDiameterPt: CGFloat { pt(meters: table.float.bodyDiameterM) }

    /// 目格宽度（pt）
    var floatEyeWidthPt: CGFloat { Swift.max(2, pt(meters: table.float.eyeWidthM)) }

    /// 水面高度（pt，自屏幕底边）
    func waterHeight(in height: CGFloat) -> CGFloat {
        height * CGFloat(table.scene.waterHeightRatio)
    }

    func fishSpec(_ species: VisualSpec.FishSpecies) -> ProportionTable.FishSpec {
        table.fish[species.rawValue] ?? ProportionTable.fallback.fish["crucian"]!
    }

    /// 某鱼种某档体长（米）
    func fishLength(species: VisualSpec.FishSpecies, adult: Bool, random: Bool = true) -> Double {
        let range = fishSpec(species).range(adult: adult)
        if random {
            return Double.random(in: range)
        }
        return (range.lowerBound + range.upperBound) / 2
    }
}
