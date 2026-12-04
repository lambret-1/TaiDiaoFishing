import SwiftUI

/// R5-H：装备商店页（推入设置栈，系统返回按钮 + 边缘左滑返回）。
///
/// 竿 / 线 / 漂三组共九件；购买扣币并写入 `ownedGear`，已拥有可装备到对应槽位。
/// 金币不足时按钮禁用并内联提示差额，不弹系统弹窗。数据读写均经 `ProfileStore`。
struct ShopView: View {

    @ObservedObject private var store = ProfileStore.shared

    private enum Phase: Equatable {
        case loading
        case loaded
        case error(String)
    }

    @State private var phase: Phase = .loading
    @State private var notice: String?

    private enum GearGroup: String, CaseIterable {
        case rod = "竿"
        case line = "线"
        case bobber = "漂"
    }

    private struct GearRow: Identifiable {
        let id: String
        let group: GearGroup
        let title: String
        let stats: [(label: String, value: String)]
        let price: Int
    }

    var body: some View {
        ZStack {
            backgroundGradient
            content
        }
        .navigationTitle("装备商店")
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
            if rows.isEmpty {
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
            Text("正在读取装备…")
                .font(DS.Typography.rounded(13))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
    }

    private var emptyView: some View {
        VStack(spacing: DS.Spacing.md) {
            Image(systemName: "shippingbox")
                .font(.system(size: 34))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            Text("商品目录暂无条目")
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
                headerCard
                if let notice {
                    noticeBanner(notice)
                }
                ForEach(GearGroup.allCases, id: \.self) { group in
                    sectionHeader(group)
                    LazyVStack(spacing: DS.Spacing.md) {
                        ForEach(rows(in: group)) { row in
                            card(for: row)
                        }
                    }
                }
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.vertical, DS.Spacing.md)
        }
    }

    private var headerCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("持有金币")
                    .font(DS.Typography.rounded(12))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
                Text("\(store.profile.coins)")
                    .font(DS.Typography.rounded(22, weight: .bold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
            }
            Spacer()
            Image(systemName: "creditcard")
                .font(.system(size: 26))
                .foregroundStyle(DS.Palette.accent.swiftUI.opacity(0.8))
        }
        .padding(DS.Spacing.lg)
        .background(DS.Palette.surface.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
    }

