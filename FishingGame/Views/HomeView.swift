import SwiftUI

struct HomeView: View {

    @State private var showGame = false
    @State private var showSettings = false
    @State private var showLearning = false
    @ObservedObject private var stats = StatsStore.shared
    @ObservedObject private var profileStore = ProfileStore.shared
    @ObservedObject private var learningStore = LearningProgressStore.shared

    /// 当前钓场：取档案选中水域，非法 / 缺失回落休闲塘。
    private var selectedZone: WaterZone {
        WaterZone(rawValue: profileStore.profile.selectedZone) ?? .pond
    }

    var body: some View {
        ZStack {
            backgroundGradient
            ScrollView {
                VStack(spacing: DS.Spacing.xl) {
                    headerRow
                    if stats.didRecoverFromDamage {
                        recoveryBanner
                    }
                    balanceRow
                    statsSection
                    entriesSection
                    startButton
                    learningEntryCard
                    footer
                }
                .padding(.horizontal, DS.Spacing.lg)
                .padding(.vertical, DS.Spacing.md)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $showGame) {
            GameView(zone: selectedZone)
        }
        .fullScreenCover(isPresented: $showSettings) {
            SettingsView()
        }
        .fullScreenCover(isPresented: $showLearning) {
            LearningLibraryView(
                onStartFishing: {
                    showLearning = false
                    showGame = true
                },
                onOpenTuning: {
                    showLearning = false
                    showSettings = true
                }
            )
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
            .accessibilityElement(children: .combine)
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                    .frame(width: 44, height: 44)
                    .background(DS.Palette.surface.swiftUI, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("设置")
        }
    }

    // MARK: 金币与当前钓场

    private var balanceRow: some View {
        HStack(spacing: DS.Spacing.md) {
            Label("\(profileStore.profile.coins) 金币", systemImage: "coins")
                .font(DS.Typography.rounded(16, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Spacer(minLength: 0)
            Label(selectedZone.displayName, systemImage: "map")
                .font(DS.Typography.rounded(14, weight: .medium))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.Palette.surface.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .accessibilityElement(children: .combine)
    }

    // MARK: 存档恢复提示（B-02：不再静默清零）

    private var recoveryBanner: some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "arrow.counterclockwise.circle.fill")
                .foregroundStyle(DS.Palette.warn.swiftUI)
            Text("上次存档异常，已按可恢复的部分重建渔护")
                .font(DS.Typography.rounded(12))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.Palette.warn.swiftUI.opacity(0.14), in: RoundedRectangle(cornerRadius: DS.Radius.sm))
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
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label) \(value)")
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

    // MARK: 长线入口（R5：图鉴 / 成就 / 任务 / 商店 / 钓场）

    private var entriesSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("营地")
                .font(DS.Typography.rounded(14, weight: .semibold))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())],
                      spacing: DS.Spacing.sm) {
                NavigationLink { CodexView() } label: {
                    entryCard(title: "图鉴", subtitle: "鱼种收集", icon: "book.closed")
                }
                NavigationLink { AchievementsView() } label: {
                    entryCard(title: "成就", subtitle: "里程碑奖励", icon: "trophy")
                }
                NavigationLink { TasksView() } label: {
                    entryCard(title: "每日任务", subtitle: "当日三条", icon: "checklist")
                }
                NavigationLink { ShopView() } label: {
                    entryCard(title: "装备商店", subtitle: "竿线漂", icon: "bag")
                }
                NavigationLink { ZoneSelectView() } label: {
                    entryCard(title: "钓场选择", subtitle: "三档水域", icon: "map")
                }
            }
        }
    }

    private func entryCard(title: String, subtitle: String, icon: String) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(DS.Palette.accent.swiftUI)
                .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(DS.Typography.rounded(15, weight: .semibold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                Text(subtitle)
                    .font(DS.Typography.rounded(11))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
            }
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.Palette.surface.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .contentShape(RoundedRectangle(cornerRadius: DS.Radius.md))
        .accessibilityElement(children: .combine)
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
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(DS.Palette.accent.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityHint("以当前钓场开始一局")
    }

    // MARK: 学习资料（次级入口，静态目录，不遍历正文）

    /// 最近阅读篇目：仅按 id 命中元数据标题；无记录时回落引导文案。
    private var recentArticle: LearningArticle? {
        guard let lastReadID = learningStore.lastReadID else { return nil }
        return LearningCatalog.all.first { $0.id == lastReadID }
    }

    private var learningRecentText: String {
        if let article = recentArticle {
            return "最近：\(article.title)"
        }
        return "从《漂相总览：真口与假口》开始"
    }

    private var learningEntryCard: some View {
        Button {
            showLearning = true
        } label: {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: "graduationcap")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: DS.Spacing.sm) {
                        Text("学习资料")
                            .font(DS.Typography.rounded(14, weight: .semibold))
                            .foregroundStyle(DS.Palette.inkLight.swiftUI)
                        Text("\(LearningCatalog.totalCount) 篇 · \(LearningCatalog.categoryCounts.count) 类")
                            .font(DS.Typography.rounded(11))
                            .foregroundStyle(DS.Palette.inkDim.swiftUI)
                    }
                    Text(learningRecentText)
                        .font(DS.Typography.rounded(12))
                        .foregroundStyle(DS.Palette.inkDim.swiftUI)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
            }
            .padding(DS.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.Palette.surface.swiftUI.opacity(0.6), in: RoundedRectangle(cornerRadius: DS.Radius.md))
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.md)
                    .stroke(DS.Palette.inkDim.swiftUI.opacity(0.18), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: DS.Radius.md))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("学习资料")
        .accessibilityHint("\(LearningCatalog.totalCount) 篇钓技图文")
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Text("漂相规则：化绍新教学口径 · 工程结构：Paul Hudson 实践")
                .font(DS.Typography.rounded(11))
                .foregroundStyle(DS.Palette.inkDim.swiftUI.opacity(0.7))
                .multilineTextAlignment(.center)
            Text("\(AppVersion.display) · 未签名侧载版")
                .font(DS.Typography.rounded(11))
                .foregroundStyle(DS.Palette.inkDim.swiftUI.opacity(0.7))
        }
        .accessibilityHidden(true)
    }
}
