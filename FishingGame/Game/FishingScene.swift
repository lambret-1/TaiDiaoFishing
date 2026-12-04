import SpriteKit
import UIKit

/// 3D 方向确认前的 2D 表示层（议题二收口版）：
/// - V-01 米制基准：尺寸全部经 `ScaleModel` 换算，水面占屏 62%，浮漂静止点距底边 62%
/// - V-02 真鱼可见：未中鱼只给极淡鱼星；中鱼瞬间写实贴图跃水，遛鱼期水下可见鱼影
/// - V-03 写实贴图 + warp 形变（`FishBodyNode`）
/// - V-04 点水面即提竿，按下同帧给反馈
/// - V-05 场景内不出任何判定文字（文字统一交 SwiftUI 顶部横幅）
final class FishingScene: SKScene {

    private let viewModel: GameViewModel

    // MARK: 节点

    private let world = SKNode()
    private var skyNode: SKShapeNode!
    private var skyHorizon: SKShapeNode!
    private var waterSprite: SKSpriteNode!
    private var skyWedge: SKShapeNode!
    private var waterlineStroke: SKShapeNode!
    private var reflectionBand: SKShapeNode!
    private var surfaceWaves: [SKShapeNode] = []
    private var sunGlint: SKShapeNode!
    private var lightShafts: [SKSpriteNode] = []
    private var suspendedParticles: [SKShapeNode] = []
    private var floatNode: FloatNode!
    private var rigNode: RigNode!
    private var rodNode: RodNode!
    private var fishBody: FishBodyNode!
    private var fishBehavior = FishBehavior()
    private var bgFish: [(body: FishBodyNode, behavior: FishBehavior)] = []
    private var shoreline = ShorelineNode()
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

    /// 世界是否已搭好（didMove 可能被多次调用，防重复 addChild 崩溃）。
    private var didBuildWorld = false

    private var particles: [SplashParticle] = []
    private let particleCap = 28
    private let gravity: Double = 980

    // MARK: 状态

    private var lastTime: TimeInterval = 0
    private var lastLayoutSize: CGSize = .zero
    private var scale = ScaleModel(ppu: 600)
    private var eyeUnit: CGFloat = 11
    private var rigPPU: CGFloat = 0
    private var waterY: CGFloat = 0

    // 咬口因果链（UI v2.3）：目标鱼可见性 / 入饵补间 / 接触帧
    private var targetFishActive = false
    private var fishSpawnPoint: CGPoint = .zero
    private var fishContactProgress: CGFloat = 0
    private var fishPresenceAlpha: CGFloat = 0
    private var contactReached = false

    /// 咬口因果链阈值（DOC-UI §4.4）
    private static let contactTweenSeconds: Double = 0.55   // PARAM:bite.contactTweenSeconds
    private static let contactBodyRatio: CGFloat = 0.08     // PARAM:bite.contactBodyRatio
    private static let preContactMaxEyes: Double = 0.25     // PARAM:bite.preContactFloatMaxEyes
    private var surfaceNodesBuilt = false
    private var waterTexture: SKTexture?
    private var baitPoint: CGPoint = .zero
    private var starTimer: Double = 0
    private var lastFrameDt: Double = 1.0 / 60.0

    // MARK: R5 水域表现层挂载点（只改颜色 / alpha，不动节点结构与物理）

    private var zoneEnvironment: ZoneEnvironment?
    private var bottomOverlay: SKShapeNode!
    private var fogOverlay: SKShapeNode!

