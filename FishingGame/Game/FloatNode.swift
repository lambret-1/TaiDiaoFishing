import SpriteKit
import UIKit

/// 枣核型纳米浮漂 —— 尺寸全部来自米制基准（V-01）：
/// - 全长 0.35m（`proportion.json`），三段比例 漂尾 0.40 : 漂身 0.35 : 漂脚 0.25
/// - 漂身直径 12mm（真实枣核漂），漂尾目宽 9mm → 换算后带最小可读下限
/// - 7 目红黑交替（自下而上红起），漆面高光 / 水线张力环 / 水下段折射视差保留
final class FloatNode: SKNode {

    private(set) var eyeUnit: CGFloat
    private(set) var eyeSegments: Int

    // 分层（水下段独立节点供折射偏移）
    private(set) var submergedGroup = SKNode()
    private(set) var surfaceGroup = SKNode()
    private(set) var tailGroup = SKNode()
    private(set) var waterlineRing: SKShapeNode!

    /// 总高（pt），供场景计算吃水
    private(set) var totalHeight: CGFloat = 0
    /// 漂身最大直径（pt）
    private(set) var bodyDiameter: CGFloat = 0

    init(scale: ScaleModel) {
        self.eyeUnit = scale.floatEyeUnit
        self.eyeSegments = Swift.max(1, scale.table.float.eyeSegments)
        super.init()
        build(scale: scale)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// 场景每帧调用：水下段折射视差偏移（目）
    func applyParallax(offsetEyes: CGFloat) {
        let shift = offsetEyes * VisualSpec.Float.submergedParallaxEyes * eyeUnit
        submergedGroup.position = CGPoint(x: shift, y: 0)
    }

    private func build(scale: ScaleModel) {
        let spec = VisualSpec.Float.self
        let table = scale.table.float
        let e = eyeUnit

        let tailLength = e * CGFloat(eyeSegments)
        // 尾/身/脚按真实比例还原全长（漂尾占比 = tailRatio）
        let totalLength = tailLength / CGFloat(Swift.max(0.01, table.tailRatio))
        let bodyLength = totalLength * CGFloat(table.bodyRatio)
        let footLength = totalLength * CGFloat(table.footRatio)
        let maxDiameter = Swift.max(3, scale.floatBodyDiameterPt)
        let eyeWidth = scale.floatEyeWidthPt
        bodyDiameter = maxDiameter
        totalHeight = tailLength + bodyLength + footLength

        // ---- 水下组：漂脚（近黑细圆脚，轻微收锥）----
        let footPath = UIBezierPath()
        let footTop = maxDiameter * spec.footTopWidthRatio / 2
        let footBottom = maxDiameter * spec.footBottomWidthRatio / 2
        footPath.move(to: CGPoint(x: -footTop, y: 0))
        footPath.addLine(to: CGPoint(x: footTop, y: 0))
        footPath.addLine(to: CGPoint(x: footBottom, y: -footLength))
        footPath.addLine(to: CGPoint(x: -footBottom, y: -footLength))
        footPath.close()
        let foot = SKShapeNode(path: footPath.cgPath)
        foot.fillColor = UIColor(white: 0.09, alpha: 0.9)
        foot.strokeColor = .clear
        foot.position = CGPoint(x: 0, y: -bodyLength)
        submergedGroup.addChild(foot)
        addChild(submergedGroup)

        // ---- 水面组：枣核漂身 ----
        let bodyPath = jujubePath(
            bodyLength: bodyLength,
            maxDiameter: maxDiameter,
            bulgeAt: spec.bodyBulgePosition
        )
        let body = SKShapeNode(path: bodyPath.cgPath)
        body.fillColor = VisualColor.ui(spec.bodyBaseColor, alpha: 0.92)
        body.strokeColor = .clear
        surfaceGroup.addChild(body)

        // 漆面高光带（左侧竖向缎面高光）
        let specular = SKShapeNode(
            rectOf: CGSize(width: Swift.max(1, maxDiameter * spec.bodySpecularWidth), height: bodyLength * 0.8)
        )
        specular.fillColor = UIColor(white: 1, alpha: spec.bodySpecularStrength * 0.5)
        specular.strokeColor = .clear
        specular.position = CGPoint(x: -maxDiameter * 0.28, y: -bodyLength * 0.45)
        surfaceGroup.addChild(specular)

        addChild(surfaceGroup)

        // ---- 漂尾组：红黑交替（自下而上红起，红=奇数目）----
        for index in 0..<eyeSegments {
            let isRed = index % 2 == 0
            let segment = SKShapeNode(rectOf: CGSize(width: eyeWidth, height: e))
            segment.fillColor = isRed ? VisualColor.ui(spec.eyeRed) : VisualColor.ui(spec.eyeBlack)
            segment.strokeColor = .clear
            segment.position = CGPoint(x: 0, y: CGFloat(index) * e + e / 2)
            if isRed {
                segment.strokeColor = VisualColor.ui(0xFFFFFF, alpha: spec.tailGlowBoost)
                segment.lineWidth = 1
            }
            tailGroup.addChild(segment)
        }
        let cap = SKShapeNode(circleOfRadius: Swift.max(1.6, eyeWidth * 0.62))
        cap.fillColor = VisualColor.ui(spec.eyeRed)
        cap.strokeColor = .clear
        cap.position = CGPoint(x: 0, y: CGFloat(eyeSegments) * e + 2)
        tailGroup.addChild(cap)
        addChild(tailGroup)

        // ---- 水线张力环（场景按吃水位置摆放）----
        waterlineRing = SKShapeNode(ellipseOf: CGSize(width: maxDiameter + 4, height: 3.5))
        waterlineRing.fillColor = .clear
        waterlineRing.strokeColor = UIColor(white: 1, alpha: spec.waterlineRingAlpha)
        waterlineRing.lineWidth = 1.2
        waterlineRing.zPosition = 1
        addChild(waterlineRing)

        zPosition = 7
    }

    /// 枣核纺锤轮廓：最大直径在自上 `bulgeAt` 处，上下对称收尖的贝塞尔腰身。
    /// 局部坐标：顶部 y=0，底部 y=-bodyLength，鼓包 y=-bodyLength·bulgeAt。
    private func jujubePath(bodyLength: CGFloat, maxDiameter: CGFloat, bulgeAt: CGFloat) -> UIBezierPath {
        let w = maxDiameter / 2
        let bulgeY = -bodyLength * bulgeAt
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addCurve(
            to: CGPoint(x: w, y: bulgeY),
            controlPoint1: CGPoint(x: w * 0.9, y: -bodyLength * 0.12),
            controlPoint2: CGPoint(x: w, y: bulgeY + bodyLength * 0.16)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: -bodyLength),
            controlPoint1: CGPoint(x: w, y: bulgeY - bodyLength * 0.16),
            controlPoint2: CGPoint(x: w * 0.9, y: -bodyLength + bodyLength * 0.12)
        )
        path.addCurve(
            to: CGPoint(x: -w, y: bulgeY),
            controlPoint1: CGPoint(x: -w * 0.9, y: -bodyLength + bodyLength * 0.12),
            controlPoint2: CGPoint(x: -w, y: bulgeY - bodyLength * 0.16)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: 0),
            controlPoint1: CGPoint(x: -w, y: bulgeY + bodyLength * 0.16),
            controlPoint2: CGPoint(x: -w * 0.9, y: -bodyLength * 0.12)
        )
        path.close()
        return path
    }
}
