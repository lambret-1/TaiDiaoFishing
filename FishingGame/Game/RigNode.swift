import SpriteKit
import UIKit

/// 线组配件节点（V-01 米制尺寸：主线 0.10–0.20mm、子线 0.06–0.14mm、漂座 12mm、
/// 铅皮座 10mm、八字环 5mm、袖钩 钩门 4mm、搓饵 8mm），细小件有最小可见像素下限。
/// 节点原点为浮漂水线位置；场景每帧喂入浮漂当前位置即可。
/// 纵向「水深」距离按屏幕约束压缩呈现（见 docs/PROPORTION-TABLE.md §3），物体尺寸不压缩。
final class RigNode: SKNode {

    private struct Metrics {
        let mainLine: CGFloat
        let subLine: CGFloat
        let beanRadius: CGFloat
        let seatHeight: CGFloat
        let seatWidth: CGFloat
        let sinkerHeight: CGFloat
        let sinkerWidth: CGFloat
        let swivelRadius: CGFloat
        let baitRadius: CGFloat
        let hookGape: CGFloat
        let hookEyeOffset: CGFloat
        let hookLine: CGFloat
        /// 铅皮座 / 八字环纵向间距（屏幕约束下的压缩呈现）
        let sinkerGap: CGFloat
        let swivelGap: CGFloat
    }

    private let m: Metrics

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

    init(scale: ScaleModel) {
        let table = scale.table
        self.m = Metrics(
            mainLine: scale.linePt(mm: table.line.mainRepresentativeMm),
            subLine: scale.linePt(mm: table.line.subRepresentativeMm),
            beanRadius: Swift.max(1.2, scale.pt(mm: 1.6)),
            seatHeight: Swift.max(7, scale.pt(mm: 12)),
            seatWidth: Swift.max(2, scale.pt(mm: 2.4)),
            sinkerHeight: Swift.max(5, scale.pt(mm: 10)),
            sinkerWidth: Swift.max(2.4, scale.pt(mm: 6)),
            swivelRadius: Swift.max(1.6, scale.pt(mm: 2.5)),
            baitRadius: Swift.max(3.2, scale.pt(mm: 4)),
            hookGape: Swift.max(3.2, scale.pt(mm: 4)),
            hookEyeOffset: Swift.max(7, scale.pt(mm: 9)),
            hookLine: Swift.max(1, scale.linePt(mm: 0.6)),
            sinkerGap: Swift.max(14, scale.pt(mm: 26)),
            swivelGap: Swift.max(8, scale.pt(mm: 14))
        )
        super.init()
        build()
    }

