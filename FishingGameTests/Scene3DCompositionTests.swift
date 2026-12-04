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
        // 水面从底边铺到水线；基准 0.58–0.62，投影口径留一档容差。
        print("COMPOSITION waterRatio=\(ratio) floatAnchorY=\(anchor)")
        XCTAssertEqual(Double(ratio), Double(VisualSpec.Camera.waterRatio), accuracy: 0.12)
        XCTAssertGreaterThan(anchor, 0)
        XCTAssertLessThan(anchor, 1)
    }

    func testMissingNodesReturnZero() {
        let scene = SCNScene()
        XCTAssertEqual(Scene3DComposition.waterScreenRatio(scene: scene), 0)
        XCTAssertEqual(Scene3DComposition.floatScreenAnchorY(scene: scene), 0)
    }
}
