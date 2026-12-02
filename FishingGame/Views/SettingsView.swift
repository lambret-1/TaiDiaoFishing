import SwiftUI

/// 设置页（独立全屏 fullScreenCover：完成按钮 + 边缘左滑返回）
struct SettingsView: View {

    @Environment(\.dismiss) private var dismiss
    @AppStorage("soundOn") private var soundOn = true
    @AppStorage("hapticsOn") private var hapticsOn = true

    private var appVersion: String {
        let raw = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return raw ?? "1.0.0"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("反馈") {
                    Toggle("漂相提示音", isOn: $soundOn)
                    Toggle("震动反馈", isOn: $hapticsOn)
                }
                Section("玩法口径") {
                    LabeledContent("真口漂相", value: "顿口 / 顶漂 / 移漂 / 黑漂")
                    LabeledContent("假口漂相", value: "轻点 / 连续点动 / 乱口")
                    LabeledContent("提竿时机", value: "真口果断 · 假口稳住")
                }
                Section("关于") {
                    LabeledContent("版本", value: "v\(appVersion)")
                    LabeledContent("漂相规则", value: "化绍新教学口径")
                    LabeledContent("工程结构", value: "Paul Hudson 实践")
                }
                Section("数据") {
                    Button("清空渔获记录", role: .destructive) {
                        StatsStore.shared.reset()
                    }
                }
            }
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("完成") {
                        dismiss()
                    }
                    .font(DS.Typography.rounded(16, weight: .semibold))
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
