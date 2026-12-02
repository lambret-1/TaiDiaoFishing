import SwiftUI
import SpriteKit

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
        view.presentScene(scene)
        return view
    }

    func updateUIView(_ uiView: SKView, context: Context) {}
}

// MARK: - 对局页（独立全屏：收竿按钮 + 边缘左滑返回）

struct GameView: View {

    @StateObject private var viewModel: GameViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showQuitConfirm = false
    @State private var showOnboarding = OnboardingGate.shouldShow
    @State private var showGuide = false

    init(difficulty: Difficulty) {
        _viewModel = StateObject(wrappedValue: GameViewModel(difficulty: difficulty))
    }

    var body: some View {
        ZStack {
            DS.Palette.background.swiftUI.ignoresSafeArea()
            VStack(spacing: 0) {
                navigationBar
                ZStack {
                    FishingSceneView(viewModel: viewModel)
                    hudOverlay
                    guideButton
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                liftBar
            }
        }
        .onAppear {
            viewModel.start()
        }
        .onDisappear {
            viewModel.stop()
        }
        .gesture(edgeSwipeToQuit)
        .overlay {
            if showOnboarding {
                OnboardingOverlay(isPresented: $showOnboarding, difficultyName: viewModel.difficulty.displayName)
            }
        }
        .fullScreenCover(isPresented: $showGuide) {
            FloatGuideView()
        }
        .confirmationDialog(
            "收竿回营？",
            isPresented: $showQuitConfirm,
            titleVisibility: .visible
        ) {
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
            }
            .buttonStyle(PressableButtonStyle())

            Spacer()

            Text(viewModel.difficulty.displayName)
                .font(DS.Typography.rounded(13, weight: .semibold))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.sm)
    }

    // MARK: HUD

    private var hudOverlay: some View {
        VStack(spacing: DS.Spacing.md) {
            HStack {
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    hudChip(text: "尾数 \(viewModel.caughtCount)", icon: "fish")
                    hudChip(text: "连竿 \(viewModel.streak)", icon: "bolt")
                }
            }
            .padding(DS.Spacing.lg)

            phaseToast

            Spacer()

            if let card = viewModel.resultCard {
                resultCardView(card)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .padding(.bottom, DS.Spacing.xl)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.resultCard)
        .animation(.easeInOut(duration: 0.15), value: viewModel.phase)
        .allowsHitTesting(false)
    }

    /// 可点目格按钮：打开漂相说明独立页（其余 HUD 保持静态、不吸收点击）
    private var guideButton: some View {
        HStack {
            Button {
                showGuide = true
            } label: {
                hudChip(text: "露 \(viewModel.eyeCount) 目", icon: "eye")
            }
            .buttonStyle(PressableButtonStyle())
            Spacer()
        }
        .padding(DS.Spacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func hudChip(text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(DS.Typography.rounded(13, weight: .semibold))
            .foregroundStyle(DS.Palette.inkLight.swiftUI)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
    }

    @ViewBuilder
    private var phaseToast: some View {
        if viewModel.phase != .still {
            Text("\(viewModel.phase.displayName) · \(viewModel.phase.action)")
                .font(DS.Typography.rounded(14, weight: .bold))
                .foregroundStyle(
                    viewModel.phase.isTrueBite
                        ? DS.Palette.danger.swiftUI
                        : DS.Palette.inkDim.swiftUI
                )
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.top, DS.Spacing.sm)
        }
    }

    private func resultCardView(_ card: GameViewModel.ResultCard) -> some View {
        var color = DS.Palette.accent.swiftUI
        var icon = "checkmark.circle.fill"
        switch card.kind {
        case .hooked:
            color = DS.Palette.accent.swiftUI
            icon = "checkmark.circle.fill"
        case .scared:
            color = DS.Palette.warn.swiftUI
            icon = "exclamationmark.triangle.fill"
        case .empty:
            color = DS.Palette.inkDim.swiftUI
            icon = "wind"
        case .late:
            color = DS.Palette.danger.swiftUI
            icon = "timer"
        }
        return HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(color)
            Text(card.text)
                .font(DS.Typography.rounded(14, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.md)
        .background(
            DS.Palette.surface.swiftUI.opacity(0.95),
            in: RoundedRectangle(cornerRadius: DS.Radius.md)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .strokeBorder(color.opacity(0.6), lineWidth: 1)
        )
    }

    // MARK: 提竿操作区

    private var liftBar: some View {
        VStack(spacing: DS.Spacing.sm) {
            Text(viewModel.toast)
                .font(DS.Typography.rounded(12))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Button {
                viewModel.lift()
            } label: {
                Text("提  竿")
                    .font(DS.Typography.rounded(22, weight: .bold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(DS.Palette.accent.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
            }
            .buttonStyle(PressableButtonStyle())

            Text("点水面同样提竿 · 早提惊鱼，晚提吐饵")
                .font(DS.Typography.rounded(11))
                .foregroundStyle(DS.Palette.inkDim.swiftUI.opacity(0.75))
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.top, DS.Spacing.sm)
        .padding(.bottom, DS.Spacing.lg)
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
