import SpriteKit
import UIKit

/// 岸线与场景配套层（T-P1-01，会五决议 4.2）：
/// 芦苇 / 荷叶 / 泥岸带 / 水面漂浮物，全部程序化绘制、零素材。
/// 红线：漂周 ±30pt 竖带零装饰（会七兜底）；杂物 alpha ≤0.50；总面积 ≤15%。
final class ShorelineNode: SKNode {

    private var debrisNodes: [SKShapeNode] = []
    private var debrisVelocities: [Double] = []
    private var sceneWidth: CGFloat = 0

    override init() {
        super.init()
        zPosition = 1
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// 场景 layout 时一次性搭建静态部分（芦苇/荷叶/泥岸）
    func build(width: CGFloat, waterY: CGFloat, floatBaseX: CGFloat) {
        removeAllChildren()
        debrisNodes.removeAll()
        debrisVelocities.removeAll()
        sceneWidth = width
        let clearance = VisualSpec.Shore.floatClearancePt

        // 泥岸带：水线上沿横带（会五 4.2：高 10pt，y∈[waterY+8, waterY+18]）
        let mudBank = SKShapeNode(rect: CGRect(x: 0, y: waterY + 8, width: width, height: VisualSpec.Shore.mudBankHeightPt))
        mudBank.fillColor = VisualSpec.Shore.mudBankColor
        mudBank.strokeColor = .clear
        mudBank.zPosition = 0
        addChild(mudBank)

        // 芦苇：两侧各 2–3 枝，静态直立（不做摇摆动画，避免被误读为漂相）
        for side in 0..<2 {
            let count = Int.random(in: VisualSpec.Shore.reedPerSide)
            for index in 0..<count {
                let height = CGFloat.random(in: VisualSpec.Shore.reedHeight)
                let x: CGFloat = side == 0
                    ? CGFloat.random(in: 8...(width * 0.24))
                    : width - CGFloat.random(in: 8...(width * 0.24))
                let reed = SKShapeNode(rectOf: CGSize(width: VisualSpec.Shore.reedWidthPt, height: height))
                reed.fillColor = VisualSpec.Shore.reedColor
                reed.strokeColor = .clear
                reed.position = CGPoint(x: x, y: waterY + 10 + height / 2)
                reed.zRotation = CGFloat.random(in: -0.06...0.06)
                reed.zPosition = 1
                addChild(reed)
            }
        }

        // 荷叶：1–2 片，避开漂周 ±30pt
        let lotusCount = Int.random(in: VisualSpec.Shore.lotusCount)
        for _ in 0..<lotusCount {
            var x: CGFloat = 0
            var attempts = 0
            repeat {
                x = CGFloat.random(in: width * 0.15...width * 0.85)
                attempts += 1
            } while abs(x - floatBaseX) < clearance && attempts < 8
            let lotus = SKShapeNode(ellipseOf: VisualSpec.Shore.lotusSize)
            lotus.fillColor = VisualSpec.Shore.lotusColor
            lotus.strokeColor = .clear
            lotus.position = CGPoint(x: x, y: waterY - CGFloat.random(in: 14...26))
            lotus.zPosition = 2
            addChild(lotus)
        }

        // 水面漂浮物：≤3 片碎屑，随表层漂移（每帧由场景推进）
        let debrisCount = Int.random(in: 1...VisualSpec.Shore.debrisMax)
        for _ in 0..<debrisCount {
            let node = SKShapeNode(ellipseOf: CGSize(
                width: CGFloat.random(in: VisualSpec.Shore.debrisRadius) * 2.4,
                height: CGFloat.random(in: VisualSpec.Shore.debrisRadius)
            ))
            node.fillColor = VisualSpec.Shore.debrisColor
            node.strokeColor = .clear
            node.position = CGPoint(x: CGFloat.random(in: 0...width), y: waterY - CGFloat.random(in: 10...40))
            node.zPosition = 2
            debrisNodes.append(node)
            debrisVelocities.append(Double.random(in: VisualSpec.Shore.debrisDriftSpeed) * (Bool.random() ? 1 : -1))
            addChild(node)
        }
    }

    /// 场景每帧：碎屑漂移 + 漂周 ±30pt 避让（进入竖带即隐藏，出带恢复）
    func step(dt: Double, floatX: CGFloat) {
        let clearance = VisualSpec.Shore.floatClearancePt
        for (index, node) in debrisNodes.enumerated() {
            let v = debrisVelocities[index]
            var x = node.position.x + CGFloat(v * dt)
            if x < 0 { x = sceneWidth }
            if x > sceneWidth { x = 0 }
            node.position.x = x
            node.alpha = abs(x - floatX) < clearance ? 0 : 1
        }
    }
}
