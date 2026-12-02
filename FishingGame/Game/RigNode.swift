import SpriteKit
import UIKit

/// 线组配件节点（议题一 P0 鱼钩链路）：主线/子线/太空豆/漂座/铅皮座/八字环/鱼钩/搓饵。
/// 节点原点为浮漂水线位置；场景每帧喂入浮漂当前位置即可。
/// 子线末端接钩眼，钩柄垂直下伸，钩弯在饵团位置，钩尖上翘指向饵团、带小倒刺；
/// 饵挂在钩弯处。咬钩瞬间钩绕钩眼旋转开门并加亮。
final class RigNode: SKNode {

    private var mainLine: SKShapeNode!
    private var subLine: SKShapeNode!
    private var floatSeat: SKShapeNode!
    private var beanTop: SKShapeNode!
    private var beanBottom: SKShapeNode!
    private var sinker: SKShapeNode!
    private var swivel: SKShapeNode!
    private var bait: SKShapeNode!
    private var hookGroup: SKNode!
    private var hookEye: SKShapeNode!
    private var hookBody: SKShapeNode!

    private var baitDeform: Double = 0

    /// 鱼嘴吸附点（饵团中心偏钩尖侧），供场景对齐鱼嘴
    private(set) var hookMouthAnchor: CGPoint = .zero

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

        // 钩眼：饵（钩弯）上方 eyeOffset 处；钩组原点即钩眼
        let eyePos = CGPoint(x: baitPos.x, y: baitPos.y + rig.hookEyeOffsetPt)
        hookGroup.position = eyePos

        // 子线：八字环 → 钩眼；咬钩瞬间绷直（控制点向钩眼收拢）
        let straighten = min(1, max(0, baitDeform))
        let subPath = UIBezierPath()
        subPath.move(to: CGPoint(x: point.x, y: swivelY))
        let ctrlX = point.x + (1 - straighten) * 6
        subPath.addQuadCurve(
            to: eyePos,
            controlPoint: CGPoint(x: ctrlX, y: (swivelY + eyePos.y) / 2)
        )
        subLine.path = subPath.cgPath
        subLine.lineWidth = rig.subLinePt

        // 咬钩：钩绕钩眼旋转开门（±12°，方向随饵偏置）并加亮，钩门清晰可见
        let bite = min(1, max(0, baitDeform))
        let biteSign: CGFloat = baitX >= point.x ? 1 : -1
        hookGroup.zRotation = biteSign * CGFloat(bite) * rig.hookBiteAngle
        let hookAlpha = rig.hookAlpha + (rig.hookBiteAlpha - rig.hookAlpha) * bite
        let hookColor = UIColor(white: 0.88, alpha: hookAlpha)
        hookBody.strokeColor = hookColor
        hookEye.strokeColor = hookColor

        // 饵：挂在钩弯，随咬钩逐渐变小（被吸食）
        let eaten = CGFloat(baitDeform)
        bait.position = baitPos
        bait.setScale(max(0.4, 1 - eaten * 0.6))
        bait.alpha = max(0.5, 1 - eaten * 0.4)

        // 鱼嘴吸附点：饵中心偏钩尖侧（钩尖朝 +x）
        hookMouthAnchor = CGPoint(x: baitPos.x + rig.hookGapePt / 2, y: baitPos.y)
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

        // 钩组：钩眼小环 + 钩体路径（钩眼在局部原点）
        hookGroup = SKNode()
        hookEye = SKShapeNode(circleOfRadius: 1.4)
        hookEye.fillColor = .clear
        hookEye.lineWidth = rig.hookLinePt
        hookBody = SKShapeNode(path: hookPath().cgPath)
        hookBody.fillColor = .clear
        hookBody.lineWidth = rig.hookLinePt
        hookBody.zPosition = 6
        hookGroup.addChild(hookEye)
        hookGroup.addChild(hookBody)

        bait = SKShapeNode(ellipseOf: CGSize(width: rig.baitRadius * 2, height: rig.baitRadius * 1.6))
        bait.fillColor = UIColor(red: 0.62, green: 0.44, blue: 0.18, alpha: 0.95)
        bait.strokeColor = .clear
        bait.zPosition = 5

        [mainLine, subLine, floatSeat, beanTop, beanBottom, sinker, swivel, hookGroup, bait].forEach { addChild($0) }
    }

    /// 钩体局部路径：钩眼(0,0) → 钩柄垂直下伸 → 钩弯半圆弧 → 钩尖上翘 → 倒刺小 notch。
    private func hookPath() -> UIBezierPath {
        let rig = VisualSpec.Rig.self
        let shankLen = rig.hookEyeOffsetPt
        let g = rig.hookGapePt / 2
        let pointRise: CGFloat = 6.5
        let path = UIBezierPath()
        // 钩柄
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: 0, y: -shankLen))
        // 钩弯：下半圆弧（钩门开口朝上）
        path.addArc(
            withCenter: CGPoint(x: g, y: -shankLen),
            radius: g,
            startAngle: .pi,
            endAngle: 0,
            clockwise: false
        )
        // 钩尖侧上翘
        path.addLine(to: CGPoint(x: g, y: -shankLen + 4.5))
        // 倒刺：外张小 notch 后回钩条
        path.addLine(to: CGPoint(x: g + 0.9, y: -shankLen + 3.6))
        path.addLine(to: CGPoint(x: g, y: -shankLen + 3.0))
        path.addLine(to: CGPoint(x: g, y: -shankLen + pointRise))
        // 钩尖内收
        path.addLine(to: CGPoint(x: g - 0.8, y: -shankLen + pointRise + 0.6))
        return path
    }

    private func bean() -> SKShapeNode {
        let node = SKShapeNode(circleOfRadius: VisualSpec.Rig.spaceBeanRadius)
        node.fillColor = UIColor(red: 0.35, green: 0.08, blue: 0.08, alpha: 1)
        node.strokeColor = .clear
        return node
    }
}
