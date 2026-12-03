import Foundation

/// R3 游动三态：巡航 / 探饵 / 逃窜。
enum FishSwimState: String, CaseIterable {
    case cruise
    case probe
    case flee
}

/// 鱼体运动状态机：速度一阶平滑、航向双约束限幅、侧倾随角速度一阶跟随、摆频随速度线性映射。
///
/// 为什么用纯值类型：状态推进不依赖场景节点，单测可以固定 dt 序列逐帧核对不变量；
/// 节点朝向 / 位置由 Fish3DRig 从这里读出后写回 SCNNode。
struct FishSwimController {

    private(set) var state: FishSwimState
    private(set) var speed: Double        // m/s
    private(set) var heading: Double       // rad，归一化到 -π…π
    private(set) var tilt: Double          // rad，|tilt| ≤ 12°·π/180
    private(set) var tailHz: Double        // 1.2…3.0
    private let lengthMeters: Double

    init(heading: Double = 0, lengthMeters: Double = 0.2) {
        self.state = .cruise
        self.speed = Self.targetSpeed(for: .cruise)
        self.heading = Self.normalize(heading)
        self.tilt = 0
        self.tailHz = Self.tailHzForSpeed(self.speed)
        self.lengthMeters = lengthMeters
    }

    /// dt 秒（外部夹紧 0…0.1）；desiredHeading 目标航向；distanceToBait 米；forced 非空时强制状态（逃窜）。
    mutating func update(dt: Double, desiredHeading: Double, distanceToBait: Double, forced: FishSwimState?) {
        let step = min(0.1, max(0.0, dt))

        // 状态裁决：forced（受惊 flee）优先级最高；进探饵距离内转 probe；其余巡航。
        let resolved: FishSwimState
        if let forced {
            resolved = forced
        } else if distanceToBait <= VisualSpec.FishMotion.probeTriggerMeters {
            resolved = .probe
        } else {
            resolved = .cruise
        }
        self.state = resolved

        // 速度朝目标值一阶平滑，时间常数取状态过渡区间上界，避免状态切换时速度突变。
        let targetSpeed = Self.targetSpeed(for: resolved)
        let transitionTau = VisualSpec.FishMotion.stateTransition.upperBound
        let speedAlpha = 1.0 - exp(-step / transitionTau)
        self.speed += (targetSpeed - self.speed) * speedAlpha

        // 角速度双约束：既不能超过最大转向角速度，也不能小于「速度 / 最小转向半径」所要求的角速度
        // （半径 = turnRadiusL × 体长）；取两者更严的一侧。
        let maxOmega = VisualSpec.FishMotion.maxTurnRateDegPerSec * Double.pi / 180.0
        let minRadius = VisualSpec.FishMotion.turnRadiusL * lengthMeters
        let radiusOmega = minRadius > 0 ? self.speed / minRadius : maxOmega
        let omegaLimit = min(maxOmega, max(0.0, radiusOmega))

        let previousHeading = self.heading
        let nextHeading = Self.clampedHeading(current: previousHeading,
                                              desired: desiredHeading,
                                              dt: step,
                                              omegaLimit: omegaLimit)
        let omega = Self.angularVelocity(from: previousHeading, to: nextHeading, dt: step)
        self.heading = nextHeading

        // 侧倾目标随角速度成比例：满角速度对应满侧倾，再夹到倾角上限；同样一阶平滑跟随。
        let tiltMax = VisualSpec.FishMotion.bodyTiltMaxDeg * Double.pi / 180.0
        let ratio = maxOmega > 0 ? tiltMax / maxOmega : 0
        var tiltTarget = omega * ratio
        tiltTarget = min(tiltMax, max(-tiltMax, tiltTarget))
        let tiltAlpha = 1.0 - exp(-step / transitionTau)
        self.tilt += (tiltTarget - self.tilt) * tiltAlpha

        self.tailHz = Self.tailHzForSpeed(self.speed)
    }

    /// 摆频随速度线性映射：速度 0 取下界，逃窜峰值速度取上界。
    static func tailHzForSpeed(_ speed: Double) -> Double {
        let range = VisualSpec.FishMotion.tailHzRange
        let peak = VisualSpec.FishMotion.fleePeakSpeedMps.upperBound
        let t = peak > 0 ? min(1.0, max(0.0, speed / peak)) : 0.0
        return range.lowerBound + (range.upperBound - range.lowerBound) * t
    }

    /// 各态目标速度：取对应速度区间中点，巡航慢、探饵更慢、逃窜最快。
    static func targetSpeed(for state: FishSwimState) -> Double {
        switch state {
        case .cruise:
            return midpoint(of: VisualSpec.FishMotion.cruiseSpeedMps)
        case .probe:
            return midpoint(of: VisualSpec.FishMotion.probeSpeedMps)
        case .flee:
            return midpoint(of: VisualSpec.FishMotion.fleePeakSpeedMps)
        }
    }

    /// 角速度限幅到最大转向角速度，返回归一化到 -π…π 的新航向。
    static func clampedHeading(current: Double, desired: Double, dt: Double) -> Double {
        let maxOmega = VisualSpec.FishMotion.maxTurnRateDegPerSec * Double.pi / 180.0
        return clampedHeading(current: current, desired: desired, dt: dt, omegaLimit: maxOmega)
    }

    // MARK: - 内部工具

    /// 带自定义角速度上限的航向限幅（半径约束在 update 内算出上限后传入）。
    private static func clampedHeading(current: Double, desired: Double, dt: Double, omegaLimit: Double) -> Double {
        let step = min(0.1, max(0.0, dt))
        let delta = shortestAngle(from: current, to: desired)
        let maxStep = omegaLimit * step
        let applied = min(maxStep, max(-maxStep, delta))
        return normalize(current + applied)
    }

    /// 两航向之间的最短有向角，落在 -π…π。
    private static func shortestAngle(from: Double, to: Double) -> Double {
        normalize(to - from)
    }

    /// 单步角速度（rad/s），用于侧倾目标计算。
    private static func angularVelocity(from: Double, to: Double, dt: Double) -> Double {
        guard dt > 0 else { return 0 }
        return shortestAngle(from: from, to: to) / dt
    }

    private static func midpoint(of range: ClosedRange<Double>) -> Double {
        (range.lowerBound + range.upperBound) / 2.0
    }

    private static func normalize(_ angle: Double) -> Double {
        var value = angle.truncatingRemainder(dividingBy: 2.0 * Double.pi)
        if value > Double.pi { value -= 2.0 * Double.pi }
        if value < -Double.pi { value += 2.0 * Double.pi }
        return value
    }
}
