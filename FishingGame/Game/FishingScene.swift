import SpriteKit
import UIKit

/// SpriteKit 场景：水天、浮漂、线组、鱼影、水面水下介质特效。
/// v1.3.0：单一垂直渐变水体（运行时生成纹理）+ 正弦水线；钩链路；背景鱼群；
/// 交互热区仅水域/提竿按钮；真口窗口嘴部吸附钩锚点。真口窗口 250–450ms 真值不动。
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
    private var lightShafts: [SKShapeNode] = []
    private var suspendedParticles: [SKShapeNode] = []
    private var floatNode: FloatNode!
    private var rigNode: RigNode!
    private var fishBody: FishBodyNode!
    private var fishBehavior = FishBehavior()
    private var bgFish: [(body: FishBodyNode, behavior: FishBehavior)] = []
    private var shoreline = ShorelineNode()
    private var causticBands: [SKShapeNode] = []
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
    private var waterTexture: SKTexture?
    private var baitPoint: CGPoint = .zero

    init(viewModel: GameViewModel) {
        self.viewModel = viewModel
        super.init(size: CGSize(width: 390, height: 720))
        backgroundColor = VisualColor.ui(0x0C3556)
        scaleMode = .resizeFill
    }

    /// 锚点色安全取值（带兜底，入口路径不做强解包）
    private func anchorColor(_ key: String, fallback: UInt32) -> UIColor {
        VisualColor.ui(VisualSpec.Light.anchors[key] ?? fallback)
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

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        // 议题五①：仅水域触点提竿；天空/岸区点击不提竿
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)
        if point.y <= waterY {
            viewModel.lift()
        }
    }

    // MARK: - 世界搭建

    private func buildWorld() {
        addChild(world)
        let anchors = VisualSpec.Light.anchors
        let surface = VisualSpec.Surface.self

        skyNode = makeRect(fill: anchorColor("skyZenith", fallback: 0xBFE0F2))
        skyHorizon = makeRect(fill: anchorColor("skyHorizon", fallback: 0xD8ECF4))

        // 渐变水体：预烘焙纹理挂 SKSpriteNode（移除 SKShapeNode fillTexture 高危路径）
        waterSprite = SKSpriteNode()
        waterSprite.color = .white
        waterSprite.zPosition = 1

        // 天空色楔形层：正弦上缘到水平上沿的封闭楔形，盖住渐变精灵的直边上缘
        skyWedge = SKShapeNode()
        skyWedge.fillColor = anchorColor("skyZenith", fallback: 0xBFE0F2)
        skyWedge.strokeColor = .clear
        skyWedge.zPosition = 1.5

        // 水天反射窄带（screen 混合，低 alpha）
        reflectionBand = SKShapeNode()
        reflectionBand.fillColor = UIColor(white: 1, alpha: surface.reflectionBandAlpha)
        reflectionBand.strokeColor = .clear
        reflectionBand.blendMode = .screen
        reflectionBand.zPosition = 2

        // 水线描边（与首层波纹同波形）
        waterlineStroke = SKShapeNode()
        waterlineStroke.strokeColor = UIColor(white: 1, alpha: surface.waterlineStrokeAlpha)
        waterlineStroke.lineWidth = surface.waterlineStrokeWidthPt
        waterlineStroke.fillColor = .clear
        waterlineStroke.zPosition = 3

        sunGlint = SKShapeNode()
        sunGlint.fillColor = UIColor(white: 1, alpha: 1)
        sunGlint.strokeColor = .clear
        sunGlint.zPosition = 2
        sunGlint.blendMode = .screen

        fishBody = FishBodyNode(scale: 1, species: .crucian)
        fishBody.alpha = 0
        fishBody.zPosition = 4

        // 背景鱼群：不同体长/体色倾向/深度，独立慢速巡游
        let bgSpecs = VisualSpec.FishSchool.entries
        for (index, spec) in bgSpecs.enumerated() {
            let species: VisualSpec.FishSpecies = spec.scale > 1 ? .carp : .crucian
            let body = FishBodyNode(scale: spec.scale, species: species)
            body.alpha = 0
            body.zPosition = 4
            bgFish.append((body, FishBehavior()))
            world.addChild(body)
        }

        world.addChild(skyNode)
        world.addChild(skyHorizon)
        world.addChild(waterSprite)
        world.addChild(skyWedge)
        world.addChild(reflectionBand)
        world.addChild(waterlineStroke)
        world.addChild(sunGlint)
        world.addChild(fishBody)

        // 焦散：水下两条低 alpha 正弦亮带
        for index in 0..<VisualSpec.Surface.causticBandCount {
            let band = SKShapeNode()
            band.strokeColor = UIColor(white: 1, alpha: VisualSpec.Surface.causticAlpha)
            band.lineWidth = 1.2
            band.fillColor = .clear
            band.zPosition = 3
            causticBands.append(band)
            world.addChild(band)
        }

        // 岸线与场景配套
        world.addChild(shoreline)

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
        guard w > 0, h > 0 else { return }
        waterY = h * 0.30
        eyeUnit = max(VisualSpec.Readability.minEyeUnit, min(16, w * 0.035))

        // 天空向下多铺 4pt，避免波谷处露出水底色
        skyNode.path = CGPath(rect: CGRect(x: 0, y: waterY - 4, width: w, height: h - waterY + 4), transform: nil)
        skyHorizon.path = CGPath(rect: CGRect(x: 0, y: waterY + (h - waterY) * 0.6, width: w, height: (h - waterY) * 0.4), transform: nil)

        // 渐变水体：预烘焙纹理挂 SKSpriteNode（运行时生成，零进包素材）
        let waveAmp = VisualSpec.Surface.waves.first?.amp ?? 2.5
        let waterTop = waterY + waveAmp + 2
        if waterTexture == nil {
            waterTexture = SKTexture(image: makeWaterGradient())
        }
        waterSprite.texture = waterTexture
        waterSprite.size = CGSize(width: w, height: waterTop)
        waterSprite.position = CGPoint(x: w / 2, y: waterTop / 2)
        skyWedge.path = wedgePath(width: w, topY: waterTop, t: 0)

        // 水天反射窄带
        reflectionBand.path = CGPath(
            rect: CGRect(x: 0, y: waterY - VisualSpec.Surface.reflectionBandHeightPt, width: w, height: VisualSpec.Surface.reflectionBandHeightPt),
            transform: nil
        )

        // 太阳反射带每帧由 updateSunGlint 跟随漂位（screen 混合，zPosition 低于浮漂）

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

        // 岸线静态部分重建
        shoreline.build(width: w, waterY: waterY, floatBaseX: w / 2)

        // 焦散亮带布局（水下 y ∈ [12, waterY−10]）
        for (index, band) in causticBands.enumerated() {
            band.userData = ["y": waterY * (0.45 + 0.18 * CGFloat(index))]
        }
    }

    // MARK: - 渲染

    private func render(_ t: TimeInterval) {
        let w = size.width
        guard waterY > 0, w > 0 else { return }
        let offset = CGFloat(viewModel.displayOffset)
        let drift = CGFloat(viewModel.displayDrift)
        let tilt = CGFloat(viewModel.displayTilt)
        let baseX = w / 2 + drift

        // 静止微晃（双正弦 × 慢包络）
        let envelope = 0.55 + 0.45 * sin(t * 0.21)
        let bob: CGFloat = viewModel.phase == .still
            ? CGFloat((1.6 * sin(t * 1.1) + 0.5 * sin(t * 2.7 + 1.3)) * envelope)
            : 0

        // 饵位局部量（与 rigNode.update 实参一致）
        let baitY = max(36, waterY * 0.25)
        let baitX = baseX + drift * 0.6
        baitPoint = CGPoint(x: baitX, y: baitY)

        // 真口窗口饵吸食形变驱动的轻微预沉（表示层，不动引擎真值）
        let preSink = CGFloat(viewModel.baitBiteAmount) * eyeUnit * 0.12

        floatNode.position = CGPoint(x: baseX, y: waterY + offset * eyeUnit + bob - preSink)
        floatNode.zRotation = tilt + (viewModel.phase == .drift ? drift * 0.004 : 0)
        floatNode.applyParallax(offsetEyes: offset)

        // 水线张力环贴吃水位置
        floatNode.waterlineRing.position = CGPoint(x: 0, y: waterY - floatNode.position.y)

        // 线组跟随
        rigNode.update(
            floatAt: CGPoint(x: baseX, y: waterY + offset * eyeUnit),
            baitY: baitY,
            baitX: baitX,
            biteAmount: viewModel.baitBiteAmount
        )

        let fishBounds = CGRect(
            x: 40, y: max(40, waterY * 0.42),
            width: w - 80, height: waterY - max(40, waterY * 0.42) - 16
        )

        // 目标鱼：行为层 dt 积分；真口窗口嘴部缓动吸附钩锚点
        fishBehavior.configure(bounds: fishBounds, homeX: baseX)
        fishBehavior.biteTarget = viewModel.phase.isTrueBite ? rigNode.hookMouthAnchor : nil
        fishBehavior.step(dt: lastFrameDt, bait: baitPoint, floatX: baseX)
        fishBody.position = fishBehavior.position
        fishBody.alpha = fishBehavior.alpha
        fishBody.zRotation = CGFloat(fishBehavior.heading) + CGFloat(sin(t * 1.7)) * 0.05

        // 摆尾频率按体长分级：小鱼 2.5–3.5 / 中 1.8–2.5 / 大 1.2–1.8 Hz
        let activity = viewModel.phase == .still ? 0.3 : 0.9
        let beatHz: Double
        if !viewModel.fishVisible {
            beatHz = VisualSpec.Motion.beatHzMid.lowerBound
        } else if viewModel.fishIsBig {
            let r = VisualSpec.Motion.beatHzBig
            beatHz = r.lowerBound + (r.upperBound - r.lowerBound) * activity
        } else {
            let r = VisualSpec.Motion.beatHzSmall
            beatHz = r.lowerBound + (r.upperBound - r.lowerBound) * activity
        }
        fishBody.beatTail(dt: lastFrameDt, hz: beatHz)

        // 目标鱼水下雾化（每 10pt 衰减 0.045 不动）
        let fishDepth = max(0, waterY - fishBody.position.y)
        fishBody.applyFog(depth: fishDepth)

        // 背景鱼群：独立巡航，远景更糊、整体 alpha 更低
        let bgSpecs = VisualSpec.FishSchool.entries
        for (index, entry) in bgFish.enumerated() {
            let spec = bgSpecs[index]
            if entry.behavior.state == .hidden {
                let center = CGPoint(x: w * (index == 0 ? 0.25 : 0.75), y: waterY * spec.depthFrac)
                entry.behavior.launch(
                    bounds: fishBounds,
                    center: center,
                    speedFactor: spec.speedFactor,
                    heading: spec.heading
                )
            }
            entry.behavior.configure(bounds: fishBounds, homeX: baseX)
            entry.behavior.step(dt: lastFrameDt, bait: baitPoint, floatX: baseX)
            entry.body.position = entry.behavior.position
            entry.body.zRotation = CGFloat(entry.behavior.heading) + CGFloat(sin(t * 1.3 + Double(index))) * 0.05
            let bgDepth = max(0, waterY - entry.body.position.y)
            entry.body.applyFog(depth: bgDepth)
            entry.body.alpha = entry.behavior.alpha * spec.alphaScale
            entry.body.beatTail(dt: lastFrameDt, hz: VisualSpec.Motion.beatHzMid.lowerBound)
        }

        updateSurface(t)
        updateShafts(t)
        updateSunGlint(t, floatX: baseX)
        updateCaustics(t)
        shoreline.step(dt: lastFrameDt, floatX: baseX)
    }

    /// 上一帧 dt（供行为层 / 粒子层 dt 积分；由 update() 写入）
    private var lastFrameDt: Double = 1.0 / 60.0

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
            let alpha = min(1, wave.alpha * boost)
            surfaceWaves[index].strokeColor = UIColor(white: 1, alpha: alpha)
        }

        // 天空色楔形层 + 水线描边：与首层波纹同波形
        let waveAmp = VisualSpec.Surface.waves.first?.amp ?? 2.5
        let waterTop = waterY + waveAmp + 2
        skyWedge.path = wedgePath(width: w, topY: waterTop, t: t)
        waterlineStroke.path = waveTopPath(width: w, t: t)
        waterlineStroke.alpha = min(1, VisualSpec.Surface.waterlineStrokeAlpha * boost)
    }

    /// 菲涅尔近似：视角越平反射越强（cos^3 衰减映射到波纹亮度）
    private func fresnelBoost() -> CGFloat {
        let f0 = VisualSpec.Surface.fresnelF0
        let cosTheta: CGFloat = 0.78   // 12° 俯角的视线-法线夹角近似
        return f0 + (1 - f0) * pow(1 - cosTheta, 3) * 8
    }

    /// 太阳反射带：跟随漂位右侧 +18pt（宽 26pt、长 40pt、微晃 ±3pt / 3.2s）
    private func updateSunGlint(_ t: TimeInterval, floatX: CGFloat) {
        let spec = VisualSpec.Surface.self
        let sway = spec.sunGlintSwayPt * CGFloat(sin(t * 2 * .pi / spec.sunGlintSwayPeriod))
        let x = floatX + spec.sunGlintFollowOffsetPt + sway
        sunGlint.path = CGPath(rect: CGRect(
            x: x - spec.sunGlintWidthPt / 2,
            y: waterY - spec.sunGlintLengthPt,
            width: spec.sunGlintWidthPt,
            height: spec.sunGlintLengthPt
        ), transform: nil)
        let base = spec.sunGlintPeakAlpha
        let flicker = 0.75 + 0.25 * sin(t * 2.3)
        sunGlint.alpha = base * flicker * fresnelBoost().clamped(0.5...1.4)
    }

    /// 焦散亮带：水下两条正弦亮带
    private func updateCaustics(_ t: TimeInterval) {
        let spec = VisualSpec.Surface.self
        for (index, band) in causticBands.enumerated() {
            guard let userData = band.userData, let y = userData["y"] as? CGFloat else { continue }
            band.path = sinePath(
                width: size.width,
                amplitude: spec.causticAmpPt,
                wavelength: spec.causticWavelengthPt,
                period: spec.causticPeriod,
                t: t + Double(index) * 0.9,
                centerY: y
            )
        }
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

    /// 首层波纹上边界（正弦波形，天空从波形上缘透出）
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

    /// 天空色楔形路径：正弦上缘（首层波纹同波形）到水平上沿的封闭楔形，
    /// 盖住渐变精灵矩形的直边上缘，等效实现「天空从波形上缘透出」。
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

    private func sinePath(width: CGFloat, amplitude: CGFloat, wavelength: CGFloat, period: Double, t: Double, centerY: CGFloat? = nil) -> CGPath {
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

    /// 运行时生成垂直渐变水体纹理（waterShallow 顶部 → waterDeep 底部，底部叠 submerged）
    private func makeWaterGradient() -> UIImage {
        let size = CGSize(width: 2, height: 256)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let c = ctx.cgContext
            let shallow = anchorColor("waterShallow", fallback: 0x2C6E9E)
            let deep = anchorColor("waterDeep", fallback: 0x0C3556)
            let submerged = anchorColor("submerged", fallback: 0x123F63)
            let colors = [shallow.cgColor, deep.cgColor] as CFArray
            if let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0, 1]
            ) {
                c.drawLinearGradient(
                    grad,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: 0, y: size.height),
                    options: []
                )
            }
            c.setFillColor(submerged.withAlphaComponent(0.35).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.3))
        }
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
            case .fishFlee:
                fishBehavior.flee()
            case .fishEntered:
                fishBehavior.enter(near: baitPoint)
            case .fishLeft:
                fishBehavior.hide()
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

    // MARK: - 鱼形（鲫鱼/鲤鱼解剖比例，鳞片用明暗纹理）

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
}

private extension CGFloat {
    func clamped(_ range: ClosedRange<CGFloat>) -> CGFloat {
        Swift.max(range.lowerBound, Swift.min(range.upperBound, self))
    }
}
