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
        // 远端水线：水面从底边一直铺到这里，越过它才是天/远景剪影。
        guard let farEdge = Self.project(scene: scene, world: SCNVector3(0, 0, -Float(half))) else { return 0 }
        return Swift.min(Swift.max(farEdge.y, 0), 1)
    }

    /// 浮漂锚点屏幕纵向位置（0 = 屏幕底，1 = 屏幕顶）。
    static func floatScreenAnchorY(scene: SCNScene) -> CGFloat {
        guard let float = Self.node(named: "float", in: scene) else { return 0 }
        return Self.project(scene: scene, world: float.worldPosition)?.y ?? 0
    }

    // MARK: - 私有投影

    private static func node(named name: String, in scene: SCNScene) -> SCNNode? {
        scene.rootNode.childNode(withName: name, recursively: true)
    }

    /// 世界坐标 → 归一化屏幕坐标（x, y ∈ [0,1]，原点左下）；相机背后返回 nil。
    ///
    /// 口径说明：世界点先由 SceneKit 自己换算到相机局部坐标（`convertPosition(_:from:)`，
    /// 不手写矩阵行/列向量约定，避免转置口径出错），再做透视除法：
    /// 相机朝自身 −z 看，`ndcY = y·focal / (−z)`，`ndcX = x·focal / (aspect·(−z))`。
    private static func project(scene: SCNScene,
                                world: SCNVector3,
                                viewport: CGSize = CGSize(width: 1080, height: 1920)) -> CGPoint? {
        guard let cameraNode = node(named: Scene3DBuilder.cameraNodeName, in: scene),
              let camera = cameraNode.camera else { return nil }

        let local = cameraNode.convertPosition(world, from: scene.rootNode)
        // 相机看向自身 -z：z 必须为负才在画面内，越界或共面直接判无效。
        let depth = -local.z
        guard depth > 1e-4, depth.isFinite else { return nil }

        let fovY = CGFloat(camera.fieldOfView) * .pi / 180
        let focal = 1 / tan(fovY / 2)
        let aspect = viewport.width / viewport.height

        let ndcX = CGFloat(local.x) * focal / aspect / CGFloat(depth)
        let ndcY = CGFloat(local.y) * focal / CGFloat(depth)
        guard ndcX.isFinite, ndcY.isFinite else { return nil }

        return CGPoint(x: (ndcX + 1) / 2, y: (ndcY + 1) / 2)
    }
}
