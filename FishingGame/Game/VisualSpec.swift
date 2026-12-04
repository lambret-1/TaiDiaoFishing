import UIKit
import CoreGraphics
import Foundation

/// 会四决议画面技术包（T-P0-01 画面参数单）
/// 单一真值：镜头、光照、水面、水下全部常量在此定义，渲染层只读不写。
enum VisualSpec {

    // MARK: - 镜头（会四决议：等效 50mm 平视）

    enum Camera {
        /// 等效焦距 42mm（无广角变形、无长焦压缩）
        static let focalLengthMM: CGFloat = 42
        /// 垂直视场角 60°（基准区间 58–62° 中值）
        static let fovDegrees: CGFloat = 60
        /// 机位俯角 16°（水面在画面下 1/3 处的自然透视来源）
        static let pitchDegrees: CGFloat = 16
        /// 水面占屏比基准（水线以下都算水面）：构图单测按此值 ±0.12 校验。
        static let waterRatio: CGFloat = 0.62   // PARAM:camera.waterRatio
        /// 垂直压缩比 0.85（俯视透视对纵深元素的压缩）
        static let verticalSquash: CGFloat = 0.85
        /// 机位离水面高度 1.35m（钓手坐姿视角），换算场景近大远小系数
        static let eyeHeightMeters: CGFloat = 1.35

        /// 由 FOV 推出场景投影参数：透视缩放随屏幕深度的衰减速率
        static var perspectiveDecay: CGFloat {
            2 * tan(fovDegrees * .pi / 180 / 2)
        }
    }

    // MARK: - 光照（会四决议：正午 5600K）

    enum Light {
        /// 正午色温 5600K（日光白）
        static let kelvin: CGFloat = 5600
        /// 主光方向：高位侧逆光（太阳在钓手身后上方偏左 35°）
        static let sunAzimuthDegrees: CGFloat = 35
        static let sunElevationDegrees: CGFloat = 72
        /// 六锚点色板（5600K 正午体系，hex）
        static let anchors: [String: UInt32] = [
            "skyZenith": 0xBFE0F2,      // 天顶
            "skyHorizon": 0xD8ECF4,     // 天际线（更亮更暖）
            "waterShallow": 0x2C6E9E,   // 近岸水（浅、偏天空反射）
            "waterDeep": 0x0C3556,      // 远水（深、偏水体色）
            "submerged": 0x123F63,      // 水下物体染色基准
            "highlight": 0xFFFFFF       // 高光
        ]
    }

    // MARK: - 水面（会四决议）

    enum Surface {
        /// 三层正弦波纹（振幅 pt / 波长 pt / 周期 s / 透明度）
        static let waves: [(amp: CGFloat, wavelength: CGFloat, period: Double, alpha: CGFloat)] = [
            (2.5, 110, 2.8, 0.16),
            (1.5, 150, 3.6, 0.10),
            (0.8, 62, 1.9, 0.07)
        ]
        /// 水天反射窄带（贴水线，screen 混合，alpha ≤0.08）
        static let reflectionBandAlpha: CGFloat = 0.07
        static let reflectionBandHeightPt: CGFloat = 10
        /// 水线描边（白，1.5pt，alpha 经菲涅尔增益）
        static let waterlineStrokeAlpha: CGFloat = 0.35
        static let waterlineStrokeWidthPt: CGFloat = 1.5
        /// 菲涅尔近似：F0 = 0.04（水），入射角越大反射越强
        static let fresnelF0: CGFloat = 0.04
        /// 太阳反射带：峰值 alpha 0.22，禁压目格（zPosition 低于浮漂）
        static let sunGlintPeakAlpha: CGFloat = 0.22
        /// 太阳反射带跟随漂位：漂右侧 +18pt（会四决议），宽 26pt、纵向长 40pt
        static let sunGlintFollowOffsetPt: CGFloat = 18
        static let sunGlintWidthPt: CGFloat = 26
        static let sunGlintLengthPt: CGFloat = 40
        /// 反射带正弦微晃 ±3pt / 3.2s
        static let sunGlintSwayPt: CGFloat = 3
        static let sunGlintSwayPeriod: Double = 3.2
        /// 焦散：水下两条低 alpha 正弦亮带（P1 深化）
        static let causticBandCount = 2
        static let causticAlpha: CGFloat = 0.06
        static let causticAmpPt: CGFloat = 1.2
        static let causticWavelengthPt: CGFloat = 90
        static let causticPeriod: Double = 2.2
        /// SKShader 仅限水线窄带（带高 pt）
        static let shaderBandHeight: CGFloat = 26
    }

