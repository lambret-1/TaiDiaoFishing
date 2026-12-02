import SpriteKit
import UIKit

/// SpriteKit 场景：水天、浮漂、线组、鱼影、水面水下介质特效。
/// v1.2.0（T-P0-01/02/03）：画面参数走 VisualSpec 单一真值；
/// 三层正弦波纹 + 菲涅尔近似 + 太阳反射带；水下雾化/光柱/颗粒；
/// 枣核纳米漂 + 线组配件 + 倾角滤镜；真口窗口 250–450ms 真值不动。
final class FishingScene: SKScene {

    private let viewModel: GameViewModel

    // MARK: 节点

    private let world = SKNode()
    private var skyNode: SKShapeNode!
    private var skyHorizon: SKShapeNode!
    private var waterTopNode: SKShapeNode!
    private var waterDeepNode: SKShapeNode!
    private var waterOverlay: SKShapeNode!
    private var surfaceWaves: [SKShapeNode] = []
    private var sunGlint: SKShapeNode!
    private var shaderBand: SKShapeNode!
    private var lightShafts: [SKShapeNode] = []
    private var suspendedParticles: [SKShapeNode] = []
    private var floatNode: FloatNode!
    private var rigNode: RigNode!
    private var fishShadow: SKShapeNode!
    private var fishTail: SKShapeNode!
    private let fxLayer = SKNode()

    // MARK: 水花粒子

    private final class SplashParticle {
        let node: SKShapeNode
        var velocity: CGPoint
        var life: Double
        init(node: SKShapeNode, velocity: CGPoint, life: Double) {
            self.node = node
            self.velocity = velocity
            self.life = life
        }
    }

    private var particles: [SplashParticle] = []
    private let particleCap = 24
    private let gravity: Double = 980

    // MARK: 状态

    private var lastTime: TimeInterval = 0
    private var lastLayoutSize: CGSize = .zero
    private var eyeUnit: CGFloat = 13
    private var waterY: CGFloat = 0
    private var surfaceNodesBuilt = false

