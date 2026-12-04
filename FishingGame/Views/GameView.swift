import SwiftUI
import SpriteKit
import UIKit

// MARK: - SpriteKit 容器

struct FishingSceneView: UIViewRepresentable {

    let viewModel: GameViewModel

    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        view.ignoresSiblingOrder = true
        view.isMultipleTouchEnabled = false
        view.preferredFramesPerSecond = 60
        let scene = FishingScene(viewModel: viewModel)
        scene.scaleMode = .resizeFill
        scene.apply(zone: viewModel.zone)
        view.presentScene(scene)
        return view
    }

    func updateUIView(_ uiView: SKView, context: Context) {}
}

// MARK: - 对局页（UI 重做 v2.2：一条胶囊 + 一个钓组入口）

/// 结构：
/// - 场景全屏铺底，中央清洁区不放假 UI；
/// - 顶部一条 64pt 胶囊（露目 / 调钓 / 尾数 / 连竿）；
/// - 左下「钓组」入口 → 半屏抽屉；
/// - 默认点水面提竿，底部不再有全宽按钮；设置可开右下圆钮。
struct GameView: View {

    @StateObject private var viewModel: GameViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("liftButton") private var keepLiftButton = false
    @AppStorage(RendererMode.storageKey) private var rendererMode = RendererMode.scene3d
    @AppStorage("debugHUD") private var showDebugHUD = false
    @StateObject private var healthGuard = Render3DHealthGuard.shared
    @State private var showQuitConfirm = false
    @State private var showGear = false
    @State private var showOnboarding = OnboardingGate.shouldShow
    @State private var showGuide = false
    /// 3D 不可用回落 2D 的一次性提示条：2.5s 自动淡出，不弹 alert、不拦截对局。
    @State private var fallbackBannerVisible = false

    init(difficulty: Difficulty) {
        _viewModel = StateObject(wrappedValue: GameViewModel(difficulty: difficulty))
    }

    init(zone: WaterZone) {
        _viewModel = StateObject(wrappedValue: GameViewModel(zone: zone))
    }

    /// 有效后端：3D 技术异常的会话级回落优先，持久偏好不被改写。
    private var effectiveMode: RendererMode {
        RenderPreference.sessionPrefersSpriteKit ? .spritekit : rendererMode
    }

