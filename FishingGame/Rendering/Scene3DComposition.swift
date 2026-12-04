import Foundation
import SceneKit

/// 构图可测量几何量：纯数学投影，纯函数、可单测；不读 GPU 帧缓冲。
/// - `waterScreenRatio`：水面在竖屏画面中的占比（基准 0.58–0.62）。
/// - `floatScreenAnchorY`：浮漂锚点的屏幕纵向位置（基准：中心偏上 1/3）。
enum Scene3DComposition {

    /// 水面占屏比：取水面四角投影 y 的均值，水面位于水线以下，故占比 = 1 − 平均屏幕 y。
    static func waterScreenRatio(scene: SCNScene) -> CGFloat {
        guard let water = Self.node(named: Scene3DBuilder.waterNodeName, in: scene) else { return 0 }
        let corners: [SCNVector3] = [
            SCNVector3(-2, 0, 2), SCNVector3(2, 0, 2),
            SCNVector3(-2, 0, -2), SCNVector3(2, 0, -2)
        ]
        let ys = corners.map { Self.project(scene: scene, world: $0).y }
        let avgY = ys.reduce(0, +) / CGFloat(ys.count)
        return 1 - avgY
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

    /// 世界坐标 → 归一化屏幕坐标（x, y ∈ [0,1]，原点左下；w 为齐次除数）。
    private static func project(scene: SCNScene, world: SCNVector3) -> CGPoint {
        let projected = scene.rootNode.projectPoint(world)
        guard abs(projected.w) > 1e-6 else { return .zero }
        return CGPoint(x: CGFloat(projected.x / projected.w),
                       y: CGFloat(projected.y / projected.w))
    }
}
