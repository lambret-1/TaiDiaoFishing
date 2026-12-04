import SwiftUI

/// R5-H：成就页（推入设置栈，系统返回按钮 + 边缘左滑返回）。
///
/// 已解锁条目高亮展示徽章、解锁时间与奖励金币；未解锁条目灰度显示标题与条件描述，
/// 进度未知时只呈现条件，不估算完成度。数据只读 `ProfileStore.shared.profile`。
struct AchievementsView: View {

    @ObservedObject private var store = ProfileStore.shared

    private enum Phase: Equatable {
        case loading
        case loaded
        case error(String)
    }

    @State private var phase: Phase = .loading

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        formatter.calendar = DailyTaskFactory.calendar
        formatter.timeZone = DailyTaskFactory.calendar.timeZone
        return formatter
    }()

    private var definitions: [AchievementDefinition] { AchievementCatalog.all }

    private func isUnlocked(_ id: AchievementID) -> Bool {
        store.profile.achievements.contains(id.rawValue)
    }

    private var unlockedCount: Int {
        definitions.filter { isUnlocked($0.id) }.count
    }

    private var earnedCoins: Int {
        definitions.reduce(0) { total, definition in
            isUnlocked(definition.id) ? total + definition.coins : total
        }
    }

    var body: some View {
        ZStack {
            backgroundGradient
            content
        }
        .navigationTitle("成就")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { refresh() }
    }

    // MARK: - 主体状态

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            loadingView
        case .loaded:
            if definitions.isEmpty {
                emptyView
            } else {
                list
            }
        case .error(let message):
            errorView(message: message)
        }
    }

    private var loadingView: some View {
        VStack(spacing: DS.Spacing.md) {
            ProgressView()
                .tint(DS.Palette.accent.swiftUI)
            Text("正在读取成就…")
                .font(DS.Typography.rounded(13))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
    }

    private var emptyView: some View {
        VStack(spacing: DS.Spacing.md) {
            Image(systemName: "rosette")
                .font(.system(size: 34))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            Text("成就目录暂无条目")
                .font(DS.Typography.rounded(15, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Button("重试") { refresh() }
                .buttonStyle(PressableButtonStyle())
                .font(DS.Typography.rounded(14, weight: .semibold))
                .foregroundStyle(DS.Palette.accent.swiftUI)
        }
    }

    private func errorView(message: String) -> some View {
        VStack(spacing: DS.Spacing.md) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 34))
                .foregroundStyle(DS.Palette.danger.swiftUI)
            Text(message)
                .font(DS.Typography.rounded(14))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
                .multilineTextAlignment(.center)
            Button("重新载入") { refresh() }
                .buttonStyle(PressableButtonStyle())
                .font(DS.Typography.rounded(14, weight: .semibold))
                .foregroundStyle(DS.Palette.accent.swiftUI)
        }
        .padding(DS.Spacing.lg)
    }

    // MARK: - 列表

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                summaryCard
                LazyVStack(spacing: DS.Spacing.md) {
                    ForEach(definitions) { definition in
                        row(for: definition)
                    }
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.vertical, DS.Spacing.md)
        }
    }

    private var summaryCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("已解锁 \(unlockedCount)/\(definitions.count)")
                    .font(DS.Typography.rounded(16, weight: .bold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                Text("累计获得 \(earnedCoins) 金币")
                    .font(DS.Typography.rounded(12))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
            }
            Spacer()
            Image(systemName: "rosette")
                .font(.system(size: 26))
                .foregroundStyle(DS.Palette.accent.swiftUI.opacity(0.8))
        }
        .padding(DS.Spacing.lg)
        .background(DS.Palette.surface.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
    }

    private func row(for definition: AchievementDefinition) -> some View {
        let unlocked = isUnlocked(definition.id)
        let date = unlockDate(for: definition.id)
        return HStack(alignment: .top, spacing: DS.Spacing.md) {
            Text(definition.badge)
                .font(.system(size: 22))
                .frame(width: 44, height: 44)
                .background(
                    unlocked
                        ? DS.Palette.accent.swiftUI.opacity(0.18)
                        : DS.Palette.surfaceAlt.swiftUI.opacity(0.5),
                    in: RoundedRectangle(cornerRadius: DS.Radius.sm)
                )
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(definition.title)
                        .font(DS.Typography.rounded(15, weight: unlocked ? .bold : .medium))
                        .foregroundStyle(unlocked ? DS.Palette.inkLight.swiftUI : DS.Palette.inkDim.swiftUI)
                    Spacer()
                    if unlocked {
                        Text("+\(definition.coins)")
                            .font(DS.Typography.rounded(13, weight: .bold))
                            .foregroundStyle(DS.Palette.warn.swiftUI)
                    }
                }
                Text(definition.detail)
                    .font(DS.Typography.rounded(12))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
                if unlocked, let date {
                    Text("解锁于 \(Self.dateFormatter.string(from: date))")
                        .font(DS.Typography.rounded(11))
                        .foregroundStyle(DS.Palette.inkDim.swiftUI.opacity(0.8))
                }
            }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            unlocked ? DS.Palette.surface.swiftUI : DS.Palette.surface.swiftUI.opacity(0.55),
            in: RoundedRectangle(cornerRadius: DS.Radius.md)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .strokeBorder(
                    unlocked
                        ? DS.Palette.accent.swiftUI.opacity(0.35)
                        : DS.Palette.inkDim.swiftUI.opacity(0.18),
                    lineWidth: 1
                )
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(unlocked ? "已解锁 \(definition.title)" : "未解锁 \(definition.title)，\(definition.detail)")
    }

    private func unlockDate(for id: AchievementID) -> Date? {
        guard let timestamp = store.profile.achievementDates[id.rawValue] else { return nil }
        return Date(timeIntervalSince1970: timestamp)
    }

    // MARK: - 载入校验

    private func refresh() {
        phase = .loading
        if let data = UserDefaults.standard.data(forKey: ProfileStore.storageKey),
           ProfileStore.decode(data) == nil {
            store.load()
            phase = .error("存档解析失败，已按可恢复部分重建渔护")
            return
        }
        phase = .loaded
    }

    private var backgroundGradient: some View {
        LinearGradient(
            colors: [DS.Palette.background.swiftUI, DS.Palette.waterDeep.swiftUI],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

#Preview {
    NavigationStack {
        AchievementsView()
    }
}
