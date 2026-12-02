import SpriteKit
import UIKit

/// 鱼体解剖节点（议题四 P0）：体/尾鳍/线纹/眼/虹膜/腹 共 6 个子节点。
/// 背鳍、胸鳍凸起并入体路径；鳃盖弧 + 侧线合并为一个线纹节点；
/// 雾化染色由场景按深度喂入。
final class FishBodyNode: SKNode {

    private var body: SKShapeNode!
    private var tail: SKShapeNode!
    private var line: SKShapeNode!
    private var eye: SKShapeNode!
    private var iris: SKShapeNode!
    private var belly: SKShapeNode!

    private let species: VisualSpec.FishSpecies
    private let scale: CGFloat
    private let baseColor: UIColor

    /// 摆尾相位（场景 dt 积分喂入）
    private(set) var tailPhase: Double = 0

    init(scale: CGFloat, species: VisualSpec.FishSpecies) {
        self.scale = scale
        self.species = species
        self.baseColor = FishBodyNode.baseColor(for: species)
        super.init()
        build()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var bodyLengthPt: CGFloat { 32 * scale }

    private static func baseColor(for species: VisualSpec.FishSpecies) -> UIColor {
        switch species {
        case .crucian: return UIColor(red: 0.10, green: 0.24, blue: 0.20, alpha: 0.92)
        case .carp:    return UIColor(red: 0.16, green: 0.22, blue: 0.16, alpha: 0.92)
        case .tilapia: return UIColor(red: 0.12, green: 0.26, blue: 0.24, alpha: 0.92)
        }
    }

    private func build() {
        let s = scale

        // 体（背鳍/胸鳍凸起并入同路径，同色同节点）
        let bodyPath = UIBezierPath()
        bodyPath.move(to: CGPoint(x: 16 * s, y: 0))
        // 头背 → 背鳍凸起
        bodyPath.addQuadCurve(to: CGPoint(x: 4 * s, y: 6.5 * s), controlPoint: CGPoint(x: 10 * s, y: 5 * s))
        bodyPath.addLine(to: CGPoint(x: 2 * s, y: 10 * s))
        bodyPath.addLine(to: CGPoint(x: -4 * s, y: 6.5 * s))
        bodyPath.addQuadCurve(to: CGPoint(x: -16 * s, y: 0), controlPoint: CGPoint(x: -10 * s, y: 6 * s))
        // 腹侧 → 胸鳍凸起
        bodyPath.addQuadCurve(to: CGPoint(x: -4 * s, y: -6.5 * s), controlPoint: CGPoint(x: -10 * s, y: -6 * s))
        bodyPath.addLine(to: CGPoint(x: 5 * s, y: -9 * s))
        bodyPath.addLine(to: CGPoint(x: 9 * s, y: -5 * s))
        bodyPath.addQuadCurve(to: CGPoint(x: 16 * s, y: 0), controlPoint: CGPoint(x: 12 * s, y: -5 * s))
        bodyPath.close()
        body = SKShapeNode(path: bodyPath.cgPath)
        body.fillColor = baseColor
        body.strokeColor = .clear
        addChild(body)

        // 尾鳍：三角叉尾，透明度低于体
        let tailLen = 10 * s * species.tailRatio * 3.3
        let tailPath = UIBezierPath()
        tailPath.move(to: CGPoint(x: -16 * s, y: 0))
        tailPath.addLine(to: CGPoint(x: -16 * s - tailLen, y: -5 * s))
        tailPath.addLine(to: CGPoint(x: -16 * s - tailLen * 0.6, y: 0))
        tailPath.addLine(to: CGPoint(x: -16 * s - tailLen, y: 5 * s))
        tailPath.close()
        tail = SKShapeNode(path: tailPath.cgPath)
        tail.fillColor = UIColor(white: 1, alpha: species.finAlpha * 0.45)
        tail.strokeColor = .clear
        tail.name = "tail"
        addChild(tail)

        // 线纹：鳃盖弧 + 侧线合并为一个节点
        let linePath = UIBezierPath()
        linePath.addArc(
            withCenter: CGPoint(x: 6 * s, y: 0),
            radius: 7 * s,
            startAngle: .pi * 0.72,
            endAngle: .pi * 1.28,
            clockwise: true
        )
        linePath.move(to: CGPoint(x: -12 * s, y: 1.5 * s))
        linePath.addQuadCurve(
            to: CGPoint(x: 13 * s, y: 0.5 * s),
            controlPoint: CGPoint(x: 0, y: 2.6 * s)
        )
        line = SKShapeNode(path: linePath.cgPath)
        line.strokeColor = UIColor(white: 0, alpha: species.gillOpacity)
        line.lineWidth = 1
        line.fillColor = .clear
        addChild(line)

        // 眼点
        eye = SKShapeNode(circleOfRadius: 1.5 * s)
        eye.fillColor = UIColor(white: 0.05, alpha: 0.9)
        eye.strokeColor = .clear
        eye.position = CGPoint(x: 11.5 * s, y: 1.5 * s)
        addChild(eye)

        // 虹膜高光
        iris = SKShapeNode(circleOfRadius: 0.5 * s)
        iris.fillColor = UIColor(white: 1, alpha: 0.80)
        iris.strokeColor = .clear
        iris.position = CGPoint(x: 12 * s, y: 2 * s)
        addChild(iris)

        // 腹部明暗：腹下 1/3 浅色（半透椭圆近似）
        let bellyPath = UIBezierPath(
            ovalIn: CGRect(x: -12 * s, y: -6.5 * s, width: 24 * s, height: 5.5 * s)
        )
        belly = SKShapeNode(path: bellyPath.cgPath)
        belly.fillColor = UIColor(white: 1, alpha: (1 - species.bellyDarkness) * 0.30)
        belly.strokeColor = .clear
        addChild(belly)
    }

    /// 场景每帧：摆尾相位推进（dt 积分，频率由体长分档）
    func beatTail(dt: Double, hz: Double) {
        tailPhase += dt * hz * 2 * .pi
        tail.zRotation = CGFloat(sin(tailPhase)) * 0.35
    }

    /// 场景每帧：水下雾化——alpha 随深度衰减 + 向深水色混色（每 10pt 衰减 0.045 不动）
    func applyFog(depth d: CGFloat) {
        let spec = VisualSpec.Underwater.self
        let step = d / 10
        let alpha = max(spec.fishFloorAlpha, spec.fishBaseAlpha - spec.alphaDecayPer10pt * step)
        let tint = min(0.8, spec.tintPer10pt * step)
        let deep = VisualColor.ui(VisualSpec.Light.anchors["submerged"] ?? 0x123F63)
        let mixed = blend(baseColor, deep, t: tint).withAlphaComponent(alpha)
        body.fillColor = mixed
        body.strokeColor = mixed.withAlphaComponent(alpha * 0.4)
        alpha_children(alpha)
    }

    private func alpha_children(_ a: CGFloat) {
        let scale = a / max(0.001, 0.92)
        line.strokeColor = UIColor(white: 0, alpha: species.gillOpacity * scale)
        iris.fillColor = UIColor(white: 1, alpha: 0.80 * scale)
        belly.fillColor = UIColor(white: 1, alpha: (1 - species.bellyDarkness) * 0.30 * scale)
        tail.fillColor = UIColor(white: 1, alpha: species.finAlpha * 0.45 * scale)
    }

    private func blend(_ a: UIColor, _ b: UIColor, t: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(
            red: r1 + (r2 - r1) * t,
            green: g1 + (g2 - g1) * t,
            blue: b1 + (b2 - b1) * t,
            alpha: a1 + (a2 - a1) * t
        )
    }
}

/// 鱼游动行为（议题四/六：日常巡航 / 受惊逃窜；真口窗口内嘴部缓动吸附钩锚点）。
/// 全部 dt 积分、帧率无关；不产生新判定相位。
final class FishBehavior {

