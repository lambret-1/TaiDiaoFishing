import Foundation
import SceneKit
import UIKit

/// R3 鱼体节点装配：root 下挂 bodyNode / finNode / billboardNode / shadowNode 四层，
/// LOD 切换只换 geometry 不重建节点；游动状态由 FishSwimController 推进，uniform 逐帧刷新。
final class Fish3DRig {

    let root = SCNNode()
    private let bodyNode = SCNNode()
    private let finNode = SCNNode()
    private let billboardNode = SCNNode()
    private let shadowNode = SCNNode()
    private let eyeNode = SCNNode()

    private var morphology: FishMorphology?
    private var controller: FishSwimController?
    private var configuredLength: Double?
    private var lod: FishLODLevel = .lod0
    private var fogBlend: Double = 0
    private var shadowAlpha: Double = 0

    init() {
        root.addChildNode(bodyNode)
        root.addChildNode(finNode)
        root.addChildNode(billboardNode)
        root.addChildNode(shadowNode)
        bodyNode.addChildNode(eyeNode)

        // 远景 billboard 与剪影层绕 Y 轴对齐相机，避免侧看成一条线。
        let billboard = SCNBillboardConstraint()
        billboard.freeAxes = .Y
        billboardNode.constraints = [billboard]
        shadowNode.constraints = [billboard]

        // 渲染顺序：水面 0 < 鱼影 10 < 鱼体 20，鱼体永远压在半透明遮罩之上（DOC-FISH §10.1）。
        shadowNode.renderingOrder = 10
        bodyNode.renderingOrder = 20
        finNode.renderingOrder = 20
        billboardNode.renderingOrder = 20

        root.isHidden = true
    }

    /// 同种同体长不重建节点；重建几何时保留当前 LOD 档位与已写入的 uniform。
    func configure(species: VisualSpec.FishSpecies, lengthMeters: Double) {
        morphology = FishMorphology(species: species, lengthMeters: lengthMeters)
        // 体长变了转向半径与摆频映射都要跟着变，控制器必须重建而不是沿用旧体长。
        if configuredLength != lengthMeters {
            controller = FishSwimController(lengthMeters: lengthMeters)
            configuredLength = lengthMeters
        }
        applyGeometry(for: lod)
        buildShadowPlane()
        buildEyes()
    }

    /// 每帧调用：推进游动控制器、按相机距离切 LOD、刷新时间与摆频 uniform。
    func update(dt: Double, time: Double, cameraPosition: SCNVector3) {
        guard let morphology else { return }
        var controller = self.controller ?? FishSwimController(lengthMeters: morphology.lengthMeters)
        // rig 不持有目标航向与饵距，本帧保持当前航向、按巡航推进；
        // 外部演出层需要转向 / 逃窜时，后续可在此注入 desiredHeading 与 forced 状态。
        controller.update(dt: dt,
                          desiredHeading: controller.heading,
                          distanceToBait: .greatestFiniteMagnitude,
                          forced: nil)
        self.controller = controller

        bodyNode.eulerAngles = SCNVector3(0, Float(controller.heading), Float(controller.tilt))

        let distance = worldDistance(root.worldPosition, cameraPosition)
        let level = FishLODPolicy.level(forDistance: distance)
        if level != lod {
            lod = level
            applyGeometry(for: level)
        }

        if let material = bodyNode.geometry?.firstMaterial {
            material.setValue(NSNumber(value: time), forKey: FishShaderLibrary.timeKey)
            material.setValue(NSNumber(value: controller.tailHz), forKey: FishShaderLibrary.tailHzKey)
        }
    }

    /// 深度雾混色 0…0.25（只调色，不改 alpha；鱼体 alpha 恒 1.0）。
    func setFogBlend(_ value: Double) {
        let maxBlend = Double(VisualSpec.FishRender.depthFogMaxBlend)
        fogBlend = min(maxBlend, max(0.0, value))
        bodyNode.geometry?.firstMaterial?.setValue(NSNumber(value: fogBlend), forKey: FishShaderLibrary.fogKey)
    }

    /// 水下鱼影剪影层（独立节点，不是鱼体本身）；alpha=0 关闭，上限取 shadowMinAlpha。
    func setShadow(alpha: Double) {
        let upper = Double(VisualSpec.Fish3D.shadowMinAlpha)
        shadowAlpha = min(upper, max(0.0, alpha))
        guard let material = shadowNode.geometry?.firstMaterial else { return }
        material.transparency = CGFloat(shadowAlpha)
        shadowNode.isHidden = shadowAlpha <= 0
    }

    /// 0 = 当前没有任何鱼体节点可见（未中鱼时必须为 0）。
    var visibleFishNodeCount: Int {
        guard !root.isHidden else { return 0 }
        if bodyNode.isHidden && billboardNode.isHidden { return 0 }
        return 1
    }