    // MARK: - 水下介质（会四决议）

    enum Underwater {
        /// 每 10pt 深度衰减 alpha 0.045（雾化强度随深度线性增强）
        static let alphaDecayPer10pt: CGFloat = 0.045
        /// 会四决议鱼影雾化公式：alpha(d) = max(0.18, 0.38 − 0.045·d/10)
        static let fishBaseAlpha: CGFloat = 0.38
        static let fishFloorAlpha: CGFloat = 0.18
        /// 会四决议色偏移：每下潜 10pt 向 submerged 色混 12%
        static let tintPer10pt: CGFloat = 0.12
        /// 基础雾化 alpha（贴水面处）
        static let baseFogAlpha: CGFloat = 0.12
        /// 蓝雾渐变层（上 0.12 → 下 0.05，P1）
        static let blueFogTopAlpha: CGFloat = 0.12
        static let blueFogBottomAlpha: CGFloat = 0.05
        /// 光柱（议题四 U-01）：最多 2 束，软边、additive、峰值 ≤0.06，随水深衰减到 0
        static let shaftCount = 2
        static let shaftWidthRatio: CGFloat = 0.12
        /// 峰值不透明度（软边横向 0→峰值→0）
        static let shaftPeakAlpha: CGFloat = 0.06
        /// 软边宽度占束宽的比例（横向衰减，禁止 1px 硬边）
        static let shaftSoftEdgeRatio: CGFloat = 0.45
        /// 垂直衰减：水面处 1.0 → 水底 0（线性）
        static let shaftBottomDecay: CGFloat = 0.0
        /// 摆动周期与幅度（只摆，不加亮）
        static let shaftSwingPeriod: Double = 7.0
        static let shaftSwingRadians: CGFloat = 0.06
        /// 悬浮颗粒上限 18；缓慢上浮 ≤12pt/s（P1：vy 恒正、上限收口）
        static let particleMax = 18
        static let particleRadiusRange: ClosedRange<CGFloat> = 0.8...1.8
        static let particleAlpha: CGFloat = 0.20
        static let particleRiseSpeed: ClosedRange<Double> = 2.0...8.0
        static let particleDriftSpeed: ClosedRange<Double> = -6.0...6.0
        /// 浑浊度染色（水下所有物体向 submerged 色偏移的比例）
        static let tintStrength: CGFloat = 0.35
    }

    // MARK: - 鱼体渲染（议题四 U-02）

    enum FishRender {
        /// 深度雾最大混色比例（≤0.25，只调色不调 alpha）
        static let depthFogMaxBlend: CGFloat = 0.25
        /// 轮廓层放大比例
        static let outlineGrowRatio: CGFloat = 0.07
        /// 深色鱼（草/青）背光轮廓 alpha（0.10–0.15）
        static let darkFishRimAlpha: CGFloat = 0.13
        static let lightOutlineColor: UInt32 = 0xC8E4F2
        /// 浅色鱼（鲫/鲤）暗边 alpha（0.08）
        static let lightFishOutlineAlpha: CGFloat = 0.08
        static let darkOutlineColor: UInt32 = 0x0A1A26
        /// 鱼体与水体背景的最小明度对比
        static let minContrastRatio: CGFloat = 3.0
        /// 中鱼后必须看到鱼体的时限（s）
        static let catchRevealSeconds: Double = 0.3
    }

