import Foundation
import SceneKit
import UIKit

/// 风摆控制器：登记束级叶节点，按错峰相位写绕叶根 X 轴的摆动；
/// 全程 `animationDuration = 0`，不触发 SceneKit 隐式动画。
final class VegetationWindController {

    private var nodes: [SCNNode] = []
    private var phases: [Double] = []
    private var frequencies: [Double] = []

    /// 已登记的摆动节点数（供单测核对）。
    var nodeCount: Int { nodes.count }

    /// 登记需要摆动的叶节点；phase ∈ [0,1) 用于错峰，禁止所有叶片同相。
    func register(_ node: SCNNode, phase: Double) {
        let clampedPhase = Self.clamp01(phase)
        let spec = VisualSpec.Scenery3D.self
        // 频率按相位在 min…max 之间插值：不同束不同频，避免整片芦苇齐摆。
        let hz = spec.windHzMin + (spec.windHzMax - spec.windHzMin) * clampedPhase
        nodes.append(node)
        phases.append(clampedPhase)
        frequencies.append(hz)
    }

    /// 每帧写姿态：sin(2π·hz·t + phase·2π) × 摆幅，绕叶根 X 轴。
    func update(time: Double) {
        let spec = VisualSpec.Scenery3D.self
        let amplitude = Float(spec.windAmplitudeDeg * Double.pi / 180.0)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0
        for index in 0..<nodes.count {
            let phase = phases[index]
            let hz = frequencies[index]
            let wave = sin(2.0 * Double.pi * hz * time + phase * 2.0 * Double.pi)
            let angle = amplitude * Float(wave)
            nodes[index].eulerAngles = SCNVector3(angle, 0, 0)
        }
        SCNTransaction.commit()
    }

    private static func clamp01(_ value: Double) -> Double {
        Swift.min(1.0, Swift.max(0.0, value))
    }
}

/// R4 植被程序化工厂：芦苇 / 水草两类；所有叶片合并进 1 个 SCNGeometry（1 draw call / 类），
/// 每束只挂 1 个摆动枢轴节点（≤16 个），不按单片叶建节点。
enum VegetationFactory3D {

    static func makeReeds(seed: UInt64, wind: VegetationWindController) -> SceneryBuild {
        buildClusters(seed: seed, wind: wind, kind: .reed)
    }

    static func makeWaterGrass(seed: UInt64, wind: VegetationWindController) -> SceneryBuild {
        // 水草用偏移后的派生种子，避免两类植被随机序列完全同步。
        buildClusters(seed: seed &+ 0x9E3779B97F4A7C15, wind: wind, kind: .grass)
    }

    private enum Kind {
        case reed
        case grass
    }

    private static func buildClusters(seed: UInt64,
                                      wind: VegetationWindController,
                                      kind: Kind) -> SceneryBuild {
        let spec = VisualSpec.Scenery3D.self
        let bundleCount = spec.reedBundles
        let bladesPerBundle = spec.reedBlades
        let bladeWidth = spec.bladeWidthM
        let leanRad = spec.bladeTiltDeg * Double.pi / 180.0

        var state = seed
        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        var indices: [Int] = []

        let root = SCNNode()
        root.name = kind == .reed ? "reeds" : "waterGrass"

        for bundle in 0..<bundleCount {
            // 束位：沿岸线方向均分，贴水侧边缘；束内叶片再做小范围散开。
            let bx = -spec.shoreLengthM / 2.0
                + spec.shoreLengthM * (Double(bundle) + 0.5) / Double(bundleCount)
            let bz = spec.shoreWidthM / 2.0 - 0.06

            let pivot = SCNNode()
            pivot.position = SCNVector3(Float(bx), 0, Float(bz))
            root.addChildNode(pivot)
            // 相位按束均分，保证束间错峰；频率由控制器按相位插值。
            wind.register(pivot, phase: Double(bundle) / Double(bundleCount))

            for _ in 0..<bladesPerBundle {
                let height: Double
                switch kind {
                case .reed:
                    height = spec.vegHeightMinM
                        + (spec.vegHeightMaxM - spec.vegHeightMinM) * Self.nextRandom(&state)
                case .grass:
                    // 水草平铺矮生：高度贴近下限，只在小范围内浮动。
                    height = spec.vegHeightMinM
                        + (spec.vegHeightMaxM - spec.vegHeightMinM)
                        * Self.nextRandom(&state) * 0.25
                }

                let yaw = Self.nextRandom(&state) * 2.0 * Double.pi
                let offsetX = (Self.nextRandom(&state) - 0.5) * 0.06
                let offsetZ = (Self.nextRandom(&state) - 0.5) * 0.06

                Self.appendBlade(
                    origin: SCNVector3(Float(bx + offsetX), 0, Float(bz + offsetZ)),
                    height: height,
                    width: bladeWidth,
                    yaw: yaw,
                    leanRad: leanRad,
                    to: &positions,
                    normals: &normals,
                    uvs: &uvs,
                    indices: &indices)
            }
        }

        let positionSource = SCNGeometrySource(vertices: positions)
        let normalSource = SCNGeometrySource(normals: normals)
        let uvSource = SCNGeometrySource(textureCoordinates: uvs)
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(
            sources: [positionSource, normalSource, uvSource],
            elements: [element])
        geometry.materials = [Self.bladeMaterial(kind: kind)]
        root.geometry = geometry

        let triangleCount = indices.count / 3
        return SceneryBuild(
            node: root,
            triangleCount: triangleCount,
            drawCallCount: 1)
    }

