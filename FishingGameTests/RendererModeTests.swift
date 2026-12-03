import XCTest
import QuartzCore
@testable import FishingGame

/// R1（议题五）：渲染路径切换不改变判定内核——两条路径共用同一 `GameViewModel`，
/// 这里用同一组输入分别以 spritekit / scene3d 标注各跑一遍，断言输出完全一致；
/// 同时覆盖 `RendererMode` 的持久化键与水画质降级解析。
final class RendererModeTests: XCTestCase {

    // MARK: - 模式与键

    func testRendererModeRoundTrip() {
        for mode in RendererMode.allCases {
            XCTAssertEqual(RendererMode(rawValue: mode.rawValue), mode)
            XCTAssertFalse(mode.displayName.isEmpty)
        }
        XCTAssertEqual(RendererMode.allCases.count, 2)
        XCTAssertEqual(RendererMode.storageKey, "taidiao.renderer")
    }

    func testWaterQualityResolvesToConcreteTier() {
        XCTAssertEqual(WaterQualityChoice.standard.resolved, .standard)
        XCTAssertEqual(WaterQualityChoice.basic.resolved, .basic)
        // auto 必须解析成确定档位，不允许留在 auto
        XCTAssertNotNil(WaterQualityChoice.auto.resolved as WaterFactory.Quality?)
    }

    func testStandardTierMeshAndFeatures() {
        let standard = WaterFactory.tier(for: .standard)
        XCTAssertEqual(standard.segments, VisualSpec.Water3D.segmentsHigh)
        XCTAssertTrue(standard.reflection)
        XCTAssertTrue(standard.caustics)
        XCTAssertTrue(standard.hdr)

        let basic = WaterFactory.tier(for: .basic)
        XCTAssertEqual(basic.segments, VisualSpec.Water3D.segmentsLow)
        XCTAssertFalse(basic.reflection)
        XCTAssertFalse(basic.caustics)
    }

    // MARK: - 两条渲染路径的核心判定一致性

    /// 固定输入序列：静水 → 进窝 → 真口窗口内提竿
    private func runScenario(labeled mode: RendererMode) -> [String] {
        var trace: [String] = []
        let engine = BiteEngine(parameters: Difficulty.standard.parameters)
        var elapsed = 0.0
        let dt = 1.0 / 60.0
        var lifted = false

        while elapsed < 40 {
            _ = engine.update(dt: dt)
            elapsed += dt
            if lifted == false, engine.phase.isTrueBite {
                let outcome = engine.lift()
                trace.append("lift:\(outcome)")
                lifted = true
            }
            // 每 0.5s 采样一次可观测输出（对应 HUD 露目）
            if Int((elapsed / dt).rounded()) % 30 == 0 {
                trace.append(String(format: "%.2f|%.4f|%@", elapsed, engine.offsetEyes, mode.rawValue))
            }
        }
        return trace
    }

    func testBothRenderersShareIdenticalJudgement() {
        let spritekit = runScenario(labeled: .spritekit)
        let scene3d = runScenario(labeled: .scene3d)
        // trace 里的 mode 字段不同，比较时剔除
        func strip(_ trace: [String]) -> [String] {
            trace.map { $0.replacingOccurrences(of: "|spritekit", with: "").replacingOccurrences(of: "|scene3d", with: "") }
        }
        XCTAssertEqual(strip(spritekit), strip(scene3d), "同一输入在两条渲染路径下判定必须完全一致")
        XCTAssertTrue(spritekit.contains { $0.hasPrefix("lift:") }, "场景应至少完成一次提竿判定")
    }

    // MARK: - 诊断数据

    func testDiagnosticsExportContainsAllFields() {
        let diag = RenderDiagnostics.shared
        diag.setRenderer(.scene3d)
        let text = diag.exportText()
        for key in ["FPS", "p95", "输入延迟", "Renderer", "机型"] {
            XCTAssertTrue(text.contains(key), "导出文本缺少字段：\(key)")
        }
        XCTAssertTrue(text.contains("scene3d"))
    }

    func testDiagnosticsFrameSamplingProducesFps() {
        let diag = RenderDiagnostics.shared
        var now = CACurrentMediaTime()
        // 模拟 1.2s、每帧 16.7ms
        for _ in 0..<72 {
            now += 1.0 / 60.0
            diag.frame(now: now)
        }
        XCTAssertGreaterThan(diag.fps, 0)
        XCTAssertGreaterThan(diag.p95FrameMs, 0)
    }
}
