import SwiftUI

/// 漂相说明页（议题五②：独立全屏 fullScreenCover，左上角返回 + 边缘左滑返回）。
/// 列出四段真口漂相的要领与提竿时机；假口提醒单列。
struct FloatGuideView: View {

    @Environment(\.dismiss) private var dismiss

    private struct GuideEntry: Identifiable {
        let id = UUID()
        let title: String
        let tag: String
        let tagIsTrue: Bool
        let body: String
    }

    private let entries: [GuideEntry] = [
        GuideEntry(
            title: "下顿（顿口）",
            tag: "真口",
            tagIsTrue: true,
            body: "漂尾短促有力地下沉半目到一目，动作干脆、有穿透力，多为鱼吸食入口的瞬间。见顿即提，不要等第二下动作。"
        ),
        GuideEntry(
            title: "上顶（送漂）",
            tag: "真口 · 大鱼多见",
            tagIsTrue: true,
            body: "漂尾稳稳向上顶起一目以上，甚至斜漂；鱼抬头上浮带起钩饵。顶起后停顿或开始走漂时果断提竿。"
        ),
        GuideEntry(
            title: "横移（移漂）",
            tag: "真口",
            tagIsTrue: true,
            body: "漂身向一侧缓慢平移或斜走，不是风浪造成的晃动。横移说明鱼已含钩游走，移漂过程中提竿命中率高。"
        ),
        GuideEntry(
            title: "黑漂（闷漂）",
            tag: "真口",
            tagIsTrue: true,
            body: "漂尾被整体拉入水下、看不见漂目；多为小鱼抢食或大鱼吞钩。黑漂出现的瞬间立刻提竿。"
        )
    ]

    var body: some View {
        NavigationStack {
            List {
                Section("四段真口漂相 · 提竿要领") {
                    ForEach(entries) { entry in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(entry.title)
                                    .font(DS.Typography.rounded(15, weight: .bold))
                                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                                Spacer()
                                Text(entry.tag)
                                    .font(DS.Typography.rounded(11, weight: .semibold))
                                    .foregroundStyle(entry.tagIsTrue ? DS.Palette.accent.swiftUI : DS.Palette.warn.swiftUI)
                            }
                            Text(entry.body)
                                .font(DS.Typography.rounded(13))
                                .foregroundStyle(DS.Palette.inkDim.swiftUI)
                        }
                        .padding(.vertical, DS.Spacing.sm)
                    }
                }
                Section("假口提醒") {
                    Text("轻点、连续点动、乱口多为杂鱼啄饵或试探：漂幅小、回弹快、没有力度。稳住不提，等真口出现再扬竿；早提惊鱼，晚提吐饵。")
                        .font(DS.Typography.rounded(13))
                        .foregroundStyle(DS.Palette.inkDim.swiftUI)
                }
            }
            .navigationTitle("漂相说明")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                            Text("返回")
                        }
                        .font(DS.Typography.rounded(16, weight: .semibold))
                        .foregroundStyle(DS.Palette.inkLight.swiftUI)
                    }
                }
            }
        }
        .gesture(edgeSwipeToDismiss)
    }

    private var edgeSwipeToDismiss: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                if value.startLocation.x < 60, value.translation.width > 120 {
                    dismiss()
                }
            }
    }
}