    // MARK: - 鱼游动（议题四 U-03 体波与三态）

    enum FishMotion {
        /// 体波波长 = 0.8 × 体长
        static let waveLengthL: Double = 0.8
        /// 摆幅（相对贴图高度归一化）：头端 0.033（≈0.015L），尾端 0.18（≈0.081L，峰峰 0.16L）
        static let headAmplitude: CGFloat = 0.033
        static let tailAmplitude: CGFloat = 0.18
        /// 上下边缘收幅，避免摆动顶到贴图边界
        static let edgeDamping: CGFloat = 0.30

        /// 三态速度（m/s）
        static let cruiseSpeedMps: ClosedRange<Double> = 0.15...0.30
        static let probeSpeedMps: ClosedRange<Double> = 0.05...0.10
        static let fleePeakSpeedMps: ClosedRange<Double> = 0.60...0.90
        static let probeTriggerMeters: Double = 0.35

        /// 受惊逃窜：加速度 m/s²、加速段与淡出时长
        static let fleeAccelMps2: ClosedRange<Double> = 2.0...3.5
        static let fleeAccelDur: ClosedRange<Double> = 0.3...0.6
        static let fleeFadeDur: ClosedRange<Double> = 0.6...1.0
        static let fleeTailHz: Double = 3.0

        /// 摆尾频率 1.2–3.0Hz（鲫偏快、鲤居中、草/青偏慢）
        static let tailHzRange: ClosedRange<Double> = 1.2...3.0
        /// 转向：弧线、最大角速度 90°/s、侧倾 ≤12°、过渡 0.2–0.4s
        static let maxTurnRateDegPerSec: Double = 90
        static let bodyTiltMaxDeg: Double = 12
        static let stateTransition: ClosedRange<Double> = 0.2...0.4
        static let turnRadiusL: Double = 1.5
    }

    // MARK: - 3D 鱼（R3：程序化网格 / 体波 / LOD / 出场演出）
    //
    // 与 docs/PARAMS.json 同源：行尾 `// PARAM:<id>` 由 tools/check_docs.py 逐条比对，
    // 代码与参数表任一侧改动未同步，CI 快检直接失败（禁止两套口径）。

    enum Fish3D {
        // 网格：椭圆截面沿体轴放样（32/12 段体轴 × 12 边截面）
        static let axialSegmentsLOD0 = 32            // PARAM:fish3d.mesh.axial.lod0
        static let axialSegmentsLOD1 = 12            // PARAM:fish3d.mesh.axial.lod1
        static let radialSegments = 12               // PARAM:fish3d.mesh.radial
        /// 单鱼 LOD0 三角面上限（含鳍）
        static let trisBudget = 3000                 // PARAM:fish3d.mesh.trisBudget

        // LOD 切换距离（相机到鱼，米）：≤3m LOD0，≤6m LOD1，>6m LOD2 billboard
        static let lodNearMeters: Double = 3.0       // PARAM:fish3d.mesh.lod.nearM
        static let lodFarMeters: Double = 6.0        // PARAM:fish3d.mesh.lod.farM

        // 形态：体高/体长，体宽/体高
        static let crucianDepth: Double = 0.42       // PARAM:fish3d.morph.crucian.depth
        static let carpDepth: Double = 0.34          // PARAM:fish3d.morph.carp.depth
        static let grassDepth: Double = 0.25         // PARAM:fish3d.morph.grass.depth
        static let blackDepth: Double = 0.28         // PARAM:fish3d.morph.black.depth
        static let widthRatio: Double = 0.52         // PARAM:fish3d.morph.widthRatio

        // 体波：顶点横向位移的峰峰值（×体长），头 0.03L → 尾 0.18L
        static let wavePeakToPeakHeadL: Double = 0.03   // PARAM:fish3d.wave.ppHeadL
        static let wavePeakToPeakTailL: Double = 0.18   // PARAM:fish3d.wave.ppTailL

