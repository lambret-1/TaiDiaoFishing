import SwiftUI

@main
struct FishingGameApp: App {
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
