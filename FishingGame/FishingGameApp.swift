import SwiftUI

@main
struct FishingGameApp: App {

    init() {
        // 首次启动把固定默认渲染 / 画质档落盘（幂等，不覆盖用户既有选择）。
        RenderPreference.migrateIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

struct RootView: View {

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 首启「画面风格」选择页闸门：已选择过即不再弹出。
    @AppStorage(RenderPreference.styleOnboardingKey) private var styleOnboarded = false
    @State private var showStyleChoice = false

    var body: some View {
        NavigationStack {
            HomeView()
        }
        .preferredColorScheme(.dark)
        // M-02：全局限定动态字体上限，避免超大字号撑破竖屏版式
        .dynamicTypeSize(.xSmall ... .accessibility3)
        .onAppear {
            DS.Typography.updateScale(for: dynamicTypeSize)
            if !styleOnboarded { showStyleChoice = true }
        }
        .onChange(of: dynamicTypeSize) { newValue in
            DS.Typography.updateScale(for: newValue)
        }
        .fullScreenCover(isPresented: $showStyleChoice) {
            StyleChoiceView()
        }
    }
}
