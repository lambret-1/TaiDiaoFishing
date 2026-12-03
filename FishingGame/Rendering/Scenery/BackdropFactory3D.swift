import Foundation
import SceneKit
import UIKit

/// R4 远景剪影：一层低模树影 / 堤岸轮廓（水平带状面片 + 树冠三角轮廓），
/// 1 个 SCNGeometry（1 draw call），constant 材质不受光，颜色随光照预设切换。
enum BackdropFactory3D {

    /// 结构规格（契约给定）：带宽 30m、最高树冠 4m，置于远景距离处。
    private static let backdropWidthM = 30.0
    private static let backdropHeightM = 4.0
    private static let canopyCount = 10

    static func makeBackdrop(preset: LightingRig.Preset) -> SceneryBuild {
        let spec = VisualSpec.Scenery3D.self
        let widthM = Self.backdropWidthM
        let heightM = Self.backdropHeightM
        let bandHeight = heightM * 0.3

        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        var indices: [Int] = []

        func addVertex(_ x: Double, _ y: Double) -> Int {
            positions.append(SCNVector3(Float(x), Float(y), 0))
            normals.append(SCNVector3(0, 0, 1))
            uvs.append(CGPoint(x: CGFloat(x / widthM + 0.5), y: CGFloat(y / heightM)))
            return positions.count - 1
        }

        // 堤岸水平带：底边贴地，顶边承托树冠轮廓。
        let bl = addVertex(-widthM / 2.0, 0)
        let br = addVertex(widthM / 2.0, 0)
        let tr = addVertex(widthM / 2.0, bandHeight)
        let tl = addVertex(-widthM / 2.0, bandHeight)
        indices.append(contentsOf: [bl, br, tr, bl, tr, tl])

        // 树冠三角轮廓：确定性正弦错峰高低，避免等高锯齿排列。
        let span = widthM / Double(Self.canopyCount)
        for j in 0..<Self.canopyCount {
            let cx = -widthM / 2.0 + span * (Double(j) + 0.5)
            let halfBase = span * 0.4
            let apexFactor = 0.5 + 0.5 * sin(Double(j) * 1.7)
            let apexY = bandHeight + (heightM - bandHeight) * apexFactor
            let left = addVertex(cx - halfBase, bandHeight)
            let right = addVertex(cx + halfBase, bandHeight)
            let apex = addVertex(cx, apexY)
            indices.append(contentsOf: [left, right, apex])
        }

        let positionSource = SCNGeometrySource(vertices: positions)
        let normalSource = SCNGeometrySource(normals: normals)
        let uvSource = SCNGeometrySource(textureCoordinates: uvs)
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(
            sources: [positionSource, normalSource, uvSource],
            elements: [element])
        geometry.materials = [Self.silhouetteMaterial(preset: preset)]

        let node = SCNNode(geometry: geometry)
        node.name = "backdrop"
        node.position = SCNVector3(0, 0, Float(-spec.backdropDistanceM))

        let triangleCount = indices.count / 3
        return SceneryBuild(
            node: node,
            triangleCount: triangleCount,
            drawCallCount: 1)
    }

    /// 视差：只按相机 X 移动视差系数倍，制造纵深；不跟俯仰（Y/Z 保持原位）。
    static func updateParallax(node: SCNNode, cameraPosition: SCNVector3) {
        let parallax = CGFloat(VisualSpec.Scenery3D.backdropParallax)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0
        node.position = SCNVector3(
            Float(cameraPosition.x * Float(parallax)),
            node.position.y,
            node.position.z)
        SCNTransaction.commit()
    }

    /// 预设切换时换色（1.2s 过渡由调用方的事务控制，此处只写 diffuse）。
    static func applyPreset(_ preset: LightingRig.Preset, to node: SCNNode) {
        let color = Self.silhouetteColor(for: preset)
        if let material = node.geometry?.firstMaterial {
            material.diffuse.contents = color
        }
        for child in node.childNodes {
            applyPreset(preset, to: child)
        }
    }

    // MARK: - 材质与配色

    private static func silhouetteMaterial(preset: LightingRig.Preset) -> SCNMaterial {
        let material = SCNMaterial()
        // 剪影不受光：constant 模型，只保留预设配色，避免被主光打成亮块。
        material.lightingModel = .constant
        material.diffuse.contents = Self.silhouetteColor(for: preset)
        material.isDoubleSided = false
        return material
    }

    private static func silhouetteColor(for preset: LightingRig.Preset) -> UIColor {
        let hex: UInt32
        switch preset {
        case .day: hex = 0x7E93A0       // 白天：偏青灰
        case .dusk: hex = 0x8A6A4A      // 黄昏：偏暖褐
        case .overcast: hex = 0x8B969C  // 阴雨：偏冷灰
        }
        return VisualColor.ui(hex)
    }
}
