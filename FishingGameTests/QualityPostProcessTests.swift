import XCTest
import SceneKit
import Foundation
@testable import FishingGame

/// R4：画质档 → 水面档位 / 反射 / 焦散 / 后处理开关映射，以及后处理三项独立开关的相机复位校验。
/// 不依赖 SCNView；`SCNCamera` 在单测里直接构造。
final class QualityPostProcessTests: XCTestCase {

    // MARK: - ① 画质档 → 后处理开关映射

    func testTierPostProcessMapping() {
        let low = QualityTier.low.post
        XCTAssertFalse(low.tonemap, "低画质必须关闭 Tonemap")
        XCTAssertFalse(low.bloom, "低画质必须关闭 Bloom")
        XCTAssertFalse(low.dof, "低画质必须关闭 DOF")

        let medium = QualityTier.medium.post
        XCTAssertTrue(medium.tonemap, "中画质开启 Tonemap")
        XCTAssertTrue(medium.bloom, "中画质开启 Bloom")
        XCTAssertFalse(medium.dof, "中画质不开启 DOF")

        let high = QualityTier.high.post
        XCTAssertTrue(high.tonemap, "高画质开启 Tonemap")
        XCTAssertTrue(high.bloom, "高画质开启 Bloom")
        XCTAssertTrue(high.dof, "高画质开启 DOF")
    }

    // MARK: - ② 后处理单独开关

    func testPostProcessIndividualSwitches() {
        let camera = SCNCamera()
        let rig = PostProcessRig(camera: camera)

        // 只开 Bloom：applied 必须与该组合一致，且相机 Bloom 强度 > 0；
        // Tonemap / DOF 不得被顺带打开。
        let bloomOnly = PostProcessSettings(tonemap: false, bloom: true, dof: false)
        rig.apply(bloomOnly)
        XCTAssertEqual(rig.applied, bloomOnly)
        XCTAssertGreaterThan(camera.bloomIntensity, 0)
        XCTAssertFalse(camera.wantsHDR)
        XCTAssertEqual(camera.fStop, 0)

        // 先开 DOF 确认景深参数确实写入，再单独关掉：焦点 / 光圈 / 叶片必须全部复位，
        // 不能留下残留模糊。
        var withDof = bloomOnly
        withDof.dof = true
        rig.apply(withDof)
        XCTAssertGreaterThan(camera.fStop, 0)
        XCTAssertGreaterThan(camera.focusDistance, 0)

        rig.apply(bloomOnly)
        XCTAssertEqual(rig.applied, bloomOnly)
        XCTAssertEqual(camera.focusDistance, 0, "关 DOF 后焦点必须复位")
        XCTAssertEqual(camera.fStop, 0, "关 DOF 后光圈必须归零，不留残留模糊")
        XCTAssertEqual(camera.apertureBladeCount, 0, "关 DOF 后叶片数必须归零")
        XCTAssertFalse(camera.wantsHDR)

        // 单独关 Bloom：强度归零，不影响已开的 Tonemap。
        var tonemapOnly = bloomOnly
        tonemapOnly.tonemap = true
        rig.apply(tonemapOnly)
        // 曝光基准 0.0 EV（PARAM render.tonemap.exposure 区间 0.0–1.2）：断言只要求非负且 HDR 已开。
        XCTAssertGreaterThanOrEqual(camera.exposureOffset, 0)
        XCTAssertTrue(camera.wantsHDR)
        var bloomOff = tonemapOnly
        bloomOff.bloom = false
        rig.apply(bloomOff)
        XCTAssertEqual(camera.bloomIntensity, 0, "关 Bloom 后强度必须归零")
        XCTAssertTrue(camera.wantsHDR)
    }

    // MARK: - ③ 画质档 → 水面档位与反射 / 焦散标志

    func testTierWaterQualityMapping() {
        XCTAssertEqual(QualityTier.low.waterQuality, .basic)
        XCTAssertFalse(QualityTier.low.reflectionEnabled, "低画质无反射")
        XCTAssertFalse(QualityTier.low.causticsEnabled, "低画质焦散关")

        for tier in [QualityTier.medium, QualityTier.high] {
            XCTAssertEqual(tier.waterQuality, .standard)
            XCTAssertTrue(tier.reflectionEnabled, "\(tier.rawValue) 开启 RT 反射")
            XCTAssertTrue(tier.causticsEnabled, "\(tier.rawValue) 开启焦散")
        }

        // 水面档位与 WaterFactory 的反射 / 焦散标志一致。
        let basic = WaterFactory.tier(for: .basic)
        XCTAssertFalse(basic.reflection)
        XCTAssertFalse(basic.caustics)
        let standard = WaterFactory.tier(for: .standard)
        XCTAssertTrue(standard.reflection)
        XCTAssertTrue(standard.caustics)
    }

    // MARK: - ④ 非法字符串回落 medium

    func testInvalidRawValueFallsBackToMedium() {
        XCTAssertNil(QualityTier(rawValue: "ultra"))
        XCTAssertNil(QualityTier(rawValue: ""))

        let defaults = UserDefaults.standard
        defaults.set("not-a-tier", forKey: QualityTier.storageKey)
        XCTAssertEqual(QualityTier.current, .medium, "非法持久化值必须回落 medium")
        defaults.removeObject(forKey: QualityTier.storageKey)
    }
}
