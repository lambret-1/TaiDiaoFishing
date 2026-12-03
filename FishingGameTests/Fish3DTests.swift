import XCTest
import SceneKit
import Foundation
@testable import FishingGame

/// R3 程序化 3D 鱼：体长换算、LOD 阈值、体波参数区间、网格规格与法线朝外校验。
final class Fish3DTests: XCTestCase {

    // MARK: - ① 体长换算

    func testLOD0MeasuredLengthWithinTolerance() {
        let cases: [(species: VisualSpec.FishSpecies, length: Double)] = [
            (.crucian, 0.20),
            (.carp, 0.55),
            (.grass, 0.72),
            (.black, 0.80)
        ]
        for item in cases {
            let build = FishMeshFactory.build(species: item.species,
                                              lengthMeters: item.length,
                                              level: .lod0)
            XCTAssertTrue(FishMorphology.lengthWithinTolerance(measured: build.measuredLengthMeters,
                                                                expected: item.length),
                          "\(item.species.rawValue) 实测体长 \(build.measuredLengthMeters) 与期望 \(item.length) 误差超 10%")
        }
    }

    // MARK: - ② LOD 阈值

    func testLODPolicyThresholds() {
        XCTAssertEqual(FishLODPolicy.level(forDistance: 0), .lod0)
        XCTAssertEqual(FishLODPolicy.level(forDistance: FishLODPolicy.nearMeters), .lod0)
        XCTAssertEqual(FishLODPolicy.level(forDistance: 3.01), .lod1)
        XCTAssertEqual(FishLODPolicy.level(forDistance: FishLODPolicy.farMeters), .lod1)
        XCTAssertEqual(FishLODPolicy.level(forDistance: 6.01), .lod2)
        // 负值与 NaN 必须回退 lod0，不允许脏距离切到远景占位档
        XCTAssertEqual(FishLODPolicy.level(forDistance: -1.0), .lod0)
        XCTAssertEqual(FishLODPolicy.level(forDistance: .nan), .lod0)
    }

    // MARK: - ③ 体波参数区间

    func testWaveParametersInRange() {
        XCTAssertGreaterThanOrEqual(VisualSpec.Fish3D.wavePeakToPeakHeadL, 0.010)
        XCTAssertLessThanOrEqual(VisualSpec.Fish3D.wavePeakToPeakHeadL, 0.060)
        XCTAssertGreaterThanOrEqual(VisualSpec.Fish3D.wavePeakToPeakTailL, 0.120)
        XCTAssertLessThanOrEqual(VisualSpec.Fish3D.wavePeakToPeakTailL, 0.220)
        XCTAssertGreaterThan(VisualSpec.Fish3D.wavePeakToPeakTailL, VisualSpec.Fish3D.wavePeakToPeakHeadL)
        XCTAssertGreaterThanOrEqual(VisualSpec.FishMotion.waveLengthL, 0.6)
        XCTAssertLessThanOrEqual(VisualSpec.FishMotion.waveLengthL, 1.0)

        let idleHz = FishSwimController.tailHzForSpeed(0)
        XCTAssertGreaterThanOrEqual(idleHz, VisualSpec.FishMotion.tailHzRange.lowerBound)
        XCTAssertLessThanOrEqual(idleHz, VisualSpec.FishMotion.tailHzRange.upperBound)
    }

    // MARK: - ④ 网格规格

    func testLOD0MeshSpec() {
        let build = FishMeshFactory.build(species: .crucian, lengthMeters: 0.20, level: .lod0)
        XCTAssertLessThanOrEqual(build.triangleCount, VisualSpec.Fish3D.trisBudget)

        let expectedVertices = (VisualSpec.Fish3D.axialSegmentsLOD0 + 1) * (VisualSpec.Fish3D.radialSegments + 1)
        XCTAssertEqual(build.vertexCount, expectedVertices)

        // θ=0（正上方）处顶点法线 y 分量必须为正，证明法线朝外、绕序正确。
        guard let normalSource = build.geometry.sources.first(where: { $0.semantic == .normal }) else {
            XCTFail("缺少法线 source")
            return
        }
        let ringIndex = VisualSpec.Fish3D.axialSegmentsLOD0 / 2
        let stride = VisualSpec.Fish3D.radialSegments + 1
        let vertexIndex = ringIndex * stride
        guard normalSource.vectorCount > vertexIndex else {
            XCTFail("法线顶点数不足")
            return
        }
        let data = normalSource.data
        data.withUnsafeBytes { raw in
            let pointer = raw.bindMemory(to: Float.self)
            let ny = pointer[vertexIndex * 3 + 1]
            XCTAssertGreaterThan(ny, 0, "正上方顶点法线 y 分量应为正")
        }
    }

    func testDepthRatiosMatchSpec() {
        let expectations: [(species: VisualSpec.FishSpecies, depth: Double)] = [
            (.crucian, VisualSpec.Fish3D.crucianDepth),
            (.carp, VisualSpec.Fish3D.carpDepth),
            (.grass, VisualSpec.Fish3D.grassDepth),
            (.black, VisualSpec.Fish3D.blackDepth)
        ]
        for item in expectations {
            let morphology = FishMorphology(species: item.species, lengthMeters: 0.5)
            XCTAssertEqual(morphology.depthRatio, item.depth, accuracy: 1e-9)
            XCTAssertEqual(morphology.widthRatio, VisualSpec.Fish3D.widthRatio, accuracy: 1e-9)
        }
    }
}
