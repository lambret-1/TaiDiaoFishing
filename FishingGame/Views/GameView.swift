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

// MARK: - 对局页（独立全屏：收竿按钮 + 边缘左滑返回）

/// 议题一：S-02 无文字报点 / S-06 遮挡挂起 / S-01 连续露目 / M-02 无障碍。
/// 议题二：V-04 默认点水面提竿（按钮仅作兜底开关）/ V-05 提示统一顶部横幅 / V-02 中鱼展示写实鱼。
struct GameView: View {

    @StateObject private var viewModel: GameViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("liftButton") private var keepLiftButton = false
    @AppStorage(RendererMode.storageKey) private var rendererMode = RendererMode.scene3d
    @AppStorage("debugHUD") private var showDebugHUD = false
    @StateObject private var healthGuard = Render3DHealthGuard.shared
    @State private var showQuitConfirm = false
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
            DS.Palette.background.swiftUI.ignoresSafeArea()
            VStack(spacing: 0) {
                navigationBar
                ZStack(alignment: .top) {
                    if effectiveMode == .scene3d {
                        FishingScene3DView(viewModel: viewModel)
                    } else {
                        FishingSceneView(viewModel: viewModel)
                    }
                    overlayLayer
                    if showDebugHUD {
                        VStack {
                            Spacer()
                            HStack {
                                DebugHUDView()
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, DS.Spacing.md)
                            .padding(.bottom, DS.Spacing.lg)
                        }
                        .allowsHitTesting(true)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if keepLiftButton { liftBar }
            }
        }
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
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active:
                if !showOnboarding && !showGuide { viewModel.resume() }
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
        .confirmationDialog("收竿回营？", isPresented: $showQuitConfirm, titleVisibility: .visible) {
            Button("收竿", role: .destructive) { dismiss() }
            Button("继续钓", role: .cancel) {}
        }
    }

    // MARK: 顶栏

    private var navigationBar: some View {
        HStack(spacing: DS.Spacing.md) {
            Button {
                showQuitConfirm = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("收竿")
                }
                .font(DS.Typography.rounded(16, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
                .frame(minHeight: 44)
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("收竿")
            .accessibilityHint("结束本局并返回首页")

            Spacer()

            Text(viewModel.tuning.label)
                .font(DS.Typography.rounded(12, weight: .semibold))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: Capsule())
                .accessibilityLabel("调 \(viewModel.tuning.floatEyes) 目 钓 \(viewModel.tuning.fishEyes) 目")

            Text(viewModel.zoneDisplayName)
                .font(DS.Typography.rounded(13, weight: .semibold))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.sm)
    }

    // MARK: 场景叠加层（V-05：所有文字都在水线以上）

    private var overlayLayer: some View {
        VStack(spacing: 6) {
            HStack(alignment: .top) {
                guideButton
                Spacer(minLength: DS.Spacing.sm)
                VStack(alignment: .trailing, spacing: 6) {
                    hudChip(text: "尾数 \(viewModel.caughtCount)", icon: "fish")
                    hudChip(text: "连竿 \(viewModel.streak)", icon: "bolt")
                }
                .accessibilityElement(children: .combine)
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.top, DS.Spacing.sm)

            // R5：水域 / 水深 / 装备三档文字 + 水库打窝按钮。
            HStack(spacing: DS.Spacing.sm) {
                hudChip(text: viewModel.zoneDisplayName, icon: "map")
                hudChip(text: "水深 \(viewModel.depthText)", icon: "arrow.down.to.line")
                hudChip(text: viewModel.rodName, icon: "figure.fishing")
                hudChip(text: viewModel.lineName, icon: "line.3.horizontal")
                hudChip(text: viewModel.bobberName, icon: "circle.fill")
                Spacer(minLength: 0)
                if viewModel.zone.requiresChum && !viewModel.hasChummed {
                    chumButton
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .accessibilityElement(children: .combine)

            fallbackBanner

            bannerView

            Spacer(minLength: 0)
        }
        .animation(.easeInOut(duration: 0.18), value: viewModel.banner)
    }

    /// 顶部横幅：高度 44pt（约 5% 屏高，≤8% 口径）、不拦截点击、≤1.6s 自动淡出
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
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DS.Spacing.md)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
            .background(
                DS.Palette.surface.swiftUI.opacity(0.70),
                in: RoundedRectangle(cornerRadius: DS.Radius.md)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.md)
                    .strokeBorder(color(for: card.kind).opacity(0.55), lineWidth: 1)
            )
            .padding(.horizontal, DS.Spacing.lg)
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
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DS.Spacing.md)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
            .background(
                DS.Palette.surface.swiftUI.opacity(0.70),
                in: RoundedRectangle(cornerRadius: DS.Radius.md)
            )
            .padding(.horizontal, DS.Spacing.lg)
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

    /// 打窝按钮：仅水库显示；命中区 ≥44pt，打窝后隐藏。
    private var chumButton: some View {
        Button {
            viewModel.chum()
        } label: {
            Label("打窝", systemImage: "leaf.fill")
                .font(DS.Typography.rounded(13, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(DS.Palette.accent.swiftUI.opacity(0.22), in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("打窝")
        .accessibilityHint("投入窝料，水库鱼口转密")
    }

    /// 可点目格按钮：打开漂相说明独立页（命中区 ≥44pt）
    private var guideButton: some View {
        Button {
            viewModel.suspend()
            showGuide = true
        } label: {
            hudChip(text: String(format: "露 %.1f 目", viewModel.visibleEyes), icon: "eye")
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("当前露出 \(String(format: "%.1f", viewModel.visibleEyes)) 目")
        .accessibilityHint("打开漂相说明")
    }

    private func hudChip(text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(DS.Typography.rounded(13, weight: .semibold))
            .foregroundStyle(DS.Palette.inkLight.swiftUI)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
    }

    // MARK: 兜底提竿按钮（默认关闭，设置内可开）

    private var liftBar: some View {
        VStack(spacing: 4) {
            Button {
                viewModel.pressFeedback()
                viewModel.lift()
            } label: {
                Text("提  竿")
                    .font(DS.Typography.rounded(20, weight: .bold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 54)
                    .background(DS.Palette.accent.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("提竿")
            .accessibilityHint("看到真口漂相时提竿，早了惊鱼，晚了吐饵")

            Text("点水面同样提竿 · 早提惊鱼，晚提吐饵")
                .font(DS.Typography.rounded(11))
                .foregroundStyle(DS.Palette.inkDim.swiftUI.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.top, DS.Spacing.sm)
        .padding(.bottom, DS.Spacing.md)
        .background(.ultraThinMaterial)
    }

    // MARK: 边缘左滑返回

    private var edgeSwipeToQuit: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                if value.startLocation.x < 48, value.translation.width > 110 {
                    showQuitConfirm = true
                }
            }
    }
}
