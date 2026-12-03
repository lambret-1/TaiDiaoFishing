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
        private let fishNode = SCNNode()
        private var waterMaterial: SCNMaterial?
        private var causticMaterial: SCNMaterial?
        private var sunLight: SCNLight?
        private var ambientLight: SCNLight?
        private var camera: SCNCamera?
        private var startTime = CACurrentMediaTime()
        private var lastPreset: LightingRig.Preset?
        private var fishTextureName: String?

        init(viewModel: GameViewModel) {
            self.viewModel = viewModel
        }

        func attach(view: SCNView) {
            self.view = view
        }

        // MARK: - 场景装配

        func buildScene() -> SCNScene {
            let scene = SCNScene()
            let quality = WaterQualityChoice.current.resolved
            let tier = WaterFactory.tier(for: quality)

            // 相机：机位 1.2m、俯角 12°（DOC-SCALE）
            let cameraNode = SCNNode()
            let cam = SCNCamera()
            cam.fieldOfView = 55
            cam.zNear = 0.05
            cam.zFar = 60
            if tier.hdr {
                cam.wantsHDR = true
                cam.bloomThreshold = CGFloat(VisualSpec.Lighting3D.bloomThreshold)
                cam.bloomIntensity = CGFloat(VisualSpec.Lighting3D.bloomIntensity)
                cam.bloomBlurRadius = 8
                cam.wantsExposureAdaptation = false
                cam.exposureOffset = 0
            }
            cameraNode.camera = cam
            cameraNode.position = SCNVector3(0, 1.2, 1.6)
            cameraNode.eulerAngles = SCNVector3(-12 * Float.pi / 180, 0, 0)
            scene.rootNode.addChildNode(cameraNode)
            camera = cam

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

            // 水面
            let water = WaterFactory.makeWater(quality: quality)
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

            // 鱼：写实贴图 billboard（无 DCC 资产时的替换槽位）
            let fishPlane = SCNPlane(width: 0.30, height: 0.14)
            let fishMaterial = SCNMaterial()
            fishMaterial.diffuse.contents = UIImage(named: "fish_crucian_adult")
            fishMaterial.lightingModel = .constant
            fishMaterial.transparency = 1.0
            fishMaterial.isDoubleSided = true
            fishPlane.materials = [fishMaterial]
            fishNode.geometry = fishPlane
            let billboard = SCNBillboardConstraint()
            billboard.freeAxes = .Y
            fishNode.constraints = [billboard]
            fishNode.isHidden = true
            scene.rootNode.addChildNode(fishNode)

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

            applyLighting()

            // 浮漂：露目连续量 → 高度（目格 0.14m / 7 目）
            let eyes = CGFloat(viewModel.visibleEyes)
            let eyeMeters = CGFloat(0.14 / 7)
            let y = -0.10 + eyes * eyeMeters + CGFloat(viewModel.displayOffset) * eyeMeters
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0
            floatNode.position = SCNVector3(0, Float(y), 0)
            floatNode.eulerAngles = SCNVector3(Float(viewModel.displayTilt), 0, 0)
            SCNTransaction.commit()

            // 鱼：遛鱼期可见（alpha 恒 1.0），贴图按鱼种切换
            updateFish(t: t)
        }

        private func updateFish(t: Double) {
            guard viewModel.isShowingCatchFish else {
                fishNode.isHidden = true
                return
            }
            fishNode.isHidden = false
            guard let plane = fishNode.geometry as? SCNPlane,
                  let material = plane.firstMaterial else { return }
            let name = "fish_\(viewModel.catchSpecies.assetKey)_adult"
            if fishTextureName != name, let image = UIImage(named: name) {
                fishTextureName = name
                material.diffuse.contents = image
                material.transparency = 1.0
            }
            let meters = CGFloat(viewModel.catchLengthMeters)
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0
            plane.width = meters
            plane.height = meters * 0.45
            fishNode.position = SCNVector3(
                Float(sin(t * 1.6) * 0.04),
                Float(-0.18 + sin(t * 2.3) * 0.02),
                Float(sin(t * 2.0) * 0.03)
            )
            SCNTransaction.commit()
        }

        /// 三套光照，切换 1.2s 过渡；预设取自设置（默认日光）
        private func applyLighting() {
            let raw = UserDefaults.standard.string(forKey: "taidiao.lighting") ?? ""
            let preset = LightingRig.Preset(rawValue: raw) ?? .day
            guard preset != lastPreset else { return }
            lastPreset = preset
            let color = LightingRig.color(kelvin: preset.kelvin)
            let intensity = LightingRig.intensity(lux: preset.lux)
            SCNTransaction.begin()
            SCNTransaction.animationDuration = VisualSpec.Lighting3D.transitionSec
            sunLight?.color = color
            sunLight?.intensity = intensity
            ambientLight?.color = preset.skyColor
            ambientLight?.intensity = intensity * 0.35
            camera?.bloomIntensity = CGFloat(VisualSpec.Lighting3D.bloomIntensity)
            waterMaterial?.diffuse.contents = preset.waterTint
            SCNTransaction.commit()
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
