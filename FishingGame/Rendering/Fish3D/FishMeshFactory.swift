import Foundation
import SceneKit
import UIKit

/// R3 网格构建结果：单测直接读计数与实测体长，不解析内部 source 布局。
struct FishMeshBuild {
    let geometry: SCNGeometry
    let vertexCount: Int
    let triangleCount: Int
    let level: FishLODLevel
    /// 网格顶点 X 轴实测体长（米），用于体长换算误差校验
    let measuredLengthMeters: Double
}

/// 程序化鱼体网格工厂：椭圆截面沿体轴放样 + 面片鳍；LOD2 为双面 billboard 占位。
enum FishMeshFactory {

    static func build(species: VisualSpec.FishSpecies, lengthMeters: Double, level: FishLODLevel) -> FishMeshBuild {
        let morphology = FishMorphology(species: species, lengthMeters: lengthMeters)
        switch level {
        case .lod0, .lod1:
            return buildLoftedBody(morphology: morphology, level: level)
        case .lod2:
            return buildBillboard(morphology: morphology)
        }
    }

    /// 鳍片单独成几何（独立双面半透材质，不进鱼体不透明批）；供 rig 挂到 finNode。
    static func buildFins(morphology: FishMorphology) -> SCNGeometry? {
        buildFinGeometry(morphology: morphology)
    }

    // MARK: - 放样鱼体

    private static func buildLoftedBody(morphology: FishMorphology, level: FishLODLevel) -> FishMeshBuild {
        let axial = level == .lod0
            ? VisualSpec.Fish3D.axialSegmentsLOD0
            : VisualSpec.Fish3D.axialSegmentsLOD1
        let radial = VisualSpec.Fish3D.radialSegments
        let length = morphology.lengthMeters
        let halfDepth = morphology.depthMeters / 2.0
        let halfWidth = morphology.widthMeters / 2.0

        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        positions.reserveCapacity((axial + 1) * (radial + 1))
        normals.reserveCapacity((axial + 1) * (radial + 1))
        uvs.reserveCapacity((axial + 1) * (radial + 1))

        // 放样：u 沿体轴（0=尾柄，1=吻端），θ 绕截面一周；接缝处重复一个顶点保证 UV 包住。
        for i in 0...axial {
            let u = Double(i) / Double(axial)
            let x = -length / 2.0 + u * length
            let c = morphology.contraction(at: u)
            for j in 0...radial {
                let theta = Double(j) / Double(radial) * 2.0 * Double.pi
                let cosT = cos(theta)
                let sinT = sin(theta)
                let y = halfDepth * c * cosT
                let z = halfWidth * c * sinT
                positions.append(SCNVector3(Float(x), Float(y), Float(z)))

                // 椭圆截面解析法线：梯度 (0, y/a², z/b²) 归一化，朝外；不依赖 SceneKit 自动法线。
                let ny = cosT / halfDepth
                let nz = sinT / halfWidth
                let gradLen = sqrt(ny * ny + nz * nz)
                if gradLen > 0 {
                    normals.append(SCNVector3(0, Float(ny / gradLen), Float(nz / gradLen)))
                } else {
                    normals.append(SCNVector3(0, 1, 0))
                }
                // v：体上=1，体下=0；θ=0 正上方 v=1。
                let v = 0.5 + 0.5 * cosT
                uvs.append(CGPoint(x: u, y: v))
            }
        }

        // 索引：每四边形拆两三角形；绕序按 dθ×du 取朝外法线（θ=0 处法线 y 分量为正）。
        let stride = radial + 1
        var indices: [Int] = []
        indices.reserveCapacity(axial * radial * 2)
        for i in 0..<axial {
            for j in 0..<radial {
                let a = i * stride + j
                let b = a + 1
                let c = (i + 1) * stride + j
                let d = c + 1
                indices.append(contentsOf: [a, b, c, a, c, d])
            }
        }

        let positionSource = SCNGeometrySource(vertices: positions)
        let normalSource = SCNGeometrySource(normals: normals)
        let uvSource = SCNGeometrySource(textureCoordinates: uvs)
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(sources: [positionSource, normalSource, uvSource], elements: [element])
        geometry.materials = [bodyMaterial(morphology: morphology)]

        // 实测体长：X 轴跨度；端点收缩只影响截面，不影响体轴跨度。
        var minX = Double.infinity
        var maxX = -Double.infinity
        for p in positions {
            minX = Swift.min(minX, Double(p.x))
            maxX = Swift.max(maxX, Double(p.x))
        }
        let measuredLength = maxX.isFinite && minX.isFinite ? maxX - minX : length

        let finTris = finTriangleCount(morphology: morphology)
        let bodyTris = axial * radial * 2
        return FishMeshBuild(
            geometry: geometry,
            vertexCount: positions.count,
            triangleCount: bodyTris + finTris,
            level: level,
            measuredLengthMeters: measuredLength
        )
    }

