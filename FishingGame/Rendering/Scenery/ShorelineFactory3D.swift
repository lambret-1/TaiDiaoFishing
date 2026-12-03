import Foundation
import SceneKit
import UIKit

/// R4 岸带程序化几何：顶面草皮 + 水/陆两侧土坡立面 + 水侧暗色浸润带，
/// 全部并入同一个 SCNGeometry（1 次合批 draw call），不按立面拆节点。
///
/// 局部坐标：X 沿岸线方向、Y 竖直向上、Z 向水面为正。
enum ShorelineFactory3D {

    static func makeShoreline() -> SceneryBuild {
        let spec = VisualSpec.Scenery3D.self
        let lengthM = spec.shoreLengthM
        let widthM = spec.shoreWidthM
        let edgeM = spec.shoreEdgeM
        let wetM = spec.wetBandHeightM
        // 结构深度：由浸润带高度派生（非新增参数），立面在浸润带以下再留一段土坡裙边。
        let facadeDepthM = wetM * 2.0

        let stations = 64              // 长边轮廓采样点 ≥64（契约硬指标）
        let transverseSegments = 12  // 横向 12 段剖分

        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        // 材质分桶：0 草皮 / 1 土坡 / 2 浸润带；同一几何内用 materialIndex 区分。
        var grassIndices: [Int] = []
        var earthIndices: [Int] = []
        var wetIndices: [Int] = []

        func addVertex(_ point: SCNVector3, _ normal: SCNVector3, _ uv: CGPoint) -> Int {
            positions.append(point)
            normals.append(normal)
            uvs.append(uv)
            return positions.count - 1
        }

        // MARK: 顶面网格（草皮）

        var topIndex: [[Int]] = []
        for i in 0...stations {
            let u = Double(i) / Double(stations)
            let x = -lengthM / 2.0 + lengthM * u
            let edge = Self.edgeOffset(x: x, amplitude: edgeM)
            let zWater = widthM / 2.0 + edge
            let zLand = -widthM / 2.0 - edge
            var row: [Int] = []
            for k in 0...transverseSegments {
                let f = Double(k) / Double(transverseSegments)
                let z = zLand + (zWater - zLand) * f
                let point = SCNVector3(Float(x), 0, Float(z))
                let uv = CGPoint(x: CGFloat(f), y: CGFloat(u))
                row.append(addVertex(point, SCNVector3(0, 1, 0), uv))
            }
            topIndex.append(row)
        }

        // MARK: 立面顶点（陆侧坡脚 / 浸润带下沿 / 水侧坡脚）

        var landBottom: [Int] = []
        var wetBottom: [Int] = []
        var waterBottom: [Int] = []
        for i in 0...stations {
            let u = Double(i) / Double(stations)
            let x = -lengthM / 2.0 + lengthM * u
            let edge = Self.edgeOffset(x: x, amplitude: edgeM)
            let zWater = widthM / 2.0 + edge
            let zLand = -widthM / 2.0 - edge
            let uv = CGPoint(x: CGFloat(u), y: 0)
            landBottom.append(addVertex(
                SCNVector3(Float(x), Float(-facadeDepthM), Float(zLand)),
                SCNVector3(0, 0, -1), uv))
            wetBottom.append(addVertex(
                SCNVector3(Float(x), Float(-wetM), Float(zWater)),
                SCNVector3(0, 0, 1), uv))
            waterBottom.append(addVertex(
                SCNVector3(Float(x), Float(-facadeDepthM), Float(zWater)),
                SCNVector3(0, 0, 1), uv))
        }

        // MARK: 索引拼接（逐段四边形拆两三角形）

        for i in 0..<stations {
            let next = i + 1

            // 顶面草皮：横向 12 个四边形。
            for k in 0..<transverseSegments {
                let a = topIndex[i][k]
                let b = topIndex[i][k + 1]
                let c = topIndex[next][k + 1]
                let d = topIndex[next][k]
                grassIndices.append(contentsOf: [a, b, c, a, c, d])
            }

            // 陆侧立面（土色）：顶边 B → 坡脚 C。
            let landTopI = topIndex[i][0]
            let landTopN = topIndex[next][0]
            earthIndices.append(contentsOf: [
                landTopI, landBottom[i], landBottom[next],
                landTopI, landBottom[next], landTopN
            ])

            // 水侧浸润带（暗色，高 wetM）：顶边 A → 浸润带下沿 D。
            let waterTopI = topIndex[i][transverseSegments]
            let waterTopN = topIndex[next][transverseSegments]
            wetIndices.append(contentsOf: [
                waterTopI, wetBottom[i], wetBottom[next],
                waterTopI, wetBottom[next], waterTopN
            ])

            // 水侧立面下段（土色）：浸润带下沿 D → 坡脚 E。
            earthIndices.append(contentsOf: [
                wetBottom[i], waterBottom[i], waterBottom[next],
                wetBottom[i], waterBottom[next], wetBottom[next]
            ])

            // 封底（土色，压在水面以下，闭合棱柱避免侧面漏空）。
            earthIndices.append(contentsOf: [
                landBottom[i], waterBottom[i], waterBottom[next],
                landBottom[i], waterBottom[next], landBottom[next]
            ])
        }

        let positionSource = SCNGeometrySource(vertices: positions)
        let normalSource = SCNGeometrySource(normals: normals)
        let uvSource = SCNGeometrySource(textureCoordinates: uvs)

        let grassElement = SCNGeometryElement(indices: grassIndices, primitiveType: .triangles)
        let earthElement = SCNGeometryElement(indices: earthIndices, primitiveType: .triangles)
        let wetElement = SCNGeometryElement(indices: wetIndices, primitiveType: .triangles)

        let geometry = SCNGeometry(
            sources: [positionSource, normalSource, uvSource],
            elements: [grassElement, earthElement, wetElement])
        // SceneKit 按图元序号取同序号材质（材质数少于图元数时复用最后一个），
        // 因此三组索引的顺序必须与材质顺序严格对齐，不能乱序。
        geometry.materials = [
            Self.grassMaterial(),
            Self.earthMaterial(),
            Self.wetBandMaterial()
        ]

        let node = SCNNode(geometry: geometry)
        node.name = "shoreline"

        let triangleCount = (grassIndices.count + earthIndices.count + wetIndices.count) / 3
        return SceneryBuild(
            node: node,
            triangleCount: triangleCount,
            // 草皮 / 土体 / 浸润带三组索引各用一种材质，即 3 次提交；
            // 不再按「合并成 1 次」上报，避免预算表出现虚假数字。
            drawCallCount: 3)
    }

