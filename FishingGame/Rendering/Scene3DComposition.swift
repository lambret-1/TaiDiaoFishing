import Foundation
import SceneKit

/// 构图可测量几何量：纯数学投影，纯函数、可单测；不读 GPU 帧缓冲。
/// - `waterScreenRatio`：水面在竖屏画面中的占比（基准 0.58–0.62）。
/// - `floatScreenAnchorY`：浮漂锚点的屏幕纵向位置（基准：中心偏上 1/3）。
enum Scene3DComposition {

    /// 水面占屏比：水面远端（水线）在画面的纵向位置，水面从底边一直铺到这条线。
    /// 取水面网格远边中点做投影，不用四角平均——靠近相机的一角会落到视锥背后，投影无意义。
    static func waterScreenRatio(scene: SCNScene) -> CGFloat {
        guard let water = Self.node(named: Scene3DBuilder.waterNodeName, in: scene) else { return 0 }
        let half = CGFloat(VisualSpec.Water3D.sizeM) / 2
        let farEdge = Self.project(scene: scene, world: SCNVector3(0, 0, -Float(half)))
        let nearEdge = Self.project(scene: scene, world: SCNVector3(0, 0, Float(half)))
        // 远端必须能投影到画面内；近端落到画面外时按 0 处理，水面占比不受影响。
        guard farEdge != .zero else { return 0 }
        _ = nearEdge
        return Swift.min(Swift.max(farEdge.y, 0), 1)
    }

    /// 浮漂锚点屏幕纵向位置（0 = 屏幕底，1 = 屏幕顶）。
    static func floatScreenAnchorY(scene: SCNScene) -> CGFloat {
        guard let float = Self.node(named: "float", in: scene) else { return 0 }
        return Self.project(scene: scene, world: float.worldPosition).y
    }

    // MARK: - 私有投影

    private static func node(named name: String, in scene: SCNScene) -> SCNNode? {
        scene.rootNode.childNode(withName: name, recursively: true)
    }

    /// 世界坐标 → 归一化屏幕坐标（x, y ∈ [0,1]，原点左下）。
    /// 纯手算：相机世界矩阵求逆 → 视空间 → 透视投影，不依赖渲染器，也不依赖任何
    /// 「需要开着渲染循环」才能用的 API（单测与离屏场景都能直接算）。
    private static func project(scene: SCNScene,
                                world: SCNVector3,
                                viewport: CGSize = CGSize(width: 1080, height: 1920)) -> CGPoint {
        guard let cameraNode = node(named: Scene3DBuilder.cameraNodeName, in: scene),
              let camera = cameraNode.camera else { return .zero }

        // 用节点自带的坐标换算进相机局部空间：SCNMatrix4 的行/列约定容易写反，
        // 交给 SceneKit 换算，投影只做「焦距 × y / 深度」这一步。
        let local = cameraNode.convertPosition(world, from: nil)
        let x = local.x
        let y = local.y
        let z = local.z
        // 相机看向自身 -z：z 必须为负才在画面内
        guard z < -1e-4 else { return .zero }

        let fovY = CGFloat(camera.fieldOfView) * .pi / 180
        let focal = 1 / tan(fovY / 2)
        let aspect = viewport.width / viewport.height
        let ndcX = CGFloat(x) * focal / aspect / CGFloat(-z)
        let ndcY = CGFloat(y) * focal / CGFloat(-z)
        return CGPoint(x: (ndcX + 1) / 2, y: (ndcY + 1) / 2)
    }
}
