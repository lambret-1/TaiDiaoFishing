import SwiftUI
import UIKit

/// 首启「画面风格」选择页（独立全屏 fullScreenCover）：
/// 两张预览卡（2D 经典 / 3D 沉浸）+ 一句话差异说明 + 「随时可在设置切换」。
/// 默认高亮 3D，2D 可直接选择，不强制；左上返回按钮 + 左缘右滑均可退出，退出即落盘当前高亮项。
struct StyleChoiceView: View {

    @Environment(\.dismiss) private var dismiss
    /// 当前选中项：进入页面时读取持久偏好，缺省回落 3D 沉浸。
    @State private var selected: RendererMode
    /// 静态帧快照：键缺失表示该卡尚未取到图（退化为符号占位）。
    @State private var previewImages: [RendererMode: UIImage] = [:]

    init() {
        _selected = State(initialValue: RendererMode.current)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Spacing.md) {
                    Text("先选一种画面风格，之后随时能在设置里切换")
                        .font(DS.Typography.rounded(14))
                        .foregroundStyle(DS.Palette.inkDim.swiftUI)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    card(.spritekit)
                    card(.scene3d)

                    Text("随时可在设置切换")
                        .font(DS.Typography.rounded(12))
                        .foregroundStyle(DS.Palette.inkDim.swiftUI)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, DS.Spacing.sm)
                }
                .padding(.horizontal, DS.Spacing.lg)
                .padding(.vertical, DS.Spacing.md)
            }
            .navigationTitle("画面风格")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        confirmAndDismiss()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                            Text("返回")
                        }
                        .font(DS.Typography.rounded(16, weight: .semibold))
                        .foregroundStyle(DS.Palette.inkLight.swiftUI)
                        .frame(minHeight: 44)
                    }
                    .accessibilityLabel("返回")
                    .accessibilityHint("保存当前选择并返回")
                }
            }
            .onAppear { loadPreviews() }
        }
        .gesture(edgeSwipeToDismiss)
    }

    // MARK: - 卡片

    private func card(_ mode: RendererMode) -> some View {
        StyleChoicePreviewCard(
            mode: mode,
            title: mode.displayName,
            subtitle: mode == .scene3d
                ? "水面光影、倒影与氛围更丰富"
                : "轻量流畅，漂相表现稳定",
            image: previewImages[mode],
            isSelected: selected == mode,
            action: { selected = mode }
        )
    }

    // MARK: - 快照与落盘

    private func loadPreviews() {
        // 静态帧快照，页面无循环动画；取图失败由卡片符号兜底。
        previewImages[.scene3d] = StylePreviewSnapshot.make3D()
        previewImages[.spritekit] = StylePreviewSnapshot.make2D()
    }

    /// 保存当前选择：写渲染后端；画质档缺失时补默认中；置位首启闸门后退出。
    private func confirmAndDismiss() {
        let defaults = UserDefaults.standard
        defaults.set(selected.rawValue, forKey: RendererMode.storageKey)
        if defaults.string(forKey: QualityTier.storageKey) == nil {
            defaults.set(QualityTier.medium.rawValue, forKey: QualityTier.storageKey)
        }
        defaults.set(true, forKey: RenderPreference.styleOnboardingKey)
        dismiss()
    }

    // MARK: - 边缘左滑返回（起点 x<60pt，位移 >120pt）

    private var edgeSwipeToDismiss: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                if value.startLocation.x < 60, value.translation.width > 120 {
                    confirmAndDismiss()
                }
            }
    }
}
