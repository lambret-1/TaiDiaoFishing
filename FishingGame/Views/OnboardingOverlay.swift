import SwiftUI

/// 新手引导浮层（会七决议 + T-P0-04）：仅首局一次性显示，可关闭即永不再现。
/// 判断信息不进常驻视觉层（无刻度线/无窗口提示/无报点）。
/// v1.4.0（S-06）：本浮层显示期间 GameView 会挂起引擎计时，不再「边看引导边被吐饵」。
struct OnboardingOverlay: View {

    @Binding var isPresented: Bool
    let difficultyName: String

    var body: some View {
        ZStack {
            DS.Palette.background.swiftUI.opacity(0.82).ignoresSafeArea()
            VStack(spacing: DS.Spacing.lg) {
                Text("第一次作钓 · 三条就够")
                    .font(DS.Typography.rounded(20, weight: .bold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)

                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    guideRow(icon: "eye", text: "只盯漂尾：红目下沉、上顶、横移、没入 = 真口")
                    guideRow(icon: "hand.tap", text: "真口果断提竿——早了惊鱼，晚了吐饵")
                    guideRow(icon: "waveform", text: "\(difficultyName)：真口窗口有长有短，全凭眼力")
                }
                .padding(DS.Spacing.lg)
                .background(DS.Palette.surface.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))

                Button {
                    markSeen()
                    isPresented = false
                } label: {
                    Text("开钓")
                        .font(DS.Typography.rounded(17, weight: .bold))
                        .foregroundStyle(DS.Palette.inkLight.swiftUI)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(DS.Palette.accent.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityHint("关闭引导并开始计时")
            }
            .padding(.horizontal, DS.Spacing.xl)
        }
        .accessibilityElement(children: .contain)
    }

    private func guideRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: DS.Spacing.md) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(DS.Palette.accent.swiftUI)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(text)
                .font(DS.Typography.rounded(14))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func markSeen() {
        UserDefaults.standard.set(true, forKey: "taidiao.onboarding.seen.v1")
    }
}

/// 引导显示判定
enum OnboardingGate {
    static var shouldShow: Bool {
        !UserDefaults.standard.bool(forKey: "taidiao.onboarding.seen.v1")
    }
}
