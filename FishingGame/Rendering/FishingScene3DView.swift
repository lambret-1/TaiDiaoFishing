import Foundation
import SceneKit
import SwiftUI
import UIKit

/// 渲染后端选择（去设备化：用户在首启风格页 / 设置页显式选择，不按机型判定）。
/// `spritekit`：2D 经典表现层；`scene3d`：3D 沉浸路径。
enum RendererMode: String, CaseIterable, Identifiable {
    case spritekit
    case scene3d

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .spritekit: return "2D 经典"
        case .scene3d: return "3D 沉浸"
        }
    }

    static let storageKey = "taidiao.renderer"

    static var current: RendererMode {
        RendererMode(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .scene3d
    }
}

/// 旧版水面画质偏好（仅保留供历史键迁移与诊断导出读取；新画质档由 `QualityTier` 承接）。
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

    /// 解析成本轮实际使用的档位（去设备化：auto 固定标准档，不再按机型分档）。
    var resolved: WaterFactory.Quality {
        switch self {
        case .standard: return .standard
        case .basic: return .basic
        case .auto: return .standard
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

        private var floatNode: SCNNode?
        private var fishRig: Fish3DRig?
        private let splashNode = FishSplashNode()
        private var director = FishAppearanceDirector()
        private var lastPhase: FishPresentationPhase = .hidden
        private var lastFrameTime: CFTimeInterval = 0
        private var configuredSpecies: VisualSpec.FishSpecies?
        private var configuredLength: Double = 0
        /// 相机机位（与 buildScene 中 cameraNode.position 一致），供 rig 算 LOD 距离。
        private var cameraAnchor = SCNVector3(0, Float(VisualSpec.Camera.eyeHeightMeters), 1.6)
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
        /// 波纹高光层材质（双速水面第二层，0.035 uv/s 滚动）。
        private var sheenMaterial: SCNMaterial?
        // R5：水域表现挂载点（只改颜色 / 缩放 / 雾曲线，不新增几何）。
        private weak var zoneScene: SCNScene?
        private var shorelineNode: SCNNode?
        private var reedsLeftNode: SCNNode?
        private var reedsRightNode: SCNNode?
        private var waterGrassNode: SCNNode?
        private var zoneFogExponent: CGFloat?

        // 3D 可玩性：竿稍 / 风线 / 进窝鱼影。
        private var lineNode: SCNNode?
        private var approachFishRoot: SCNNode?
        private var approachActive = false
        private var approachProgress: CGFloat = 0
        private var approachContactReached = false
        private var approachConfiguredSpecies: VisualSpec.FishSpecies?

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
            // 只换浅水端颜色并重生成深度渐变，不整幅覆写 diffuse（否则深度渐变被抹成单色）。
            if let material = waterMaterial {
                WaterFactory.applyShallowTint(env.waterTint, to: material)
            }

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
            // 场景装配唯一入口：实时视图 / 首启预览 / 离屏快照共用 Scene3DBuilder。
            let quality = QualityTier.current
            let scene = Scene3DBuilder.makeScene(lighting: .day, quality: quality)

            // 相机引用 + 机位（供 rig LOD 距离与远景视差）。
            let cameraNode = scene.rootNode.childNode(withName: Scene3DBuilder.cameraNodeName,
                                                      recursively: true)
            camera = cameraNode?.camera
            cameraAnchor = cameraNode?.position
                ?? SCNVector3(0, Float(VisualSpec.Camera.eyeHeightMeters), 1.6)

            // 水面 / 焦散引用（每帧时间 uniform、法线滚动、焦散流动仍由本 Coordinator 驱动）。
            let water = scene.rootNode.childNode(withName: Scene3DBuilder.waterNodeName, recursively: true)
            waterMaterial = water?.geometry?.firstMaterial
            causticMaterial = water?.childNode(withName: "caustic", recursively: false)?.geometry?.firstMaterial
            sheenMaterial = water?.childNode(withName: "rippleSheen", recursively: false)?.geometry?.firstMaterial

            // 浮漂节点引用（builder 已装配默认姿态；每帧按露目量驱动高度与倾角）。
            floatNode = scene.rootNode.childNode(withName: "float", recursively: true)
            lineNode = scene.rootNode.childNode(withName: FishingRig3D.lineNodeName, recursively: true)
            approachFishRoot = scene.rootNode.childNode(withName: FishingRig3D.approachFishNodeName, recursively: true)

            // 光照节点引用（氛围导演绑定）。
            sunLight = scene.rootNode.childNode(withName: "sun", recursively: true)?.light
            ambientLight = scene.rootNode.childNode(withName: "ambient", recursively: true)?.light

            // 鱼 rig + 水花（builder 场景不含鱼；未中鱼时 reset + 隐藏，节点数 0）。
            let rig = Fish3DRig()
            rig.root.renderingOrder = 20
            scene.rootNode.addChildNode(rig.root)
            fishRig = rig
            splashNode.root.renderingOrder = 12
            scene.rootNode.addChildNode(splashNode.root)

            // 植被枢轴登记到本 Coordinator 的风摆控制器（builder 已按名装配，几何不在此重建）。
            registerVegetation(in: scene)

            // R5 水域表现挂载点：岸线 / 芦苇 / 水草 / 远景全部按节点名取回；
            // 几何由 Scene3DBuilder 统一装配，这里只持有引用供水域染色与视差驱动。
            shorelineNode = scene.rootNode.childNode(withName: Scene3DBuilder.shorelineNodeName,
                                                     recursively: true)
            reedsLeftNode = scene.rootNode.childNode(withName: Scene3DBuilder.reedsLeftNodeName,
                                                     recursively: true)
            reedsRightNode = scene.rootNode.childNode(withName: Scene3DBuilder.reedsRightNodeName,
                                                      recursively: true)
            waterGrassNode = scene.rootNode.childNode(withName: Scene3DBuilder.waterGrassNodeName,
                                                      recursively: true)
            backdropNode = scene.rootNode.childNode(withName: Scene3DBuilder.backdropNodeName,
                                                    recursively: true)

            // 雨丝层：默认隐藏，阴雨预设由氛围导演开启。
            let rain = RainNode()
            scene.rootNode.addChildNode(rain.root)
            rainNode = rain

            // 氛围导演：串联光照 / 雾 / 远景换色 / 雨丝开关，1.2s 过渡。
            atmosphere = AtmosphereDirector(scene: scene,
                                            sunLight: sunLight,
                                            ambientLight: ambientLight,
                                            waterMaterial: waterMaterial,
                                            backdropNode: backdropNode,
                                            rainNode: rain)
            zoneScene = scene

            // 后处理：builder 已按快照口径套过一次；这里重建挂载点供运行时切档重放。
            if let camera {
                let rig = PostProcessRig(camera: camera)
                rig.apply(quality.post)
                self.postRig = rig
            }

            startTime = CACurrentMediaTime()
            return scene
        }

        /// 把 builder 装配出的芦苇 / 水草枢轴节点登记到本 Coordinator 的风摆控制器。
        private func registerVegetation(in scene: SCNScene) {
            for rootName in [Scene3DBuilder.reedsLeftNodeName,
                             Scene3DBuilder.reedsRightNodeName,
                             Scene3DBuilder.waterGrassNodeName] {
                guard let root = scene.rootNode.childNode(withName: rootName, recursively: true) else { continue }
                let pivots = root.childNodes
                let count = Double(max(pivots.count, 1))
                pivots.enumerated().forEach { index, node in
                    windController.register(node, phase: Double(index) / count)
                }
            }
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
                // 平铺密度与 WaterFactory 的 1.1m/格 折算保持一致（44m 水面 ≈ 40 格）。
                let normalTiles = Float(max(CGFloat(VisualSpec.Water3D.sizeM) / 1.1, 4))
                material.normal.contentsTransform =
                    SCNMatrix4Mult(SCNMatrix4MakeScale(normalTiles, normalTiles, 1),
                                   SCNMatrix4MakeTranslation(Float(s1), Float(s1 * 0.62), 0))
                let s2 = CGFloat(VisualSpec.Water3D.normalScroll2) * CGFloat(t)
                material.setValue(NSNumber(value: Double(s2)), forKey: "uScroll2")
            }
            if let caustic = causticMaterial {
                let c = CGFloat(VisualSpec.Water3D.causticSpeed) * CGFloat(t)
                caustic.diffuse.contentsTransform = SCNMatrix4MakeTranslation(Float(c), Float(c * 0.7), 0)
            }
            // 双速之二：波纹高光层按 0.035 uv/s 滚动（法线层已在上面按 0.02 uv/s 滚动）。
            if let sheenMaterial {
                let s2 = CGFloat(VisualSpec.Water3D.normalScroll2) * CGFloat(t)
                sheenMaterial.diffuse.contentsTransform =
                    SCNMatrix4Mult(SCNMatrix4MakeScale(Float(max(CGFloat(VisualSpec.Water3D.sizeM) / 2.2, 4)),
                                                       Float(max(CGFloat(VisualSpec.Water3D.sizeM) / 2.2, 4)), 1),
                                   SCNMatrix4MakeTranslation(Float(s2), Float(s2 * 0.8), 0))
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
            // 进窝鱼影先推进，接触门闩再决定浮漂显示位移。
            updateApproachFish(dt: dt, time: t)

            if let floatNode {
                let eyes = CGFloat(viewModel.visibleEyes)
                let eyeMeters = CGFloat(0.14 / 7)
                var displayOffset = viewModel.displayOffset
                if viewModel.fishVisible, !approachContactReached, abs(displayOffset) > 0.25 {
                    displayOffset = displayOffset > 0 ? 0.25 : -0.25
                }
                let y = -0.10 + eyes * eyeMeters + CGFloat(displayOffset) * eyeMeters
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0
                floatNode.position = SCNVector3(0, Float(y), 0)
                floatNode.eulerAngles = SCNVector3(Float(viewModel.displayTilt), 0, 0)
                SCNTransaction.commit()
            }
            updateFishingLine()

            // 鱼：按出场导演阶段写姿态；未中鱼时节点数为 0
            updateFish(dt: dt, time: t)
        }

        // MARK: - 3D 竿线 / 进窝鱼影

        /// 进窝鱼影：fishVisible 当帧出现，0.55s 内游到钩饵左下方；中鱼后立即让位给中鱼演出。
        private func updateApproachFish(dt: Double, time: Double) {
            guard let root = approachFishRoot else { return }

            let species = viewModel.zone.species(forUnit: 0.5)
            if approachConfiguredSpecies != species {
                approachConfiguredSpecies = species
                if let material = root.childNodes.first?.geometry?.firstMaterial {
                    material.diffuse.contents = UIImage(named: "fish_\(species.assetKey)_adult")
                }
            }

            if viewModel.isShowingCatchFish {
                root.isHidden = true
                root.opacity = 0
                approachActive = false
                approachContactReached = false
                return
            }

            let active = viewModel.fishVisible
            if active {
                if !approachActive {
                    approachActive = true
                    approachProgress = 0
                    approachContactReached = false
                    root.isHidden = false
                    root.opacity = 0
                    root.position = SCNVector3(-0.75, -0.30, -0.20)
                }

                approachProgress = min(1, approachProgress + CGFloat(dt) / 0.55)
                let k = 1 - CGFloat(pow(1 - Double(approachProgress), 3))
                let start = SCNVector3(-0.75, -0.30, -0.20)
                let target = SCNVector3(-0.16, -0.30, -0.55)
                let sway = Float(sin(time * 2.2)) * 0.006
                root.position = SCNVector3(
                    start.x + (target.x - start.x) * Float(k),
                    start.y + (target.y - start.y) * Float(k) + sway,
                    start.z + (target.z - start.z) * Float(k))
                root.opacity = min(0.86, root.opacity + CGFloat(dt) * 3.2)
                if approachProgress >= 0.98 { approachContactReached = true }
            } else {
                approachActive = false
                approachContactReached = false
                root.opacity = max(0, root.opacity - CGFloat(dt) * 4.0)
                if root.opacity <= 0.01 { root.isHidden = true }
            }
        }

        /// 风线每帧从竿稍重连到浮漂顶端；浮漂下沉 / 黑漂时线跟着走。
        private func updateFishingLine() {
            guard let line = lineNode, let floatNode else { return }
            let top = SCNVector3(floatNode.position.x,
                                 floatNode.position.y + 0.32,
                                 floatNode.position.z)
            FishingRig3D.orient(line, from: FishingRig3D.rodTip, to: top)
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