    init(viewModel: GameViewModel) {
        self.viewModel = viewModel
        super.init(size: CGSize(width: 390, height: 720))
        backgroundColor = VisualColor.ui(0x0C3556)
        scaleMode = .resizeFill
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func anchorColor(_ key: String, fallback: UInt32) -> UIColor {
        VisualColor.ui(VisualSpec.Light.anchors[key] ?? fallback)
    }

    /// R5：按水域表现参数刷新底质色 / 水面色 / 水下雾 alpha；节点结构与物理不变。
    func apply(zone: WaterZone) {
        let env = zone.environment
        zoneEnvironment = env
        applyEnvironment(env)
    }

    private func applyEnvironment(_ env: ZoneEnvironment) {
        waterSprite?.color = env.waterTint
        waterSprite?.colorBlendFactor = 0.35
        bottomOverlay?.fillColor = env.bottomColor
        fogOverlay?.fillColor = env.waterTint
        // 水下雾上限沿用既有 FishRender 0.25 混色边界，越界夹紧。
        let fogAlpha = min(env.fogAlpha, Double(VisualSpec.FishRender.depthFogMaxBlend))
        fogOverlay?.alpha = CGFloat(fogAlpha)
    }

    override func didMove(to view: SKView) {
        super.didMove(to: view)
        buildWorld()
        layout()
        if let env = zoneEnvironment { applyEnvironment(env) }
        lastLayoutSize = size
    }

    // MARK: - 主循环

    override func update(_ currentTime: TimeInterval) {
        super.update(currentTime)
        if viewModel.consumeClockReset() { lastTime = 0 }
        var dt: TimeInterval
        if lastTime == 0 || currentTime < lastTime {
            dt = 1.0 / 60.0
        } else {
            // S-05：真实 dt 交给固定步长累加器，真口窗口按墙钟计时
            dt = min(max(currentTime - lastTime, 0), 0.25)
        }
        lastTime = currentTime
        lastFrameDt = dt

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

    // MARK: - 输入（V-04：点水面即提竿）

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)
        // 左侧 60pt 留给「边缘左滑收竿」手势，避免与系统返回手势打架
        guard point.x > 60, waterY > 0, point.y <= waterY + 6 else { return }
        viewModel.pressFeedback()
        playPressFeedback(at: point)
        viewModel.lift()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
    }

    // MARK: - 世界搭建

