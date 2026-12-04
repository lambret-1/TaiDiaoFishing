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

    /// 世界坐标 → 归一化屏幕坐标（x, y ∈ [0,1]，原点左下）。
    /// 纯手算：相机世界矩阵求逆 → 视空间 → 透视投影，不依赖渲染器，也不依赖任何
    /// 「需要开着渲染循环」才能用的 API（单测与离屏场景都能直接算）。
    private static func project(scene: SCNScene,
                                world: SCNVector3,
                                viewport: CGSize = CGSize(width: 1080, height: 1920)) -> CGPoint {
        guard let cameraNode = node(named: Scene3DBuilder.cameraNodeName, in: scene),
              let camera = cameraNode.camera else { return .zero }

        let inv = SCNMatrix4Invert(cameraNode.worldTransform)
        let x = inv.m11 * world.x + inv.m12 * world.y + inv.m13 * world.z + inv.m14
        let y = inv.m21 * world.x + inv.m22 * world.y + inv.m23 * world.z + inv.m24
        let z = inv.m31 * world.x + inv.m32 * world.y + inv.m33 * world.z + inv.m34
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
