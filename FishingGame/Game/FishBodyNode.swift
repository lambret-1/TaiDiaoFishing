import SpriteKit
import UIKit

/// 写实贴图鱼（议题二 V-02 / V-03）：
/// - 贴图来自 Assets.xcassets：`fish_<species>_<adult|juvenile|breach>`（写实鳞片、鳍、鳃盖、侧线，左上光源）
/// - 尺寸由 `proportion.json` 的真实体长 × PPU 得出，入画不小于 60pt（V-01）
/// - 游动/挣扎用 SKWarpGeometryGrid 对鱼体做分段纵向形变（尾部摆幅大），禁止整张图硬平移
/// - 水下雾化：colorize（submerged）+ colorBlendFactor 随深度增长，替换原先手写混色
final class FishBodyNode: SKNode {

    enum Pose { case side, breach }
    enum Stage: String { case juvenile, adult }

    private let sprite = SKSpriteNode()

    private(set) var species: VisualSpec.FishSpecies = .crucian
    private(set) var stage: Stage = .adult
    private(set) var pose: Pose = .side
    private(set) var lengthMeters: Double = 0.2
    /// 贴图宽度 = 体长（pt）
    private(set) var bodyLengthPt: CGFloat = 100

    private var scale: ScaleModel = ScaleModel(ppu: 600)
    private var tailPhase: Double = 0
    private var struggleAmplitude: Double = 0.10

    init(species: VisualSpec.FishSpecies,
         lengthMeters: Double,
         pose: Pose = .side,
         stage: Stage = .adult,
         scale: ScaleModel) {
        super.init()
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        sprite.zPosition = 0
        addChild(sprite)
        configure(species: species, lengthMeters: lengthMeters, pose: pose, stage: stage, scale: scale)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: - 配置

    func configure(species: VisualSpec.FishSpecies,
                   lengthMeters: Double,
                   pose: Pose = .side,
                   stage: Stage = .adult,
                   scale: ScaleModel) {
        self.species = species
        self.lengthMeters = lengthMeters
        self.pose = pose
        self.stage = stage
        self.scale = scale
        applyTexture()
    }

    func setPose(_ pose: Pose) {
        guard self.pose != pose else { return }
        self.pose = pose
        applyTexture()
    }

    /// 遛鱼/出水时挣扎幅度（0 = 平静巡航）
    func setStruggle(_ amplitude: Double) {
        struggleAmplitude = Swift.max(0, Swift.min(0.35, amplitude))
    }

    private func applyTexture() {
        let name: String
        switch pose {
        case .side:
            name = "fish_\(species.assetKey)_\(stage.rawValue)"
        case .breach:
            name = "fish_\(species.assetKey)_breach"
        }
        let texture = SKTexture(imageNamed: name)
        texture.filteringMode = .linear
        sprite.texture = texture

        let textureSize = texture.size()
        let aspect = textureSize.width > 0 ? textureSize.height / textureSize.width : 0.45
        let width: CGFloat
        switch pose {
        case .side:
            width = scale.fishLengthPt(meters: lengthMeters)
            // 侧视：头朝左的贴图翻成朝右，方便按 heading 旋转
            sprite.xScale = -1
        case .breach:
            // 出水姿态：贴图本身是斜向上跃出的构图，尺寸略放大以含完整鳍
            width = scale.fishLengthPt(meters: lengthMeters) * 1.12
            sprite.xScale = 1
        }
        bodyLengthPt = width
        sprite.size = CGSize(width: width, height: Swift.max(1, width * aspect))
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        sprite.zRotation = 0
        sprite.warpGeometry = nil
    }

    // MARK: - 游动

    /// 场景每帧：尾部摆动（warp 形变 + 轻微侧摆），频率由体长分档
    func beatTail(dt: Double, hz: Double) {
        tailPhase += dt * hz * 2 * .pi
        let sway = sin(tailPhase)
        if pose == .side {
            sprite.warpGeometry = Self.warp(sway: CGFloat(sway) * 0.030)
        }
        sprite.zRotation = CGFloat(sway * struggleAmplitude)
    }

    /// 三段网格纵向弯曲：越靠尾部（u→1）偏移越大，形成连续摆尾而不是硬平移
    private static func warp(sway: CGFloat) -> SKWarpGeometryGrid {
        let columns = 3
        let rows = 2
        var dest: [SIMD2<Float>] = []
        dest.reserveCapacity((columns + 1) * (rows + 1))
        for row in 0...rows {
            let v = Float(row) / Float(rows)
            for column in 0...columns {
                let u = Float(column) / Float(columns)
                let amp = pow(u, 2.2) * Float(sway)
                let y = Swift.min(0.97, Swift.max(0.03, v + amp))
                dest.append(SIMD2<Float>(u, y))
            }
        }
        // SpriteKit 的 Swift 导入把这层 init 的列数标签改成了 __columns（columns 与 ObjC 冲突）
        return SKWarpGeometryGrid(__columns: columns, rows: rows,
                                  sourcePositions: nil, destPositions: dest)
    }

    /// 场景每帧：水下雾化（深度越大越偏 submerged 色、越淡）
    func applyFog(depth d: CGFloat, opaque: Bool = false) {
        let spec = VisualSpec.Underwater.self
        let step = Swift.max(0, d) / 10
        let blend = Swift.min(0.62, spec.tintPer10pt * step)
        let deep = VisualColor.ui(VisualSpec.Light.anchors["submerged"] ?? 0x123F63)
        sprite.color = deep
        sprite.colorBlendFactor = blend
        if opaque {
            // 中鱼遛鱼阶段：水体半透明可见鱼影（V-02），不能雾到看不见
            sprite.alpha = Swift.max(0.62, 0.95 - spec.alphaDecayPer10pt * step * 0.8)
        } else {
            sprite.alpha = Swift.max(VisualSpec.Readability.fishMinAlpha,
                                     0.86 - spec.alphaDecayPer10pt * step * 1.2)
        }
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
            if position.y < bounds.minY { position.y = bounds.minY; heading = -heading }
            if position.y > bounds.maxY { position.y = bounds.maxY; heading = -heading }
            if position.x < bounds.minX || position.x > bounds.maxX {
                heading = .pi - heading
                position.x = max(bounds.minX, min(bounds.maxX, position.x))
            }
            alpha = max(VisualSpec.Readability.fishMinAlpha, alpha)
        case .flee:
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
            alpha = max(0, VisualSpec.Readability.fishMinAlpha
                * CGFloat(fleeFadeRemaining / VisualSpec.Motion.fleeFadeDur.lowerBound))
            if fleeFadeRemaining <= 0 {
                hide()
            }
        }
    }
}
