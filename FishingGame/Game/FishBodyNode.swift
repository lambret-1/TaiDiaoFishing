import SpriteKit
import UIKit

/// 写实贴图鱼（议题二 V-02/V-03 + 议题四 U-02/U-03）：
/// - 贴图来自 Assets.xcassets：`fish_<species>_<adult|juvenile|breach>`
/// - 尺寸由 `proportion.json` 的真实体长 × PPU 得出
/// - U-03：体波驱动（SKWarpGeometryGrid 12×4 网格，沿体轴传播正弦波，
///   波长 0.8L、头端小摆幅、尾端大摆幅且相位滞后）
/// - U-02：水下 alpha 恒 1.0，水下感靠色偏 + 深度雾（≤0.25）；深色鱼加背光轮廓、
///   浅色鱼加暗边，保证与水体明度对比 ≥ 3:1
final class FishBodyNode: SKNode {

    enum Pose { case side, breach }
    enum Stage: String { case juvenile, adult }

    private let sprite = SKSpriteNode()
    /// U-02：轮廓层（描边光晕），恒定渲染在鱼体之下
    private let rim = SKSpriteNode()

    private(set) var species: VisualSpec.FishSpecies = .crucian
    private(set) var stage: Stage = .adult
    private(set) var pose: Pose = .side
    private(set) var lengthMeters: Double = 0.2
    /// 贴图宽度 = 体长（pt）
    private(set) var bodyLengthPt: CGFloat = 100
    /// 贴图高度（pt），体波归一化换算基准
    private(set) var bodyHeightPt: CGFloat = 45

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
        rim.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        rim.zPosition = -0.01
        rim.colorBlendFactor = 1
        addChild(rim)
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

    /// 嘴部世界坐标（咬口因果链验收用）：侧视贴图头朝局部 +x，按当前旋转取 0.45 体长。
    var mouthPointInScene: CGPoint {
        let half = bodyLengthPt * 0.45
        return CGPoint(x: position.x + cos(zRotation) * half,
                       y: position.y + sin(zRotation) * half)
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
        rim.texture = texture

        let textureSize = texture.size()
        let aspect = textureSize.width > 0 ? textureSize.height / textureSize.width : 0.45
        let width: CGFloat
        switch pose {
        case .side:
            width = scale.fishLengthPt(meters: lengthMeters)
            // 侧视：头朝左的贴图翻成朝右，方便按 heading 旋转
            sprite.xScale = -1
            rim.xScale = -1
        case .breach:
            // 出水姿态：贴图本身是斜向上跃出的构图，尺寸略放大以含完整鳍
            width = scale.fishLengthPt(meters: lengthMeters) * 1.12
            sprite.xScale = 1
            rim.xScale = 1
        }
        bodyLengthPt = width
        bodyHeightPt = Swift.max(1, width * aspect)
        sprite.size = CGSize(width: width, height: bodyHeightPt)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        sprite.zRotation = 0
        sprite.warpGeometry = nil

        // U-02：轮廓层比鱼体大 7%，同向翻转，颜色按鱼体明暗反相
        rim.size = sprite.size
        rim.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        let rimSpec = VisualSpec.FishRender.self
        let dark = VisualColor.ui(rimSpec.darkOutlineColor)
        let light = VisualColor.ui(rimSpec.lightOutlineColor)
        switch species {
        case .crucian, .carp:
            // 浅色鱼（银白/金）：暗边，让鱼体从亮水中脱离
            rim.color = dark
            rim.alpha = rimSpec.lightFishOutlineAlpha
        case .grass, .black:
            // 深色鱼（草/青）：背光轮廓，让鱼体从深水中脱离
            rim.color = light
            rim.alpha = rimSpec.darkFishRimAlpha
        }
        let grow: CGFloat = 1 + rimSpec.outlineGrowRatio
        rim.xScale = sprite.xScale * grow
        rim.yScale = grow
        rim.zRotation = sprite.zRotation
    }

    // MARK: - 游动（U-03 体波）

