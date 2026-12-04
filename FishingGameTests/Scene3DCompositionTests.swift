import XCTest
import SceneKit
@testable import FishingGame

/// 构图纯函数：纯数学投影，不依赖 Metal 设备；缺节点时回落 0，不 crash。
final class Scene3DCompositionTests: XCTestCase {

    func testCompositionRatiosFiniteForBuiltScene() {
        let scene = Scene3DBuilder.makeScene(lighting: .day, quality: .medium)
        let ratio = Scene3DComposition.waterScreenRatio(scene: scene)
        let anchor = Scene3DComposition.floatScreenAnchorY(scene: scene)

        XCTAssertTrue(ratio.isFinite)
        XCTAssertTrue(anchor.isFinite)
        // 水面占屏落在合理区间（基准 0.58–0.62，留容差给投影口径）。
        XCTAssertGreaterThan(ratio, 0.3)
        XCTAssertLessThan(ratio, 0.9)
        XCTAssertGreaterThan(anchor, 0)
        XCTAssertLessThan(anchor, 1)
    }

    func testMissingNodesReturnZero() {
        let scene = SCNScene()
        XCTAssertEqual(Scene3DComposition.waterScreenRatio(scene: scene), 0)
        XCTAssertEqual(Scene3DComposition.floatScreenAnchorY(scene: scene), 0)
    }
}
