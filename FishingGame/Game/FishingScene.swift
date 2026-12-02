import SpriteKit
import UIKit

/// SpriteKit 场景：水天、浮漂、鱼影、子线、特效。
/// v1.1.0（会一决议）：
/// - 咬口/横移动画 = GameViewModel 弹簧输出；静止晃动 = 双正弦(1.6+0.5pt)×慢包络
/// - 水花 = 重力弹道粒子（980 pt/s²，并发上限 24）
/// - 涟漪 = 三环同心 0.8/0.7/0.6s 衰减
/// - 水面 = 双正弦曲面 2.8s/3.6s
final class FishingScene: SKScene {

    private let viewModel: GameViewModel

    // MARK: 节点

    private let world = SKNode()
    private var skyNode: SKShapeNode!
    private var waterTopNode: SKShapeNode!
    private var waterDeepNode: SKShapeNode!
    private var surfaceGlint: SKShapeNode!
    private var waterOverlay: SKShapeNode!
    private var surfaceA: SKShapeNode!
    private var surfaceB: SKShapeNode!
    private var floatNode: FloatNode!
    private var fishShadow: SKShapeNode!
    private var hookLine: SKShapeNode!
    private var baitNode: SKShapeNode!
    private let fxLayer = SKNode()

    // MARK: 粒子（重力弹道，并发上限 24）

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

    init(viewModel: GameViewModel) {
        self.viewModel = viewModel
        super.init(size: CGSize(width: 390, height: 720))
        backgroundColor = DS.Palette.waterDeep.ui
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
        render(currentTime)
        runSceneEvents()
    }

