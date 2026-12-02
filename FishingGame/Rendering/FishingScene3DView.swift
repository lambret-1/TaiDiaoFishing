import Foundation
import SceneKit
import SwiftUI
import UIKit

/// 渲染后端选择（DOC-ARCH §7 回退开关）。
/// 默认 `spritekit`：v1.4.0 已验收的 2D 表现层；`scene3d` 为 CR-3D-001 阶段一灰盒。
enum RendererMode: String, CaseIterable, Identifiable {
    case spritekit
    case scene3d

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .spritekit: return "2D（已验收）"
        case .scene3d: return "3D（灰盒）"
        }
    }

    static let storageKey = "taidiao.renderer"

    static var current: RendererMode {
        RendererMode(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .spritekit
    }
}

/// CR-3D-001 阶段一：SceneKit 灰盒场景（可编译、可运行、可回退）。
/// 只做三件事：搭相机与光照、放水面与浮漂、点水面提竿；判定内核完全复用 `GameViewModel`。
/// 材质/水体/鱼模型留给阶段二、三（见 docs/ROADMAP-3D.md）。
struct FishingScene3DView: UIViewRepresentable {

    let viewModel: GameViewModel

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: [
            SCNView.Option.preferredRenderingAPI.rawValue: SCNRenderingAPI.metal.rawValue
        ])
        view.scene = context.coordinator.buildScene()
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        view.isPlaying = true
        view.backgroundColor = UIColor(red: 0.11, green: 0.20, blue: 0.30, alpha: 1)

        let tap = UITapGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    final class Coordinator: NSObject {
        private let viewModel: GameViewModel
        private weak var scnView: SCNView?
        private let floatNode = SCNNode()

        init(viewModel: GameViewModel) {
            self.viewModel = viewModel
        }

        func buildScene() -> SCNScene {
            let scene = SCNScene()

            // 相机：机位高 1.2m、俯角 12°（DOC-SCALE §3.5），朝 -Z 看水面
            let cameraNode = SCNNode()
            let camera = SCNCamera()
            camera.fieldOfView = 60
            camera.zNear = 0.05
            camera.zFar = 50
            cameraNode.camera = camera
            cameraNode.position = SCNVector3(0, 1.2, 1.4)
            cameraNode.eulerAngles = SCNVector3(-12 * Float.pi / 180, 0, 0)
            scene.rootNode.addChildNode(cameraNode)

            // 光照：主光左上（5600K 近似），环境光补底
            let sun = SCNLight()
            sun.type = .directional
            sun.intensity = 1200
            sun.color = UIColor(red: 1.0, green: 0.97, blue: 0.92, alpha: 1)
            let sunNode = SCNNode()
            sunNode.light = sun
            sunNode.eulerAngles = SCNVector3(-72 * Float.pi / 180, 35 * Float.pi / 180, 0)
            scene.rootNode.addChildNode(sunNode)

            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.intensity = 450
            ambient.color = UIColor(red: 0.72, green: 0.84, blue: 0.95, alpha: 1)
            let ambientNode = SCNNode()
            ambientNode.light = ambient
            scene.rootNode.addChildNode(ambientNode)

            // 水面：4m × 4m 平面，半透，够跑通接触判定
            let water = SCNPlane(width: 4, height: 4)
            let waterMaterial = SCNMaterial()
            waterMaterial.diffuse.contents = UIColor(red: 0.17, green: 0.43, blue: 0.62, alpha: 1)
            waterMaterial.transparency = 0.86
            waterMaterial.lightingModel = .physicallyBased
            waterMaterial.roughness.contents = 0.05
            water.materials = [waterMaterial]
            let waterNode = SCNNode(geometry: water)
            waterNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
            scene.rootNode.addChildNode(waterNode)

            // 浮漂灰盒：35cm 漂身 + 漂尾（真实尺寸，DOC-SCALE §3.1）
            let body = SCNCylinder(radius: 0.006, height: 0.35)
            let bodyMaterial = SCNMaterial()
            bodyMaterial.diffuse.contents = UIColor(red: 0.886, green: 0.29, blue: 0.357, alpha: 1)
            bodyMaterial.lightingModel = .physicallyBased
            bodyMaterial.roughness.contents = 0.28
            body.materials = [bodyMaterial]
            floatNode.geometry = body
            floatNode.position = SCNVector3(0, 0.10, 0)
            scene.rootNode.addChildNode(floatNode)

            let tip = SCNCylinder(radius: 0.0045, height: 0.14)
            let tipMaterial = SCNMaterial()
            tipMaterial.diffuse.contents = UIColor(red: 1.0, green: 0.18, blue: 0.26, alpha: 1)
            tipMaterial.emission.contents = UIColor(red: 0.35, green: 0.05, blue: 0.08, alpha: 1)
            tip.materials = [tipMaterial]
            let tipNode = SCNNode(geometry: tip)
            tipNode.position = SCNVector3(0, 0.245, 0)
            floatNode.addChildNode(tipNode)

            return scene
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            // 灰盒阶段：全屏点击都算点水面（边缘 60pt 除外，留左滑返回）
            guard let view = gesture.view else { return }
            let point = gesture.location(in: view)
            guard point.x > 60 else { return }
            viewModel.pressFeedback()
            viewModel.lift()
        }
    }
}