    // MARK: - 材质

    /// 鱼体 PBR 材质：漫反射贴图 / 兜底纯色 + 程序化鳞片法线 + 体波与雾着色器；透明度恒 1.0。
    private static func bodyMaterial(morphology: FishMorphology) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        if let image = FishTextureFactory.bodyDiffuseImage(species: morphology.species) {
            material.diffuse.contents = image
        } else {
            material.diffuse.contents = FishTextureFactory.fallbackBodyColor()
        }
        material.roughness.contents = FishTextureFactory.roughnessTexture()
        material.metalness.contents = 0.0
        material.normal.contents = FishTextureFactory.scaleNormalTexture()
        material.normal.intensity = FishTextureFactory.normalIntensity
        material.normal.contentsTransform = FishTextureFactory.normalContentsTransform()
        // 平铺 8×6 必须配 repeat，否则 clamp 边缘会把鳞片拉成条纹
        material.normal.wrapS = .repeat
        material.normal.wrapT = .repeat

        // 鱼体绝不半透：水下感只由 surface 入口雾混色承担。
        material.transparency = 1.0
        material.isDoubleSided = false

        material.shaderModifiers = [
            .geometry: FishShaderLibrary.bodyGeometryModifier(),
            .surface: FishShaderLibrary.bodySurfaceModifier()
        ]
        FishShaderLibrary.applyUniforms(to: material, morphology: morphology, tailHz: VisualSpec.FishMotion.tailHzRange.lowerBound)
        return material
    }

    /// 鳍片材质：双面半透、不写深度，避免薄片遮挡鱼体造成硬边。
    private static func finMaterial() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = VisualColor.ui(0x1B2A33)
        material.isDoubleSided = true
        material.transparency = 0.62
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        return material
    }

    // MARK: - 鳍片几何

    private static func buildFinGeometry(morphology: FishMorphology) -> SCNGeometry? {
        let length = morphology.lengthMeters
        let halfDepth = morphology.depthMeters / 2.0
        let halfWidth = morphology.widthMeters / 2.0
        guard halfDepth > 0, halfWidth > 0, length > 0 else { return nil }

        var verts: [SCNVector3] = []
        var triangles: [[Int]] = []

        func addVert(_ point: SCNVector3) -> Int {
            verts.append(point)
            return verts.count - 1
        }

        // 背鳍：背部 u 0.30–0.58 条状面片，中部高、两端收低。
        let dorsalA = 0.30
        let dorsalB = 0.58
        let cA = morphology.contraction(at: dorsalA)
        let cB = morphology.contraction(at: dorsalB)
        let xA = -length / 2.0 + dorsalA * length
        let xB = -length / 2.0 + dorsalB * length
        let finHeight = morphology.depthMeters * 0.22
        let baseA = addVert(SCNVector3(Float(xA), Float(halfDepth * cA), 0))
        let baseB = addVert(SCNVector3(Float(xB), Float(halfDepth * cB), 0))
        let apexA = addVert(SCNVector3(Float(xA), Float(halfDepth * cA + finHeight), 0))
        let apexB = addVert(SCNVector3(Float(xB), Float(halfDepth * cB + finHeight * 0.6), 0))
        triangles.append([baseA, apexA, baseB])
        triangles.append([baseB, apexA, apexB])

        // 左右胸鳍：u≈0.70 两侧外展小三角。
        let pectoralU = 0.70
        let cP = morphology.contraction(at: pectoralU)
        let xP = -length / 2.0 + pectoralU * length
        for sign in [1.0, -1.0] {
            let top = addVert(SCNVector3(Float(xP), Float(halfDepth * cP * 0.35), Float(sign * halfWidth * cP * 0.8)))
            let bottom = addVert(SCNVector3(Float(xP), Float(-halfDepth * cP * 0.2), Float(sign * halfWidth * cP * 0.8)))
            let tip = addVert(SCNVector3(Float(xP - length * 0.12), Float(-halfDepth * cP * 0.3), Float(sign * halfWidth * cP * 1.35)))
            triangles.append([top, tip, bottom])
        }

        // 尾鳍：u<0.03 后缘，上下两叶中间留缺口形成分叉。
        let caudalU = 0.03
        let cC = morphology.contraction(at: caudalU)
        let xC = -length / 2.0 + caudalU * length
        let rootTop = addVert(SCNVector3(Float(xC), Float(halfDepth * cC * 0.6), 0))
        let rootBottom = addVert(SCNVector3(Float(xC), Float(-halfDepth * cC * 0.6), 0))
        let notch = addVert(SCNVector3(Float(-length / 2.0 - length * 0.05), 0, 0))
        let lobeTop = addVert(SCNVector3(Float(-length / 2.0 - length * 0.16), Float(halfDepth * 0.5), 0))
        let lobeBottom = addVert(SCNVector3(Float(-length / 2.0 - length * 0.16), Float(-halfDepth * 0.5), 0))
        triangles.append([rootTop, lobeTop, notch])
        triangles.append([rootBottom, notch, lobeBottom])

        // 面片法线：逐三角形叉积；双面材质不依赖绕序，法线只用于微弱高光。
        var normals: [SCNVector3] = Array(repeating: SCNVector3(0, 1, 0), count: verts.count)
        var indices: [Int] = []
        for tri in triangles {
            let normal = faceNormal(verts[tri[0]], verts[tri[1]], verts[tri[2]])
            for vi in tri { normals[vi] = normal }
            indices.append(contentsOf: tri)
        }

        let positionSource = SCNGeometrySource(vertices: verts)
        let normalSource = SCNGeometrySource(normals: normals)
        let uvSource = SCNGeometrySource(textureCoordinates: Array(repeating: CGPoint(x: 0.5, y: 0.5), count: verts.count))
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(sources: [positionSource, normalSource, uvSource], elements: [element])
        geometry.materials = [finMaterial()]
        return geometry
    }

    /// 鳍片三角面数（与几何构建保持同一套结构，供 FishMeshBuild 统计预算）。
    private static func finTriangleCount(morphology: FishMorphology) -> Int {
        // 背鳍 2 + 胸鳍左右各 1 + 尾鳍上下各 1
        guard morphology.depthMeters > 0, morphology.widthMeters > 0 else { return 0 }
        return 2 + 2 + 2
    }

    private static func faceNormal(_ a: SCNVector3, _ b: SCNVector3, _ c: SCNVector3) -> SCNVector3 {
        let u = SCNVector3(b.x - a.x, b.y - a.y, b.z - a.z)
        let v = SCNVector3(c.x - a.x, c.y - a.y, c.z - a.z)
        let nx = u.y * v.z - u.z * v.y
        let ny = u.z * v.x - u.x * v.z
        let nz = u.x * v.y - u.y * v.x
        let len = sqrt(nx * nx + ny * ny + nz * nz)
        guard len > 0 else { return SCNVector3(0, 1, 0) }
        return SCNVector3(nx / len, ny / len, nz / len)
    }

    // MARK: - LOD2 billboard

    /// LOD2：双面 SCNPlane 占位，宽=体长、高=体长×depthRatio。
    /// 这是 CONTENT-PIPELINE 的 USDZ 替换槽位：远景先用贴图 billboard 兜底，
    /// 后续资源管线导入写实 USDZ 模型后替换本几何，节点结构与 LOD 策略不变。
    private static func buildBillboard(morphology: FishMorphology) -> FishMeshBuild {
        let plane = SCNPlane(width: CGFloat(morphology.lengthMeters),
                             height: CGFloat(morphology.depthMeters))
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.transparency = 1.0
        if let image = FishTextureFactory.bodyDiffuseImage(species: morphology.species) {
            material.diffuse.contents = image
        } else {
            material.diffuse.contents = FishTextureFactory.fallbackBodyColor()
        }
        plane.materials = [material]

        let vertexCount = plane.sources.first?.vectorCount ?? 0
        let triangleCount = plane.elements.reduce(0) { $0 + $1.primitiveCount }
        return FishMeshBuild(
            geometry: plane,
            vertexCount: vertexCount,
            triangleCount: triangleCount,
            level: .lod2,
            measuredLengthMeters: morphology.lengthMeters
        )
    }
}
