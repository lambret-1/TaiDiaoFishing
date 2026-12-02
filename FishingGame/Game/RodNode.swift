import SpriteKit
import UIKit

/// 鱼竿（V-01 比例统一）：真实竿长 3.6–5.4m（默认 4.5m），竿先径 4mm、元径 18mm。
/// 屏幕只能容纳竿稍一段，因此按 1:1 米制画出「右下入画 → 竿稍指向浮漂」的锥形竿身，
/// 长度换算用同一 PPU，不做独立缩放。
final class RodNode: SKNode {

    private let buttDiameter: CGFloat
    private let tipDiameter: CGFloat
    private let rodLengthPt: CGFloat
    private let rod = SKShapeNode()

    init(scale: ScaleModel) {
        let table = scale.table.rod
        self.buttDiameter = scale.pt(meters: table.buttDiameterM)
        self.tipDiameter = Swift.max(1.2, scale.pt(meters: table.tipDiameterM))
        self.rodLengthPt = scale.pt(meters: table.lengthM)
        super.init()
        rod.fillColor = UIColor(red: 0.11, green: 0.10, blue: 0.11, alpha: 0.55)
        rod.strokeColor = UIColor(white: 0.82, alpha: 0.22)
        rod.lineWidth = 0.6
        rod.zPosition = 5
        addChild(rod)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// 可视竿长（pt）：4.5m 竿在 600 PPU 下为 2700pt，远超屏宽，仅画入画段
    var visibleLengthPt: CGFloat { rodLengthPt }

    /// 布局：从屏幕右下角外侧起笔，竿稍落在浮漂右上方
    func layout(size: CGSize, tip: CGPoint) {
        guard size.width > 0, size.height > 0 else { return }
        let start = CGPoint(x: size.width + 24, y: -36)
        let dx = tip.x - start.x
        let dy = tip.y - start.y
        let length = Swift.max(1, sqrt(dx * dx + dy * dy))

        // 单位法向量，用于做锥形（根部粗、竿稍细）
        let nx = -dy / length
        let ny = dx / length
        let butt = Swift.min(buttDiameter, length * 0.12) / 2
        let tipW = tipDiameter / 2

        let path = CGMutablePath()
        path.move(to: CGPoint(x: start.x + nx * butt, y: start.y + ny * butt))
        path.addLine(to: CGPoint(x: tip.x + nx * tipW, y: tip.y + ny * tipW))
        path.addLine(to: CGPoint(x: tip.x - nx * tipW, y: tip.y - ny * tipW))
        path.addLine(to: CGPoint(x: start.x - nx * butt, y: start.y - ny * butt))
        path.closeSubpath()
        rod.path = path

        // 竿稍一小段高光（细，不抢漂）
        rod.alpha = 0.9
    }

    /// 提竿瞬间竿稍抖动（V-04 即时反馈，<50ms 出动作）
    func snap() {
        rod.removeAllActions()
        let up = SKAction.rotate(byAngle: 0.012, duration: 0.04)
        let back = SKAction.rotate(byAngle: -0.012, duration: 0.10)
        rod.run(SKAction.sequence([up, back]))
    }
}