        // 出场演出：跃水三段 + 入护前完整鱼体展示
        static let breachRiseSec: Double = 0.46         // PARAM:fish.breach.rise.sec
        static let breachHangSec: Double = 0.10         // PARAM:fish.breach.hang.sec
        static let breachFallSec: Double = 0.38         // PARAM:fish.breach.fall.sec
        static let showcaseSeconds: Double = 1.2        // PARAM:fish.breach.showcase.sec
        static let splashDropletCount = 14              // PARAM:fish.breach.splash.count
        /// 水下鱼影（独立剪影层，不是鱼体本身）的最低 alpha
        static let shadowMinAlpha: CGFloat = 0.62       // PARAM:fish.shadow.alpha
    }

    // MARK: - 3D 场景美术（R4：岸线 / 植被 / 远景）
    //
    // 同 `// PARAM:<id>` 约定：行尾标记与 docs/PARAMS.json 逐条比对，代码与参数表不得分叉。

    enum Scenery3D {
        static let shoreLengthM = 4.0                 // PARAM:scenery.shore.lengthM
        static let shoreWidthM = 0.75                 // PARAM:scenery.shore.widthM
        /// 岸线边缘不规则起伏幅度（3–5cm）
        static let shoreEdgeM = 0.04                  // PARAM:scenery.shore.edgeM
        static let shoreTrisBudget = 8000             // PARAM:scenery.shore.trisBudget
        static let vegetationTrisBudget = 12000       // PARAM:scenery.vegetation.trisBudget
        static let backdropTrisBudget = 2000          // PARAM:scenery.backdrop.trisBudget
        /// 场景装饰启用后允许的 draw call 增量上限（合批后）
        static let drawcallIncrementBudget = 20       // PARAM:scenery.drawcallIncrement
        static let reedBlades = 7                     // PARAM:scenery.reed.blades
        static let reedBundles = 8                    // PARAM:scenery.reed.bundles
        static let vegHeightMinM = 0.4                // PARAM:scenery.veg.heightMin
        static let vegHeightMaxM = 1.2                // PARAM:scenery.veg.heightMax
        static let windAmplitudeDeg = 3.0             // PARAM:scenery.wind.amplitudeDeg
        static let windHzMin = 0.6                    // PARAM:scenery.wind.hzMin
        static let windHzMax = 1.0                    // PARAM:scenery.wind.hzMax
        /// 水陆交界暗色浸润带高度
        static let wetBandHeightM = 0.15              // PARAM:scenery.wetband.heightM
        static let backdropParallax = 0.2             // PARAM:scenery.backdrop.parallax

        // 结构性常量（不入 PARAMS：由网格规格直接决定，改动即换模型）
        /// 单片草叶/芦苇叶宽度
        static let bladeWidthM = 0.022
        /// 叶片法线相对竖直方向偏 15°，避免正对相机时整片死黑
        static let bladeTiltDeg = 15.0
        /// 远景剪影与岸线的间距（米）
        static let backdropDistanceM = 18.0
    }

    // MARK: - 氛围（R4：昼夜/阴雨 + 雨丝）

    enum Atmosphere3D {
        /// 雨丝条数上限
        static let rainCount = 600                    // PARAM:atmosphere.rain.count
        /// 雨丝透明度上限
        static let rainAlpha = 0.25                   // PARAM:atmosphere.rain.alpha
        /// 雨丝下落速度（m/s），视觉近似，不追求真实终端速度
        static let rainFallSpeedMps = 6.0
        /// 雨丝长度（米）
        static let rainStreakM = 0.22
    }

    // MARK: - 后处理定稿（R4）

    enum PostProcess3D {
        /// 轻 DOF 只作用于远景，焦距下限 / 上限（米）
        static let dofNearM = 8.0                     // PARAM:render.dof.nearM
        static let dofFarM = 20.0                     // PARAM:render.dof.farM
        /// 模糊半径上限（pt）
        static let dofMaxBlurPt = 3.0                 // PARAM:render.dof.blurPt
    }

