import Foundation
import SceneKit
import SwiftUI
import UIKit

/// 渲染后端选择（DOC-ARCH §7 回退开关）。
/// 默认 `spritekit`：已验收的 2D 表现层；`scene3d` 为 CR-3D-001 3D 路径（R1 灰盒 → R2 水面）。
enum RendererMode: String, CaseIterable, Identifiable {
    case spritekit
    case scene3d

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .spritekit: return "2D（已验收）"
        case .scene3d: return "3D"
        }
    }

    static let storageKey = "taidiao.renderer"

    static var current: RendererMode {
        RendererMode(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .spritekit
    }
}

/// 水面画质（R2 降级开关）
enum WaterQualityChoice: String, CaseIterable, Identifiable {
    case auto
    case standard
    case basic

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "自动"
        case .standard: return "标准"
        case .basic: return "基础"
        }
    }

    static let storageKey = "taidiao.waterQuality"

    static var current: WaterQualityChoice {
        WaterQualityChoice(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .auto
    }

    /// 解析成本轮实际使用的档位
    var resolved: WaterFactory.Quality {
        switch self {
        case .standard: return .standard
        case .basic: return .basic
        case .auto: return DeviceTier.isMidOrNewer ? .standard : .basic
        }
    }
}

/// 机型分档（A13 及以下 → basic，A14 及以上 → standard）
enum DeviceTier {
    static var isMidOrNewer: Bool {
        let machine = hardwareModel
        if machine.hasPrefix("iPhone1") || machine.hasPrefix("iPhone2") || machine.hasPrefix("iPad") {
            return true
        }
        return machine.contains("Simulator")
    }

    static var hardwareModel: String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        return mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            result.append(Character(UnicodeScalar(UInt8(value))))
        }
    }
}

/// CR-3D-001：SceneKit 渲染路径（R1 灰盒收口 + R2 水面/光照）。
/// 判定内核完全复用 `GameViewModel`（BiteEngine / FloatPhase / TuningSetup 只读调用），
/// 两条渲染路径共用同一份状态与 HUD，因此玩法闭环一致。
struct FishingScene3DView: UIViewRepresentable {

