import SwiftUI

/// R5-H：钓场选择页（推入设置栈，系统返回按钮 + 边缘左滑返回）。
///
/// 三档水域卡片展示水深、主力鱼种与窗口 / 鱼口系数；未解锁条目灰化并说明解锁条件，
/// 本页不执行解锁（解锁由主循环按钓获数判定）。已解锁点击后写入 `selectedZone`、
/// 落盘并返回上一页。
struct ZoneSelectView: View {

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = ProfileStore.shared

    private enum Phase: Equatable {
        case loading
        case loaded
        case error(String)
    }

    @State private var phase: Phase = .loading

    private var zones: [WaterZone] { WaterZone.allCases }

    var body: some View {
        ZStack {
            backgroundGradient
            content
        }
        .navigationTitle("钓场选择")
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
            if zones.isEmpty {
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
            Text("正在读取钓场…")
                .font(DS.Typography.rounded(13))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
    }

    private var emptyView: some View {
        VStack(spacing: DS.Spacing.md) {
            Image(systemName: "map")
                .font(.system(size: 34))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            Text("钓场目录暂无条目")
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
                Text("选择后立即生效，返回主界面按当前钓场开局")
                    .font(DS.Typography.rounded(12))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
                LazyVStack(spacing: DS.Spacing.md) {
                    ForEach(zones) { zone in
                        card(for: zone)
                    }
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.vertical, DS.Spacing.md)
        }
    }

    private func card(for zone: WaterZone) -> some View {
        let unlocked = store.profile.unlockedZones.contains(zone.rawValue)
        let selected = store.profile.selectedZone == zone.rawValue
        let card = VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(zone.displayName)
                        .font(DS.Typography.rounded(16, weight: .bold))
                        .foregroundStyle(unlocked ? DS.Palette.inkLight.swiftUI : DS.Palette.inkDim.swiftUI)
                    Text(zone.subtitle)
                        .font(DS.Typography.rounded(12))
                        .foregroundStyle(DS.Palette.inkDim.swiftUI)
                }
                Spacer()
                if selected {
                    Text("当前钓场")
                        .font(DS.Typography.rounded(11, weight: .semibold))
                        .foregroundStyle(DS.Palette.accent.swiftUI)
                } else if !unlocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(DS.Palette.inkDim.swiftUI)
                }
            }
            statsRow(for: zone)
            if !unlocked {
                Text(Self.unlockHint(for: zone))
                    .font(DS.Typography.rounded(11))
                    .foregroundStyle(DS.Palette.warn.swiftUI.opacity(0.9))
            }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            unlocked ? DS.Palette.surface.swiftUI : DS.Palette.surface.swiftUI.opacity(0.5),
            in: RoundedRectangle(cornerRadius: DS.Radius.md)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .strokeBorder(
                    selected
                        ? DS.Palette.accent.swiftUI.opacity(0.4)
                        : DS.Palette.inkDim.swiftUI.opacity(0.18),
                    lineWidth: 1
                )
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(unlocked ? "\(zone.displayName)，\(zone.subtitle)" : "\(zone.displayName)，未解锁")

        return Group {
            if unlocked {
                Button {
                    select(zone)
                } label: {
                    card
                }
                .buttonStyle(PressableButtonStyle())
            } else {
                card
            }
        }
    }

    private func statsRow(for zone: WaterZone) -> some View {
        HStack(spacing: DS.Spacing.lg) {
            statItem(label: "水深", value: String(format: "%.1f m", zone.depthM))
            statItem(label: "主钓鱼种", value: zone.mainSpecies.displayName)
            statItem(label: "窗口", value: String(format: "×%.2f", zone.windowScale))
            statItem(label: "鱼口", value: String(format: "×%.2f", zone.biteRateScale))
        }
    }

    private func statItem(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(DS.Typography.rounded(10))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            Text(value)
                .font(DS.Typography.rounded(12, weight: .medium))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
        }
    }

    private static func unlockHint(for zone: WaterZone) -> String {
        switch zone {
        case .pond: return "新手默认开放"
        case .reservoir: return "在休闲塘累计钓获后由主流程解锁"
        case .giant: return "在水库累计钓获后由主流程解锁"
        }
    }

    // MARK: - 写操作

    private func select(_ zone: WaterZone) {
        var profile = store.profile
        profile.selectedZone = zone.rawValue
        store.apply(profile)
        dismiss()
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
        ZoneSelectView()
    }
}