    // MARK: - 音频（R4：三套 BGM 交叉淡化）

    enum Audio3D {
        /// BGM 交叉淡化时长（≥0.8s，短于此会听出「切换」而不是「过渡」）
        static let bgmCrossfadeSec = 0.8              // PARAM:audio.bgm.crossfadeSec
    }

    // MARK: 岸线与场景（会五决议 4.2，T-P1-01）

    enum Shore {
        /// 漂周 ±30pt 竖带零装饰（会七兜底）
        static let floatClearancePt: CGFloat = 30
        /// 芦苇：两侧各 2–3 枝，高 40–55pt、宽 2pt
        static let reedPerSide: ClosedRange<Int> = 2...3
        static let reedHeight: ClosedRange<CGFloat> = 40...55
        static let reedWidthPt: CGFloat = 2
        static let reedColor = UIColor(red: 0.35, green: 0.30, blue: 0.18, alpha: 0.85)
        /// 荷叶：1–2 片 22×10pt，不压漂位
        static let lotusCount: ClosedRange<Int> = 1...2
        static let lotusSize = CGSize(width: 22, height: 10)
        static let lotusColor = UIColor(red: 0.18, green: 0.32, blue: 0.16, alpha: 0.70)
        /// 泥岸带：高 10pt，贴水线上沿
        static let mudBankHeightPt: CGFloat = 10
        static let mudBankColor = UIColor(red: 0.30, green: 0.24, blue: 0.16, alpha: 0.90)
        /// 水面漂浮物：并发 ≤3，r 1.5–2.5pt，随表层漂移
        static let debrisMax = 3
        static let debrisRadius: ClosedRange<CGFloat> = 1.5...2.5
        static let debrisColor = UIColor(red: 0.25, green: 0.22, blue: 0.12, alpha: 0.50)
        static let debrisDriftSpeed: ClosedRange<Double> = 4.0...9.0
    }

    // MARK: 饵料形态（会五决议 4.6，T-P1-01：搓饵 / 红虫 / 玉米）

    enum BaitForm {
        case knead    // 搓饵：米粒状复合团
        case worm     // 红虫：细条簇
        case corn     // 玉米：双黄粒

        static let all: [BaitForm] = [.knead, .worm, .corn]
    }

    // MARK: - 浮漂形制（会五决议：枣核型 + 纳米 + 7 目红黑荧光尾）

    enum Float {
        /// 三段比例（占漂全长）由 `Resources/proportion.json` 提供（V-01 单一米制基准），
        /// 此处只保留与外观/可读性相关、不随屏幕变化的常量。
        /// 漂脚：近黑细圆脚，顶宽 / 底宽（占漂身直径的比例）
        static let footTopWidthRatio: CGFloat = 0.42
        static let footBottomWidthRatio: CGFloat = 0.26
        /// 枣核最大直径位置（自漂身顶部 40% 处，上下对称收尖）
        static let bodyBulgePosition: CGFloat = 0.40
        /// 7 目刻度（红黑相间，荧光红为奇数目）
        static let eyeSegments = 7
        /// 静止（钓目）时露出水面的目数：漂尾底端据此下沉，M-08
        static let visibleEyesAtRest = 2
        static let eyeRed: UInt32 = 0xFF2E43        // 荧光红
        static let eyeBlack: UInt32 = 0x14161A
        /// 荧光尾自发光（漂尾亮度提升比例）
        static let tailGlowBoost: CGFloat = 0.18
        /// 材质常量：纳米漂（不吸水，哑光偏缎面）
        static let bodyBaseColor: UInt32 = 0xE24A5B
        static let bodySpecularStrength: CGFloat = 0.55   // 漆面高光强度
        static let bodySpecularWidth: CGFloat = 0.25      // 高光带宽度（占直径比）
        /// 入水后水膜/表面张力：水线处高光环
        static let waterlineRingAlpha: CGFloat = 0.30
        /// 水下段折射偏移（目单位）：视差偏移使水下段轻微错位
        static let submergedParallaxEyes: CGFloat = 0.08
    }