    private func buildWorld() {
        // 幂等闸门：SKScene.didMove 在「重新挂到另一个 SKView」时会被再次调用，
        // 重复 addChild(world) 会抛 "SKNode which already has a parent" 直接崩溃；
        // 首启预览卡与快照测试都会把场景挂进离屏 SKView，必须防重入。
        guard !didBuildWorld else { return }
        didBuildWorld = true

        scale = ScaleModel(size: size)
        addChild(world)

        skyNode = makeRect(fill: anchorColor("skyZenith", fallback: 0xBFE0F2))
        skyHorizon = makeRect(fill: anchorColor("skyHorizon", fallback: 0xD8ECF4))

        // 渐变水体：预烘焙纹理挂 SKSpriteNode（移除 SKShapeNode 渐变填充的高危路径，B-01）
        waterSprite = SKSpriteNode()
        waterSprite.color = .white
        waterSprite.zPosition = 1

        // R5 水域配色挂载层：底质色沉底条 + 水下雾 overlay；只承载颜色 / alpha，不参与物理。
        bottomOverlay = SKShapeNode()
        bottomOverlay.fillColor = .clear
        bottomOverlay.strokeColor = .clear
        bottomOverlay.zPosition = 1.2
        fogOverlay = SKShapeNode()
        fogOverlay.fillColor = .clear
        fogOverlay.strokeColor = .clear
        fogOverlay.alpha = 0
        fogOverlay.zPosition = 1.4
        // 这两个 overlay 在下方统一按 zPosition 顺序挂载，此处不得重复 addChild。

        skyWedge = SKShapeNode()
        skyWedge.fillColor = anchorColor("skyZenith", fallback: 0xBFE0F2)
        skyWedge.strokeColor = .clear
        skyWedge.zPosition = 1.5

        reflectionBand = SKShapeNode()
        reflectionBand.fillColor = UIColor(white: 1, alpha: VisualSpec.Surface.reflectionBandAlpha)
        reflectionBand.strokeColor = .clear
        reflectionBand.blendMode = .screen
        reflectionBand.zPosition = 2

        waterlineStroke = SKShapeNode()
        waterlineStroke.strokeColor = UIColor(white: 1, alpha: VisualSpec.Surface.waterlineStrokeAlpha)
        waterlineStroke.lineWidth = VisualSpec.Surface.waterlineStrokeWidthPt
        waterlineStroke.fillColor = .clear
        waterlineStroke.zPosition = 3

        sunGlint = SKShapeNode()
        sunGlint.fillColor = UIColor(white: 1, alpha: 1)
        sunGlint.strokeColor = .clear
        sunGlint.zPosition = 5.2
        sunGlint.blendMode = .screen

        // 目标鱼：未中鱼不可见（V-02），中鱼后切换为真实鱼种贴图
        fishBody = FishBodyNode(species: .crucian,
                                lengthMeters: scale.fishLength(species: .crucian, adult: true),
                                pose: .side,
                                stage: .adult,
                                scale: scale)
        fishBody.alpha = 0
        fishBody.zPosition = 4

        // 背景鱼：幼体档写实贴图，远、淡、慢
        let bgSpecs = VisualSpec.FishSchool.entries
        for (index, spec) in bgSpecs.enumerated() {
            let species: VisualSpec.FishSpecies = index == 0 ? .crucian : .grass
            let meters = scale.fishLength(species: species, adult: false, random: false)
            let body = FishBodyNode(species: species,
                                    lengthMeters: meters,
                                    pose: .side,
                                    stage: .juvenile,
                                    scale: scale)
            body.alpha = 0
            body.zPosition = 4
            bgFish.append((body, FishBehavior()))
            world.addChild(body)
        }

        world.addChild(skyNode)
        world.addChild(skyHorizon)
        world.addChild(waterSprite)
        world.addChild(bottomOverlay)
        world.addChild(fogOverlay)
        world.addChild(skyWedge)
        world.addChild(reflectionBand)
        world.addChild(waterlineStroke)
        world.addChild(sunGlint)
        world.addChild(fishBody)

        world.addChild(shoreline)

        rodNode = RodNode(scale: scale)
        world.addChild(rodNode)

        floatNode = FloatNode(scale: scale)
        world.addChild(floatNode)

        rigNode = RigNode(scale: scale)
        rigPPU = scale.ppu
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

    /// U-01：体积光只允许 2 层软边，additive 混合、峰值 ≤0.06、随水深线性衰减到 0。
    /// 软边由预烘焙纹理的横向 0→峰值→0 平滑衰减实现，禁止用矩形遮罩冒充光柱。
    private func buildLightShafts() {
        let spec = VisualSpec.Underwater.self
        let texture = Self.makeShaftTexture(softEdge: spec.shaftSoftEdgeRatio)
        for index in 0..<spec.shaftCount {
            let shaft = SKSpriteNode(texture: texture)
            shaft.blendMode = .add
            shaft.color = .white
            shaft.colorBlendFactor = 0
            shaft.alpha = spec.shaftPeakAlpha
            // 水体(1) 之后、鱼(4) 之前
            shaft.zPosition = 2.2 + CGFloat(index) * 0.01
            shaft.userData = ["index": index]
            lightShafts.append(shaft)
            world.addChild(shaft)
        }
    }

    /// 横向软边纹理：alpha 在束宽内按 sin² 从 0 升到峰值再回到 0；纵向自水面到水底线性衰减
    static func makeShaftTexture(softEdge: CGFloat) -> SKTexture {
        let w = 64
        let h = 128
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: w, height: h))
        let image = renderer.image { ctx in
            let c = ctx.cgContext
            for x in 0..<w {
                let u = CGFloat(x) / CGFloat(w - 1)          // 0…1 横向
                let env = sin(CGFloat.pi * u)                        // 0→1→0 平滑
                let edge = Swift.max(0, Swift.min(1, env / Swift.max(0.01, softEdge)))
                let horizontal = edge * edge                  // 平滑收边
                for y in 0..<h {
                    let v = CGFloat(y) / CGFloat(h - 1)       // 0 = 水面（纹理顶部）
                    let depth = 1 - v                          // 随水深线性衰减到 0
                    let a = horizontal * depth
                    guard a > 0.002 else { continue }
                    c.setFillColor(UIColor(white: 1, alpha: a).cgColor)
                    c.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        return texture
    }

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
        guard w > 0, h > 0 else { return }

        scale = ScaleModel(size: size)
        // V-01：水面占屏 62%（镜头口径 55–65%），浮漂静止点即水线高度（距底边 62%）
        waterY = scale.waterHeight(in: h)
        eyeUnit = scale.floatEyeUnit

        skyNode.path = CGPath(rect: CGRect(x: 0, y: waterY - 4, width: w, height: h - waterY + 4), transform: nil)
        skyHorizon.path = CGPath(rect: CGRect(x: 0, y: waterY + (h - waterY) * 0.6, width: w, height: (h - waterY) * 0.4), transform: nil)

        let waveAmp = VisualSpec.Surface.waves.first?.amp ?? 2.5
        let waterTop = waterY + waveAmp + 2
        if waterTexture == nil {
            waterTexture = SKTexture(image: makeWaterGradient())
        }
        waterSprite.texture = waterTexture
        waterSprite.size = CGSize(width: w, height: waterTop)
        waterSprite.position = CGPoint(x: w / 2, y: waterTop / 2)
        bottomOverlay.path = CGPath(rect: CGRect(x: 0, y: 0, width: w, height: waterY * 0.45), transform: nil)
        fogOverlay.path = CGPath(rect: CGRect(x: 0, y: 0, width: w, height: waterTop), transform: nil)
        skyWedge.path = wedgePath(width: w, topY: waterTop, t: 0)

        reflectionBand.path = CGPath(
            rect: CGRect(x: 0, y: waterY - VisualSpec.Surface.reflectionBandHeightPt,
                         width: w, height: VisualSpec.Surface.reflectionBandHeightPt),
            transform: nil
        )

        sunGlint.path = CGPath(rect: CGRect(
            x: -VisualSpec.Surface.sunGlintWidthPt / 2,
            y: -VisualSpec.Surface.sunGlintLengthPt,
            width: VisualSpec.Surface.sunGlintWidthPt,
            height: VisualSpec.Surface.sunGlintLengthPt
        ), transform: nil)

        let shaftWidth = w * VisualSpec.Underwater.shaftWidthRatio
        for (index, shaft) in lightShafts.enumerated() {
            let x = w * (0.32 + 0.30 * CGFloat(index))
            shaft.size = CGSize(width: shaftWidth, height: Swift.max(1, waterY - 8))
            shaft.position = CGPoint(x: x, y: (waterY - 8) / 2)
            shaft.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        }

        // 浮漂：目格或屏幕尺寸变化时重建（米制尺寸随 PPU 变化）
        if floatNode.eyeUnit != eyeUnit {
            floatNode.removeFromParent()
            floatNode = FloatNode(scale: scale)
            world.addChild(floatNode)
        }

        // 线组配件尺寸随 PPU 变化时重建
        if abs(rigPPU - scale.ppu) > 0.5 {
            rigNode.removeFromParent()
            rigNode = RigNode(scale: scale)
            rigPPU = scale.ppu
            world.addChild(rigNode)
        }

        rodNode.layout(size: size,
                       tip: CGPoint(x: w / 2 + scale.pt(meters: 0.10),
                                    y: waterY + scale.pt(meters: 0.16)))

        shoreline.build(width: w, waterY: waterY, floatBaseX: w / 2)
    }

    // MARK: - 渲染

    private func render(_ t: TimeInterval) {
        let w = size.width
        guard waterY > 0, w > 0 else { return }
        // 接触门闩：鱼嘴未到饵前，漂相最多 0.25 目；只限幅显示，不改判定真值。
        var displayOffset = viewModel.displayOffset
        if viewModel.fishVisible, !contactReached, abs(displayOffset) > Self.preContactMaxEyes {
            displayOffset = displayOffset > 0 ? Self.preContactMaxEyes : -Self.preContactMaxEyes
        }
        let offset = CGFloat(displayOffset)
        let drift = CGFloat(viewModel.displayDrift)
        let tilt = CGFloat(viewModel.displayTilt)
        let baseX = w / 2 + drift

        let envelope = 0.55 + 0.45 * sin(t * 0.21)
        let bob: CGFloat = viewModel.phase == .still
            ? CGFloat((1.6 * sin(t * 1.1) + 0.5 * sin(t * 2.7 + 1.3)) * envelope)
            : 0

        let baitY = max(scale.pt(meters: 0.22), waterY * 0.25)
        let baitX = baseX + drift * 0.6
        baitPoint = CGPoint(x: baitX, y: baitY)

        let preSink = CGFloat(viewModel.baitBiteAmount) * eyeUnit * 0.12

        // V-06：露出目数基准 = 钓目（默认 2），黑漂时整体没入水面
        let restEyes = CGFloat(viewModel.tuning.restEyes)
        let submergedEyes = Swift.max(0, CGFloat(VisualSpec.Float.eyeSegments) - restEyes)
        let floatY = waterY - submergedEyes * eyeUnit + offset * eyeUnit + bob - preSink
        floatNode.position = CGPoint(x: baseX, y: floatY)
        floatNode.zRotation = tilt + (viewModel.phase == .drift ? drift * 0.004 : 0)
        floatNode.applyParallax(offsetEyes: offset)
        floatNode.waterlineRing.position = CGPoint(x: 0, y: waterY - floatNode.position.y)

        rigNode.update(
            floatAt: CGPoint(x: baseX, y: floatY),
            baitY: baitY,
            baitX: baitX,
            biteAmount: viewModel.baitBiteAmount
        )

        let fishBounds = CGRect(
            x: 40, y: max(40, waterY * 0.42),
            width: w - 80, height: waterY - max(40, waterY * 0.42) - 16
        )

        // ---- 目标鱼 ----
        if viewModel.isShowingCatchFish {
            // V-02：遛鱼阶段，水下可见真实鱼影，随挣扎摆动
            let lengthMeters = viewModel.catchLengthMeters
            if fishBody.species != viewModel.catchSpecies || fishBody.lengthMeters != lengthMeters {
                fishBody.configure(species: viewModel.catchSpecies,
                                   lengthMeters: lengthMeters,
                                   pose: .side,
                                   stage: .adult,
                                   scale: scale)
            }
            let struggle = sin(t * 3.4)
            fishBody.position = CGPoint(x: baseX - scale.pt(meters: 0.05) + CGFloat(struggle) * 14,
                                        y: waterY - scale.pt(meters: 0.16) + CGFloat(sin(t * 1.9)) * 10)
            fishBody.zRotation = CGFloat(struggle) * 0.22 + .pi
            fishBody.setStruggle(0.22)
            fishBody.beatTail(dt: lastFrameDt, hz: Self.tailHz(for: viewModel.catchSpecies, fast: true))
            fishBody.applyFog(depth: waterY - fishBody.position.y, opaque: true)
            fishBody.alpha = 1
            fishPresenceAlpha = 0
            targetFishActive = false
            contactReached = false
        } else if viewModel.fishVisible {
            // 咬口因果链：引擎 fishEntered 后目标鱼必须出现，并先于任何漂相抵达钩饵。
            if !targetFishActive {
                targetFishActive = true
                fishBehavior.configure(bounds: fishBounds, homeX: baseX)
                fishBehavior.pointsPerMeter = Double(scale.ppu)
                fishBehavior.lengthMetersHint = fishBody.lengthMeters
                fishBehavior.enter(near: baitPoint)
                // 从左侧入场、头朝右（贴图已翻面），避免 180° 旋转导致鱼体倒置。
                fishSpawnPoint = CGPoint(x: rigNode.hookMouthAnchor.x - fishBody.bodyLengthPt * 1.25,
                                         y: rigNode.hookMouthAnchor.y - 8)
                fishContactProgress = 0
                fishPresenceAlpha = 0
            }

            let hook = rigNode.hookMouthAnchor
            let desired = CGPoint(x: hook.x - fishBody.bodyLengthPt * 0.42,
                                  y: hook.y + 1)
            fishContactProgress = Swift.min(1, fishContactProgress + CGFloat(lastFrameDt) / CGFloat(Self.contactTweenSeconds))
            let k = 1 - CGFloat(pow(1 - Double(fishContactProgress), 3))
            let pos = CGPoint(x: fishSpawnPoint.x + (desired.x - fishSpawnPoint.x) * k,
                              y: fishSpawnPoint.y + (desired.y - fishSpawnPoint.y) * k)
            fishBody.position = pos
            // 头朝右（贴图已翻面），带 1.7Hz 微摆
            fishBody.zRotation = CGFloat(sin(t * 1.7)) * 0.02
            fishPresenceAlpha = Swift.min(0.88, fishPresenceAlpha + CGFloat(lastFrameDt) * 3.2)
            fishBody.alpha = fishPresenceAlpha
            fishBody.setStruggle(0.05)
            fishBody.beatTail(dt: lastFrameDt, hz: 2.2)
            fishBody.applyFog(depth: Swift.max(0, waterY - pos.y))

            let mouth = fishBody.mouthPointInScene
            let distance = hypot(mouth.x - hook.x, mouth.y - hook.y)
            contactReached = distance <= Swift.max(3, fishBody.bodyLengthPt * Self.contactBodyRatio)
        } else {
            // 未进窝 / 已离场：沿用行为层，可见度淡出。
            targetFishActive = false
            contactReached = false
            fishPresenceAlpha = Swift.max(0, fishPresenceAlpha - CGFloat(lastFrameDt) * 4)
            fishBody.alpha = fishPresenceAlpha
            fishBehavior.configure(bounds: fishBounds, homeX: baseX)
            fishBehavior.pointsPerMeter = Double(scale.ppu)
            fishBehavior.lengthMetersHint = fishBody.lengthMeters
            fishBehavior.biteTarget = nil
            fishBehavior.step(dt: lastFrameDt, bait: baitPoint, floatX: baseX)
            fishBody.position = fishBehavior.position
            fishBody.zRotation = CGFloat(fishBehavior.heading) + CGFloat(fishBehavior.bodyTilt)
            fishBody.beatTail(dt: lastFrameDt, hz: fishBehavior.tailHz)
        }

        // ---- 鱼星：未中鱼时只给极淡环境暗示 ----
        starTimer -= lastFrameDt
        if viewModel.fishVisible, !viewModel.isShowingCatchFish, starTimer <= 0 {
            starTimer = Double.random(in: 0.45...0.85)
            spawnFishStars(at: baitPoint)
        }

        // ---- 背景鱼 ----
        let bgSpecs = VisualSpec.FishSchool.entries
        for (index, entry) in bgFish.enumerated() {
            let spec = bgSpecs[min(index, bgSpecs.count - 1)]
            if entry.behavior.state == .hidden {
                let center = CGPoint(x: w * (index == 0 ? 0.25 : 0.75), y: waterY * spec.depthFrac)
                entry.behavior.launch(bounds: fishBounds,
                                      center: center,
                                      speedFactor: spec.speedFactor,
                                      heading: spec.heading)
            }
            entry.behavior.configure(bounds: fishBounds, homeX: baseX)
            entry.behavior.pointsPerMeter = Double(scale.ppu)
            entry.behavior.lengthMetersHint = entry.body.lengthMeters
            entry.behavior.step(dt: lastFrameDt, bait: baitPoint, floatX: baseX)
            entry.body.position = entry.behavior.position
            entry.body.zRotation = CGFloat(entry.behavior.heading) + CGFloat(entry.behavior.bodyTilt)
            entry.body.applyFog(depth: max(0, waterY - entry.body.position.y))
            entry.body.alpha = entry.behavior.alpha * spec.alphaScale
            entry.body.beatTail(dt: lastFrameDt, hz: entry.behavior.tailHz)
        }

        updateSurface(t)
        updateShafts(t)
        updateSunGlint(t, floatX: baseX)
        shoreline.step(dt: lastFrameDt, floatX: baseX)

        // 竿身随漂位轻移（竿稍始终指向浮漂上方）
        rodNode.position = CGPoint(x: drift * 0.4, y: 0)
    }

    /// 三层正弦波纹 + 水线描边（菲涅尔增益）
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
        let boost = fresnelBoost()
        for (index, wave) in VisualSpec.Surface.waves.enumerated() {
            surfaceWaves[index].path = sinePath(
                width: w,
                amplitude: wave.amp,
                wavelength: wave.wavelength,
                period: wave.period,
                t: t * (index == 1 ? 0.7 : 1.0) + Double(index) * 2
            )
            surfaceWaves[index].strokeColor = UIColor(white: 1, alpha: min(1, wave.alpha * boost))
        }

        let waveAmp = VisualSpec.Surface.waves.first?.amp ?? 2.5
        let waterTop = waterY + waveAmp + 2
        skyWedge.path = wedgePath(width: w, topY: waterTop, t: t)
        waterlineStroke.path = waveTopPath(width: w, t: t)
        waterlineStroke.alpha = min(1, VisualSpec.Surface.waterlineStrokeAlpha * boost)
    }

