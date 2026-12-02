import Foundation

/// 表示层弹簧积分器（会一决议 P0：判定隔离 spring）。
///
/// 规格：安定 ≤220ms、过冲 ≤0.15 目上限（按最大步进 1.25 目折算）。
/// 实现取 ω_n = 33 rad/s、ζ = 0.58：
/// - 安定时间 4/(ζω) ≈ 209ms ✓
/// - 过冲比 exp(-πζ/√(1-ζ²)) ≈ 10.7% → 1.25 目步进过冲 ≈ 0.134 目 ✓
/// 半隐式欧拉 + 1/120s 子步长，任意帧率（30/60/120fps）收敛到同一轨迹，判定不经过此层。
struct SpringSolver {

    private(set) var value: Double = 0
    private var velocity: Double = 0

    private let omega: Double = 33
    private let zeta: Double = 0.58
    private let subStep: Double = 1.0 / 120.0

    mutating func step(_ dt: Double, target: Double) {
        let capped = min(dt, 1.0 / 30.0)
        var remaining = capped
        while remaining > 0 {
            let h = min(subStep, remaining)
            let accel = omega * omega * (target - value) - 2 * zeta * omega * velocity
            velocity += accel * h
            value += velocity * h
            remaining -= h
        }
    }

    mutating func reset(to v: Double = 0) {
        value = v
        velocity = 0
    }
}
