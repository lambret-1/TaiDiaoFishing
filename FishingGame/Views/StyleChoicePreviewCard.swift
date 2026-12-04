import SwiftUI
import SceneKit
import SpriteKit
import UIKit

/// 首启风格选择页的预览快照加载器。
///
/// 跨工作流契约：3D 帧由 `Scene3DBuilder` / `Scene3DSnapshots`（合并后到位）提供；
/// 任一环节失败都返回 nil，卡片退化为符号占位，不白屏、不崩溃。
enum StylePreviewSnapshot {

    /// 3D 沉浸卡：真实渲染一帧 day / 中画质静态预览。
    static func make3D() -> UIImage? {
        let scene = Scene3DBuilder.makeScene(lighting: .day, quality: .medium)
        return Scene3DSnapshots.render(
            scene: scene,
            size: CGSize(width: 320, height: 400),
            scale: UIScreen.main.scale
        )
    }

    /// 2D 经典卡：离屏 SKView 渲染一次 `FishingScene` 静态帧（暂停、只取一帧层级快照后即释放）。
    static func make2D() -> UIImage? {
        let viewModel = GameViewModel(difficulty: .standard)
        let scene = FishingScene(viewModel: viewModel)
        scene.scaleMode = .resizeFill

        let skView = SKView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        skView.isPaused = true
        skView.presentScene(scene)
        skView.layoutIfNeeded()

        let renderer = UIGraphicsImageRenderer(size: skView.bounds.size)
        return renderer.image { _ in
            skView.drawHierarchy(in: skView.bounds, afterScreenUpdates: true)
        }
    }
}

/// 风格选择卡：上部预览视口（静态帧 / 符号兜底），下部标题 + 一句话说明 + 选中描边。
struct StyleChoicePreviewCard: View {

    let mode: RendererMode
    let title: String
    let subtitle: String
    let image: UIImage?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                previewLayer
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(DS.Typography.rounded(16, weight: .semibold))
                        .foregroundStyle(DS.Palette.inkLight.swiftUI)
                    Text(subtitle)
                        .font(DS.Typography.rounded(12))
                        .foregroundStyle(DS.Palette.inkDim.swiftUI)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(DS.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.Palette.surface.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.md)
                    .strokeBorder(isSelected ? DS.Palette.accent.swiftUI : .clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityElement(children: .combine)
    }

    private var previewLayer: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: mode == .scene3d ? "cube" : "fish")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 180, maxHeight: 220)
        .clipped()
        .background(DS.Palette.surfaceAlt.swiftUI)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
    }
}