    private func fresnelBoost() -> CGFloat {
        let f0 = VisualSpec.Surface.fresnelF0
        let cosTheta: CGFloat = 0.78
        return f0 + (1 - f0) * pow(1 - cosTheta, 3) * 8
    }

    private func updateSunGlint(_ t: TimeInterval, floatX: CGFloat) {
        let spec = VisualSpec.Surface.self
        let sway = spec.sunGlintSwayPt * CGFloat(sin(t * 2 * .pi / spec.sunGlintSwayPeriod))
        sunGlint.position = CGPoint(x: floatX + spec.sunGlintFollowOffsetPt + sway, y: waterY)
        let base = spec.sunGlintPeakAlpha
        let flicker = 0.75 + 0.25 * sin(t * 2.3)
        sunGlint.alpha = base * flicker * fresnelBoost().clamped(0.5...1.4)
    }

    /// 鱼种摆尾基准频率：鲫偏快、鲤居中、草/青偏慢（1.2–3.0Hz）
    static func tailHz(for species: VisualSpec.FishSpecies, fast: Bool) -> Double {
        let base: Double
        switch species {
        case .crucian: base = 3.0
        case .carp: base = 2.2
        case .grass: base = 1.6
        case .black: base = 1.4
        }
        return fast ? Swift.min(3.0, base * 1.15) : base
    }

