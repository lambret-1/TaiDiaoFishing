import UIKit
import CoreGraphics
import Foundation

/// 会四决议画面技术包（T-P0-01 画面参数单）
/// 单一真值：镜头、光照、水面、水下全部常量在此定义，渲染层只读不写。
enum VisualSpec {

    // MARK: - 镜头（会四决议：等效 50mm 平视）

    enum Camera {
        /// 等效焦距 50mm（无广角变形、无长焦压缩）
        static let focalLengthMM: CGFloat = 50
        /// 垂直视场角 60°
        static let fovDegrees: CGFloat = 60
        /// 机位俯角 12°（水面在画面下 1/3 处的自然透视来源）
        static let pitchDegrees: CGFloat = 12
        /// 垂直压缩比 0.85（俯视透视对纵深元素的压缩）
        static let verticalSquash: CGFloat = 0.85
        /// 机位离水面高度 1.2m（钓手坐姿视角），换算场景近大远小系数
        static let eyeHeightMeters: CGFloat = 1.2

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
        /// 菲涅尔近似：F0 = 0.04（水），入射角越大反射越强
        static let fresnelF0: CGFloat = 0.04
        /// 太阳反射带：峰值 alpha 0.22，禁压目格（zPosition 低于浮漂）
        static let sunGlintPeakAlpha: CGFloat = 0.22
        /// 太阳反射带水平摆动宽度比例
        static let sunGlintWidthRatio: CGFloat = 0.30
        /// SKShader 仅限水线窄带（带高 pt）
        static let shaderBandHeight: CGFloat = 26
    }

    // MARK: - 水下介质（会四决议）

    enum Underwater {
        /// 每 10pt 深度衰减 alpha 0.045（雾化强度随深度线性增强）
        static let alphaDecayPer10pt: CGFloat = 0.045
        /// 基础雾化 alpha（贴水面处）
        static let baseFogAlpha: CGFloat = 0.12
        /// 光柱：2 束（倾斜平行四边形，慢速摆动）
        static let shaftCount = 2
        static let shaftWidthRatio: CGFloat = 0.12
        static let shaftAlpha: CGFloat = 0.08
        static let shaftSwingPeriod: Double = 7.0
        /// 悬浮颗粒上限 18
        static let particleMax = 18
        static let particleRadiusRange: ClosedRange<CGFloat> = 0.8...1.8
        static let particleAlpha: CGFloat = 0.20
        /// 浑浊度染色（水下所有物体向 submerged 色偏移的比例）
        static let tintStrength: CGFloat = 0.35
    }

    // MARK: - 浮漂形制（会五决议：枣核型 + 纳米 + 7 目红黑荧光尾）

    enum Float {
        /// 枣核型轮廓：全长 / 最大直径 / 漂脚长 / 漂尾长（比例，以漂全长为 1）
        static let bodyBulgeRatio: CGFloat = 0.34   // 最大直径在全长 40% 处
        static let bodyBulgePosition: CGFloat = 0.40
        static let footRatio: CGFloat = 0.28
        static let tailRatio: CGFloat = 0.38
        /// 7 目刻度（红黑相间，荧光红为奇数目）
        static let eyeSegments = 7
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

    // MARK: - 鱼种与解剖（会五决议：按难度分鲫鱼→鲤鱼→罗非）

    enum FishSpecies {
        case crucian   // 鲫鱼（休闲/标准）
        case carp      // 鲤鱼（标准大鱼/大师大鱼）
        case tilapia   // 罗非（大师池 P1）

        var bodyRatio: CGFloat { 2.4 }        // 体长/体高
        var tailRatio: CGFloat { 0.30 }       // 尾长/体长
        var bellyDarkness: CGFloat { 0.55 }   // 腹部明暗（白腹亮度）
        var finAlpha: CGFloat { 0.72 }        // 尾鳍透明度
        var scaleSpacing: CGFloat { 5.5 }     // 鳞片间距 pt（法线用明暗替代）
        var gillOpacity: CGFloat { 0.35 }     // 鳃盖线透明度
    }

    // MARK: - 线组配件（会五决议 P0：必须可见）

    enum Rig {
        /// 主线 1.5 号 / 子线 0.4 号 → 渲染粗细 pt
        static let mainLinePt: CGFloat = 1.6
        static let subLinePt: CGFloat = 0.8
        /// 太空豆（漂座上下各一颗）
        static let spaceBeanRadius: CGFloat = 1.6
        /// 漂座（硅胶管）
        static let floatSeatHeight: CGFloat = 9
        /// 铅皮座（小卷）
        static let sinkerHeight: CGFloat = 7
        static let sinkerWidth: CGFloat = 3.5
        /// 八字环（O 形）
        static let swivelRadius: CGFloat = 2.2
        /// 饵料：搓饵（默认）
        static let baitRadius: CGFloat = 4.2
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
    }

    // MARK: - 可读性兜底（会七决议：优先于真实感）

    enum Readability {
        /// 近处鱼 alpha ≥ 0.30
        static let fishMinAlpha: CGFloat = 0.30
        /// 7 目在 eyeUnit=10pt 下可辨（目高下限）
        static let minEyeUnit: CGFloat = 10
        /// 漂周 ±30pt 零装饰
        static let floatClearancePt: CGFloat = 30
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