    private func noticeBanner(_ text: String) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "info.circle")
                .foregroundStyle(DS.Palette.warn.swiftUI)
            Text(text)
                .font(DS.Typography.rounded(13))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Spacer()
        }
        .padding(DS.Spacing.md)
        .background(DS.Palette.warn.swiftUI.opacity(0.14), in: RoundedRectangle(cornerRadius: DS.Radius.sm))
    }

    private func sectionHeader(_ group: GearGroup) -> some View {
        Text(group.rawValue)
            .font(DS.Typography.rounded(14, weight: .semibold))
            .foregroundStyle(DS.Palette.inkDim.swiftUI)
            .padding(.top, DS.Spacing.sm)
    }

    private func card(for row: GearRow) -> some View {
        let owned = store.profile.ownedGear.contains(row.id)
        let equipped = isEquipped(row)
        let affordable = EconomyEngine.canAfford(coins: store.profile.coins, price: row.price)
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack {
                Text(row.title)
                    .font(DS.Typography.rounded(15, weight: .bold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                Spacer()
                if equipped {
                    Text("装备中")
                        .font(DS.Typography.rounded(11, weight: .semibold))
                        .foregroundStyle(DS.Palette.accent.swiftUI)
                } else if owned {
                    Text("已拥有")
                        .font(DS.Typography.rounded(11, weight: .medium))
                        .foregroundStyle(DS.Palette.inkDim.swiftUI)
                }
            }
            statsGrid(row.stats)
            HStack {
                Text("\(row.price) 金币")
                    .font(DS.Typography.rounded(14, weight: .bold))
                    .foregroundStyle(DS.Palette.warn.swiftUI)
                Spacer()
                actionButton(for: row, owned: owned, equipped: equipped, affordable: affordable)
            }
            if !owned && !affordable {
                Text("还差 \(row.price - store.profile.coins) 金币")
                    .font(DS.Typography.rounded(11))
                    .foregroundStyle(DS.Palette.danger.swiftUI)
            }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.Palette.surface.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .strokeBorder(
                    equipped
                        ? DS.Palette.accent.swiftUI.opacity(0.4)
                        : DS.Palette.inkDim.swiftUI.opacity(0.18),
                    lineWidth: 1
                )
        )
        .accessibilityElement(children: .combine)
    }

    private func statsGrid(_ stats: [(label: String, value: String)]) -> some View {
        HStack(spacing: DS.Spacing.lg) {
            ForEach(stats, id: \.label) { stat in
                VStack(alignment: .leading, spacing: 2) {
                    Text(stat.label)
                        .font(DS.Typography.rounded(10))
                        .foregroundStyle(DS.Palette.inkDim.swiftUI)
                    Text(stat.value)
                        .font(DS.Typography.rounded(12, weight: .medium))
                        .foregroundStyle(DS.Palette.inkLight.swiftUI)
                }
            }
        }
    }

    @ViewBuilder
    private func actionButton(for row: GearRow, owned: Bool, equipped: Bool, affordable: Bool) -> some View {
        if equipped {
            EmptyView()
        } else if owned {
            Button {
                equip(row)
            } label: {
                Text("装备")
                    .font(DS.Typography.rounded(13, weight: .semibold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                    .padding(.horizontal, DS.Spacing.lg)
                    .padding(.vertical, DS.Spacing.sm)
                    .background(DS.Palette.accent.swiftUI.opacity(0.22), in: Capsule())
            }
            .buttonStyle(PressableButtonStyle())
        } else {
            Button {
                purchase(row)
            } label: {
                Text("购买")
                    .font(DS.Typography.rounded(13, weight: .semibold))
                    .foregroundStyle(affordable ? DS.Palette.inkLight.swiftUI : DS.Palette.inkDim.swiftUI)
                    .padding(.horizontal, DS.Spacing.lg)
                    .padding(.vertical, DS.Spacing.sm)
                    .background(
                        affordable
                            ? DS.Palette.accent.swiftUI
                            : DS.Palette.surfaceAlt.swiftUI.opacity(0.6),
                        in: Capsule()
                    )
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(!affordable)
            .accessibilityHint(affordable ? "购买 \(row.title)" : "金币不足")
        }
    }

    // MARK: - 目录与判定

    private var rows: [GearRow] {
        let rods: [GearRow] = RodTier.allCases.map { tier in
            GearRow(
                id: tier.itemID,
                group: .rod,
                title: tier.displayName,
                stats: [
                    ("抛距", String(format: "%.1f m", tier.castM)),
                    ("控鱼", String(format: "×%.2f", tier.power)),
                    ("拉力", String(format: "%.1f kg", tier.breakKg))
                ],
                price: tier.price
            )
        }
        let lines: [GearRow] = LineTier.allCases.map { tier in
            GearRow(
                id: tier.itemID,
                group: .line,
                title: tier.displayName,
                stats: [
                    ("拉力", String(format: "%.1f kg", tier.tensionKg)),
                    ("窗口", String(format: "×%.2f", tier.windowScale))
                ],
                price: tier.price
            )
        }
        let bobbers: [GearRow] = BobberTier.allCases.map { tier in
            GearRow(
                id: tier.itemID,
                group: .bobber,
                title: tier.displayName,
                stats: [
                    ("吃铅", String(format: "%.1f g", tier.leadG)),
                    ("灵敏度", String(format: "×%.2f", tier.sensitivity)),
                    ("抗风", String(format: "×%.2f", tier.windResist))
                ],
                price: tier.price
            )
        }
        return rods + lines + bobbers
    }

    private func rows(in group: GearGroup) -> [GearRow] {
        rows.filter { $0.group == group }
    }

    private func isEquipped(_ row: GearRow) -> Bool {
        switch row.group {
        case .rod: return store.profile.equippedRod == row.id
        case .line: return store.profile.equippedLine == row.id
        case .bobber: return store.profile.equippedBobber == row.id
        }
    }

    // MARK: - 写操作

    private func purchase(_ row: GearRow) {
        var profile = store.profile
        guard EconomyEngine.canAfford(coins: profile.coins, price: row.price) else {
            notice = "还差 \(row.price - profile.coins) 金币"
            return
        }
        guard !profile.ownedGear.contains(row.id) else { return }
        profile.coins -= row.price
        profile.ownedGear.insert(row.id)
        store.apply(profile)
        notice = "已购入 \(row.title)"
    }

    private func equip(_ row: GearRow) {
        var profile = store.profile
        switch row.group {
        case .rod: profile.equippedRod = row.id
        case .line: profile.equippedLine = row.id
        case .bobber: profile.equippedBobber = row.id
        }
        store.apply(profile)
        notice = "已装备 \(row.title)"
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
        ShopView()
    }
}