    /// U-01：只做缓慢摆动（±0.06 rad），峰值不透明度恒 ≤0.06，禁止闪烁式加亮
    private func updateShafts(_ t: TimeInterval) {
        let spec = VisualSpec.Underwater.self
        for (index, shaft) in lightShafts.enumerated() {
            let phase = t / spec.shaftSwingPeriod + Double(index) * 1.7
            shaft.zRotation = CGFloat(sin(phase * 2 * .pi)) * spec.shaftSwingRadians
            shaft.alpha = spec.shaftPeakAlpha
        }
    }

    private func waveTopPath(width: CGFloat, t: Double) -> CGPath {
        let wave = VisualSpec.Surface.waves[0]
        let phase = CGFloat(2 * .pi * t / wave.period)
        let path = CGMutablePath()
        let steps = 36
        for i in 0...steps {
            let x = width * CGFloat(i) / CGFloat(steps)
            let y = waterY + wave.amp * sin(x / wave.wavelength * 2 * .pi + phase)
            if i == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }

    private func wedgePath(width: CGFloat, topY: CGFloat, t: Double) -> CGPath {
        let wave = VisualSpec.Surface.waves[0]
        let phase = CGFloat(2 * .pi * t / wave.period)
        let path = CGMutablePath()
        let steps = 36
        path.move(to: CGPoint(x: 0, y: topY))
        path.addLine(to: CGPoint(x: 0, y: waterY + wave.amp * sin(phase)))
        for i in 0...steps {
            let x = width * CGFloat(i) / CGFloat(steps)
            let y = waterY + wave.amp * sin(x / wave.wavelength * 2 * .pi + phase)
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: width, y: topY))
        path.closeSubpath()
        return path
    }