    override init() {
        self.m = Metrics(
            mainLine: 1.2, subLine: 1.0, beanRadius: 1.4, seatHeight: 8, seatWidth: 2.4,
            sinkerHeight: 6, sinkerWidth: 3.2, swivelRadius: 2, baitRadius: 3.6,
            hookGape: 3.4, hookEyeOffset: 7.5, hookLine: 1, sinkerGap: 18, swivelGap: 10
        )
        super.init()
        build()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// 场景每帧：喂入浮漂位置与饵咬钩形变（0–1）
    func update(floatAt point: CGPoint, baitY: CGFloat, baitX: CGFloat, biteAmount: Double) {
        baitDeform = biteAmount

        // 漂座 → 铅皮座 → 八字环（垂直）
        let seatTop = point.y + 4
        let seatY = seatTop - m.seatHeight
        let sinkerY = seatY - m.sinkerGap
        let swivelY = sinkerY - m.sinkerHeight - m.swivelGap
        let baitPos = CGPoint(x: baitX, y: baitY)

        let mainPath = UIBezierPath()
        mainPath.move(to: CGPoint(x: point.x, y: seatY))
        mainPath.addLine(to: CGPoint(x: point.x, y: sinkerY + m.sinkerHeight))
        mainPath.addLine(to: CGPoint(x: point.x, y: swivelY))
        mainLine.path = mainPath.cgPath
        mainLine.lineWidth = m.mainLine

        floatSeat.position = CGPoint(x: point.x, y: seatY + m.seatHeight / 2)
        beanTop.position = CGPoint(x: point.x, y: seatY + m.seatHeight + m.beanRadius * 2)
        beanBottom.position = CGPoint(x: point.x, y: seatY - m.beanRadius * 2)
        sinker.position = CGPoint(x: point.x, y: sinkerY)
        swivel.position = CGPoint(x: point.x, y: swivelY)

        // 钩眼：饵（钩弯）上方 eyeOffset 处；钩组原点即钩眼
        let eyePos = CGPoint(x: baitPos.x, y: baitPos.y + m.hookEyeOffset)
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
        subLine.lineWidth = m.subLine

        // 咬钩：钩绕钩眼旋转开门（±12°，方向随饵偏置）并加亮，钩门清晰可见
        let bite = min(1, max(0, baitDeform))
        let biteSign: CGFloat = baitX >= point.x ? 1 : -1
        hookGroup.zRotation = biteSign * CGFloat(bite) * VisualSpec.Rig.hookBiteAngle
        let hookAlpha = VisualSpec.Rig.hookAlpha
            + (VisualSpec.Rig.hookBiteAlpha - VisualSpec.Rig.hookAlpha) * CGFloat(bite)
        let hookColor = UIColor(white: 0.88, alpha: hookAlpha)
        hookBody.strokeColor = hookColor
        hookEye.strokeColor = hookColor

        // 饵：挂在钩弯，随咬钩逐渐变小（被吸食）
        let eaten = CGFloat(baitDeform)
        bait.position = baitPos
        bait.setScale(max(0.4, 1 - eaten * 0.6))
        bait.alpha = max(0.5, 1 - eaten * 0.4)

        // 鱼嘴吸附点：饵中心偏钩尖侧（钩尖朝 +x）
        hookMouthAnchor = CGPoint(x: baitPos.x + m.hookGape / 2, y: baitPos.y)
    }

    private func build() {
        mainLine = SKShapeNode()
        mainLine.strokeColor = UIColor(white: 0.95, alpha: 0.42)
        mainLine.zPosition = 5
        subLine = SKShapeNode()
        subLine.strokeColor = UIColor(white: 0.95, alpha: 0.34)
        subLine.zPosition = 5

        floatSeat = SKShapeNode(rectOf: CGSize(width: m.seatWidth, height: m.seatHeight))
        floatSeat.fillColor = UIColor(red: 0.15, green: 0.12, blue: 0.10, alpha: 1)
        floatSeat.strokeColor = .clear
        floatSeat.zPosition = 5

        beanTop = bean()
        beanBottom = bean()
        beanTop.zPosition = 6
        beanBottom.zPosition = 6

        sinker = SKShapeNode(rectOf: CGSize(width: m.sinkerWidth, height: m.sinkerHeight))
        sinker.fillColor = UIColor(red: 0.42, green: 0.44, blue: 0.48, alpha: 1)
        sinker.strokeColor = .clear
        sinker.zPosition = 5

        swivel = SKShapeNode(circleOfRadius: m.swivelRadius)
        swivel.fillColor = .clear
        swivel.strokeColor = UIColor(red: 0.62, green: 0.62, blue: 0.66, alpha: 1)
        swivel.lineWidth = 1.2
        swivel.zPosition = 5

        // 钩组：钩眼小环 + 钩体路径（钩眼在局部原点）
        hookGroup = SKNode()
        hookEye = SKShapeNode(circleOfRadius: Swift.max(1.2, m.hookGape * 0.34))
        hookEye.fillColor = .clear
        hookEye.lineWidth = m.hookLine
        hookBody = SKShapeNode(path: hookPath().cgPath)
        hookBody.fillColor = .clear
        hookBody.lineWidth = m.hookLine
        hookBody.zPosition = 6
        hookGroup.addChild(hookEye)
        hookGroup.addChild(hookBody)

        bait = SKShapeNode(ellipseOf: CGSize(width: m.baitRadius * 2, height: m.baitRadius * 1.6))
        bait.fillColor = UIColor(red: 0.62, green: 0.44, blue: 0.18, alpha: 0.95)
        bait.strokeColor = .clear
        bait.zPosition = 5

        [mainLine, subLine, floatSeat, beanTop, beanBottom, sinker, swivel, hookGroup, bait].forEach {
            addChild($0)
        }
    }

    /// 钩体局部路径：钩眼(0,0) → 钩柄垂直下伸 → 钩弯半圆弧 → 钩尖上翘 → 倒刺小 notch。
    private func hookPath() -> UIBezierPath {
        let shankLen = m.hookEyeOffset * 0.92
        let g = m.hookGape / 2
        let pointRise = m.hookGape * 1.35
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: 0, y: -shankLen))
        path.addArc(
            withCenter: CGPoint(x: g, y: -shankLen),
            radius: g,
            startAngle: .pi,
            endAngle: 0,
            clockwise: false
        )
        path.addLine(to: CGPoint(x: g, y: -shankLen + pointRise * 0.55))
        // 倒刺：外张小 notch 后回钩条
        path.addLine(to: CGPoint(x: g + g * 0.28, y: -shankLen + pointRise * 0.44))
        path.addLine(to: CGPoint(x: g, y: -shankLen + pointRise * 0.36))
        path.addLine(to: CGPoint(x: g, y: -shankLen + pointRise))
        path.addLine(to: CGPoint(x: g - g * 0.22, y: -shankLen + pointRise * 1.06))
        return path
    }

    private func bean() -> SKShapeNode {
        let node = SKShapeNode(circleOfRadius: m.beanRadius)
        node.fillColor = UIColor(red: 0.35, green: 0.08, blue: 0.08, alpha: 1)
        node.strokeColor = .clear
        return node
    }
}