    enum State {
        case hidden, cruise, flee
    }

    private(set) var state: State = .hidden
    private(set) var position: CGPoint = .zero
    private(set) var heading: Double = 0        // 弧线切向（rad）
    private(set) var alpha: CGFloat = 0

    /// 真口窗口内的鱼嘴吸附目标（钩锚点）；nil = 自由巡航
    var biteTarget: CGPoint?

    private var speed: Double = 28
    private var turnRate: Double = 0.9          // rad/s（半径 = speed/turnRate）
    private var fleeVelocity: Double = 0
    private var fleeAccel: Double = 0
    private var fleeAccelRemaining: Double = 0
    private var fleeFadeRemaining: Double = 0
    private var wanderTimer: Double = 0

    private var bounds: CGRect = .zero
    private var homeX: CGFloat = 0

    func configure(bounds: CGRect, homeX: CGFloat) {
        self.bounds = bounds
        self.homeX = homeX
    }

    /// 背景鱼进场：固定深度带、独立速度/相位/方向
    func launch(bounds: CGRect, center: CGPoint, speedFactor: Double, heading: Double) {
        self.bounds = bounds
        state = .cruise
        position = center
        self.heading = heading
        speed = Double.random(in: VisualSpec.Motion.cruiseSpeed) * speedFactor
        alpha = VisualSpec.Readability.fishMinAlpha
        wanderTimer = Double.random(in: 0.5...1.5)
    }