    var body: some View {
        ZStack {
            scene
                .ignoresSafeArea()

            VStack(spacing: 0) {
                GameTopBar(place: viewModel.zoneDisplayName,
                           depth: viewModel.depthText,
                           onBack: requestQuit,
                           onPause: requestQuit)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)

                GameStatusCapsule(eyes: viewModel.visibleEyes,
                                  floatEyes: viewModel.tuning.floatEyes,
                                  fishEyes: viewModel.tuning.fishEyes,
                                  caught: viewModel.caughtCount,
                                  streak: viewModel.streak,
                                  onEyesTap: openGuide)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                fallbackBanner
                bannerView

                Spacer(minLength: 0)

                bottomBar

                if showDebugHUD {
                    HStack {
                        DebugHUDView()
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 4)
                }
            }

            if showQuitConfirm {
                EndSessionDialog(onContinue: continueFishing,
                                 onEnd: { dismiss() })
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: viewModel.banner)
        .onAppear {
            viewModel.start()
            if showOnboarding { viewModel.suspend() }
            // R4：进入 3D 时做 Metal 判活 + 首帧看门狗；失败由守卫收口回落 2D。
            healthGuard.evaluate()
        }
        .onDisappear {
            viewModel.stop()
        }
        .onChange(of: showOnboarding) { showing in
            if showing { viewModel.suspend() } else { viewModel.resume() }
        }
        .onChange(of: showGear) { showing in
            if showing { viewModel.suspend() } else if !showOnboarding && !showGuide && !showQuitConfirm { viewModel.resume() }
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active:
                if !showOnboarding && !showGuide && !showQuitConfirm && !showGear { viewModel.resume() }
            case .inactive, .background:
                viewModel.suspend()
            @unknown default: break
            }
        }
        .onChange(of: viewModel.banner) { banner in
            guard let banner else { return }
            UIAccessibility.post(notification: .announcement, argument: banner.text)
        }
        // 3D 出第一帧后撤销看门狗；守卫回落时弹出一次性非阻断提示条。
        .onReceive(RenderDiagnostics.shared.$renderedFrameCount) { count in
            if count > 0 { healthGuard.markAlive() }
        }
        .onChange(of: healthGuard.fallbackThisSession) { occurred in
            if occurred { showFallbackBanner() }
        }
        .gesture(edgeSwipeToQuit)
        .overlay {
            if showOnboarding {
                OnboardingOverlay(isPresented: $showOnboarding,
                                  difficultyName: viewModel.difficulty.displayName)
            }
        }
        .fullScreenCover(isPresented: $showGuide, onDismiss: { viewModel.resume() }) {
            FloatGuideView()
        }
        .sheet(isPresented: $showGear) {
            GearSheetView(subtitle: gearSubtitle,
                          rows: gearRows,
                          canChum: viewModel.zone.requiresChum && !viewModel.hasChummed,
                          onChum: {
                              viewModel.chum()
                              showGear = false
                          })
        }
    }

    // MARK: 场景

    @ViewBuilder
    private var scene: some View {
        if effectiveMode == .scene3d {
            FishingScene3DView(viewModel: viewModel)
        } else {
            FishingSceneView(viewModel: viewModel)
        }
    }

    // MARK: 底部

    private var bottomBar: some View {
        VStack(spacing: 6) {
            HStack(alignment: .center) {
                GearEntryButton(summary: "\(viewModel.rodName) · \(viewModel.lineName)") {
                    showGear = true
                }

                if viewModel.zone.requiresChum && !viewModel.hasChummed {
                    Button {
                        viewModel.chum()
                    } label: {
                        Label("打窝", systemImage: "leaf.fill")
                            .font(DS.Typography.rounded(11, weight: .semibold))
                            .foregroundStyle(GameTheme.warm)
                            .padding(.horizontal, 11)
                            .frame(height: 32)
                            .background(GameTheme.warm.opacity(0.14), in: Capsule())
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("打窝")
                }

                Spacer(minLength: 0)

                if keepLiftButton {
                    FloatingLiftButton {
                        viewModel.pressFeedback()
                        viewModel.lift()
                    }
                }
            }
            .padding(.horizontal, 16)

            Text("点水面提竿 · 早提惊鱼，晚提吐饵")
                .font(DS.Typography.rounded(11))
                .foregroundStyle(GameTheme.faint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityHidden(true)
                .padding(.bottom, 2)
        }
        .padding(.bottom, 6)
    }

    // MARK: 结束确认

    private func requestQuit() {
        viewModel.suspend()
        withAnimation(.easeOut(duration: 0.18)) { showQuitConfirm = true }
    }

    private func continueFishing() {
        withAnimation(.easeOut(duration: 0.15)) { showQuitConfirm = false }
        viewModel.resume()
    }

    private func openGuide() {
        viewModel.suspend()
        showGuide = true
    }

    // MARK: 钓组数据

    private var gearSubtitle: String {
        "\(viewModel.zoneDisplayName) · 水深 \(viewModel.depthText) · 调 \(viewModel.tuning.floatEyes) 钓 \(viewModel.tuning.fishEyes)"
    }

    private var gearRows: [GearSheetView.Row] {
        [
            .init(name: "竿", value: viewModel.rodName),
            .init(name: "主线", value: viewModel.lineName),
            .init(name: "浮漂", value: viewModel.bobberName),
            .init(name: "钓场", value: viewModel.zoneDisplayName),
            .init(name: "水深", value: viewModel.depthText),
            .init(name: "调钓", value: "调 \(viewModel.tuning.floatEyes) · 钓 \(viewModel.tuning.fishEyes)")
        ]
    }

    // MARK: 提示横幅

    /// 顶部横幅：高度 44pt、不拦截点击、≤1.6s 自动淡出
    @ViewBuilder
    private var bannerView: some View {
        if let card = viewModel.banner {
            HStack(spacing: 10) {
                if let image = card.fishImage {
                    Image(image)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 32)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: iconName(for: card.kind))
                        .foregroundStyle(color(for: card.kind))
                }
                Text(card.text)
                    .font(DS.Typography.rounded(14, weight: .semibold))
                    .foregroundStyle(GameTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
            .background(GameTheme.glass(corner: DS.Radius.md))
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                    .strokeBorder(color(for: card.kind).opacity(0.55), lineWidth: 1)
            )
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .allowsHitTesting(false)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    /// 3D 回落提示条：顶部一条、高度 44pt、不拦截点击，2.5s 后自动淡出。
    @ViewBuilder
    private var fallbackBanner: some View {
        if fallbackBannerVisible {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(DS.Palette.warn.swiftUI)
                Text("3D 渲染不可用，已切回 2D")
                    .font(DS.Typography.rounded(14, weight: .semibold))
                    .foregroundStyle(GameTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
            .background(GameTheme.glass(corner: DS.Radius.md))
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .allowsHitTesting(false)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    /// 提示条只展示一次：2.5s 后以动画收起；会话内不重复弹 alert。
    private func showFallbackBanner() {
        fallbackBannerVisible = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            withAnimation { fallbackBannerVisible = false }
        }
    }

    private func color(for kind: GameViewModel.ResultKind) -> Color {
        switch kind {
        case .hooked: return DS.Palette.accent.swiftUI
        case .scared: return DS.Palette.warn.swiftUI
        case .empty, .notice: return DS.Palette.inkDim.swiftUI
        case .late, .lineBreak: return DS.Palette.danger.swiftUI
        }
    }

    private func iconName(for kind: GameViewModel.ResultKind) -> String {
        switch kind {
        case .hooked: return "checkmark.circle.fill"
        case .scared: return "exclamationmark.triangle.fill"
        case .empty: return "wind"
        case .late: return "timer"
        case .notice: return "info.circle"
        case .lineBreak: return "exclamationmark.octagon.fill"
        }
    }

    // MARK: 边缘左滑返回

    private var edgeSwipeToQuit: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                if value.startLocation.x < 48, value.translation.width > 110 {
                    requestQuit()
                }
            }
    }
}
