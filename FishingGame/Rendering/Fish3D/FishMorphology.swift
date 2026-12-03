import Foundation

/// R3 鱼体形态参数：体长 / 体高 / 体宽与体轴收缩曲线的只读换算出口。
///
/// 为什么独立成结构体：网格工厂、游动控制器、着色器 uniform 三处都要读同一组尺寸，
/// 把「鱼种 → 体高比」的映射收口在这里，避免各写一份口径导致头身比例不一致。
struct FishMorphology {

    let species: VisualSpec.FishSpecies
    let lengthMeters: Double
    /// 体高 / 体长，取自 Fish3D 各鱼种常量
    let depthRatio: Double
    /// 体宽 / 体高，取自 Fish3D.widthRatio
    let widthRatio: Double

    init(species: VisualSpec.FishSpecies, lengthMeters: Double) {
        self.species = species
        self.lengthMeters = lengthMeters
        switch species {
        case .crucian:
            self.depthRatio = VisualSpec.Fish3D.crucianDepth
        case .carp:
            self.depthRatio = VisualSpec.Fish3D.carpDepth
        case .grass:
            self.depthRatio = VisualSpec.Fish3D.grassDepth
        case .black:
            self.depthRatio = VisualSpec.Fish3D.blackDepth
        }
        self.widthRatio = VisualSpec.Fish3D.widthRatio
    }

    /// 体高（米）= 体长 × 体高比
    var depthMeters: Double { lengthMeters * depthRatio }

    /// 体宽（米）= 体高 × 体宽比
    var widthMeters: Double { depthMeters * widthRatio }

    /// 体轴收缩曲线控制点：u=0 尾柄 → u=1 吻端，c 为该截面相对最大体高的比例。
    /// 控制点冻结自 R3 几何规格，相邻两点之间用 smoothstep 插值，保证曲线无折角。
    private static let profile: [(u: Double, c: Double)] = [
        (0.00, 0.10),
        (0.10, 0.20),
        (0.22, 0.62),
        (0.38, 0.92),
        (0.52, 1.00),
        (0.68, 0.94),
        (0.80, 0.76),
        (0.90, 0.50),
        (1.00, 0.10)
    ]

    /// 收缩系数下限：端点若收到 0 会退化为零面积三角形，法线与光照都会出问题，
    /// 因此最低夹到 0.06，保留一个极小截面。
    private static let minimumContraction: Double = 0.06

    /// 体轴 u∈[0,1]（0=尾柄，1=吻端）的截面收缩系数，取值 0.06…1.0。
    func contraction(at u: Double) -> Double {
        let clamped = min(1.0, max(0.0, u))
        let points = Self.profile
        // 找到 u 落入的控制段；首尾直接取端点值
        guard let last = points.last, clamped > 0 else {
            return max(Self.minimumContraction, points[0].c)
        }
        guard clamped < last.u else {
            return max(Self.minimumContraction, last.c)
        }
        for index in 0..<(points.count - 1) {
            let a = points[index]
            let b = points[index + 1]
            guard clamped >= a.u, clamped <= b.u else { continue }
            let span = b.u - a.u
            let t = span > 0 ? (clamped - a.u) / span : 0
            // smoothstep：两端斜率为 0，放样曲面在控制点处切线连续
            let smoothed = t * t * (3.0 - 2.0 * t)
            let value = a.c + (b.c - a.c) * smoothed
            return max(Self.minimumContraction, value)
        }
        return max(Self.minimumContraction, last.c)
    }

    /// 体长换算自检：实测体长与期望体长相对误差 ≤10% 视为通过（放样端点收缩不影响 X 轴跨度）。
    static func lengthWithinTolerance(measured: Double, expected: Double) -> Bool {
        guard expected > 0, measured.isFinite else { return false }
        let relativeError = abs(measured - expected) / expected
        return relativeError <= 0.10
    }
}
