import Foundation

/// 表示层弹簧积分器（会一决议 P0：判定隔离 spring）。
///
/// 规格（v1.4.0 重标定，议题一 S-04）：
/// - 安定时间 ≤220ms：4/(ζω) = 4/(0.72 × 33) ≈ 168ms ✓
/// - 过冲：exp(-πζ/√(1-ζ²)) ≈ 3.8%，按引擎最大步进 3.0 目（黑漂）折算 ≈ 0.11 目 ≤ 0.15 目 ✓
///   （原 ζ=0.58 在 3.0 目步进下过冲 ≈ 0.32 目，超规格 2 倍，故上调阻尼）
/// - 半隐式欧拉 + 1/120s 子步长：任意帧率（30/60/120fps）收敛到同一轨迹，判定不经过此层。
///
/// 自 v1.4.0 起由 `MotionFilter` 实际接线使用（此前为未被任何代码引用的死代码）。
struct SpringSolver {

    private(set) var value: Double = 0
    private(set) var velocity: Double = 0

    private let omega: Double = 33
    private let zeta: Double = 0.72
    private let subStep: Double = 1.0 / 120.0

    mutating func step(_ dt: Double, target: Double) {
        guard dt.isFinite, dt > 0 else { return }
        var remaining = min(dt, 1.0 / 30.0)
        while remaining > 1e-9 {
            let h = min(subStep, remaining)
            let accel = omega * omega * (target - value) - 2 * zeta * omega * velocity
            velocity += accel * h
            value += velocity * h
            remaining -= h
        }
    }

    /// 触顶刹车：过冲限幅命中时把状态钉在限幅值并清零速度，避免继续积速产生二次弹跳。
    mutating func stop(at newValue: Double) {
        value = newValue
        velocity = 0
    }

    mutating func reset(to v: Double = 0) {
        value = v
        velocity = 0
    }
}
