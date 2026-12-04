import Foundation
import SceneKit
import UIKit

/// 3D 场景唯一装配入口：实时视图、首启预览、离屏快照三处共用，禁止在多处重复装配节点。
///
/// 装配结果自包含：不读 `UserDefaults`、不持有 `GameViewModel`、浮漂取默认位置 0，
/// 返回的 `SCNScene` 可被 `SCNRenderer` 直接一次快照出图。
/// 鱼 rig / 水花 / 雨丝 / 氛围导演属于每帧驱动对象，由实时视图 Coordinator 挂接；
/// 快照场景在默认姿态下出图，不依赖运行时状态。
enum Scene3DBuilder {

    /// 固定节点名（快照测试按名字取节点做断言，必须存在且唯一）
    static let cameraNodeName = "mainCamera"
    static let waterNodeName = "water"
    static let shorelineNodeName = "shoreline"
    static let backdropNodeName = "backdrop"
    static let skyNodeName = "sky"
    static let reedsLeftNodeName = "reedsLeft"
    static let reedsRightNodeName = "reedsRight"
    static let waterGrassNodeName = "waterGrass"

    private static let sunNodeName = "sun"
    private static let ambientNodeName = "ambient"

    /// 装配完整可渲染场景：光照预设 + 画质档决定材质与后处理，返回的 scene 必须自带相机（名为 cameraNodeName）。
    static func makeScene(lighting: LightingRig.Preset, quality: QualityTier) -> SCNScene {
        let scene = SCNScene()

        // MARK: 相机
        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.fieldOfView = CGFloat(VisualSpec.Camera.fovDegrees)
        camera.zNear = 0.05
        camera.zFar = 60
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, Float(VisualSpec.Camera.eyeHeightMeters), 1.6)
        cameraNode.eulerAngles = SCNVector3(-Float(VisualSpec.Camera.pitchDegrees) * .pi / 180, 0, 0)
        cameraNode.name = Self.cameraNodeName
        scene.rootNode.addChildNode(cameraNode)

        // MARK: 后处理（三项独立开关，幂等重放；快照与实时视图共用同一份档位口径）
        let postRig = PostProcessRig(camera: camera)
        postRig.apply(quality.post)

        // MARK: 光照：主光 + 环境（三预设共用节点，只换颜色/强度）
        let sun = SCNLight()
        sun.type = .directional
        // 自阴影关闭：deferred 阴影贴图的覆盖边界会在一块 44m 水面上投出多边形暗块，
        // 快照里表现为"水面中间一个十边形"，dusk/high 档最明显。场景里除了浮漂没有别的
        // 投影主体，关掉净收益远大于损失；真机观感若要阴影再按设备恢复。
        sun.castsShadow = false
        sun.shadowMode = .deferred
        sun.shadowRadius = 6
        sun.shadowSampleCount = 8
        sun.color = LightingRig.color(kelvin: lighting.kelvin)
        sun.intensity = LightingRig.intensity(lux: lighting.lux)
        let sunNode = SCNNode()
        sunNode.light = sun
        sunNode.name = Self.sunNodeName
        sunNode.eulerAngles = SCNVector3(-72 * Float.pi / 180, 35 * Float.pi / 180, 0)
        scene.rootNode.addChildNode(sunNode)

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = lighting.skyColor
        ambient.intensity = LightingRig.intensity(lux: lighting.lux) * 0.45
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        ambientNode.name = Self.ambientNodeName
        scene.rootNode.addChildNode(ambientNode)

        // MARK: 水面（渲染顺序 0：鱼影 10 < 鱼体 20）
        let water = WaterFactory.makeWater(quality: quality.waterQuality)
        water.renderingOrder = 0
        scene.rootNode.addChildNode(water)
        if let waterMaterial = water.geometry?.firstMaterial {
            Self.applyWaterUniforms(to: waterMaterial)
        }

        // MARK: 浮漂：真实 0.35m，漂身 + 漂尾，默认位置 0
        let floatNode = SCNNode()
        let body = SCNCylinder(radius: 0.016, height: 0.35)
        let bodyMaterial = SCNMaterial()
        bodyMaterial.diffuse.contents = UIColor(red: 0.62, green: 0.10, blue: 0.20, alpha: 1)
        bodyMaterial.lightingModel = .physicallyBased
        bodyMaterial.roughness.contents = 0.52
        body.materials = [bodyMaterial]
        floatNode.geometry = body
        floatNode.position = SCNVector3(0, -0.02, 0)
        floatNode.name = "float"
        floatNode.renderingOrder = 30
        scene.rootNode.addChildNode(floatNode)