    // MARK: - 鱼种（V-01/V-03：鲫鱼 / 鲤鱼 / 草鱼 / 青鱼，体长取自 proportion.json）

    enum FishSpecies: String, CaseIterable, Identifiable {
        case crucian   // 鲫鱼 15–25cm
        case carp      // 鲤鱼 40–70cm
        case grass     // 草鱼 60–85cm
        case black     // 青鱼 60–100cm

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .crucian: return "鲫鱼"
            case .carp: return "鲤鱼"
            case .grass: return "草鱼"
            case .black: return "青鱼"
            }
        }

        /// 写实贴图族键（Assets.xcassets：fish_<key>_adult / _juvenile / _breach）
        var assetKey: String { rawValue }
    }

    // MARK: - 线组（尺寸已迁到 proportion.json 米制表，此处只留下与外观相关、与尺寸无关的常量）

    enum Rig {
        /// 常态钩体 alpha / 咬钩加亮 alpha
        static let hookAlpha: CGFloat = 0.75
        static let hookBiteAlpha: CGFloat = 0.95
        /// 咬钩瞬间绕钩眼开门角（rad，≈±12°）
        static let hookBiteAngle: CGFloat = 0.21
    }

    // MARK: - 动效滤镜（会六决议）

    enum Motion {
        /// 水阻系数 k=2.2 s⁻¹（指数衰减滤波）
        static let waterDragK: Double = 2.2
        /// 倾角次级弹簧：响应 120ms / ζ=0.7
        static let tiltOmega: Double = 52
        static let tiltZeta: Double = 0.7
        /// 鱼摆尾频率（按体长换算 1.2–3.5 Hz）
        static let tailBeatMinHz: Double = 1.2
        static let tailBeatMaxHz: Double = 3.5
        /// 惯性过冲上限（目）
        static let maxOvershootEyes: CGFloat = 0.15

        // MARK: P1（会六决议 4.1.2）：四段视觉速度斜率上限（目/s，仅约束表示层曲线）
        static let slopeProbe: ClosedRange<Double> = 2.0...3.5
        static let slopeDip: ClosedRange<Double> = 8.0...12.0
        static let slopeRise: ClosedRange<Double> = 4.0...6.0
        static let slopeBlack: ClosedRange<Double> = 10.0...14.0

        // MARK: P1（会六决议 4.2）：摆尾频率按体长分级
        static let beatHzSmall: ClosedRange<Double> = 2.5...3.5
        static let beatHzMid: ClosedRange<Double> = 1.8...2.5
        static let beatHzBig: ClosedRange<Double> = 1.2...1.8

        // MARK: P1（会六决议 4.2）：鱼游动——日常真实化 / 受惊逃窜游戏化
        static let cruiseSpeed: ClosedRange<Double> = 20.0...35.0      // 巡航 pt/s
        static let turnRadiusL: Double = 1.5                           // 转向半径 ≥1.5 倍体长
        static let fishBodyLengthPt: CGFloat = 32
        static let fleeAccel: ClosedRange<Double> = 180.0...260.0      // 二段冲刺加速度 pt/s²
        static let fleePeakSpeed: ClosedRange<Double> = 90.0...120.0   // 冲刺峰值 pt/s
        static let fleeAccelDur: ClosedRange<Double> = 0.3...0.6       // 加速段 s
        static let fleeFadeDur: ClosedRange<Double> = 0.6...1.0        // 淡出 s
    }

    // MARK: - 背景鱼群（议题四 P0：目标鱼之外 2 条独立巡游）

    enum FishSchool {
        /// 背景鱼体长系数 / 整体 alpha 系数（远景更糊更低）/ 深度占比（水面下 0–1）/ 速度系数 / 初始朝向
        static let entries: [(scale: CGFloat, alphaScale: CGFloat, depthFrac: CGFloat, speedFactor: Double, heading: Double)] = [
            (0.7, 0.72, 0.62, 0.8, .pi),
            (1.2, 0.60, 0.80, 1.1, 0)
        ]
    }

    // MARK: - 可读性兜底（会七决议：优先于真实感）

    enum Readability {
        /// 近处鱼 alpha ≥ 0.30
        static let fishMinAlpha: CGFloat = 0.30
        /// 7 目在 eyeUnit=10pt 下可辨（目高下限）
        static let minEyeUnit: CGFloat = 10
        /// 目格上限（避免大屏漂体过大）
        static let maxEyeUnit: CGFloat = 16
        /// 水下可用深度预算（目单位）：吃水 5 目 + 漂身/漂脚约 11.5 目，留 0.5 余量
        static let submergedDepthBudgetEyes: CGFloat = 17
        /// 漂周 ±30pt 零装饰
        static let floatClearancePt: CGFloat = 30
    }
}