    // MARK: - 边缘起伏

    /// 三频正弦叠加（2.1 / 5.3 / 9.7 Hz，相位错开）；权重和为 1，天然 |和|≤1，
    /// 再夹到 shoreEdgeM 内，禁止直线硬边。
    private static func edgeOffset(x: Double, amplitude: Double) -> Double {
        let raw = 0.50 * sin(2.1 * x)
            + 0.30 * sin(5.3 * x + 1.7)
            + 0.20 * sin(9.7 * x + 3.1)
        let clamped = Swift.min(1.0, Swift.max(-1.0, raw))
        return clamped * amplitude
    }

    // MARK: - 材质（纯色兜底，贴图槽位缺失不崩）

    private static func grassMaterial() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = VisualColor.ui(0x3E5A2A)
        material.roughness.contents = 0.85
        material.metalness.contents = 0.0
        return material
    }

    private static func earthMaterial() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = VisualColor.ui(0x4A3B2A)
        material.roughness.contents = 0.85
        material.metalness.contents = 0.0
        return material
    }

    /// 浸润带：土色压暗，表现长期泡水的深色泥面。
    private static func wetBandMaterial() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = VisualColor.ui(0x2E241A)
        material.roughness.contents = 0.85
        material.metalness.contents = 0.0
        return material
    }
}