    /// 估算 draw call：当前可见层数（鱼体 / 鳍 / billboard / 剪影各计一层）。
    var estimatedDrawCalls: Int {
        guard !root.isHidden else { return 0 }
        var calls = 0
        if !bodyNode.isHidden { calls += 1 }
        if !eyeNode.isHidden, !eyeNode.childNodes.isEmpty { calls += 1 }
        if !finNode.isHidden, finNode.geometry != nil { calls += 1 }
        if !billboardNode.isHidden { calls += 1 }
        if !shadowNode.isHidden, shadowAlpha > 0 { calls += 1 }
        return calls
    }

    var currentLOD: FishLODLevel { lod }

    /// LOD2 为双面 billboard 占位（CONTENT-PIPELINE 的 USDZ 替换槽位）。
    var usesPlaceholderBillboard: Bool { lod == .lod2 }

    /// 隐藏 + 状态归位（一局结束调用）。
    func reset() {
        root.isHidden = true
        controller = nil
        lod = .lod0
        fogBlend = 0
        shadowAlpha = 0
        bodyNode.geometry = nil
        finNode.geometry = nil
        billboardNode.geometry = nil
        shadowNode.geometry = nil
        eyeNode.childNodes.forEach { $0.removeFromParentNode() }
    }

    // MARK: - 内部装配

    private func applyGeometry(for level: FishLODLevel) {
        guard let morphology else { return }
        switch level {
        case .lod0, .lod1:
            let build = FishMeshFactory.build(species: morphology.species,
                                              lengthMeters: morphology.lengthMeters,
                                              level: level)
            bodyNode.geometry = build.geometry
            bodyNode.isHidden = false
            // 重建几何后材质是新实例，补写当前雾混色，避免 fog uniform 回到初值 0。
            bodyNode.geometry?.firstMaterial?.setValue(NSNumber(value: fogBlend), forKey: FishShaderLibrary.fogKey)
            finNode.geometry = FishMeshFactory.buildFins(morphology: morphology)
            finNode.isHidden = false
            billboardNode.isHidden = true
        case .lod2:
            let build = FishMeshFactory.build(species: morphology.species,
                                              lengthMeters: morphology.lengthMeters,
                                              level: .lod2)
            billboardNode.geometry = build.geometry
            bodyNode.geometry = nil
            finNode.geometry = nil
            bodyNode.isHidden = true
            finNode.isHidden = true
            billboardNode.isHidden = false
        }
    }

    /// 剪影层：与鱼体同宽高的深色半透平面，渲染顺序压在鱼体之后，不写深度。
    private func buildShadowPlane() {
        guard let morphology else { return }
        let plane = SCNPlane(width: CGFloat(morphology.lengthMeters),
                             height: CGFloat(morphology.depthMeters))
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = VisualColor.ui(VisualSpec.FishRender.darkOutlineColor)
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        material.transparency = CGFloat(shadowAlpha)
        plane.materials = [material]
        shadowNode.geometry = plane
        shadowNode.renderingOrder = -1
        shadowNode.isHidden = shadowAlpha <= 0
    }

    /// 眼球：头侧左右各一深色瞳孔 + 左上受光高光小球，挂在 bodyNode 下跟随体波父节点。
    private func buildEyes() {
        eyeNode.childNodes.forEach { $0.removeFromParentNode() }
        guard let morphology else { return }
        let length = morphology.lengthMeters
        let halfDepth = morphology.depthMeters / 2.0
        let halfWidth = morphology.widthMeters / 2.0
        let eyeRadius = CGFloat(Swift.max(length * 0.03, 0.004))
        let eyeX = Float(length / 2.0 * 0.86)
        let eyeY = Float(halfDepth * 0.35)
        let eyeZ = Float(halfWidth * 0.8)

        let pupilMaterial = SCNMaterial()
        pupilMaterial.lightingModel = .constant
        pupilMaterial.diffuse.contents = VisualColor.ui(0x0A1218)
        let glintMaterial = SCNMaterial()
        glintMaterial.lightingModel = .constant
        glintMaterial.emission.contents = UIColor(white: 1, alpha: 0.9)

        for sign in [Float(1.0), -1.0] {
            let pupil = SCNSphere(radius: eyeRadius)
            pupil.materials = [pupilMaterial]
            let pupilNode = SCNNode(geometry: pupil)
            pupilNode.position = SCNVector3(eyeX, eyeY, sign * eyeZ)
            eyeNode.addChildNode(pupilNode)

            let glint = SCNSphere(radius: eyeRadius * 0.35)
            glint.materials = [glintMaterial]
            let glintNode = SCNNode(geometry: glint)
            let glintOffset = Float(eyeRadius * 0.3)
            glintNode.position = SCNVector3(eyeX + glintOffset, eyeY + glintOffset, sign * eyeZ)
            eyeNode.addChildNode(glintNode)
        }
    }

    private func worldDistance(_ a: SCNVector3, _ b: SCNVector3) -> Double {
        let dx = Double(a.x - b.x)
        let dy = Double(a.y - b.y)
        let dz = Double(a.z - b.z)
        return sqrt(dx * dx + dy * dy + dz * dz)
    }
}