// MARK: - 3D 水面与光照（议题五 R2）

extension VisualSpec {

    enum Water3D {
        /// 水面尺寸 4m × 4m
        static let sizeM: CGFloat = 44
        /// 网格分段：标准档 96×96，降级 64×64
        static let segmentsHigh = 64
        static let segmentsLow = 64
        /// Gerstner：波长 0.8/1.6/3.2m，振幅 0.008/0.012/0.02m，方向差 ≥35°
        static let waveLengths: [CGFloat] = [0.8, 1.6, 3.2]
        static let waveAmps: [CGFloat] = [0.008, 0.012, 0.02]
        static let waveDirSpreadDeg: CGFloat = 35
        /// 可平铺法线 512×512，双速滚动 0.02 / 0.035 uv/s
        static let normalSizePx = 512
        static let normalScroll1: CGFloat = 0.02
        static let normalScroll2: CGFloat = 0.035
        /// 屏幕空间折射 UV 偏移上限（屏幕比例）
        static let refractMaxUv: CGFloat = 0.02
        /// 反射：强度随 Fresnel 0.25–0.45；降级用 512 平面反射 RT
        static let reflectMin: CGFloat = 0.25
        static let reflectMax: CGFloat = 0.45
        static let reflectRtPx = 512
        static let fresnelF0: CGFloat = 0.04
        /// 焦散：additive ≤0.15，0.05 uv/s
        static let causticStrength: CGFloat = 0.15
        static let causticSpeed: CGFloat = 0.05
        /// 深度渐变：近岸浅水色 → 远水深水色（片元按视深插值）
        static let shallowColorHex: UInt32 = 0x3E8FA8
        static let deepColorHex: UInt32 = 0x0B2434
        /// 透明面视深渐变：贴水面 0.74 → 深处 0.97（越深越看不见）
        /// 近端低于 0.7 会把天空整片透出来，水面读成「粉彩白板」（离屏快照已复现）。
        static let alphaShallow: CGFloat = 0.74
        static let alphaDeep: CGFloat = 0.97
    }

    enum Lighting3D {
        static let dayK: CGFloat = 5600
        static let dayLux: CGFloat = 10000
        static let duskK: CGFloat = 3200
        static let duskLux: CGFloat = 3000
        static let overcastK: CGFloat = 7500
        static let overcastLux: CGFloat = 5000
        /// 切换过渡 1.2s（不闪白不闪黑）
        static let transitionSec: Double = 1.2
        /// 后处理：ACES 近似 + Bloom
        static let bloomThreshold: CGFloat = 0.8
        static let bloomIntensity: CGFloat = 0.25
        /// ACES 近似高光压缩系数
        static let tonemapAccent: CGFloat = 0.15
    }

    enum DebugHUD {
        /// FPS 1s 滑动均值
        static let windowSec: Double = 1.0
        /// p95 帧时间窗口
        static let p95Frames = 120
        /// 设置页长按版本号开启
        static let longPressSec: Double = 1.0
    }
}

// MARK: - 色彩工具

enum VisualColor {
    static func ui(_ hex: UInt32, alpha: CGFloat = 1) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}