    /// 目标鱼进场（engine.fishEntered）
    func enter(near target: CGPoint) {
        state = .cruise
        position = CGPoint(x: target.x + 60, y: target.y)
        heading = .pi        // 朝饵方向（向左）
        speed = Double.random(in: VisualSpec.Motion.cruiseSpeed)
        alpha = VisualSpec.Readability.fishMinAlpha
        biteTarget = nil
    }

    /// 受惊（.scaredFish / .missedWindow，二段冲刺离窝）
    func flee() {
        guard state != .hidden else { return }
        state = .flee
        biteTarget = nil
        fleeAccel = Double.random(in: VisualSpec.Motion.fleeAccel)
        fleeVelocity = speed
        fleeAccelRemaining = Double.random(in: VisualSpec.Motion.fleeAccelDur)
        fleeFadeRemaining = Double.random(in: VisualSpec.Motion.fleeFadeDur)
    }

    func hide() {
        state = .hidden
        alpha = 0
        biteTarget = nil
    }

    func step(dt: Double, bait: CGPoint, floatX: CGFloat) {
        let capped = min(dt, 1.0 / 30.0)
        switch state {
        case .hidden:
            return
        case .cruise:
            // 驻窝弧线巡航：缓慢转向 + 朝饵微引力，半径 ≥1.5L（ω = v/r）
            let radius = max(VisualSpec.Motion.turnRadiusL * Double(VisualSpec.Motion.fishBodyLengthPt), 1)
            let maxTurn = speed / radius
            wanderTimer -= capped
            if wanderTimer <= 0 {
                wanderTimer = Double.random(in: 0.8...1.8)
                turnRate = Double.random(in: 0.35...0.8) * (Bool.random() ? 1 : -1)
            }
            // 真口窗口：嘴部缓动吸附钩锚点；否则朝饵微引力
            let steerTarget = biteTarget ?? bait
            let toBait = atan2(Double(steerTarget.y - position.y), Double(steerTarget.x - position.x))
            var delta = toBait - heading
            while delta > .pi { delta -= 2 * .pi }
            while delta < -.pi { delta += 2 * .pi }
            let steerGain: Double = biteTarget != nil ? 1.2 : 0.5
            let steer = max(-maxTurn * capped, min(maxTurn * capped, delta * steerGain))
            heading += steer + turnRate * capped * 0.3
            position.x += CGFloat(speed * cos(heading) * capped)
            position.y += CGFloat(speed * sin(heading) * capped)
            // 留在水面下区域
            if position.y < bounds.minY { position.y = bounds.minY; heading = -heading }
            if position.y > bounds.maxY { position.y = bounds.maxY; heading = -heading }
            if position.x < bounds.minX || position.x > bounds.maxX {
                heading = .pi - heading
                position.x = max(bounds.minX, min(bounds.maxX, position.x))
            }
            alpha = max(VisualSpec.Readability.fishMinAlpha, alpha)
        case .flee:
            // 二段冲刺：加速段后匀速，alpha 淡出；不产生新判定相位
            if fleeAccelRemaining > 0 {
                let h = min(capped, fleeAccelRemaining)
                fleeVelocity = min(
                    Double.random(in: VisualSpec.Motion.fleePeakSpeed),
                    fleeVelocity + fleeAccel * h
                )
                fleeAccelRemaining -= h
            }
            position.x += CGFloat(fleeVelocity * cos(heading) * capped)
            position.y += CGFloat(fleeVelocity * sin(heading) * capped)
            fleeFadeRemaining -= capped
            alpha = max(0, VisualSpec.Readability.fishMinAlpha * CGFloat(fleeFadeRemaining / VisualSpec.Motion.fleeFadeDur.lowerBound))
            if fleeFadeRemaining <= 0 {
                hide()
            }
        }
    }
}
