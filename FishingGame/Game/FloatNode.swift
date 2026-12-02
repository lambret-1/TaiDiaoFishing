import SpriteKit
import UIKit

/// 枣核型纳米浮漂（T-P0-02）：会五决议逐条材质常量。
/// - 枣核轮廓：三次贝塞尔腰身，最大直径在 40% 处
/// - 漆面高光：左侧竖向高光带（specularStrength/width）
/// - 漂尾 7 目红黑荧光尾（自发光亮度 +18%）
/// - 水膜/表面张力：水线处高光环（由场景按吃水位置摆放）
/// - 水下段折射偏移：脚与水线下漂身加视差偏移（由场景分层位移）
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
        let body = spec.bodyBaseColor
        let bulge = eyeUnit * spec.bodyBulgeRatio
        let tailLength = eyeUnit * CGFloat(spec.eyeSegments)
        let bodyLength = eyeUnit * 2.2
        let footLength = eyeUnit * 1.5
        totalHeight = footLength + bodyLength + tailLength + 6

        // ---- 水下组：漂脚 + 漂身下段 ----
        let foot = SKShapeNode(rectOf: CGSize(width: 2, height: footLength))
        foot.fillColor = UIColor(white: 0.08, alpha: 0.9)
        foot.strokeColor = .clear
        foot.position = CGPoint(x: 0, y: -footLength / 2 - 2)
        submergedGroup.addChild(foot)

        let bodyPath = jujubePath(width: bulge * 2, length: bodyLength, bulgeAt: spec.bodyBulgePosition)
        let lowerBody = SKShapeNode(path: bodyPath.cgPath)
        lowerBody.fillColor = VisualColor.ui(body, alpha: 0.92)
        lowerBody.strokeColor = .clear
        lowerBody.position = CGPoint(x: 0, y: -bodyLength * (1 - spec.bodyBulgePosition))
        submergedGroup.addChild(lowerBody)
        addChild(submergedGroup)

        // ---- 水面组：漂身上段 ----
        let upperBody = SKShapeNode(path: bodyPath.cgPath)
        upperBody.fillColor = VisualColor.ui(body)
        upperBody.strokeColor = .clear
        upperBody.position = CGPoint(x: 0, y: -bodyLength * (1 - spec.bodyBulgePosition))
        surfaceGroup.addChild(upperBody)

        // 漆面高光带（左侧竖向缎面高光）
        let specular = SKShapeNode(rectOf: CGSize(width: bulge * 2 * spec.bodySpecularWidth, height: bodyLength * 0.8))
        specular.fillColor = UIColor(white: 1, alpha: spec.bodySpecularStrength * 0.5)
        specular.strokeColor = .clear
        specular.position = CGPoint(x: -bulge * 0.55, y: -bodyLength * 0.1)
        surfaceGroup.addChild(specular)

        addChild(surfaceGroup)

        // ---- 漂尾组：7 目荧光红黑 ----
        for index in 0..<spec.eyeSegments {
            let isRed = index % 2 == 0
            let segment = SKShapeNode(rectOf: CGSize(width: 3.5, height: eyeUnit))
            segment.fillColor = isRed ? VisualColor.ui(spec.eyeRed) : VisualColor.ui(spec.eyeBlack)
            segment.strokeColor = .clear
            segment.position = CGPoint(x: 0, y: CGFloat(index) * eyeUnit + eyeUnit / 2 + 2)
            // 荧光自发光：红色目格叠加亮描边
            if isRed {
                segment.strokeColor = VisualColor.ui(0xFFFFFF, alpha: spec.tailGlowBoost)
                segment.lineWidth = 1
            }
            tailGroup.addChild(segment)
        }
        let cap = SKShapeNode(circleOfRadius: 2.4)
        cap.fillColor = VisualColor.ui(spec.eyeRed)
        cap.strokeColor = .clear
        cap.position = CGPoint(x: 0, y: CGFloat(spec.eyeSegments) * eyeUnit + 4)
        tailGroup.addChild(cap)
        addChild(tailGroup)

        // ---- 水线张力环（场景按吃水位置摆放）----
        waterlineRing = SKShapeNode(ellipseOf: CGSize(width: bulge * 2 + 3, height: 3.5))
        waterlineRing.fillColor = .clear
        waterlineRing.strokeColor = UIColor(white: 1, alpha: spec.waterlineRingAlpha)
        waterlineRing.lineWidth = 1.2
        waterlineRing.zPosition = 1
        addChild(waterlineRing)

        zPosition = 7
    }

    /// 枣核腰身：上下收尖、中部鼓起的贝塞尔轮廓
    private func jujubePath(width: CGFloat, length: CGFloat, bulgeAt: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        let w = width / 2
        let bulgeY = -length * (1 - bulgeAt)   // 鼓起位置（原点在水线）
        path.move(to: CGPoint(x: 0, y: length / 2))
        path.addCurve(
            to: CGPoint(x: w, y: bulgeY),
            controlPoint1: CGPoint(x: w * 0.4, y: length / 2 - length * 0.18),
            controlPoint2: CGPoint(x: w, y: bulgeY + length * 0.22)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: -length / 2),
            controlPoint1: CGPoint(x: w, y: bulgeY - length * 0.22),
            controlPoint2: CGPoint(x: w * 0.4, y: -length / 2 + length * 0.18)
        )
        path.addCurve(
            to: CGPoint(x: -w, y: bulgeY),
            controlPoint1: CGPoint(x: -w * 0.4, y: -length / 2 + length * 0.18),
            controlPoint2: CGPoint(x: -w, y: bulgeY - length * 0.22)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: length / 2),
            controlPoint1: CGPoint(x: -w, y: bulgeY + length * 0.22),
            controlPoint2: CGPoint(x: -w * 0.4, y: length / 2 - length * 0.18)
        )
        path.close()
        return path
    }
}
