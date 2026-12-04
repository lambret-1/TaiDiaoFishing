import Foundation
import SceneKit
import UIKit
import simd

/// 3D 第一人称钓具：竿体、竿稍、风线、进窝鱼影。
///
/// 3D 路径此前只有水面与浮漂，玩家看不到竿、线和鱼，观感等同于空水。
/// 这里用最少的节点补齐「我在钓鱼」的三个视觉锚点，几何均为常量，运行时只更新风线与鱼影位置。
enum FishingRig3D {

    static let rodNodeName = "rod"
    static let rodTipNodeName = "rodTip"
    static let lineNodeName = "fishingLine"
    static let approachFishNodeName = "approachFish"

    /// 竿把（屏幕右下外侧）与竿稍（画面中央偏上）的世界坐标。
    static let rodBase = SCNVector3(0.45, 0.95, 1.25)
    static let rodTip = SCNVector3(0.02, 0.58, -0.30)

    /// 组装竿 + 风线；风线初值连到默认浮漂顶端，运行时由 Coordinator 每帧重连。
    static func makeRig() -> SCNNode {
        let root = SCNNode()
        root.name = rodNodeName

        let butt = makeSegment(from: rodBase,
                               to: SCNVector3(0.26, 0.80, 0.35),
                               radius: 0.015,
                               color: UIColor(red: 0.13, green: 0.10, blue: 0.08, alpha: 1))
        root.addChildNode(butt)
        let upper = makeSegment(from: SCNVector3(0.26, 0.80, 0.35),
                                to: rodTip,
                                radius: 0.007,
                                color: UIColor(red: 0.19, green: 0.15, blue: 0.11, alpha: 1))
        root.addChildNode(upper)

        // 竿稍端点：风线从这里出发，也是提竿抖动的枢轴。
        let tip = SCNNode()
        tip.name = rodTipNodeName
        tip.position = rodTip
        root.addChildNode(tip)

        let line = SCNNode(geometry: SCNCylinder(radius: 0.0016, height: 1))
        line.name = lineNodeName
        line.renderingOrder = 38
        if let material = line.geometry?.firstMaterial {
            material.lightingModel = .constant
            material.diffuse.contents = UIColor(white: 0.92, alpha: 0.55)
            material.writesToDepthBuffer = false
            material.readsFromDepthBuffer = false
        }
        orient(line, from: rodTip, to: SCNVector3(0, 0.30, 0))
        root.addChildNode(line)

        return root
    }

    /// 进窝鱼影：用现有侧视贴图做面向相机的 billboard，保证水下鱼体可见。
    static func makeApproachFish(species: VisualSpec.FishSpecies) -> SCNNode {
        let root = SCNNode()
        root.name = approachFishNodeName
        root.renderingOrder = 20
        root.isHidden = true

        let plane = SCNPlane(width: 0.46, height: 0.23)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        material.readsFromDepthBuffer = false
        material.transparency = 0.90
        material.diffuse.contents = UIImage(named: "fish_\(species.assetKey)_adult")
        material.multiply.contents = UIColor(red: 0.55, green: 0.74, blue: 0.72, alpha: 1)
        plane.materials = [material]

        let body = SCNNode(geometry: plane)
        // 贴图头朝左；翻面后头朝右，朝浮漂方向。
        body.scale = SCNVector3(-1, 1, 1)
        root.addChildNode(body)

        let billboard = SCNBillboardConstraint()
        billboard.freeAxes = .Y
        root.constraints = [billboard]
        return root
    }

    /// 把一根单位高圆柱摆到 from→to：中点定位、Y 轴对准方向、Y 缩放为长度。
    static func orient(_ node: SCNNode, from: SCNVector3, to: SCNVector3) {
        let delta = SIMD3<Float>(to.x - from.x, to.y - from.y, to.z - from.z)
        let length = simd_length(delta)
        guard length > 0.0001 else { return }
        node.position = SCNVector3((from.x + to.x) * 0.5,
                                   (from.y + to.y) * 0.5,
                                   (from.z + to.z) * 0.5)
        node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: delta / length)
        node.scale = SCNVector3(1, length, 1)
    }

    private static func makeSegment(from: SCNVector3,
                                    to: SCNVector3,
                                    radius: CGFloat,
                                    color: UIColor) -> SCNNode {
        let cylinder = SCNCylinder(radius: radius, height: 1)
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.roughness.contents = 0.62
        material.metalness.contents = 0.05
        cylinder.materials = [material]
        let node = SCNNode(geometry: cylinder)
        node.renderingOrder = 40
        orient(node, from: from, to: to)
        return node
    }
}
