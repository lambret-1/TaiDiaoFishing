import SwiftUI

struct HomeView: View {

    @State private var selectedDifficulty: Difficulty = .standard
    @State private var showGame = false
    @State private var showSettings = false
    @ObservedObject private var stats = StatsStore.shared

    private var appVersion: String {
        let raw = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return raw ?? "1.0.0"
    }

    var body: some View {
        ZStack {
            backgroundGradient
            ScrollView {
                VStack(spacing: DS.Spacing.xl) {
                    headerRow
                    statsSection
                    difficultyPicker
                    startButton
                    footer
                }
                .padding(.horizontal, DS.Spacing.lg)
                .padding(.vertical, DS.Spacing.md)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $showGame) {
            GameView(difficulty: selectedDifficulty)
        }
        .fullScreenCover(isPresented: $showSettings) {
            SettingsView()
        }
    }

    // MARK: 背景

    private var backgroundGradient: some View {
        LinearGradient(
            colors: [
                DS.Palette.background.swiftUI,
                DS.Palette.waterDeep.swiftUI
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    // MARK: 标题栏（自定义，含设置入口）

    private var headerRow: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("台钓 · 看漂")
                    .font(DS.Typography.rounded(34, weight: .bold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                Text("真实漂相模拟 · 提竿时机训练")
                    .font(DS.Typography.rounded(14))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
            }
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                    .frame(width: 40, height: 40)
                    .background(DS.Palette.surface.swiftUI, in: Circle())
            }
            .buttonStyle(PressableButtonStyle())
        }
    }

    // MARK: 战绩

    private var statsSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("渔护")
                .font(DS.Typography.rounded(14, weight: .semibold))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            HStack(spacing: DS.Spacing.md) {
                statChip(value: "\(stats.totalFish)", label: "总尾数")
                statChip(value: "\(stats.bigFish)", label: "大鱼")
                statChip(value: "\(stats.bestStreak)", label: "最高连竿")
            }
            if stats.totalFish == 0 {
                Text("渔护还空着 · 先钓一竿")
                    .font(DS.Typography.rounded(13))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI.opacity(0.8))
            } else {
                recentCatches
            }
        }
        .padding(DS.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.Palette.surface.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
    }

    private func statChip(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(DS.Typography.rounded(22, weight: .bold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Text(label)
                .font(DS.Typography.rounded(12))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var recentCatches: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("最近渔获")
                .font(DS.Typography.rounded(12))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DS.Spacing.sm) {
                    ForEach(Array(stats.recent.prefix(8))) { fish in
                        Text("\(fish.name) · \(fish.weightText)")
                            .font(DS.Typography.rounded(12))
                            .foregroundStyle(DS.Palette.inkLight.swiftUI)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                fish.isBig
                                    ? DS.Palette.warn.swiftUI.opacity(0.25)
                                    : DS.Palette.surfaceAlt.swiftUI,
                                in: Capsule()
                            )
                    }
                }
            }
        }
    }

    // MARK: 难度选择

    private var difficultyPicker: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("钓场")
                .font(DS.Typography.rounded(14, weight: .semibold))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            HStack(spacing: DS.Spacing.sm) {
                ForEach(Difficulty.allCases) { level in
                    difficultyCard(level)
                }
            }
        }
    }

    private func difficultyCard(_ level: Difficulty) -> some View {
        let isSelected = level == selectedDifficulty
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                selectedDifficulty = level
            }
        } label: {
            VStack(spacing: 4) {
                Text(level.displayName)
                    .font(DS.Typography.rounded(14, weight: isSelected ? .bold : .medium))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                Text(level.subtitle)
                    .font(DS.Typography.rounded(10))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(
                isSelected
                    ? DS.Palette.accent.swiftUI.opacity(0.22)
                    : DS.Palette.surface.swiftUI,
                in: RoundedRectangle(cornerRadius: DS.Radius.md)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.md)
                    .strokeBorder(
                        isSelected
                            ? DS.Palette.accent.swiftUI
                            : DS.Palette.inkDim.swiftUI.opacity(0.25),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(PressableButtonStyle())
    }

    // MARK: 开始

    private var startButton: some View {
        Button {
            showGame = true
        } label: {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: "figure.fishing")
                    .font(.system(size: 18, weight: .semibold))
                Text("开始作钓")
                    .font(DS.Typography.rounded(20, weight: .bold))
            }
            .foregroundStyle(DS.Palette.inkLight.swiftUI)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(DS.Palette.accent.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Text("漂相规则：化绍新教学口径 · 工程结构：Paul Hudson 实践")
                .font(DS.Typography.rounded(11))
                .foregroundStyle(DS.Palette.inkDim.swiftUI.opacity(0.7))
            Text("v\(appVersion) · 未签名侧载版")
                .font(DS.Typography.rounded(11))
                .foregroundStyle(DS.Palette.inkDim.swiftUI.opacity(0.7))
        }
    }
}