    private func sinePath(width: CGFloat, amplitude: CGFloat, wavelength: CGFloat,
                          period: Double, t: Double, centerY: CGFloat? = nil) -> CGPath {
        let center = centerY ?? waterY
        let path = CGMutablePath()
        let steps = 36
        let phase = CGFloat(2 * Double.pi * t / period)
        for i in 0...steps {
            let x = width * CGFloat(i) / CGFloat(steps)
            let y = center + amplitude * sin(x / wavelength * 2 * CGFloat.pi + phase)
            if i == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }

    private func makeWaterGradient() -> UIImage {
        let size = CGSize(width: 2, height: 256)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let c = ctx.cgContext
            // U-01-3：只有一层垂直渐变（水面亮→水底暗，色相连续），无横向条带
            let shallow = anchorColor("waterShallow", fallback: 0x2C6E9E)
            let mid = anchorColor("submerged", fallback: 0x123F63)
            let deep = anchorColor("waterDeep", fallback: 0x0C3556)
            let colors = [shallow.cgColor, mid.cgColor, deep.cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: colors,
                                     locations: [0, 0.45, 1]) {
                c.drawLinearGradient(grad,
                                     start: CGPoint(x: 0, y: 0),
                                     end: CGPoint(x: 0, y: size.height),
                                     options: [])
            }
        }
    }

