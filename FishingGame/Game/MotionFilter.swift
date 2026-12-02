import Foundation

/// 会六决议动效滤镜层（T-P0-03）：惯性/水阻/倾角次级弹簧。
/// 纯表示层——输入引擎阶跃真值，输出视觉曲线；判定不经过此层，可整体回滚。
///
/// v1.4.0（议题一 S-01 / S-04 修复）：
/// 1. 删除对位移值本身的绝对裁剪（原 `offset = max(-0.45, min(0.45, offset))`
///    把顿口 −1.25、顶漂 +1.8、黑漂 −3.0 全部截平到 ±0.45 目，黑漂不可见、露目恒为 2）。
///    改为「相对目标值的过冲限幅」：峰值必须能到达引擎真值，只限制越过目标的部分
///    ≤ 0.15 目（含 10% 容差）。
/// 2. 主位移求解改由 `SpringSolver`（ω=33、ζ=0.72）承担，删除每帧阶跃注能
///    （原 `offsetVelocity += stepDelta * 6.0` 造成 2–3 倍过冲）。
final class MotionFilter {

    // MARK: 状态

    /// 水阻滤波后的漂尾位移（目）
    private(set) var offset: Double = 0
    /// 水阻滤波后的横移（pt）
    private(set) var drift: Double = 0
    /// 倾角次级弹簧输出（rad，跟随竖直速度）
    private(set) var tilt: Double = 0

    private var offsetSpring = SpringSolver()
    private var tiltSpring = TiltSpring()
    /// 斜率整形后的当前目标（用于斜率上限的逐帧递推）
    private var lastShapedTarget: Double = 0
    /// 本相位开始时的真实目标值（用于判定相位切换）
    private var phaseTarget: Double = 0
    /// 相位切换瞬间的位移值（过冲限幅的锚点）
    private var entryValue: Double = 0

    // MARK: - 主循环（dt 驱动，帧率无关）

    /// - Parameters:
    ///   - dt: 帧间隔（任意帧率一致收敛）
    ///   - targetOffset: 引擎漂尾阶跃真值（目）
    ///   - targetDrift: 引擎横移阶跃真值（pt）
    ///   - slopeCapEyes: 视觉速度斜率上限（目/s，会六 4.1.2；nil = 不限）
    func step(dt: Double, targetOffset: Double, targetDrift: Double, slopeCapEyes: Double? = nil) {
        guard dt.isFinite, dt > 0, targetOffset.isFinite, targetDrift.isFinite else { return }
        let k = VisualSpec.Motion.waterDragK
        let capped = min(dt, 1.0 / 30.0)

        // 相位切换：锚定本次运动的起点，供过冲限幅使用
        if abs(targetOffset - phaseTarget) > 1e-9 {
            phaseTarget = targetOffset
            entryValue = offset
        }

        // 视觉速度斜率限制（会六决议：试探 2–3.5 / 下顿 8–12 / 送漂 4–6 / 黑漂 10–14 目/s）
        // 只约束表示层对阶跃目标的跟随速度，不改引擎 offsetEyes 真值
        var shapedTarget = targetOffset
        if let cap = slopeCapEyes, cap > 0, cap.isFinite {
            let maxDelta = cap * capped
            shapedTarget = lastShapedTarget + max(-maxDelta, min(maxDelta, targetOffset - lastShapedTarget))
        }
        lastShapedTarget = shapedTarget

        // 主位移：半隐式欧拉弹簧（1/120 子步），无阶跃注能
        offsetSpring.step(capped, target: shapedTarget)
        offset = limitOvershoot(offsetSpring.value)

        // 横移：纯水阻指数趋近（pt 量级，与目位移互不影响）
        drift += (targetDrift - drift) * min(1, max(0, k * capped * 1.6))

        // 倾角次级弹簧：由竖直速度驱动（下压低头、上顶抬头）
        tiltSpring.step(dt: capped, target: offsetSpring.velocity * 0.014)
        tilt = tiltSpring.value
    }

    // MARK: - 过冲限幅（S-01）

    /// 允许到达目标值，只限制「越过目标」的部分：
    /// - 目标高于起点：位移 ∈ [起点, 目标 + 容差]
    /// - 目标低于起点：位移 ∈ [目标 − 容差, 起点]
    /// - 目标等于起点：位移 ∈ [目标 − 容差, 目标 + 容差]
    /// 容差 = maxOvershootEyes × 1.1（0.165 目），即规格 0.15 目 ±10%。
    private func limitOvershoot(_ value: Double) -> Double {
        guard value.isFinite else { return entryValue }
        let tolerance = Double(VisualSpec.Motion.maxOvershootEyes) * 1.1
        let clamped: Double
        if phaseTarget > entryValue {
            clamped = min(max(value, entryValue), phaseTarget + tolerance)
        } else if phaseTarget < entryValue {
            clamped = min(max(value, phaseTarget - tolerance), entryValue)
        } else {
            clamped = min(max(value, phaseTarget - tolerance), phaseTarget + tolerance)
        }
        if abs(clamped - value) > 1e-9 {
            // 触顶即刹住，避免速度继续累积造成二次弹跳
            offsetSpring.stop(at: clamped)
        }
        return clamped
    }

    func reset() {
        offset = 0
        drift = 0
        tilt = 0
        lastShapedTarget = 0
        phaseTarget = 0
        entryValue = 0
        offsetSpring.reset()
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
        var remaining = min(max(dt, 0), 1.0 / 30.0)
        while remaining > 1e-9 {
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
