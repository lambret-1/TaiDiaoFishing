import Foundation

/// 会六决议动效滤镜层（T-P0-03）：惯性/水阻/倾角次级弹簧。
/// 纯表示层——输入引擎阶跃真值，输出视觉曲线；判定不经过此层，可整体回滚。
final class MotionFilter {

    // MARK: 状态

    /// 水阻滤波后的漂尾位移（目）
    private(set) var offset: Double = 0
    /// 水阻滤波后的横移（pt）
    private(set) var drift: Double = 0
    /// 倾角次级弹簧输出（rad，跟随竖直速度）
    private(set) var tilt: Double = 0

    private var offsetVelocity: Double = 0
    private var tiltSpring = TiltSpring()
    private var lastTarget: Double = 0

    // MARK: - 主循环（dt 驱动，帧率无关）

    /// - Parameters:
    ///   - dt: 帧间隔（任意帧率一致收敛）
    ///   - targetOffset: 引擎漂尾阶跃真值（目）
    ///   - targetDrift: 引擎横移阶跃真值（pt）
    ///   - slopeCapEyes: 视觉速度斜率上限（目/s，会六 4.1.2；nil = 不限）
    func step(dt: Double, targetOffset: Double, targetDrift: Double, slopeCapEyes: Double? = nil) {
        let k = VisualSpec.Motion.waterDragK
        let capped = min(dt, 1.0 / 30.0)

        // 视觉速度斜率限制（会六决议：试探 2–3.5 / 下顿 8–12 / 送漂 4–6 / 黑漂 10–14 目/s）
        // 只约束表示层对阶跃目标的跟随速度，不改引擎 offsetEyes 真值
        var shapedTarget = targetOffset
        if let cap = slopeCapEyes, cap > 0 {
            let maxDelta = cap * capped
            shapedTarget = lastTarget + max(-maxDelta, min(maxDelta, targetOffset - lastTarget))
        }

        // 惯性估计：目标阶跃差 → 初速度（模拟配重系统的蓄能释放）
        let stepDelta = shapedTarget - lastTarget
        lastTarget = shapedTarget
        if abs(stepDelta) > 0.001 {
            offsetVelocity += stepDelta * 6.0   // 阶跃能量注入
        }

        // 水阻滤波：半隐式积分，弹簧回复 + 指数阻尼
        let springK = 90.0
        offsetVelocity += (springK * (shapedTarget - offset) - k * offsetVelocity) * capped
        offset += offsetVelocity * capped

        // 过冲保护（会七可读性兜底）
        let limit = Double(VisualSpec.Motion.maxOvershootEyes)
        offset = max(-limit * 3, min(limit * 3, offset))

        // 横移：纯水阻指数趋近
        drift += (targetDrift - drift) * min(1, k * capped * 1.6)

        // 倾角次级弹簧：由竖直速度驱动（下压低头、上顶抬头）
        tiltSpring.step(dt: capped, target: offsetVelocity * 0.014)
        tilt = tiltSpring.value
    }

    func reset() {
        offset = 0
        drift = 0
        tilt = 0
        offsetVelocity = 0
        lastTarget = 0
        tiltSpring.reset()
    }
}

/// 次级弹簧（响应 120ms / ζ=0.7）：ω=2π/0.12·0.22≈52，独立于主位移弹簧
private struct TiltSpring {

    private(set) var value: Double = 0
    private var velocity: Double = 0

    private let omega: Double = VisualSpec.Motion.tiltOmega
    private let zeta: Double = VisualSpec.Motion.tiltZeta
    private let subStep: Double = 1.0 / 120.0

    mutating func step(dt: Double, target: Double) {
        var remaining = min(dt, 1.0 / 30.0)
        while remaining > 0 {
            let h = min(subStep, remaining)
            let accel = omega * omega * (target - value) - 2 * zeta * omega * velocity
            velocity += accel * h
            value += velocity * h
            remaining -= h
        }
    }

    mutating func reset() {
        value = 0
        velocity = 0
    }
}