    init(viewModel: GameViewModel) {
        self.viewModel = viewModel
        super.init(size: CGSize(width: 390, height: 720))
        backgroundColor = VisualColor.ui(VisualSpec.Light.anchors["waterDeep"]!)
        scaleMode = .resizeFill
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMove(to view: SKView) {
        super.didMove(to: view)
        buildWorld()
        layout()
        lastLayoutSize = size
    }

    // MARK: - 主循环

    override func update(_ currentTime: TimeInterval) {
        super.update(currentTime)
        var dt: TimeInterval
        if lastTime == 0 {
            dt = 1.0 / 60.0
        } else {
            let raw = currentTime - lastTime
            dt = min(max(raw, 1.0 / 240.0), 1.0 / 15.0)
        }
        lastTime = currentTime

        if size != lastLayoutSize {
            layout()
            lastLayoutSize = size
        }

        viewModel.tick(dt)
        updateParticles(dt)
        updateSuspended(dt)
        render(currentTime)
        runSceneEvents()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        viewModel.lift()
    }

    // MARK: - 世界搭建

    private func buildWorld() {
        addChild(world)
        let anchors = VisualSpec.Light.anchors

        skyNode = makeRect(fill: VisualColor.ui(anchors["skyZenith"]!))
        skyHorizon = makeRect(fill: VisualColor.ui(anchors["skyHorizon"]!))
        waterTopNode = makeRect(fill: VisualColor.ui(anchors["waterShallow"]!))
        waterDeepNode = makeRect(fill: VisualColor.ui(anchors["waterDeep"]!))
        waterOverlay = makeRect(fill: VisualColor.ui(anchors["submerged"]!), alpha: 0.45)

        sunGlint = SKShapeNode()
        sunGlint.fillColor = UIColor(white: 1, alpha: 1)
        sunGlint.strokeColor = .clear
        sunGlint.zPosition = 2
        sunGlint.blendMode = .screen

        shaderBand = SKShapeNode(rectOf: CGSize(width: 1, height: 1))
        shaderBand.fillColor = UIColor(white: 1, alpha: 0.10)
        shaderBand.strokeColor = .clear
        shaderBand.zPosition = 3

        fishShadow = makeFishShape(scale: 1, species: .crucian)
        fishShadow.alpha = 0
        fishShadow.zPosition = 4

        fishTail = makeTailShape(scale: 1, species: .crucian)
        fishTail.alpha = 0
        fishTail.zPosition = 4

        world.addChild(skyNode)
        world.addChild(skyHorizon)
        world.addChild(waterTopNode)
        world.addChild(waterDeepNode)
        world.addChild(sunGlint)
        world.addChild(shaderBand)
        world.addChild(waterOverlay)
        world.addChild(fishShadow)
        world.addChild(fishTail)

        floatNode = FloatNode(eyeUnit: eyeUnit)
        world.addChild(floatNode)

        rigNode = RigNode()
        world.addChild(rigNode)

        buildLightShafts()
        buildSuspended()

        fxLayer.zPosition = 8
        world.addChild(fxLayer)
    }

    private func makeRect(fill: UIColor, alpha: CGFloat = 1) -> SKShapeNode {
        let node = SKShapeNode(rect: CGRect(x: 0, y: 0, width: 1, height: 1))
        node.fillColor = fill.withAlphaComponent(alpha)
        node.strokeColor = .clear
        return node
    }

    // MARK: 光柱（2 束倾斜平行四边形，慢摆）

    private func buildLightShafts() {
        for index in 0..<VisualSpec.Underwater.shaftCount {
            let shaft = SKShapeNode(rectOf: CGSize(width: 1, height: 1))
            shaft.fillColor = UIColor(white: 1, alpha: VisualSpec.Underwater.shaftAlpha)
            shaft.strokeColor = .clear
            shaft.zPosition = 3
            shaft.userData = ["index": index]
            lightShafts.append(shaft)
            world.addChild(shaft)
        }
    }

    // MARK: 悬浮颗粒（≤18，慢速漂移）

    private func buildSuspended() {
        let count = VisualSpec.Underwater.particleMax
        for _ in 0..<count {
            let node = SKShapeNode(circleOfRadius: CGFloat.random(in: VisualSpec.Underwater.particleRadiusRange))
            node.fillColor = UIColor(white: 1, alpha: VisualSpec.Underwater.particleAlpha)
            node.strokeColor = .clear
            node.zPosition = 4
            node.userData = [
                "vx": Double.random(in: -6...6),
                "vy": Double.random(in: -4...4)
            ]
            suspendedParticles.append(node)
            world.addChild(node)
        }
    }

    private func updateSuspended(_ dt: Double) {
        for node in suspendedParticles {
            guard let data = node.userData else { continue }
            let vx = data["vx"] as? Double ?? 0
            let vy = data["vy"] as? Double ?? 0
            var p = node.position
            p.x += CGFloat(vx * dt)
            p.y += CGFloat(vy * dt)
            if p.y < 12 { p.y = waterY * 0.9 }
            if p.y > waterY - 6 { p.y = 14 }
            if p.x < 0 { p.x = size.width }
            if p.x > size.width { p.x = 0 }
            node.position = p
        }
    }

    // MARK: - 布局

    private func layout() {
        let w = size.width
        let h = size.height
        waterY = h * 0.30
        eyeUnit = max(VisualSpec.Readability.minEyeUnit, min(16, w * 0.035))

        skyNode.path = CGPath(rect: CGRect(x: 0, y: waterY, width: w, height: h - waterY), transform: nil)
        skyHorizon.path = CGPath(rect: CGRect(x: 0, y: waterY + (h - waterY) * 0.6, width: w, height: (h - waterY) * 0.4), transform: nil)
        waterTopNode.path = CGPath(rect: CGRect(x: 0, y: waterY * 0.45, width: w, height: waterY * 0.55), transform: nil)
        waterDeepNode.path = CGPath(rect: CGRect(x: 0, y: 0, width: w, height: waterY * 0.45), transform: nil)
        waterOverlay.path = CGPath(rect: CGRect(x: 0, y: 0, width: w, height: waterY), transform: nil)
        waterOverlay.zPosition = 6

        // 水线窄带（SKShader 限带：普通形状近似）
        shaderBand.path = CGPath(rect: CGRect(x: 0, y: waterY - VisualSpec.Surface.shaderBandHeight, width: w, height: VisualSpec.Surface.shaderBandHeight), transform: nil)

        // 太阳反射带：竖向亮带（screen 混合，zPosition 低于浮漂 → 不压目格）
        let bandWidth = w * VisualSpec.Surface.sunGlintWidthRatio
        sunGlint.path = CGPath(rect: CGRect(x: w * 0.68 - bandWidth / 2, y: 0, width: bandWidth, height: waterY), transform: nil)
        sunGlint.alpha = VisualSpec.Surface.sunGlintPeakAlpha * 0.6

        // 光柱布局
        for (index, shaft) in lightShafts.enumerated() {
            let width = w * VisualSpec.Underwater.shaftWidthRatio
            let x = w * (0.30 + 0.25 * CGFloat(index))
            shaft.path = CGPath(
                roundedRect: CGRect(x: x, y: 8, width: width, height: waterY - 16),
                cornerWidth: width / 3, cornerHeight: 6, transform: nil
            )
        }

        // 目格随 eyeUnit 变化时重建浮漂
        if floatNode.eyeUnit != eyeUnit {
            floatNode.removeFromParent()
            floatNode = FloatNode(eyeUnit: eyeUnit)
            world.addChild(floatNode)
        }
    }

    // MARK: - 渲染

    private func render(_ t: TimeInterval) {
        let w = size.width
        let offset = CGFloat(viewModel.displayOffset)
        let drift = CGFloat(viewModel.displayDrift)
        let tilt = CGFloat(viewModel.displayTilt)
        let baseX = w / 2 + drift

        // 静止微晃（双正弦 × 慢包络）
        let envelope = 0.55 + 0.45 * sin(t * 0.21)
        let bob: CGFloat = viewModel.phase == .still
            ? CGFloat((1.6 * sin(t * 1.1) + 0.5 * sin(t * 2.7 + 1.3)) * envelope)
            : 0

        floatNode.position = CGPoint(x: baseX, y: waterY + offset * eyeUnit + bob)
        floatNode.zRotation = tilt + (viewModel.phase == .drift ? drift * 0.004 : 0)
        floatNode.applyParallax(offsetEyes: offset)

        // 水线张力环贴吃水位置
        floatNode.waterlineRing.position = CGPoint(x: 0, y: waterY - floatNode.position.y)

        // 线组跟随
        rigNode.update(
            floatAt: CGPoint(x: baseX, y: waterY + offset * eyeUnit),
            baitY: max(36, waterY * 0.25),
            baitX: baseX + drift * 0.6,
            biteAmount: viewModel.baitBiteAmount
        )

        // 鱼影：靠近饵，摆尾 dt 积分
        let targetAlpha: CGFloat = viewModel.fishVisible
            ? max(VisualSpec.Readability.fishMinAlpha, 0.38)
            : 0
        fishShadow.alpha += (targetAlpha - fishShadow.alpha) * 0.12
        fishTail.alpha = fishShadow.alpha * VisualSpec.FishSpecies.crucian.finAlpha
        let beatHz = VisualSpec.Motion.tailBeatMinHz
            + (VisualSpec.Motion.tailBeatMaxHz - VisualSpec.Motion.tailBeatMinHz)
            * (viewModel.phase == .still ? 0.3 : 0.9)
        let beat = sin(t * beatHz * 2 * .pi)
        let fishX = baseX + 26 * CGFloat(sin(t * 1.2))
        let fishY = max(40, waterY - 70 - offset * eyeUnit * 0.6)
        fishShadow.position = CGPoint(x: fishX, y: fishY)
        fishShadow.zRotation = CGFloat(sin(t * 3.0)) * 0.08
        fishTail.position = CGPoint(x: fishX - 24, y: fishY)
        fishTail.zRotation = CGFloat(beat) * 0.35

        // 水下雾化染色：鱼影向 submerged 色偏移（会四决议 tintStrength）
        let fishColor = VisualColor.ui(VisualSpec.Light.anchors["submerged"]!)
        fishShadow.fillColor = fishColor.withAlphaComponent(0.92)
        fishShadow.strokeColor = fishColor.withAlphaComponent(0.4)

        updateSurface(t)
        updateShafts(t)
        updateSunGlint(t)
    }

    /// 三层正弦波纹（会四决议参数）
    private func updateSurface(_ t: TimeInterval) {
        let w = size.width
        if !surfaceNodesBuilt {
            for (index, wave) in VisualSpec.Surface.waves.enumerated() {
                let node = SKShapeNode()
                node.strokeColor = UIColor(white: 1, alpha: wave.alpha)
                node.lineWidth = index == 0 ? 2 : 1.5
                node.zPosition = 3
                surfaceWaves.append(node)
                world.addChild(node)
            }
            surfaceNodesBuilt = true
        }
        for (index, wave) in VisualSpec.Surface.waves.enumerated() {
            surfaceWaves[index].path = sinePath(
                width: w,
                amplitude: wave.amp,
                wavelength: wave.wavelength,
                period: wave.period,
                t: t * (index == 1 ? 0.7 : 1.0) + Double(index) * 2
            )
        }
    }

    /// 菲涅尔近似：视角越平反射越强（cos^3 衰减映射到波纹亮度）
    private func fresnelBoost() -> CGFloat {
        let f0 = VisualSpec.Surface.fresnelF0
        let cosTheta: CGFloat = 0.78   // 12° 俯角的视线-法线夹角近似
        return f0 + (1 - f0) * pow(1 - cosTheta, 3) * 8
    }

    /// 太阳反射带：慢速宽度呼吸 + 亮度微闪
    private func updateSunGlint(_ t: TimeInterval) {
        let base = VisualSpec.Surface.sunGlintPeakAlpha
        let flicker = 0.75 + 0.25 * sin(t * 2.3)
        sunGlint.alpha = base * flicker * fresnelBoost().clamped(0.5...1.4)
    }

    /// 光柱慢摆（7s 周期）
    private func updateShafts(_ t: TimeInterval) {
        let period = VisualSpec.Underwater.shaftSwingPeriod
        for (index, shaft) in lightShafts.enumerated() {
            let phase = t / period + Double(index) * 1.7
            shaft.zRotation = CGFloat(sin(phase * 2 * .pi) * 0.06)
            shaft.alpha = 0.5 + 0.5 * sin(phase * 2 * .pi + 1.2)
        }
    }

    private func sinePath(width: CGFloat, amplitude: CGFloat, wavelength: CGFloat, period: Double, t: Double) -> CGPath {
        let path = CGMutablePath()
        let steps = 36
        let phase = CGFloat(2 * Double.pi * t / period)
        for i in 0...steps {
            let x = width * CGFloat(i) / CGFloat(steps)
            let y = waterY + amplitude * sin(x / wavelength * 2 * CGFloat.pi + phase)
            if i == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }

    // MARK: - 粒子推进

    private func updateParticles(_ dt: Double) {
        var i = particles.count - 1
        while i >= 0 {
            let p = particles[i]
            let vy = Double(p.velocity.y) - gravity * dt
            let vx = Double(p.velocity.x)
            let nx = p.node.position.x + CGFloat(vx * dt)
            let ny = p.node.position.y + CGFloat(vy * dt)
            p.node.position = CGPoint(x: nx, y: ny)
            p.velocity = CGPoint(x: CGFloat(vx), y: CGFloat(vy))
            p.life -= dt
            p.node.alpha = CGFloat(max(0, min(1, p.life / 0.45)))
            if p.life <= 0 || ny < waterY - 8 {
                p.node.removeFromParent()
                particles.remove(at: i)
            }
            i -= 1
        }
    }

    private func spawnDrops(origin: CGPoint, count: Int, vyRange: ClosedRange<Double>, radiusRange: ClosedRange<CGFloat>, lifeRange: ClosedRange<Double>) {
        let budget = particleCap - particles.count
        let spawn = min(count, max(0, budget))
        for _ in 0..<spawn {
            let radius = CGFloat.random(in: radiusRange)
            let node = SKShapeNode(circleOfRadius: radius)
            node.fillColor = UIColor(white: 1, alpha: 0.85)
            node.strokeColor = .clear
            node.position = origin
            node.zPosition = 9
            fxLayer.addChild(node)
            let velocity = CGPoint(
                x: CGFloat.random(in: -70...70),
                y: CGFloat.random(in: CGFloat(vyRange.lowerBound)...CGFloat(vyRange.upperBound))
            )
            particles.append(SplashParticle(node: node, velocity: velocity, life: Double.random(in: lifeRange)))
        }
    }

    // MARK: - 特效事件

    private func runSceneEvents() {
        for event in viewModel.drainSceneEvents() {
            switch event {
            case .ripple, .baitBite:
                spawnRipple(at: floatNode.position)
            case .splash(let big):
                playSplash(big: big)
            case .scareFlash:
                playScare()
            }
        }
    }

    /// 三环同心涟漪
    private func spawnRipple(at point: CGPoint) {
        let specs: [(delay: Double, duration: Double, scale: Double)] = [
            (0.0, 0.8, 4.0),
            (0.12, 0.7, 3.4),
            (0.24, 0.6, 2.8)
        ]
        for spec in specs {
            let ring = SKShapeNode(ellipseOf: CGSize(width: 14, height: 6))
            ring.strokeColor = UIColor(white: 1, alpha: 0.7)
            ring.lineWidth = 1.5
            ring.fillColor = .clear
            ring.position = point
            ring.zPosition = 9
            let grow = SKAction.scale(to: spec.scale, duration: spec.duration)
            grow.timingMode = .easeOut
            let fade = SKAction.fadeOut(withDuration: spec.duration)
            fade.timingMode = .easeIn
            ring.run(SKAction.sequence([
                SKAction.wait(forDuration: spec.delay),
                SKAction.group([grow, fade]),
                SKAction.removeFromParent()
            ]))
            fxLayer.addChild(ring)
        }
    }

    private func playSplash(big: Bool) {
        let origin = floatNode.position
        spawnDrops(
            origin: origin,
            count: big ? Int.random(in: 12...14) : Int.random(in: 8...10),
            vyRange: 220...340,
            radiusRange: 2.2...3.6,
            lifeRange: 0.5...0.8
        )
        let fish = makeFishShape(scale: big ? 1.6 : 1.0, species: big ? .carp : .crucian)
        fish.position = CGPoint(x: origin.x, y: waterY)
        fish.zPosition = 9
        let dx = CGFloat.random(in: -20...20)
        let dy: CGFloat = big ? 190 : 130
        let up = SKAction.moveBy(x: dx, y: dy, duration: 0.45)
        up.timingMode = .easeOut
        let down = SKAction.moveBy(x: dx, y: -dy, duration: 0.4)
        down.timingMode = .easeIn
        fish.run(SKAction.sequence([
            SKAction.group([up, SKAction.rotate(byAngle: 0.5, duration: 0.45)]),
            down,
            SKAction.fadeOut(withDuration: 0.15),
            SKAction.removeFromParent()
        ]))
        fxLayer.addChild(fish)
        spawnRipple(at: origin)
        spawnRipple(at: origin)
    }

    private func playScare() {
        spawnRipple(at: floatNode.position)
        spawnDrops(
            origin: floatNode.position,
            count: 5,
            vyRange: 120...200,
            radiusRange: 1.8...2.4,
            lifeRange: 0.3...0.45
        )
    }

    // MARK: - 鱼形（会五：鲫鱼/鲤鱼解剖比例，鳞片用明暗纹理）

    private func makeFishShape(scale: CGFloat, species: VisualSpec.FishSpecies) -> SKShapeNode {
        let body = UIBezierPath(
            ovalIn: CGRect(
                x: -16 * scale,
                y: -7 * scale / species.bodyRatio * 2.4,
                width: 32 * scale,
                height: 14 * scale / species.bodyRatio * 2.4
            )
        )
        let node = SKShapeNode(path: body.cgPath)
        node.fillColor = UIColor(red: 0.07, green: 0.22, blue: 0.32, alpha: 0.92)
        node.strokeColor = .clear
        return node
    }

    private func makeTailShape(scale: CGFloat, species: VisualSpec.FishSpecies) -> SKShapeNode {
        let tail = UIBezierPath()
        let tailLen = 10 * scale * species.tailRatio * 3.3
        tail.move(to: CGPoint(x: 0, y: 0))
        tail.addLine(to: CGPoint(x: -tailLen, y: -5 * scale))
        tail.addLine(to: CGPoint(x: -tailLen * 0.7, y: 0))
        tail.addLine(to: CGPoint(x: -tailLen, y: 5 * scale))
        tail.close()
        let node = SKShapeNode(path: tail.cgPath)
        node.fillColor = UIColor(white: 1, alpha: species.finAlpha * 0.5)
        node.strokeColor = .clear
        return node
    }
}

private extension CGFloat {
    func clamped(_ range: ClosedRange<CGFloat>) -> CGFloat {
        Swift.max(range.lowerBound, Swift.min(range.upperBound, self))
    }
}
