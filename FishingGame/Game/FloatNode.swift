import SpriteKit
import UIKit

/// 立漂节点：漂脚（水下）+ 漂身（水线附近）+ 漂尾 6 目格（水上）。
/// 节点原点对齐水面线；目标位移由场景按 offsetEyes 换算后整体移动。
final class FloatNode: SKNode {

    private(set) var eyeUnit: CGFloat

    init(eyeUnit: CGFloat) {
        self.eyeUnit = eyeUnit
        super.init()
        build()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func build() {
        // 漂脚（水下）
        let foot = SKShapeNode(rectOf: CGSize(width: 2, height: eyeUnit * 2.6))
        foot.fillColor = UIColor(white: 0.08, alpha: 0.9)
        foot.strokeColor = .clear
        foot.position = CGPoint(x: 0, y: -eyeUnit * 1.3 - 12)
        addChild(foot)

        // 漂身（红，横跨水线）
        let bodyPath = UIBezierPath(
            roundedRect: CGRect(x: -7, y: -30, width: 14, height: 34),
            cornerRadius: 7
        )
        let body = SKShapeNode(path: bodyPath.cgPath)
        body.fillColor = SKColor(DS.Palette.floatRed.ui)
        body.strokeColor = .clear
        addChild(body)

        // 漂尾目格（水上，6 目，红黑相间）
        for index in 0..<6 {
            let segment = SKShapeNode(rectOf: CGSize(width: 3.5, height: eyeUnit))
            segment.fillColor = index % 2 == 0
                ? UIColor(red: 0.9, green: 0.2, blue: 0.25, alpha: 1)
                : UIColor(white: 0.12, alpha: 1)
            segment.strokeColor = .clear
            segment.position = CGPoint(x: 0, y: CGFloat(index) * eyeUnit + eyeUnit / 2 + 4)
            addChild(segment)
        }

        // 顶帽
        let cap = SKShapeNode(rectOf: CGSize(width: 5, height: 4))
        cap.fillColor = UIColor(white: 0.92, alpha: 1)
        cap.strokeColor = .clear
        cap.position = CGPoint(x: 0, y: 6 * eyeUnit + 8)
        addChild(cap)

        zPosition = 7
    }
}
