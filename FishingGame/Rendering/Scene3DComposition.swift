import Foundation
import SceneKit
import simd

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
    /// 用相机投影矩阵 × 世界→视空间矩阵求齐次裁剪坐标，比手写焦距除法更贴近真实渲染口径，
    /// 也不会因为俯角/宽高比漏项把锚点算到画面外。
    private static func project(scene: SCNScene,
                                world: SCNVector3,
                                viewport: CGSize = CGSize(width: 1080, height: 1920)) -> CGPoint? {
        guard let cameraNode = node(named: Scene3DBuilder.cameraNodeName, in: scene),
              let camera = cameraNode.camera else { return nil }

        // 组合矩阵 = 投影 × 视图（列向量约定），再用逐列搬进 simd 4x4 做矩阵乘向量，
        // 避免依赖平台差异的 SCNMatrix4 ↔ simd 初始化器。
        let view = SCNMatrix4Invert(cameraNode.worldTransform)
        let projection = camera.projectionTransform(withViewportSize: viewport)
        let combined = SCNMatrix4Mult(projection, view)
        let matrix = simd_float4x4(columns: (SIMD4<Float>(combined.m11, combined.m12, combined.m13, combined.m14),
                                           SIMD4<Float>(combined.m21, combined.m22, combined.m23, combined.m24),
                                           SIMD4<Float>(combined.m31, combined.m32, combined.m33, combined.m34),
                                           SIMD4<Float>(combined.m41, combined.m42, combined.m43, combined.m44)))
        let clip = matrix * SIMD4<Float>(world.x, world.y, world.z, 1)
        // w = -z_view：≤0 表示点在相机背后或与相机共面，投影无意义。
        guard clip.w > 1e-4, clip.w.isFinite else { return nil }

        let projection = simd_float4x4(camera.projectionTransform(withViewportSize: viewport))
        let view = simd_inverse(cameraNode.simdWorldTransform)
        let clip = projection * view * SIMD4<Float>(world.x, world.y, world.z, 1)
        // w = -z_view：≤0 表示点在相机背后或与相机共面，投影无意义。
        guard clip.w > 1e-4, clip.w.isFinite else { return nil }

        let ndcX = clip.x / clip.w
        let ndcY = clip.y / clip.w
        guard ndcX.isFinite, ndcY.isFinite else { return nil }
        return CGPoint(x: CGFloat((ndcX + 1) / 2), y: CGFloat((ndcY + 1) / 2))
    }
}