        let tip = SCNCylinder(radius: 0.011, height: 0.16)
        let tipMaterial = SCNMaterial()
        tipMaterial.diffuse.contents = UIColor(red: 0.95, green: 0.10, blue: 0.16, alpha: 1)
        tipMaterial.emission.contents = UIColor(red: 0.42, green: 0.05, blue: 0.09, alpha: 1)
        tip.materials = [tipMaterial]
        let tipNode = SCNNode(geometry: tip)
        tipNode.position = SCNVector3(0, 0.245, 0)
        tipNode.renderingOrder = 31
        floatNode.addChildNode(tipNode)

        // MARK: 第一人称竿线 + 进窝鱼影（3D 可玩性补齐）
        scene.rootNode.addChildNode(FishingRig3D.makeRig())
        scene.rootNode.addChildNode(
            FishingRig3D.makeApproachFish(species: .crucian))

        // MARK: 场景美术：岸线 / 芦苇 / 水草 / 远景
        // 机位 1.35m / 俯角 16° / FOV 60°：画面下边缘落在镜头前约 1.3m 处，
        // 因此近岸必须放到 z≈0.25（距镜头 1.35m）才刚好压住构图底部，站在 1.2 会整体出画。
        let shoreline = ShorelineFactory3D.makeShoreline()
        shoreline.node.position = SCNVector3(0, 0.06, 0.25)
        shoreline.node.name = Self.shorelineNodeName
        scene.rootNode.addChildNode(shoreline.node)

        let windController = VegetationWindController()
        let reedsLeft = VegetationFactory3D.makeReeds(seed: 101, wind: windController)
        // 芦苇放到 4m 外、横向 ±1.25m：这是该机位下画面左右边缘刚好能收进来的位置。
        reedsLeft.node.position = SCNVector3(-1.15, 0, -3.0)
        reedsLeft.node.scale = SCNVector3(1.8, 1.8, 1.8)
        reedsLeft.node.name = Self.reedsLeftNodeName
        scene.rootNode.addChildNode(reedsLeft.node)
        let reedsRight = VegetationFactory3D.makeReeds(seed: 202, wind: windController)
        reedsRight.node.position = SCNVector3(1.15, 0, -3.0)
        reedsRight.node.scale = SCNVector3(1.8, 1.8, 1.8)
        reedsRight.node.name = Self.reedsRightNodeName
        scene.rootNode.addChildNode(reedsRight.node)

        let waterGrass = VegetationFactory3D.makeWaterGrass(seed: 303, wind: windController)
        // 水草贴浮漂左侧的水陆过渡带，不进入漂周净空、也不挡浮漂。
        waterGrass.node.position = SCNVector3(-0.95, 0, -0.75)
        waterGrass.node.name = Self.waterGrassNodeName
        scene.rootNode.addChildNode(waterGrass.node)

        let backdrop = BackdropFactory3D.makeBackdrop(preset: lighting)
        backdrop.node.position = SCNVector3(0, 0, -Float(VisualSpec.Scenery3D.backdropDistanceM))
        backdrop.node.name = Self.backdropNodeName
        scene.rootNode.addChildNode(backdrop.node)

        // MARK: 天穹 + 环境反射（IBL）
        let sky = SkyFactory3D.makeSky(preset: lighting)
        scene.rootNode.addChildNode(sky)
        scene.lightingEnvironment.contents = EnvironmentTextureFactory.skyImage(preset: lighting)

        return scene
    }

    // MARK: - 水面 shader uniform

    private static func applyWaterUniforms(to material: SCNMaterial) {
        let spec = VisualSpec.Water3D.self
        material.setValue(NSNumber(value: Double(spec.waveAmps[0])), forKey: "uAmp0")
        material.setValue(NSNumber(value: Double(spec.waveAmps[1])), forKey: "uAmp1")
        material.setValue(NSNumber(value: Double(spec.waveAmps[2])), forKey: "uAmp2")
        material.setValue(NSNumber(value: Double(spec.waveLengths[0])), forKey: "uLen0")
        material.setValue(NSNumber(value: Double(spec.waveLengths[1])), forKey: "uLen1")
        material.setValue(NSNumber(value: Double(spec.waveLengths[2])), forKey: "uLen2")
        let angles = [20.0, 55.0, 125.0].map { $0 * Double.pi / 180 }
        for (index, angle) in angles.enumerated() {
            material.setValue(NSNumber(value: cos(angle)), forKey: "uDirX\(index)")
            material.setValue(NSNumber(value: sin(angle)), forKey: "uDirZ\(index)")
        }
        // 浅/深水色与透明度已烘进 depth/alpha 渐变贴图（见 WaterFactory），
        // 不再作为 uniform 传递：避免 CGColor→vec3 的 KVC 传递不确定性。
    }
}
