import XCTest
import SceneKit
import Foundation
@testable import FishingGame

/// R4 场景美术预算核对：岸线 / 芦苇 / 水草 / 远景的三角面与合批 draw call，
/// 以及风摆控制器的登记数与摆幅上限。不依赖 SCNView 与真机，直接构造几何与节点。
final class SceneryBudgetTests: XCTestCase {

    // MARK: - ① 岸线预算

    func testShorelineBudget() {
        let build = ShorelineFactory3D.makeShoreline()
        XCTAssertGreaterThan(build.triangleCount, 0, "岸线必须有三角面")
        XCTAssertLessThanOrEqual(build.triangleCount, VisualSpec.Scenery3D.shoreTrisBudget)
        // 草皮 / 土体 / 浸润带三组索引三种材质，按图元数如实计 3 次提交。
        XCTAssertEqual(build.drawCallCount, 3, "岸线三组材质的提交数")
        XCTAssertLessThanOrEqual(build.drawCallCount, VisualSpec.Scenery3D.drawcallIncrementBudget)
    }

    // MARK: - ② 芦苇 / 水草预算

    func testReedsBudget() {
        let wind = VegetationWindController()
        let build = VegetationFactory3D.makeReeds(seed: 42, wind: wind)
        XCTAssertGreaterThan(build.triangleCount, 0, "芦苇必须有三角面")
        XCTAssertLessThanOrEqual(build.triangleCount, VisualSpec.Scenery3D.vegetationTrisBudget)
        XCTAssertEqual(build.drawCallCount, 1, "芦苇合并为 1 次 draw call")
    }

    func testWaterGrassBudget() {
        let wind = VegetationWindController()
        let build = VegetationFactory3D.makeWaterGrass(seed: 7, wind: wind)
        XCTAssertGreaterThan(build.triangleCount, 0, "水草必须有三角面")
        XCTAssertLessThanOrEqual(build.triangleCount, VisualSpec.Scenery3D.vegetationTrisBudget)
        XCTAssertEqual(build.drawCallCount, 1, "水草合并为 1 次 draw call")
    }

    // MARK: - ③ 远景预算

    func testBackdropBudget() {
        let build = BackdropFactory3D.makeBackdrop(preset: .day)
        XCTAssertGreaterThan(build.triangleCount, 0, "远景必须有三角面")
        XCTAssertLessThanOrEqual(build.triangleCount, VisualSpec.Scenery3D.backdropTrisBudget)
        XCTAssertEqual(build.drawCallCount, 1, "远景合批为 1 次 draw call")
    }

    // MARK: - ④ 装饰 draw call 增量合计

    func testTotalDrawCallIncrement() {
        let reedWind = VegetationWindController()
        let grassWind = VegetationWindController()
        let shore = ShorelineFactory3D.makeShoreline()
        let reeds = VegetationFactory3D.makeReeds(seed: 1, wind: reedWind)
        let grass = VegetationFactory3D.makeWaterGrass(seed: 2, wind: grassWind)
        let backdrop = BackdropFactory3D.makeBackdrop(preset: .day)
        let total = shore.drawCallCount
            + reeds.drawCallCount
            + grass.drawCallCount
            + backdrop.drawCallCount
        XCTAssertLessThanOrEqual(total, VisualSpec.Scenery3D.drawcallIncrementBudget)
    }

    // MARK: - ⑤ 风摆控制器：登记数与摆幅上限

    func testWindControllerRegistrationAndAmplitude() {
        let wind = VegetationWindController()
        var nodes: [SCNNode] = []
        for index in 0..<4 {
            let node = SCNNode()
            wind.register(node, phase: Double(index) / 4.0)
            nodes.append(node)
        }
        XCTAssertEqual(wind.nodeCount, 4)

        wind.update(time: 1.37)
        let maxAngle = VisualSpec.Scenery3D.windAmplitudeDeg * Double.pi / 180.0 + 1e-6
        for node in nodes {
            let angle = abs(Double(node.eulerAngles.x))
            XCTAssertLessThanOrEqual(angle, maxAngle, "风摆绕 X 轴角度不得超过摆幅上限")
        }
    }
}