    let viewModel: GameViewModel

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: [
            SCNView.Option.preferredRenderingAPI.rawValue: SCNRenderingAPI.metal.rawValue
        ])
        view.scene = context.coordinator.buildScene()
        context.coordinator.apply(zone: viewModel.zone)
        view.delegate = context.coordinator
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        view.isPlaying = true
        view.backgroundColor = LightingRig.Preset.day.skyColor
        context.coordinator.attach(view: view)

        let tap = UITapGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
        RenderDiagnostics.shared.setRenderer(.scene3d)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    final class Coordinator: NSObject, SCNSceneRendererDelegate {

        private let viewModel: GameViewModel
        private weak var view: SCNView?

        private let floatNode = SCNNode()
        private var fishRig: Fish3DRig?
        private let splashNode = FishSplashNode()
        private var director = FishAppearanceDirector()
        private var lastPhase: FishPresentationPhase = .hidden
        private var lastFrameTime: CFTimeInterval = 0
        private var configuredSpecies: VisualSpec.FishSpecies?
        private var configuredLength: Double = 0
        /// 相机机位（与 buildScene 中 cameraNode.position 一致），供 rig 算 LOD 距离。
        private let cameraAnchor = SCNVector3(0, 1.2, 1.6)
        private var waterMaterial: SCNMaterial?
        private var causticMaterial: SCNMaterial?
        private var sunLight: SCNLight?
        private var ambientLight: SCNLight?
        private var camera: SCNCamera?
        private var startTime = CACurrentMediaTime()
        // R4：后处理挂载点 / 氛围导演 / 植被风摆控制器 / 远景与雨丝节点。
        private var postRig: PostProcessRig?
        private var atmosphere: AtmosphereDirector?
        private let windController = VegetationWindController()
        private var backdropNode: SCNNode?
        private var rainNode: RainNode?
        private var lastQualityTier: QualityTier?
        // R5：水域表现挂载点（只改颜色 / 缩放 / 雾曲线，不新增几何）。
        private weak var zoneScene: SCNScene?
        private var shorelineNode: SCNNode?
        private var reedsLeftNode: SCNNode?
        private var reedsRightNode: SCNNode?
        private var waterGrassNode: SCNNode?
        private var zoneFogExponent: CGFloat?

        init(viewModel: GameViewModel) {
            self.viewModel = viewModel
        }

        func attach(view: SCNView) {
            self.view = view
        }

        // MARK: R5 水域表现

        /// 浅水 / 深水雾指数两端（与 `AtmosphereDirector` 日光 / 阴雨档位同口径）：
        /// 指数越小雾越早变浓；水深由浅到深线性插值，只复用既有 `fogDensityExponent`。
        private static let shallowFogExponent: CGFloat = 2.0
        private static let deepFogExponent: CGFloat = 0.8

        /// 按水域表现参数刷新水面染色 / 岸线底质色 / 植被高度 / 雾曲线；
        /// 不新增几何，draw call 与三角面增量为 0。
        func apply(zone: WaterZone) {
            let env = zone.environment
            waterMaterial?.diffuse.contents = env.waterTint

            // 岸线土体立面与浸润带染底质色；草皮顶面保留植被色不动。
            if let shore = shorelineNode,
               let materials = shore.geometry?.materials,
               materials.count >= 2 {
                materials[1].diffuse.contents = env.bottomColor
                if materials.count >= 3 {
                    materials[2].diffuse.contents = env.bottomColor
                }
            }

            // 植被密度映射到束级 scale.y（0.55…1.0），叶片几何与合批不变。
            let density = CGFloat(env.vegetationDensity)
            reedsLeftNode?.scale = SCNVector3(1, density, 1)
            reedsRightNode?.scale = SCNVector3(1, density, 1)
            waterGrassNode?.scale = SCNVector3(1, density, 1)

            zoneFogExponent = Self.fogExponent(depthM: env.depthM)
            applyZoneFog()
        }

        private static func fogExponent(depthM: Double) -> CGFloat {
            let minDepth = ContentSpec.Zone.pondDepthM
            let maxDepth = ContentSpec.Zone.giantDepthM
            let span = max(maxDepth - minDepth, 1e-6)
            let fraction = Swift.min(1.0, Swift.max(0.0, (depthM - minDepth) / span))
            return shallowFogExponent - (shallowFogExponent - deepFogExponent) * CGFloat(fraction)
        }

        private func applyZoneFog() {
            guard let exponent = zoneFogExponent else { return }
            zoneScene?.fogDensityExponent = exponent
        }

        // MARK: - 场景装配

        func buildScene() -> SCNScene {
            let scene = SCNScene()
            // 水面档位由画质档统一出口；旧 WaterQualityChoice 类型保留供迁移与设置页使用。
            let quality = QualityTier.current.waterQuality

            // 相机：机位 1.2m、俯角 12°（DOC-SCALE）
            let cameraNode = SCNNode()
            let cam = SCNCamera()
            cam.fieldOfView = 55
            cam.zNear = 0.05
            cam.zFar = 60
            cameraNode.camera = cam
            cameraNode.position = SCNVector3(0, 1.2, 1.6)
            cameraNode.eulerAngles = SCNVector3(-12 * Float.pi / 180, 0, 0)
            scene.rootNode.addChildNode(cameraNode)
            camera = cam

            // 后处理定稿：Tonemap / Bloom / DOF 由 PostProcessRig 按画质档独立开关，
            // 场景不直接写相机 HDR / Bloom / 景深参数；切档时由每帧循环即时重放。
            let postRig = PostProcessRig(camera: cam)
            postRig.apply(QualityTier.current.post)
            self.postRig = postRig

            // 光照：主光 + 环境（三套预设共用节点，只换颜色/强度）
            let sun = SCNLight()
            sun.type = .directional
            sun.castsShadow = true
            sun.shadowMode = .deferred
            sun.shadowRadius = 6
            sun.shadowSampleCount = 8
            let sunNode = SCNNode()
            sunNode.light = sun
            sunNode.eulerAngles = SCNVector3(-72 * Float.pi / 180, 35 * Float.pi / 180, 0)
            scene.rootNode.addChildNode(sunNode)
            sunLight = sun

            let ambient = SCNLight()
            ambient.type = .ambient
            let ambientNode = SCNNode()
            ambientNode.light = ambient
            scene.rootNode.addChildNode(ambientNode)
            ambientLight = ambient

            // 水面：渲染顺序 0（鱼影 10 < 鱼体 20），保证鱼体能透过水面被看到。
            let water = WaterFactory.makeWater(quality: quality)
            water.renderingOrder = 0
            scene.rootNode.addChildNode(water)
            waterMaterial = water.geometry?.firstMaterial
            causticMaterial = water.childNode(withName: "caustic", recursively: false)?.geometry?.firstMaterial
            applyUniforms(to: waterMaterial)

            // 浮漂：真实 0.35m，漂身 + 漂尾
            let body = SCNCylinder(radius: 0.006, height: 0.35)
            let bodyMaterial = SCNMaterial()
            bodyMaterial.diffuse.contents = UIColor(red: 0.886, green: 0.29, blue: 0.357, alpha: 1)
            bodyMaterial.lightingModel = .physicallyBased
            bodyMaterial.roughness.contents = 0.28
            body.materials = [bodyMaterial]
            floatNode.geometry = body
            floatNode.position = SCNVector3(0, 0.02, 0)
            scene.rootNode.addChildNode(floatNode)

            let tip = SCNCylinder(radius: 0.0045, height: 0.14)
            let tipMaterial = SCNMaterial()
            tipMaterial.diffuse.contents = UIColor(red: 1.0, green: 0.18, blue: 0.26, alpha: 1)
            tipMaterial.emission.contents = UIColor(red: 0.30, green: 0.04, blue: 0.07, alpha: 1)
            tip.materials = [tipMaterial]
            let tipNode = SCNNode(geometry: tip)
            tipNode.position = SCNVector3(0, 0.245, 0)
            floatNode.addChildNode(tipNode)

            // 鱼：R3 程序化网格 rig。未中鱼时 reset + 隐藏，场景内鱼节点数为 0；
            // 鱼体渲染顺序 20，永远在鱼影剪影层(10)与水面(0)之上。
            let rig = Fish3DRig()
            rig.root.renderingOrder = 20
            scene.rootNode.addChildNode(rig.root)
            fishRig = rig

            // 水花颗粒层：独立于鱼体，落水瞬间可见，0.6s 内消散。
            splashNode.root.renderingOrder = 12
            scene.rootNode.addChildNode(splashNode.root)

            // R4 场景美术：岸线 / 芦苇 / 水草 / 远景剪影 / 雨丝。
            // 工厂由 A 侧提供（契约 §3 冻结签名），这里只负责站位与挂载，不自行实现几何。
            let shoreline = ShorelineFactory3D.makeShoreline()
            // 岸线放在相机近侧（Z ≈ +1.2），不压漂位（Z=0）与鱼的演出站位。
            shoreline.node.position = SCNVector3(0, 0, 1.2)
            scene.rootNode.addChildNode(shoreline.node)
            shorelineNode = shoreline.node

            // 芦苇左右各一丛，落在岸线上；种子固定以保证两丛叶片错峰、形态稳定。
            let reedsLeft = VegetationFactory3D.makeReeds(seed: 101, wind: windController)
            reedsLeft.node.position = SCNVector3(-1.4, 0, 1.2)
            scene.rootNode.addChildNode(reedsLeft.node)
            reedsLeftNode = reedsLeft.node
            let reedsRight = VegetationFactory3D.makeReeds(seed: 202, wind: windController)
            reedsRight.node.position = SCNVector3(1.4, 0, 1.2)
            scene.rootNode.addChildNode(reedsRight.node)
            reedsRightNode = reedsRight.node

            // 水草落在水陆交界浸润带，高度低于芦苇，不进入漂周净空。
            let waterGrass = VegetationFactory3D.makeWaterGrass(seed: 303, wind: windController)
            waterGrass.node.position = SCNVector3(0, 0, 0.9)
            scene.rootNode.addChildNode(waterGrass.node)
            waterGrassNode = waterGrass.node

            // 远景剪影层（Z = -18），颜色随光照预设由氛围导演联动。
            let backdrop = BackdropFactory3D.makeBackdrop(preset: .day)
            backdrop.node.position = SCNVector3(0, 0, -Float(VisualSpec.Scenery3D.backdropDistanceM))
            scene.rootNode.addChildNode(backdrop.node)
            backdropNode = backdrop.node

            // 雨丝层：默认隐藏，阴雨预设开启时由氛围导演显示。
            let rain = RainNode()
            scene.rootNode.addChildNode(rain.root)
            rainNode = rain

            // 氛围导演：串联光照 / 水面染色 / 雾 / 远景换色 / 雨丝开关，1.2s 过渡。
            atmosphere = AtmosphereDirector(scene: scene,
                                            sunLight: sun,
                                            ambientLight: ambient,
                                            waterMaterial: waterMaterial,
                                            backdropNode: backdrop.node,
                                            rainNode: rain)
            zoneScene = scene

            startTime = CACurrentMediaTime()
            return scene
        }

        /// 自定义 uniform 通过 material KVC 传入 shader modifier（不支持时退化为平水面，不崩溃）
        private func applyUniforms(to material: SCNMaterial?) {
            guard let material else { return }
            let spec = VisualSpec.Water3D.self
            material.setValue(NSNumber(value: Double(spec.waveAmps[0])), forKey: "uAmp0")
            material.setValue(NSNumber(value: Double(spec.waveAmps[1])), forKey: "uAmp1")
            material.setValue(NSNumber(value: Double(spec.waveAmps[2])), forKey: "uAmp2")
            material.setValue(NSNumber(value: Double(spec.waveLengths[0])), forKey: "uLen0")
            material.setValue(NSNumber(value: Double(spec.waveLengths[1])), forKey: "uLen1")
            material.setValue(NSNumber(value: Double(spec.waveLengths[2])), forKey: "uLen2")
            // 三组方向差 ≥35°
            let angles = [20.0, 55.0, 125.0].map { $0 * Double.pi / 180 }
            for (index, angle) in angles.enumerated() {
                material.setValue(NSNumber(value: cos(angle)), forKey: "uDirX\(index)")
                material.setValue(NSNumber(value: sin(angle)), forKey: "uDirZ\(index)")
            }
            material.setValue(NSNumber(value: Double(VisualSpec.Water3D.reflectMin)), forKey: "uReflectMin")
            material.setValue(NSNumber(value: Double(VisualSpec.Water3D.reflectMax)), forKey: "uReflectMax")
            material.setValue(NSNumber(value: Double(VisualSpec.Water3D.refractMaxUv)), forKey: "uRefractMax")
        }

        // MARK: - 每帧

        func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
            let now = CACurrentMediaTime()
            RenderDiagnostics.shared.frame(now: now)
            let t = now - startTime

            // dt 取墙钟差值并夹紧 0…0.1：挂起恢复 / 掉帧不把演出推进带进大步长。
            var dt: Double = 0
            if lastFrameTime > 0 {
                dt = min(max(now - lastFrameTime, 0), 0.1)
            }
            lastFrameTime = now

            // 水面：时间 uniform + 法线双速滚动 + 焦散流动
            if let material = waterMaterial {
                material.setValue(NSNumber(value: t), forKey: "uTime")
                // 兜底层：法线按 0.02 uv/s 滚动（双速之一），保证任何机型都有流动感
                let s1 = CGFloat(VisualSpec.Water3D.normalScroll1) * CGFloat(t)
                material.normal.contentsTransform =
                    SCNMatrix4Mult(SCNMatrix4MakeScale(6, 6, 1), SCNMatrix4MakeTranslation(Float(s1), Float(s1 * 0.62), 0))
                let s2 = CGFloat(VisualSpec.Water3D.normalScroll2) * CGFloat(t)
                material.setValue(NSNumber(value: Double(s2)), forKey: "uScroll2")
            }
            if let caustic = causticMaterial {
                let c = CGFloat(VisualSpec.Water3D.causticSpeed) * CGFloat(t)
                caustic.diffuse.contentsTransform = SCNMatrix4MakeTranslation(Float(c), Float(c * 0.7), 0)
            }

            // 氛围导演：读当前光照预设，变化时 1.2s 过渡联动水面 / 雾 / 环境光 / 远景 / 雨丝。
            let rawPreset = UserDefaults.standard.string(forKey: "taidiao.lighting") ?? ""
            let preset = LightingRig.Preset(rawValue: rawPreset) ?? .day
            atmosphere?.refresh(preset: preset)
            // 水域雾指数在氛围导演之后覆写：只改曲线指数，不动雾色与起止距离。
            applyZoneFog()

            // 植被风摆、远景视差、雨丝下落；后处理按画质档切档即时生效。
            windController.update(time: t)
            if let backdrop = backdropNode {
                BackdropFactory3D.updateParallax(node: backdrop, cameraPosition: cameraAnchor)
            }
            rainNode?.update(dt: dt, cameraPosition: cameraAnchor)

            let qualityTier = QualityTier.current
            if qualityTier != lastQualityTier {
                lastQualityTier = qualityTier
                postRig?.apply(qualityTier.post)
            }

            // 浮漂：露目连续量 → 高度（目格 0.14m / 7 目）
            let eyes = CGFloat(viewModel.visibleEyes)
            let eyeMeters = CGFloat(0.14 / 7)
            let y = -0.10 + eyes * eyeMeters + CGFloat(viewModel.displayOffset) * eyeMeters
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0
            floatNode.position = SCNVector3(0, Float(y), 0)
            floatNode.eulerAngles = SCNVector3(Float(viewModel.displayTilt), 0, 0)
            SCNTransaction.commit()

            // 鱼：按出场导演阶段写姿态；未中鱼时节点数为 0
            updateFish(dt: dt, time: t)
        }

        // MARK: - 鱼出场演出

        /// 水下鱼影站位：下潜至 y≈-0.35、后退到 z≈-4.0，让距离落到 LOD1/LOD2 区间。
        private static let underwaterY: Float = -0.35
        private static let underwaterZ: Float = -4.0
        /// 展示段站位：浮出水面 y≈+0.10、靠前 z≈0.5，距离相机 <3m 自然落在 LOD0。
        private static let showcaseY: Float = 0.10
        private static let showcaseZ: Float = 0.5
        /// 展示段慢速偏航：约 0.15 圈/s，完整鱼体示人而不快速转走。
        private static let showcaseYawRevPerSec: Double = 0.15

        private func updateFish(dt: Double, time: Double) {
            guard let rig = fishRig else { return }
            director.update(dt: dt, isShowingCatchFish: viewModel.isShowingCatchFish)
            let phase = director.phase

            // 出场闸门：未中鱼 / 演出结束 → 鱼节点数必须为 0，rig 归位并隐藏。
            guard phase != .hidden, phase != .finished else {
                rig.reset()
                rig.root.isHidden = true
                splashNode.reset()
                // reset 释放了网格，必须让下一口重新 configure，否则同种同体长会被去重跳过。
                configuredSpecies = nil
                configuredLength = 0
                RenderDiagnostics.shared.setSceneStats(fishNodes: 0, drawCalls: 0)
                lastPhase = phase
                return
            }

            // 鱼种 / 体长变化时重建网格；同种同体长不重建（去重在 rig 内部）。
            let species = viewModel.catchSpecies
            let length = viewModel.catchLengthMeters
            if configuredSpecies != species || abs(configuredLength - length) > 1e-6 {
                configuredSpecies = species
                configuredLength = length
                rig.configure(species: species, lengthMeters: length)
            }

            // 水花：跃出 / 落水边界各触发一次。
            if director.splashShouldFire(previous: lastPhase, current: phase) {
                splashNode.fire(at: SCNVector3(0, 0, 0), big: viewModel.fishIsBig)
            }

            rig.root.isHidden = false
            // 水下感只用深度雾混色（≤0.25）；鱼体 alpha 恒 1.0，剪影由独立阴影层承担。
            rig.setFogBlend(director.fogBlend)
            rig.setShadow(alpha: director.shadowAlpha)

            // 先落姿态再算 LOD：否则本帧距离用的是上一帧位置，跃水/下潜瞬间会差一档。
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0
            applyPhasePose(phase: phase, time: time, lengthMeters: length)
            SCNTransaction.commit()

            rig.update(dt: dt, time: time, cameraPosition: cameraAnchor)

            splashNode.update(dt: dt)

            RenderDiagnostics.shared.setSceneStats(fishNodes: rig.visibleFishNodeCount,
                                                   drawCalls: rig.estimatedDrawCalls)
            RenderDiagnostics.shared.setSceneLOD(label: rig.currentLOD.label,
                                                  placeholderBillboard: rig.usesPlaceholderBillboard)
            lastPhase = phase
        }

        /// 按阶段写鱼体位置与姿态；位置 / 姿态全部走 animationDuration=0 的事务，与既有浮漂写法一致。
        private func applyPhasePose(phase: FishPresentationPhase, time: Double, lengthMeters: Double) {
            switch phase {
            case .breach(let elapsed):
                let apex = Float(director.breachHeight(lengthMeters: lengthMeters))
                let y: Float
                if elapsed < VisualSpec.Fish3D.breachRiseSec {
                    let k = Self.clamp01(elapsed / VisualSpec.Fish3D.breachRiseSec)
                    y = apex * Self.easeOutQuad(k)
                } else if elapsed < VisualSpec.Fish3D.breachRiseSec + VisualSpec.Fish3D.breachHangSec {
                    y = apex
                } else {
                    let fall = elapsed - VisualSpec.Fish3D.breachRiseSec - VisualSpec.Fish3D.breachHangSec
                    let k = Self.clamp01(fall / VisualSpec.Fish3D.breachFallSec)
                    y = apex * (1 - Self.easeInQuad(k))
                }
                fishRig?.root.position = SCNVector3(0, y, 0)
                fishRig?.root.eulerAngles = SCNVector3(0, 0, 0)
            case .underwater:
                fishRig?.root.position = SCNVector3(0, Self.underwaterY, Self.underwaterZ)
            case .showcase:
                fishRig?.root.position = SCNVector3(0, Self.showcaseY, Self.showcaseZ)
                let yaw = Float(Self.showcaseYawRevPerSec * 2 * Double.pi * time)
                fishRig?.root.eulerAngles = SCNVector3(0, yaw, 0)
            case .hidden, .finished:
                break
            }
        }

        private static func clamp01(_ value: Double) -> Float {
            guard value.isFinite else { return 0 }
            return Float(min(max(value, 0), 1))
        }

        private static func easeOutQuad(_ k: Float) -> Float {
            1 - (1 - k) * (1 - k)
        }

        private static func easeInQuad(_ k: Float) -> Float {
            k * k
        }

        // MARK: - 输入

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view else { return }
            let point = gesture.location(in: view)
            // 左缘 60pt 留给左滑返回
            guard point.x > 60 else { return }
            RenderDiagnostics.shared.inputDown(now: CACurrentMediaTime())
            viewModel.pressFeedback()
            viewModel.lift()
        }
    }
}
