import SpriteKit
import UIKit

/// SpriteKit 场景：水天、浮漂、鱼影、水线特效。
/// 每帧从 GameViewModel 拉取连续量渲染；离散事件由 VM 派发 SceneEvent。
final class FishingScene: SKScene {

    private let viewModel: GameViewModel

    // MARK: 节点

    private let world = SKNode()
    private var skyNode: SKShapeNode!
    private var waterTopNode: SKShapeNode!
    private var waterDeepNode: SKShapeNode!
    private var surfaceGlint: SKShapeNode!
    private var waterOverlay: SKShapeNode!   // 水下压色层（把入水部分压暗）
    private var waveA: SKShapeNode!
    private var waveB: SKShapeNode!
    private var floatNode: FloatNode!
    private var fishShadow: SKShapeNode!
    private var hookLine: SKShapeNode!
    private var baitNode: SKShapeNode!
    private let fxLayer = SKNode()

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
        surfaceGlint.fillColor = UIColor(white: 1, alpha: 0.55)
        surfaceGlint.strokeColor = .clear
        surfaceGlint.zPosition = 2

        waveA = SKShapeNode(rectOf: CGSize(width: 1, height: 1))
        waveA.fillColor = UIColor(white: 1, alpha: 0.10)
        waveA.strokeColor = .clear
        waveA.zPosition = 2
        waveB = SKShapeNode(rectOf: CGSize(width: 1, height: 1))
        waveB.fillColor = UIColor(white: 1, alpha: 0.07)
        waveB.strokeColor = .clear
        waveB.zPosition = 2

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
        world.addChild(waveA)
        world.addChild(waveB)
        world.addChild(waterOverlay)
        world.addChild(fishShadow)
        world.addChild(hookLine)
        world.addChild(baitNode)

        floatNode = FloatNode(eyeUnit: eyeUnit)
        world.addChild(floatNode)

        fxLayer.zPosition = 8
        world.addChild(fxLayer)

        startWaveAnimation()
    }

    private func makeRect(fill: UIColor, alpha: CGFloat = 1) -> SKShapeNode {
        let node = SKShapeNode(rect: CGRect(x: 0, y: 0, width: 1, height: 1))
        node.fillColor = fill.withAlphaComponent(alpha)
        node.strokeColor = .clear
        return node
    }

    private func startWaveAnimation() {
        let sway = { duration in
            SKAction.sequence([
                SKAction.moveBy(x: 40, y: 0, duration: duration),
                SKAction.moveBy(x: -80, y: 0, duration: duration * 2),
                SKAction.moveBy(x: 40, y: 0, duration: duration)
            ])
        }
        waveA.run(SKAction.repeatForever(sway(2.4)))
        waveB.run(SKAction.repeatForever(sway(3.2)))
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
        waveA.path = CGPath(rect: CGRect(x: -80, y: waterY - 9, width: w + 160, height: 3), transform: nil)
        waveB.path = CGPath(rect: CGRect(x: -80, y: waterY - 17, width: w + 160, height: 3), transform: nil)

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

        // 静止时的自然轻晃
        let bob: CGFloat = viewModel.phase == .still ? CGFloat(2.2 * sin(t * 1.6)) : 0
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

    private func spawnRipple(at point: CGPoint) {
        let ring = SKShapeNode(ellipseOf: CGSize(width: 14, height: 6))
        ring.strokeColor = UIColor(white: 1, alpha: 0.7)
        ring.lineWidth = 1.5
        ring.fillColor = .clear
        ring.position = point
        ring.zPosition = 9
        ring.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 4, duration: 0.9),
                SKAction.fadeOut(withDuration: 0.9)
            ]),
            SKAction.removeFromParent()
        ]))
        fxLayer.addChild(ring)
    }

    private func playSplash(big: Bool) {
        let origin = floatNode.position
        for _ in 0..<10 {
            let drop = SKShapeNode(circleOfRadius: 3)
            drop.fillColor = UIColor(white: 1, alpha: 0.85)
            drop.strokeColor = .clear
            drop.position = origin
            drop.zPosition = 9
            let dx = CGFloat.random(in: -50...50)
            let dy = CGFloat.random(in: 60...140)
            drop.run(SKAction.sequence([
                SKAction.moveBy(x: dx, y: dy, duration: 0.35),
                SKAction.moveBy(x: dx * 0.3, y: -dy - 60, duration: 0.3),
                SKAction.fadeOut(withDuration: 0.15),
                SKAction.removeFromParent()
            ]))
            fxLayer.addChild(drop)
        }

        let fish = makeFishShape(scale: big ? 1.6 : 1.0)
        fish.position = CGPoint(x: origin.x, y: waterY)
        fish.zPosition = 9
        let dx = CGFloat.random(in: -20...20)
        let dy: CGFloat = big ? 180 : 120
        fish.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: dx, y: dy, duration: 0.45),
                SKAction.rotate(byAngle: 0.6, duration: 0.45)
            ]),
            SKAction.moveBy(x: dx, y: -dy, duration: 0.4),
            SKAction.fadeOut(withDuration: 0.2),
            SKAction.removeFromParent()
        ]))
        fxLayer.addChild(fish)
        spawnRipple(at: origin)
        spawnRipple(at: origin)
    }

    private func playScare() {
        let origin = floatNode.position
        spawnRipple(at: origin)
        for _ in 0..<6 {
            let drop = SKShapeNode(circleOfRadius: 2)
            drop.fillColor = UIColor(white: 1, alpha: 0.6)
            drop.strokeColor = .clear
            drop.position = origin
            drop.zPosition = 9
            drop.run(SKAction.sequence([
                SKAction.moveBy(x: CGFloat.random(in: -60...60), y: 40, duration: 0.3),
                SKAction.fadeOut(withDuration: 0.2),
                SKAction.removeFromParent()
            ]))
            fxLayer.addChild(drop)
        }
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
