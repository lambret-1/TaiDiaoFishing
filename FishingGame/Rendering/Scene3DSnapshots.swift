import Foundation
import SceneKit
import Metal
import UIKit

/// 离屏静态快照：供首启预览卡与 CI 验收产物复用。
/// 拿不到 Metal 设备或渲染失败返回 nil，绝不 crash。
enum Scene3DSnapshots {

    /// 离屏渲染一张静态图。
    /// - Parameters:
    ///   - scene: 由 `Scene3DBuilder.makeScene` 装配的自包含场景
    ///   - size: 输出像素尺寸
    ///   - scale: 视图缩放（保留入参；内部按 size 直接出图）
    static func render(scene: SCNScene, size: CGSize, scale: CGFloat) -> UIImage? {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        if let camera = scene.rootNode.childNode(withName: Scene3DBuilder.cameraNodeName,
                                                 recursively: true) {
            renderer.pointOfView = camera
        }
        _ = scale
        return renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling2X)
    }
}