    // MARK: - 单片叶（3 段折线梯形面片）

    private static func appendBlade(origin: SCNVector3,
                                    height: Double,
                                    width: Double,
                                    yaw: Double,
                                    leanRad: Double,
                                    to positions: inout [SCNVector3],
                                    normals: inout [SCNVector3],
                                    uvs: inout [CGPoint],
                                    indices: inout [Int]) {
        // 叶面水平宽度方向与垂直叶面的弯曲方向，在水平面内正交。
        let widthDir = SCNVector3(Float(cos(yaw)), 0, Float(sin(yaw)))
        let bendDir = SCNVector3(Float(-sin(yaw)), 0, Float(cos(yaw)))
        // 竖直方向向弯曲方向偏 bladeTiltDeg，避免正对相机时整片死黑。
        let up = SCNVector3(
            bendDir.x * Float(sin(leanRad)),
            Float(cos(leanRad)),
            bendDir.z * Float(sin(leanRad)))

        // 三段折线：0 → 1/3 → 2/3 → 1；弯曲量沿高度平方增长，叶尖轻微外弯。
        let levels = [0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0]
        var levelVertices: [[Int]] = []
        for f in levels {
            let center = SCNVector3(
                origin.x + up.x * Float(height * f) + bendDir.x * Float(height * 0.18 * f * f),
                origin.y + up.y * Float(height * f),
                origin.z + up.z * Float(height * f) + bendDir.z * Float(height * 0.18 * f * f))
            let halfWidth = Float(width * 0.5 * (1.0 - 0.7 * f))
            let left = SCNVector3(
                center.x - widthDir.x * halfWidth,
                center.y - widthDir.y * halfWidth,
                center.z - widthDir.z * halfWidth)
            let right = SCNVector3(
                center.x + widthDir.x * halfWidth,
                center.y + widthDir.y * halfWidth,
                center.z + widthDir.z * halfWidth)

            // 面片法线：widthDir × up，双面材质下只用于微弱高光。
            let normal = Self.planeNormal(widthDir, up)
            let leftIndex = positions.count
            positions.append(left)
            normals.append(normal)
            uvs.append(CGPoint(x: 0, y: CGFloat(f)))
            let rightIndex = positions.count
            positions.append(right)
            normals.append(normal)
            uvs.append(CGPoint(x: 1, y: CGFloat(f)))
            levelVertices.append([leftIndex, rightIndex])
        }

        for segment in 0..<(levelVertices.count - 1) {
            let l0 = levelVertices[segment][0]
            let r0 = levelVertices[segment][1]
            let l1 = levelVertices[segment + 1][0]
            let r1 = levelVertices[segment + 1][1]
            indices.append(contentsOf: [l0, r0, r1, l0, r1, l1])
        }
    }

    private static func planeNormal(_ a: SCNVector3, _ b: SCNVector3) -> SCNVector3 {
        let nx = a.y * b.z - a.z * b.y
        let ny = a.z * b.x - a.x * b.z
        let nz = a.x * b.y - a.y * b.x
        let len = sqrt(nx * nx + ny * ny + nz * nz)
        guard len > 0 else { return SCNVector3(0, 1, 0) }
        return SCNVector3(nx / len, ny / len, nz / len)
    }

    // MARK: - 材质

    private static func bladeMaterial(kind: Kind) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        let hex: UInt32
        switch kind {
        case .reed: hex = 0x5E7330
        case .grass: hex = 0x3A6329
        }
        material.diffuse.contents = VisualColor.ui(hex)
        material.roughness.contents = 0.85
        material.metalness.contents = 0.0
        // 叶片双面可见；半透 0.9，避免薄片在逆光下整片死黑。
        material.isDoubleSided = true
        material.transparency = 0.9
        return material
    }

    // MARK: - 确定性伪随机（给定种子的线性同余）

    private static func nextRandom(_ state: inout UInt64) -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 33) / Double(UInt32.max)
    }
}