    // MARK: - 粒子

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

    private func spawnDrops(origin: CGPoint, count: Int,
                            vyRange: ClosedRange<Double>,
                            radiusRange: ClosedRange<CGFloat>,
                            lifeRange: ClosedRange<Double>) {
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
            particles.append(SplashParticle(node: node, velocity: velocity,
                                            life: Double.random(in: lifeRange)))
        }
    }

    /// 鱼星：极淡小气泡，缓慢上浮（V-02：未中鱼只给环境暗示，不露鱼）
    private func spawnFishStars(at point: CGPoint) {
        for _ in 0..<Int.random(in: 2...3) {
            let node = SKShapeNode(circleOfRadius: CGFloat.random(in: 0.8...1.6))
            node.fillColor = UIColor(white: 1, alpha: 0.22)
            node.strokeColor = .clear
            node.position = CGPoint(x: point.x + CGFloat.random(in: -14...14),
                                    y: point.y + CGFloat.random(in: -6...6))
            node.zPosition = 7
            fxLayer.addChild(node)
            let rise = SKAction.moveBy(x: CGFloat.random(in: -4...4), y: CGFloat.random(in: 16...30),
                                       duration: Double.random(in: 0.9...1.4))
            rise.timingMode = .easeOut
            node.run(SKAction.sequence([SKAction.group([rise, SKAction.fadeOut(withDuration: 1.2)]),
                                        SKAction.removeFromParent()]))
        }
    }

    // MARK: - 事件

    private func runSceneEvents() {
        for event in viewModel.drainSceneEvents() {
            switch event {
            case .ripple, .baitBite:
                spawnRipple(at: floatNode.position)
            case .splash(let big):
                playSplash(big: big)
            case .scareFlash:
                playScare()
            case .fishFlee:
                fishBehavior.flee()
            case .fishEntered:
                fishBehavior.enter(near: baitPoint)
            case .fishLeft:
                fishBehavior.hide()
            case .press:
                rodNode.snap()
            case .hookedShow(let speciesKey, let big):
                playBreach(speciesKey: speciesKey, big: big)
            }
        }
    }

    /// V-04：按下即反馈（竿稍抖 + 水花 + 漂身高亮），与判定同帧
    private func playPressFeedback(at point: CGPoint) {
        spawnDrops(origin: point, count: 4, vyRange: 90...150,
                   radiusRange: 1.2...2.0, lifeRange: 0.22...0.32)
        spawnRipple(at: point)
        let flash = SKShapeNode(ellipseOf: CGSize(width: floatNode.bodyDiameter + 8,
                                                   height: floatNode.bodyDiameter + 8))
        flash.fillColor = UIColor(white: 1, alpha: 0.35)
        flash.strokeColor = .clear
        flash.position = floatNode.position
        flash.zPosition = 8
        fxLayer.addChild(flash)
        flash.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.12),
                                     SKAction.removeFromParent()]))
    }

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
        spawnDrops(origin: origin,
                   count: big ? Int.random(in: 12...16) : Int.random(in: 8...10),
                   vyRange: 220...340,
                   radiusRange: 2.2...3.6,
                   lifeRange: 0.5...0.8)
        spawnRipple(at: origin)
        spawnRipple(at: origin)
    }

    /// V-02：中鱼瞬间真实鱼体跃出水面（写实出水姿态贴图 + 水花）
    private func playBreach(speciesKey: String, big: Bool) {
        let species = VisualSpec.FishSpecies(rawValue: speciesKey) ?? .crucian
        let length = viewModel.catchLengthMeters
        let fish = FishBodyNode(species: species, lengthMeters: length,
                                pose: .breach, stage: .adult, scale: scale)
        let start = CGPoint(x: floatNode.position.x, y: waterY - 6)
        fish.position = start
        fish.zPosition = 9
        fish.alpha = 1
        let rise = SKAction.moveBy(x: CGFloat.random(in: -16...16),
                                   y: big ? 210 : 150, duration: 0.46)
        rise.timingMode = .easeOut
        let hang = SKAction.wait(forDuration: 0.10)
        let fall = SKAction.moveBy(x: 0, y: big ? -206 : -146, duration: 0.38)
        fall.timingMode = .easeIn
        let tiltUp = SKAction.rotate(toAngle: 0.18, duration: 0.46)
        let tiltDown = SKAction.rotate(toAngle: -0.12, duration: 0.38)
        fish.run(SKAction.sequence([
            SKAction.group([rise, tiltUp]),
            hang,
            SKAction.group([fall, tiltDown]),
            SKAction.run { [weak self] in
                guard let self else { return }
                self.spawnDrops(origin: CGPoint(x: self.floatNode.position.x, y: self.waterY),
                                count: 8, vyRange: 120...200,
                                radiusRange: 1.8...2.8, lifeRange: 0.4...0.6)
                self.spawnRipple(at: CGPoint(x: self.floatNode.position.x, y: self.waterY))
            },
            SKAction.fadeOut(withDuration: 0.12),
            SKAction.removeFromParent()
        ]))
        fxLayer.addChild(fish)
        spawnFishStars(at: CGPoint(x: floatNode.position.x, y: waterY - 20))
    }

    private func playScare() {
        spawnRipple(at: floatNode.position)
        spawnDrops(origin: floatNode.position, count: 5, vyRange: 120...200,
                   radiusRange: 1.8...2.4, lifeRange: 0.3...0.45)
    }
}

private extension CGFloat {
    func clamped(_ range: ClosedRange<CGFloat>) -> CGFloat {
        Swift.max(range.lowerBound, Swift.min(range.upperBound, self))
    }
}
