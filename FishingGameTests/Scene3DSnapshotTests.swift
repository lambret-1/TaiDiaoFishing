import XCTest
import Metal
import SceneKit
import SpriteKit
import UIKit
@testable import FishingGame

/// 3D 画质可视化验收：离屏渲染固定机位快照。
///
/// 为什么放在单测里：CI 只有 macOS runner 能跑 Metal 与模拟器，本地（Linux）没有渲染能力；
/// 把「渲染一张图」做成断言之外的产物，就能把画面本身当作验收证据上传成 artifact。
/// 用例同时承担两件事：
/// 1. 产出 3 光照 × 3 画质 + 2D 基线 ≥10 张 PNG（1080×1920）；
/// 2. 把镜头/构图/水面等可量化契约变成断言（数值漂移立刻红，不用等肉眼看图）。
final class Scene3DSnapshotTests: XCTestCase {

    /// 快照像素尺寸：竖屏 1080×1920（9:16）
    private static let pixelSize = CGSize(width: 1080, height: 1920)
    /// 相机契约（等效 42mm 的竖屏取景）：机位高 1.35m、俯角 16°、FOV 58–62°
    private static let cameraHeightM: Float = 1.35
    private static let cameraPitchDeg: Float = 16
    private static let fovRange: ClosedRange<Float> = 58...62

    private var outDir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let fm = FileManager.default
        var dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("3d-snapshots", isDirectory: true)
        // 允许 CI 指定宿主机上的输出目录；写不进去就退回沙盒临时目录（日志里会打印真实路径）。
        if let env = ProcessInfo.processInfo.environment["SNAPSHOT_OUT_DIR"], !env.isEmpty {
            let candidate = URL(fileURLWithPath: env, isDirectory: true)
            if (try? fm.createDirectory(at: candidate, withIntermediateDirectories: true)) != nil {
                dir = candidate
            }
        }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        outDir = dir
    }

    // MARK: - 主用例：9 张 3D 快照

    func testRenderNineSnapshots() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("无 Metal 设备，快照不可用")
        }

        var files: [String] = []
        for preset in LightingRig.Preset.allCases {
            for tier in QualityTier.allCases {
                let scene = Scene3DBuilder.makeScene(lighting: preset, quality: tier)
                let name = "3D-\(preset.rawValue)-\(tier.rawValue).png"
                let image = Scene3DSnapshots.render(scene: scene, size: Self.pixelSize, scale: 1)
                guard let image else {
                    XCTFail("快照渲染失败：\(name)")
                    continue
                }
                try writePNG(image, name: name)
                files.append(name)
            }
        }

        XCTAssertEqual(files.count, 9, "应为 3 光照 × 3 画质 = 9 张，实际 \(files.count)")
        report(files)
    }

    // MARK: - 2D 基线

    func testRender2DBaseline() throws {
        let viewModel = GameViewModel(difficulty: .standard)
        let scene = FishingScene(viewModel: viewModel)
        // 2D 场景按 390×720 设计，先按设计尺寸出一帧，再放大到 1080×1920 统一规格。
        scene.size = CGSize(width: 390, height: 694)
        scene.scaleMode = .resizeFill

        let view = SKView(frame: CGRect(origin: .zero, size: scene.size))
        view.shouldCullNonVisibleNodes = false
        view.presentScene(scene)
        view.isPaused = true

        guard let texture = view.texture(from: scene) else {
            throw XCTSkip("SKView 取不到纹理，2D 基线跳过")
        }
        guard let cg = texture.cgImage() else {
            throw XCTSkip("SKTexture 转 CGImage 失败，2D 基线跳过")
        }
        let upscaled = Self.upscale(cg, to: Self.pixelSize)
        let image = UIImage(cgImage: upscaled)
        try writePNG(image, name: "2D-baseline.png")
        report(["2D-baseline.png"])
    }

    // MARK: - 镜头与构图契约（可量化断言，防数值漂移）

    func testCameraCompositionContract() throws {
        let scene = Scene3DBuilder.makeScene(lighting: .day, quality: .medium)
        guard let cameraNode = scene.rootNode.childNode(withName: Scene3DBuilder.cameraNodeName, recursively: true),
              let camera = cameraNode.camera else {
            return XCTFail("场景缺少名为 \(Scene3DBuilder.cameraNodeName) 的相机节点")
        }

        XCTAssertTrue(Self.fovRange.contains(camera.fieldOfView),
                      "FOV 应在 58–62°，实际 \(camera.fieldOfView)")
        XCTAssertEqual(cameraNode.position.y, Self.cameraHeightM, accuracy: 0.05,
                       "机位高应 1.35m，实际 \(cameraNode.position.y)")

        // 俯角：向下俯视时绕 X 轴为负值；只比较绝对值，避免符号口径争议。
        let pitchDeg = abs(cameraNode.eulerAngles.x) * 180 / Float.pi
        XCTAssertEqual(pitchDeg, Self.cameraPitchDeg, accuracy: 1.5,
                       "俯角应 16°，实际 \(pitchDeg)")

        XCTAssertTrue(camera.wantsHDR, "中画质应开启 HDR（ACES 近似 tonemap 的前提）")
    }

    func testWaterNodeExistsWithGeometry() throws {
        let scene = Scene3DBuilder.makeScene(lighting: .day, quality: .high)
        guard let water = scene.rootNode.childNode(withName: Scene3DBuilder.waterNodeName, recursively: true) else {
            return XCTFail("场景缺少名为 \(Scene3DBuilder.waterNodeName) 的水面节点")
        }
        XCTAssertNotNil(water.geometry, "水面节点必须有几何体")
        let material = water.geometry?.firstMaterial
        XCTAssertNotNil(material, "水面必须有材质")
        // 高画质档水面必须是 PBR：塑料感/纯色平面的旧写法不符合本轮硬指标。
        XCTAssertEqual(material?.lightingModel, .physicallyBased, "水面材质应为 physicallyBased")
    }

    func testSkyAndBackdropPresent() throws {
        let scene = Scene3DBuilder.makeScene(lighting: .dusk, quality: .high)
        XCTAssertNotNil(scene.rootNode.childNode(withName: Scene3DBuilder.skyNodeName, recursively: true),
                        "缺少天空节点（天空渐变 + 太阳光晕）")
        XCTAssertNotNil(scene.rootNode.childNode(withName: Scene3DBuilder.backdropNodeName, recursively: true),
                        "缺少远景剪影节点")
    }

    // MARK: - 工具

    private func writePNG(_ image: UIImage, name: String) throws {
        guard let data = image.pngData() else {
            return XCTFail("PNG 编码失败：\(name)")
        }
        try data.write(to: outDir.appendingPathComponent(name), options: .atomic)
    }

    /// 把快照目录与清单打到测试日志：CI 用 `SNAPSHOT_DIR=` 定位并上传 artifact。
    private func report(_ files: [String]) {
        print("SNAPSHOT_DIR=\(outDir.path)")
        for file in files {
            print("SNAPSHOT_FILE=\(file)")
        }
        print("SNAPSHOT_COUNT=\(files.count)")
    }

    private static func upscale(_ cg: CGImage, to size: CGSize) -> CGImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { _ in
            UIImage(cgImage: cg).draw(in: CGRect(origin: .zero, size: size))
        }
        return image.cgImage ?? cg
    }
}
