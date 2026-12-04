import SwiftUI

/// R5-H：渔获图鉴页（推入设置栈，系统返回按钮 + 边缘左滑返回）。
///
/// 数据只读 `ProfileStore.shared.profile.codex`；未解锁条目只展示剪影与「未解锁」，
/// 不透露鱼名、阶段与稀有度，避免剧透。
struct CodexView: View {

    @ObservedObject private var store = ProfileStore.shared

    private enum Phase: Equatable {
        case loading
        case loaded
        case error(String)
    }

    @State private var phase: Phase = .loading

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.calendar = DailyTaskFactory.calendar
        formatter.timeZone = DailyTaskFactory.calendar.timeZone
        return formatter
    }()

    private var entries: [CodexKey] { CodexCatalog.all }

    private var unlockedCount: Int {
        entries.filter { store.profile.codex[$0.id] != nil }.count
    }

    var body: some View {
        ZStack {
            backgroundGradient
            content
        }
        .navigationTitle("图鉴")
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
            if entries.isEmpty {
                emptyView
            } else {
                grid
            }
        case .error(let message):
            errorView(message: message)
        }
    }

    private var loadingView: some View {
        VStack(spacing: DS.Spacing.md) {
            ProgressView()
                .tint(DS.Palette.accent.swiftUI)
            Text("正在读取渔护…")
                .font(DS.Typography.rounded(13))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
    }

    private var emptyView: some View {
        VStack(spacing: DS.Spacing.md) {
            Image(systemName: "book.closed")
                .font(.system(size: 34))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            Text("图鉴目录暂无条目")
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

    // MARK: - 网格

    private var grid: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                headerRow
                LazyVGrid(columns: adaptiveColumns, spacing: DS.Spacing.md) {
                    ForEach(entries, id: \.id) { key in
                        card(for: key)
                    }
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.vertical, DS.Spacing.md)
        }
    }

    private var adaptiveColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 150), spacing: DS.Spacing.md)]
    }

    private var headerRow: some View {
        HStack {
            Text("已解锁 \(unlockedCount)/\(entries.count)")
                .font(DS.Typography.rounded(15, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Spacer()
            Text("首次入护 / 最大体长 / 尾数")
                .font(DS.Typography.rounded(11))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
    }

    private func card(for key: CodexKey) -> some View {
        let entry = store.profile.codex[key.id]
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if let entry {
                revealedHeader(key: key, entry: entry)
                infoRow(label: "首次入护", value: Self.dayFormatter.string(from: Date(timeIntervalSince1970: entry.firstCaughtAt)))
                infoRow(label: "最大体长", value: String(format: "%.1f cm", entry.maxLengthM * 100.0))
                infoRow(label: "累计尾数", value: "\(entry.count) 尾")
            } else {
                lockedHeader
                Text("未解锁")
                    .font(DS.Typography.rounded(12))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
            }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.Palette.surface.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .strokeBorder(
                    entry == nil
                        ? DS.Palette.inkDim.swiftUI.opacity(0.18)
                        : DS.Palette.accent.swiftUI.opacity(0.35),
                    lineWidth: 1
                )
        )
    }

    @ViewBuilder
    private func revealedHeader(key: CodexKey, entry: CodexEntrySnapshot) -> some View {
        HStack(alignment: .top) {
            Image(systemName: "fish.fill")
                .font(.system(size: 20))
                .foregroundStyle(DS.Palette.accent.swiftUI)
            VStack(alignment: .leading, spacing: 2) {
                Text(key.displayName)
                    .font(DS.Typography.rounded(14, weight: .bold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                if let rarity = rarity(for: key) {
                    rarityBadge(rarity)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var lockedHeader: some View {
        HStack(alignment: .top) {
            Image(systemName: "fish")
                .font(.system(size: 20))
                .foregroundStyle(DS.Palette.inkDim.swiftUI.opacity(0.5))
            Spacer(minLength: 0)
        }
    }

    private func rarityBadge(_ rarity: Rarity) -> some View {
        Text(rarity.displayName)
            .font(DS.Typography.rounded(10, weight: .semibold))
            .foregroundStyle(rarityColor(rarity).swiftUI)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(rarityColor(rarity).swiftUI.opacity(0.16), in: Capsule())
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(DS.Typography.rounded(11))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            Spacer()
            Text(value)
                .font(DS.Typography.rounded(12, weight: .medium))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
        }
    }

    private func rarity(for key: CodexKey) -> Rarity? {
        guard let species = VisualSpec.FishSpecies(rawValue: key.speciesKey) else { return nil }
        return CodexCatalog.rarity(species: species, isBig: key.stageKey == CodexKey.stageAdult)
    }

    private func rarityColor(_ rarity: Rarity) -> DSColor {
        switch rarity {
        case .common: return DS.Palette.inkDim
        case .rare: return DS.Palette.warn
        case .epic: return DS.Palette.floatRed
        }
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
        CodexView()
    }
}