    /// 场景每帧：沿体轴传播的行波
    /// - 波长 = 0.8L，尾端相位滞后于头端（`phase - k·u`）
    /// - 摆幅：头端 0.03L 峰峰 → 尾端 0.16L 峰峰（按体高归一化后送入 SKWarpGeometryGrid）
    func beatTail(dt: Double, hz: Double) {
        tailPhase += dt * hz * 2 * .pi
        guard pose == .side else { return }
        let boost = 1.0 + Swift.min(0.35, struggleAmplitude)
        sprite.warpGeometry = Self.bodyWave(phase: tailPhase, boost: CGFloat(boost))
    }

    /// 12×4 网格体波：dest = 原位置 + 摆幅(u)·sin(phase − k·u)
    private static func bodyWave(phase: Double, boost: CGFloat) -> SKWarpGeometryGrid {
        let columns = 12
        let rows = 4
        let spec = VisualSpec.FishMotion.self
        let k = 2 * Double.pi / spec.waveLengthL
        var dest: [SIMD2<Float>] = []
        dest.reserveCapacity((columns + 1) * (rows + 1))
        for row in 0...rows {
            let v = Float(row) / Float(rows)
            // 上下边缘略收，避免摆动时顶到贴图边界
            let edgeDamp = 1 - Float(spec.edgeDamping) * abs(2 * v - 1)
            let headAmp = Float(spec.headAmplitude)
            let tailAmp = Float(spec.tailAmplitude)
            for column in 0...columns {
                let u = Float(column) / Float(columns)
                let amp = (headAmp + (tailAmp - headAmp) * pow(u, 1.6)) * edgeDamp * Float(boost)
                let wave = sin(phase - k * Double(u))
                let y = Swift.min(0.98, Swift.max(0.02, v + amp * Float(wave)))
                dest.append(SIMD2<Float>(u, y))
            }
        }
        // SpriteKit 的 Swift 导入把这层 init 的列数标签改成了 __columns（columns 与 ObjC 冲突）
        return SKWarpGeometryGrid(__columns: columns, rows: rows,
                                  sourcePositions: nil, destPositions: dest)
    }

    /// U-02：水下雾化只调色，不降 alpha
    func applyFog(depth d: CGFloat, opaque: Bool = false) {
        let spec = VisualSpec.Underwater.self
        let step = Swift.max(0, d) / 10
        let cap = VisualSpec.FishRender.depthFogMaxBlend
        let blend = Swift.min(cap, spec.tintPer10pt * step)
        let deep = VisualColor.ui(VisualSpec.Light.anchors["submerged"] ?? 0x123F63)
        sprite.color = deep
        sprite.colorBlendFactor = blend
        // 鱼体不靠透明度做水下感（U-02-1）
        sprite.alpha = 1
    }
}

/// 鱼游动行为（议题四 U-03）：巡游 / 试探 / 受惊逃窜三态，
/// 速度按米制（m/s）给，经 PPU 换算成 pt/s；转向走弧线、限角速度、带侧倾。
/// 全部 dt 积分、帧率无关；不产生新判定相位。
final class FishBehavior {

    enum State {
        case hidden, cruise, probe, flee
    }

    private(set) var state: State = .hidden
    private(set) var position: CGPoint = .zero
    private(set) var heading: Double = 0        // 弧线切向（rad）
    private(set) var alpha: CGFloat = 0
    /// 侧倾（rad，|tilt| ≤ 12°）
    private(set) var bodyTilt: Double = 0
    /// 当前摆尾频率（Hz），由速度档位给出
    private(set) var tailHz: Double = 2.0

    /// 真口窗口内的鱼嘴吸附目标（钩锚点）；nil = 自由巡航
    var biteTarget: CGPoint?
    /// 1 米 = 多少 pt（由场景 ScaleModel 注入）
    var pointsPerMeter: Double = 600

