import SpriteKit
import UIKit

/// 枣核型纳米浮漂（议题二 P0 造型整改）：
/// - 三段比例：漂身 0.34 : 漂尾 0.38 : 漂脚 0.28（占全长）
/// - 枣核纺锤轮廓：最大直径在漂身自上 40% 处，上下对称收尖
/// - 漂脚：近黑细圆脚，轻微收锥；漂尾 7 目红黑交替（自下而上红起）
/// - 漆面高光 / 水线张力环 / 水下段折射视差 / 三组分层结构保留
final class FloatNode: SKNode {

    private(set) var eyeUnit: CGFloat

    // 分层（水下段独立节点供折射偏移）
    private(set) var submergedGroup = SKNode()
    private(set) var surfaceGroup = SKNode()
    private(set) var tailGroup = SKNode()
    private(set) var waterlineRing: SKShapeNode!

    /// 总高（pt），供场景计算吃水
    private(set) var totalHeight: CGFloat = 0

    init(eyeUnit: CGFloat) {
        self.eyeUnit = eyeUnit
        super.init()
        build()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// 场景每帧调用：水下段折射视差偏移（VisualSpec.Float.submergedParallaxEyes 目）
    func applyParallax(offsetEyes: CGFloat) {
        let shift = offsetEyes * VisualSpec.Float.submergedParallaxEyes * eyeUnit
        submergedGroup.position = CGPoint(x: shift, y: 0)
    }

    private func build() {
        let spec = VisualSpec.Float.self
        let e = eyeUnit

        // 三段比例：尾 = 7 目 × eyeUnit；全长 ≈ 尾/0.38；身/脚按比例
        let tailLength = e * CGFloat(spec.eyeSegments)
        let totalLength = tailLength / spec.tailLengthRatio
        let bodyLength = totalLength * spec.bodyLengthRatio
        let footLength = totalLength * spec.footLengthRatio
        let maxDiameter = spec.bodyMaxDiameterRatio * bodyLength
        totalHeight = tailLength + bodyLength + footLength

        // ---- 水下组：漂脚（近黑细圆脚，轻微收锥）----
        let footPath = UIBezierPath()
        let footTop = spec.footTopWidthPt / 2
        let footBottom = spec.footBottomWidthPt / 2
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

        // ---- 水面组：枣核漂身（单一路径，不再上下重复叠画）----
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
            rectOf: CGSize(width: maxDiameter * spec.bodySpecularWidth, height: bodyLength * 0.8)
        )
        specular.fillColor = UIColor(white: 1, alpha: spec.bodySpecularStrength * 0.5)
        specular.strokeColor = .clear
        specular.position = CGPoint(x: -maxDiameter * 0.28, y: -bodyLength * 0.45)
        surfaceGroup.addChild(specular)

        addChild(surfaceGroup)

        // ---- 漂尾组：7 目红黑交替（自下而上红起，红=奇数目）----
        for index in 0..<spec.eyeSegments {
            let isRed = index % 2 == 0
            let segment = SKShapeNode(rectOf: CGSize(width: 3.5, height: e))
            segment.fillColor = isRed ? VisualColor.ui(spec.eyeRed) : VisualColor.ui(spec.eyeBlack)
            segment.strokeColor = .clear
            segment.position = CGPoint(x: 0, y: CGFloat(index) * e + e / 2)
            // 荧光自发光：红色目格叠加白荧光描边
            if isRed {
                segment.strokeColor = VisualColor.ui(0xFFFFFF, alpha: spec.tailGlowBoost)
                segment.lineWidth = 1
            }
            tailGroup.addChild(segment)
        }
        let cap = SKShapeNode(circleOfRadius: 2.4)
        cap.fillColor = VisualColor.ui(spec.eyeRed)
        cap.strokeColor = .clear
        cap.position = CGPoint(x: 0, y: CGFloat(spec.eyeSegments) * e + 2)
        tailGroup.addChild(cap)
        addChild(tailGroup)

        // ---- 水线张力环（场景按吃水位置摆放）----
        waterlineRing = SKShapeNode(ellipseOf: CGSize(width: maxDiameter + 3, height: 3.5))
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
        // 右上
        path.addCurve(
            to: CGPoint(x: w, y: bulgeY),
            controlPoint1: CGPoint(x: w * 0.9, y: -bodyLength * 0.12),
            controlPoint2: CGPoint(x: w, y: bulgeY + bodyLength * 0.16)
        )
        // 右下
        path.addCurve(
            to: CGPoint(x: 0, y: -bodyLength),
            controlPoint1: CGPoint(x: w, y: bulgeY - bodyLength * 0.16),
            controlPoint2: CGPoint(x: w * 0.9, y: -bodyLength + bodyLength * 0.12)
        )
        // 左下
        path.addCurve(
            to: CGPoint(x: -w, y: bulgeY),
            controlPoint1: CGPoint(x: -w * 0.9, y: -bodyLength + bodyLength * 0.12),
            controlPoint2: CGPoint(x: -w, y: bulgeY - bodyLength * 0.16)
        )
        // 左上
        path.addCurve(
            to: CGPoint(x: 0, y: 0),
            controlPoint1: CGPoint(x: -w, y: bulgeY + bodyLength * 0.16),
            controlPoint2: CGPoint(x: -w * 0.9, y: -bodyLength * 0.12)
        )
        path.close()
        return path
    }
}
