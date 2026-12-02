import SpriteKit
import UIKit

/// 线组配件节点（T-P0-02）：主线/子线/太空豆/漂座/铅皮座/八字环/搓饵。
/// 节点原点为浮漂水线位置；场景每帧喂入浮漂当前位置即可。
final class RigNode: SKNode {

    private var mainLine: SKShapeNode!
    private var subLine: SKShapeNode!
    private var floatSeat: SKShapeNode!
    private var beanTop: SKShapeNode!
    private var beanBottom: SKShapeNode!
    private var sinker: SKShapeNode!
    private var swivel: SKShapeNode!
    private var bait: SKShapeNode!
    private var baitDeform: Double = 0

    override init() {
        super.init()
        build()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// 场景每帧：喂入浮漂位置与饵咬钩形变（0–1）
    func update(floatAt point: CGPoint, baitY: CGFloat, baitX: CGFloat, biteAmount: Double) {
        baitDeform = biteAmount
        let rig = VisualSpec.Rig.self

        // 主线：漂座 → 铅皮座 → 八字环（垂直）
        let seatTop = point.y - VisualSpec.Float.waterlineRingAlpha + 4 // 视觉锚
        let seatY = seatTop - rig.floatSeatHeight
        let sinkerY = seatY - 22
        let swivelY = sinkerY - rig.sinkerHeight - 8
        let baitPos = CGPoint(x: baitX, y: baitY)

        let mainPath = UIBezierPath()
        mainPath.move(to: CGPoint(x: point.x, y: seatY))
        mainPath.addLine(to: CGPoint(x: point.x, y: sinkerY + rig.sinkerHeight))
        mainPath.addLine(to: CGPoint(x: point.x, y: swivelY))
        mainLine.path = mainPath.cgPath
        mainLine.lineWidth = rig.mainLinePt
        floatSeat.position = CGPoint(x: point.x, y: seatY + rig.floatSeatHeight / 2)
        beanTop.position = CGPoint(x: point.x, y: seatY + rig.floatSeatHeight + 5)
        beanBottom.position = CGPoint(x: point.x, y: seatY - 5)
        sinker.position = CGPoint(x: point.x, y: sinkerY)
        swivel.position = CGPoint(x: point.x, y: swivelY)

        // 子线：八字环 → 饵（8 字双钩简化为单钩主线，粗细差异可见）
        let subPath = UIBezierPath()
        subPath.move(to: CGPoint(x: point.x, y: swivelY))
        subPath.addQuadCurve(
            to: baitPos,
            controlPoint: CGPoint(x: point.x + 6, y: (swivelY + baitPos.y) / 2)
        )
        subLine.path = subPath.cgPath
        subLine.lineWidth = rig.subLinePt

        // 饵：搓饵随咬钩逐渐变小（被吸食）
        let eaten = CGFloat(biteDeform)
        bait.position = baitPos
        bait.setScale(max(0.4, 1 - eaten * 0.6))
        bait.alpha = max(0.5, 1 - eaten * 0.4)
    }

    private func build() {
        let rig = VisualSpec.Rig.self
        mainLine = SKShapeNode()
        mainLine.strokeColor = UIColor(white: 0.95, alpha: 0.4)
        mainLine.zPosition = 5
        subLine = SKShapeNode()
        subLine.strokeColor = UIColor(white: 0.95, alpha: 0.32)
        subLine.zPosition = 5

        floatSeat = SKShapeNode(rectOf: CGSize(width: 3, height: rig.floatSeatHeight))
        floatSeat.fillColor = UIColor(red: 0.15, green: 0.12, blue: 0.10, alpha: 1)
        floatSeat.strokeColor = .clear
        floatSeat.zPosition = 5

        beanTop = bean()
        beanBottom = bean()
        beanTop.zPosition = 6
        beanBottom.zPosition = 6

        sinker = SKShapeNode(rectOf: CGSize(width: rig.sinkerWidth, height: rig.sinkerHeight))
        sinker.fillColor = UIColor(red: 0.42, green: 0.44, blue: 0.48, alpha: 1)
        sinker.strokeColor = .clear
        sinker.zPosition = 5

        swivel = SKShapeNode(circleOfRadius: rig.swivelRadius)
        swivel.fillColor = .clear
        swivel.strokeColor = UIColor(red: 0.62, green: 0.62, blue: 0.66, alpha: 1)
        swivel.lineWidth = 1.2
        swivel.zPosition = 5

        bait = SKShapeNode(ellipseOf: CGSize(width: rig.baitRadius * 2, height: rig.baitRadius * 1.6))
        bait.fillColor = UIColor(red: 0.62, green: 0.44, blue: 0.18, alpha: 0.95)
        bait.strokeColor = .clear
        bait.zPosition = 5

        [mainLine, subLine, floatSeat, beanTop, beanBottom, sinker, swivel, bait].forEach { addChild($0) }
    }

    private func bean() -> SKShapeNode {
        let node = SKShapeNode(circleOfRadius: VisualSpec.Rig.spaceBeanRadius)
        node.fillColor = UIColor(red: 0.35, green: 0.08, blue: 0.08, alpha: 1)
        node.strokeColor = .clear
        return node
    }
}
