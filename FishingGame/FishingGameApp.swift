import SwiftUI

@main
struct FishingGameApp: App {

    init() {
        // R4：首次启动把机型判定的默认渲染 / 画质档落盘（幂等，不覆盖用户既有选择）。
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

    var body: some View {
        NavigationStack {
            HomeView()
        }
        .preferredColorScheme(.dark)
        // M-02：全局限定动态字体上限，避免超大字号撑破竖屏版式
        .dynamicTypeSize(.xSmall ... .accessibility3)
        .onAppear { DS.Typography.updateScale(for: dynamicTypeSize) }
        .onChange(of: dynamicTypeSize) { newValue in
            DS.Typography.updateScale(for: newValue)
        }
    }
}