    /// 点水面 = 提竿（与底部提竿按钮等价）
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        viewModel.lift()
    }

    // MARK: - 世界搭建

    private func buildWorld() {
        addChild(world)

        skyNode = makeRect(fill: DS.Palette.sky.ui)
        waterTopNode = makeRect(fill: DS.Palette.waterTop.ui)
        waterDeepNode = makeRect(fill: DS.Palette.waterDeep.ui)
        waterOverlay = makeRect(fill: DS.Palette.waterDeep.ui, alpha: 0.45)

        surfaceGlint = SKShapeNode(rectOf: CGSize(width: 1, height: 1))
        surfaceGlint.fillColor = UIColor(white: 1, alpha: 0.5)
        surfaceGlint.strokeColor = .clear
        surfaceGlint.zPosition = 2

        surfaceA = SKShapeNode()
        surfaceA.strokeColor = UIColor(white: 1, alpha: 0.16)
        surfaceA.lineWidth = 2
        surfaceA.zPosition = 3

        surfaceB = SKShapeNode()
        surfaceB.strokeColor = UIColor(white: 1, alpha: 0.10)
        surfaceB.lineWidth = 1.5
        surfaceB.zPosition = 3

        fishShadow = makeFishShape(scale: 1)
        fishShadow.alpha = 0
        fishShadow.zPosition = 4

        hookLine = SKShapeNode()
        hookLine.strokeColor = UIColor(white: 1, alpha: 0.35)
        hookLine.lineWidth = 1
        hookLine.zPosition = 5

        baitNode = SKShapeNode(circleOfRadius: 4)
        baitNode.fillColor = UIColor(red: 0.45, green: 0.3, blue: 0.1, alpha: 0.9)
        baitNode.strokeColor = .clear
        baitNode.zPosition = 5

        world.addChild(skyNode)
        world.addChild(waterTopNode)
        world.addChild(waterDeepNode)
        world.addChild(surfaceGlint)
        world.addChild(surfaceA)
        world.addChild(surfaceB)
        world.addChild(waterOverlay)
        world.addChild(fishShadow)
        world.addChild(hookLine)
        world.addChild(baitNode)

        floatNode = FloatNode(eyeUnit: eyeUnit)
        world.addChild(floatNode)

        fxLayer.zPosition = 8
        world.addChild(fxLayer)
    }

    private func makeRect(fill: UIColor, alpha: CGFloat = 1) -> SKShapeNode {
        let node = SKShapeNode(rect: CGRect(x: 0, y: 0, width: 1, height: 1))
        node.fillColor = fill.withAlphaComponent(alpha)
        node.strokeColor = .clear
        return node
    }

    // MARK: - 布局（尺寸变化时重算）

    private func layout() {
        let w = size.width
        let h = size.height
        waterY = h * 0.30
        eyeUnit = max(10, min(16, w * 0.035))

        skyNode.path = CGPath(rect: CGRect(x: 0, y: waterY, width: w, height: h - waterY), transform: nil)
        waterTopNode.path = CGPath(rect: CGRect(x: 0, y: waterY * 0.45, width: w, height: waterY * 0.55), transform: nil)
        waterDeepNode.path = CGPath(rect: CGRect(x: 0, y: 0, width: w, height: waterY * 0.45), transform: nil)
        waterOverlay.path = CGPath(rect: CGRect(x: 0, y: 0, width: w, height: waterY), transform: nil)
        waterOverlay.zPosition = 6

        surfaceGlint.path = CGPath(rect: CGRect(x: 0, y: waterY - 2, width: w, height: 4), transform: nil)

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
        let offset = viewModel.displayOffset
        let drift = viewModel.displayDrift
        let baseX = w / 2 + drift

        // 静止微晃：双正弦（1.6pt + 0.5pt）× 慢包络（决议参数）
        let envelope = 0.55 + 0.45 * sin(t * 0.21)
        let bob: CGFloat = viewModel.phase == .still
            ? CGFloat((1.6 * sin(t * 1.1) + 0.5 * sin(t * 2.7 + 1.3)) * envelope)
            : 0

        floatNode.position = CGPoint(x: baseX, y: waterY + CGFloat(offset) * eyeUnit + bob)
        floatNode.zRotation = viewModel.phase == .drift ? CGFloat(drift) * 0.004 : 0

        // 鱼影：可见时靠近饵，随水波轻摆
        let targetAlpha: CGFloat = viewModel.fishVisible ? 0.38 : 0
        fishShadow.alpha += (targetAlpha - fishShadow.alpha) * 0.12
        let fishX = baseX + 26 * CGFloat(sin(t * 1.2))
        let fishY = max(40, waterY - 70 - CGFloat(offset) * eyeUnit * 0.6)
        fishShadow.position = CGPoint(x: fishX, y: fishY)
        fishShadow.zRotation = CGFloat(sin(t * 3.0)) * 0.08

        // 子线与饵
        let floatBottom = floatNode.position.y - 34
        let baitY = max(36, waterY * 0.25)
        let baitX = baseX + CGFloat(drift) * 0.6
        let linePath = UIBezierPath()
        linePath.move(to: CGPoint(x: baseX, y: floatBottom))
        linePath.addLine(to: CGPoint(x: baitX, y: baitY))
        hookLine.path = linePath.cgPath
        baitNode.position = CGPoint(x: baitX, y: baitY)

        updateSurface(t)
    }

    /// 双正弦水面：A 层 2.5pt/110pt/2.8s，B 层 1.5pt/150pt/3.6s（决议参数）
    private func updateSurface(_ t: TimeInterval) {
        let w = size.width
        surfaceA.path = sinePath(width: w, amplitude: 2.5, wavelength: 110, period: 2.8, t: t)
        surfaceB.path = sinePath(width: w, amplitude: 1.5, wavelength: 150, period: 3.6, t: t * 0.7 + 2)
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

    // MARK: - 粒子推进（重力弹道）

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
            case .ripple:
                spawnRipple(at: floatNode.position)
            case .splash(let big):
                playSplash(big: big)
            case .scareFlash:
                playScare()
            }
        }
    }

    /// 三环同心涟漪：0.8/0.7/0.6s 依次错峰衰减（决议参数）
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
        // 8–14 滴重力弹道（决议参数）
        spawnDrops(
            origin: origin,
            count: big ? Int.random(in: 12...14) : Int.random(in: 8...10),
            vyRange: 220...340,
            radiusRange: 2.2...3.6,
            lifeRange: 0.5...0.8
        )

        // 鱼跃（缓出缓入）
        let fish = makeFishShape(scale: big ? 1.6 : 1.0)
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

    // MARK: - 形状工具

    private func makeFishShape(scale: CGFloat) -> SKShapeNode {
        let body = UIBezierPath(
            ovalIn: CGRect(x: -16 * scale, y: -7 * scale, width: 32 * scale, height: 14 * scale)
        )
        let tail = UIBezierPath()
        tail.move(to: CGPoint(x: -16 * scale, y: 0))
        tail.addLine(to: CGPoint(x: -26 * scale, y: -8 * scale))
        tail.addLine(to: CGPoint(x: -26 * scale, y: 8 * scale))
        tail.close()
        body.append(tail)
        let node = SKShapeNode(path: body.cgPath)
        node.fillColor = UIColor(red: 0.07, green: 0.22, blue: 0.32, alpha: 0.92)
        node.strokeColor = .clear
        return node
    }
}