    private var speedTargetMps: Double = 0.22
    private var speedNowMps: Double = 0.22
    private var transitionRemaining: Double = 0
    private var turnRate: Double = 0.6          // rad/s，按弧线随机换向
    private var fleeVelocityMps: Double = 0
    private var fleeAccel: Double = 0
    private var fleeAccelRemaining: Double = 0
    private var fleeFadeRemaining: Double = 0
    private var fleeTurned = false
    private var wanderTimer: Double = 0
    private var probeTimer: Double = 0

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
        let base = Double.random(in: VisualSpec.FishMotion.cruiseSpeedMps)
        speedNowMps = base * speedFactor
        speedTargetMps = speedNowMps
        alpha = 1
        wanderTimer = Double.random(in: 0.5...1.5)
    }

    /// 目标鱼进场（engine.fishEntered）
    func enter(near target: CGPoint) {
        state = .cruise
        position = CGPoint(x: target.x + CGFloat(0.12 * pointsPerMeter), y: target.y)
        heading = .pi        // 朝饵方向（向左）
        speedNowMps = Double.random(in: VisualSpec.FishMotion.cruiseSpeedMps)
        speedTargetMps = speedNowMps
        alpha = 1
        biteTarget = nil
    }

    /// 受惊（.scaredFish / .missedWindow，二段冲刺离窝）
    func flee() {
        guard state != .hidden else { return }
        state = .flee
        biteTarget = nil
        fleeAccel = Double.random(in: VisualSpec.FishMotion.fleeAccelMps2)
        fleeVelocityMps = Swift.max(speedNowMps, VisualSpec.FishMotion.fleePeakSpeedMps.lowerBound * 0.6)
        fleeAccelRemaining = Double.random(in: VisualSpec.FishMotion.fleeAccelDur)
        fleeFadeRemaining = Double.random(in: VisualSpec.FishMotion.fleeFadeDur)
        fleeTurned = false
        tailHz = VisualSpec.FishMotion.fleeTailHz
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
        case .cruise, .probe:
            stepCruise(capped: capped, bait: bait, floatX: floatX)
        case .flee:
            stepFlee(capped: capped)
        }
    }

    // MARK: - 巡游 / 试探

    private func stepCruise(capped: Double, bait: CGPoint, floatX: CGFloat) {
        let spec = VisualSpec.FishMotion.self

        // 状态判定：靠近饵料 0.35m 内转试探（低俗、短停），真口吸附时保持试探
        let distance = hypot(Double(bait.x - position.x), Double(bait.y - position.y)) / Swift.max(1, pointsPerMeter)
        if biteTarget != nil || distance < spec.probeTriggerMeters {
            if state != .probe {
                enterState(.probe, target: Double.random(in: spec.probeSpeedMps))
            }
        } else if state == .probe {
            enterState(.cruise, target: Double.random(in: spec.cruiseSpeedMps))
        }

        // 试探期偶发短停（0.3–0.6s），巡航期偶发加速
        if state == .probe {
            probeTimer -= capped
            if probeTimer <= 0 {
                probeTimer = Double.random(in: 0.9...1.8)
                speedTargetMps = Bool.random() ? 0 : Double.random(in: spec.probeSpeedMps)
            }
        } else {
            wanderTimer -= capped
            if wanderTimer <= 0 {
                wanderTimer = Double.random(in: 0.8...1.8)
                turnRate = Double.random(in: 0.35...0.8) * (Bool.random() ? 1 : -1)
                if Double.random(in: 0...1) < 0.25 {
                    speedTargetMps = Double.random(in: spec.cruiseSpeedMps) * 1.35
                    transitionRemaining = spec.stateTransition.lowerBound
                }
            }
        }

        // 0.2–0.4s 过渡：速度线性靠拢目标，禁止硬切
        transitionRemaining = Swift.max(0, transitionRemaining - capped)
        if transitionRemaining > 0 {
            let rate = capped / Swift.max(0.05, spec.stateTransition.lowerBound)
            speedNowMps += (speedTargetMps - speedNowMps) * Swift.min(1, rate * 2)
        } else {
            speedNowMps += (speedTargetMps - speedNowMps) * Swift.min(1, capped * 3)
        }

        // 弧线转向：角速度上限 = min(v/r, 90°/s)
        let radiusMeters = spec.turnRadiusL * Swift.max(0.05, lengthMetersHint)
        let arcLimit = speedNowMps / Swift.max(0.02, radiusMeters)
        let maxTurn = Swift.min(arcLimit, spec.maxTurnRateDegPerSec * Double.pi / 180)

        let steerTarget = biteTarget ?? bait
        let toBait = atan2(Double(steerTarget.y - position.y), Double(steerTarget.x - position.x))
        var delta = toBait - heading
        while delta > .pi { delta -= 2 * .pi }
        while delta < -.pi { delta += 2 * .pi }
        let steerGain: Double = biteTarget != nil ? 1.2 : 0.5
        let steer = Swift.max(-maxTurn * capped, Swift.min(maxTurn * capped, delta * steerGain))
        let turn = steer + turnRate * capped * 0.3
        heading += turn

        let vpt = speedNowMps * pointsPerMeter
        position.x += CGFloat(vpt * cos(heading) * capped)
        position.y += CGFloat(vpt * sin(heading) * capped)

        // 边界：弧线折回（不瞬间反向）
        if position.y < bounds.minY { position.y = bounds.minY; heading += maxTurn * capped * 2 }
        if position.y > bounds.maxY { position.y = bounds.maxY; heading -= maxTurn * capped * 2 }
        if position.x < bounds.minX || position.x > bounds.maxX {
            heading = .pi - heading
            position.x = Swift.max(bounds.minX, Swift.min(bounds.maxX, position.x))
        }

        // 侧倾：与转向角速度成正比，上限 12°
        let tiltMax = spec.bodyTiltMaxDeg * Double.pi / 180
        let tiltTarget = Swift.max(-tiltMax, Swift.min(tiltMax, -turn / Swift.max(capped, 1e-4) * 0.09))
        bodyTilt += (tiltTarget - bodyTilt) * Swift.min(1, capped * 6)

        // 摆尾频率随速度：1.2–3.0Hz 线性映射
        let t = (speedNowMps - spec.cruiseSpeedMps.lowerBound)
            / Swift.max(0.01, spec.cruiseSpeedMps.upperBound - spec.cruiseSpeedMps.lowerBound)
        tailHz = Swift.max(spec.tailHzRange.lowerBound,
                           Swift.min(spec.tailHzRange.upperBound,
                                    spec.tailHzRange.lowerBound + (spec.tailHzRange.upperBound - spec.tailHzRange.lowerBound) * Swift.min(1, Swift.max(0, t))))

        alpha = 1
    }

    // MARK: - 受惊逃窜

    private func stepFlee(capped: Double) {
        let spec = VisualSpec.FishMotion.self
        if fleeAccelRemaining > 0 {
            let h = Swift.min(capped, fleeAccelRemaining)
            fleeVelocityMps = Swift.min(Double.random(in: spec.fleePeakSpeedMps),
                                        fleeVelocityMps + fleeAccel * h)
            fleeAccelRemaining -= h
        }
        let vpt = Swift.max(fleeVelocityMps, spec.fleePeakSpeedMps.lowerBound * 0.8) * pointsPerMeter
        position.x += CGFloat(vpt * cos(heading) * capped)
        position.y += CGFloat(vpt * sin(heading) * capped)
        // 直线 + 一次急转（受惊路径不是直线到底），全程只转一次
        if !fleeTurned, fleeAccelRemaining <= 0 {
            fleeTurned = true
            heading += Double.random(in: 0.7...1.2) * (Bool.random() ? 1 : -1)
            let tiltMax = spec.bodyTiltMaxDeg * Double.pi / 180
            bodyTilt = Swift.max(-tiltMax, Swift.min(tiltMax, bodyTilt + 0.12))
        }
        tailHz = spec.fleeTailHz
        fleeFadeRemaining -= capped
        alpha = Swift.max(0, CGFloat(fleeFadeRemaining / spec.fleeFadeDur.lowerBound))
        if fleeFadeRemaining <= 0 { hide() }
    }

    private func enterState(_ next: State, target: Double) {
        guard state != next else { return }
        state = next
        speedTargetMps = target
        transitionRemaining = Double.random(in: VisualSpec.FishMotion.stateTransition)
    }

    /// 由场景在配置时注入，用于弧度半径换算（避免 FishBehavior 依赖 ScaleModel）
    var lengthMetersHint: Double = 0.2
}
