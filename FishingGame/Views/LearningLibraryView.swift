import SwiftUI

/// 学习资料目录页（由首页 `fullScreenCover` 弹出）。
///
/// - 左上角返回按钮 + 左缘右滑手势返回；不调用 `interactiveDismissDisabled`，
///   系统边缘下滑关闭链路保持可用。
/// - 检索走 `LearningCatalog.search(_:)`；分类走 `LearningCatalog.articles(in:)`；
///   收藏与已读状态来自 `LearningProgressStore.shared`。
/// - 进度读档失败仅在顶部给出内联提示，不阻断目录浏览。
struct LearningLibraryView: View {

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = LearningProgressStore.shared

    private let onStartFishing: () -> Void
    private let onOpenTuning: () -> Void

    init(onStartFishing: @escaping () -> Void = {},
         onOpenTuning: @escaping () -> Void = {}) {
        self.onStartFishing = onStartFishing
        self.onOpenTuning = onOpenTuning
    }

    private enum Phase {
        case loading
        case ready
    }

    @State private var phase: Phase = .loading
    @State private var query: String = ""
    @State private var selectedCategory: LearningCategory?
    @State private var favoritesOnly: Bool = false
    @State private var notice: String?
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                backgroundGradient
                content
            }
            .navigationDestination(for: String.self) { articleID in
                if let article = LearningCatalog.all.first(where: { $0.id == articleID }) {
                    LearningDetailView(
                        article: article,
                        onStartFishing: onStartFishing,
                        onOpenTuning: onOpenTuning
                    )
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .onAppear { refresh() }
        .gesture(edgeSwipeToDismiss)
    }

    // MARK: - 主体三态

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            loadingView
        case .ready:
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    headerBar
                    if let notice {
                        noticeBanner(notice)
                    }
                    searchField
                    categoryChips
                    favoritesToggle
                    if let recent = recentArticle {
                        recentSection(recent)
                    }
                    if filtered.isEmpty {
                        emptyState
                    } else {
                        articleList
                    }
                }
                .padding(.horizontal, DS.Spacing.lg)
                .padding(.vertical, DS.Spacing.md)
            }
        }
    }

    private var loadingView: some View {
        VStack(spacing: DS.Spacing.md) {
            ProgressView()
                .tint(DS.Palette.accent.swiftUI)
            Text("正在读取学习资料…")
                .font(DS.Typography.rounded(13))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
    }

    private var emptyState: some View {
        VStack(spacing: DS.Spacing.md) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 34))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            Text("没有匹配的学习篇目")
                .font(DS.Typography.rounded(15, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Text("换个关键词，或清除分类与收藏筛选")
                .font(DS.Typography.rounded(12))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
                .multilineTextAlignment(.center)
            Button {
                clearFilters()
            } label: {
                Text("清除筛选")
                    .font(DS.Typography.rounded(14, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent.swiftUI)
                    .padding(.horizontal, DS.Spacing.lg)
                    .padding(.vertical, DS.Spacing.sm)
                    .background(DS.Palette.accent.swiftUI.opacity(0.16), in: Capsule())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityHint("清空搜索词、分类与收藏筛选")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DS.Spacing.xl)
    }

    // MARK: - 顶部导航条

    private var headerBar: some View {
        HStack(spacing: DS.Spacing.md) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                    .frame(width: 44, height: 44)
                    .background(DS.Palette.surface.swiftUI, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("返回")

            Text("学习资料 · \(LearningCatalog.totalCount) 篇 · \(LearningCatalog.categoryCounts.count) 类")
                .font(DS.Typography.rounded(16, weight: .bold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
                .multilineTextAlignment(.leading)
                .minimumScaleFactor(0.8)
                .lineLimit(2)

            Spacer(minLength: 0)
        }
    }

    private func noticeBanner(_ text: String) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(DS.Palette.warn.swiftUI)
            Text(text)
                .font(DS.Typography.rounded(12))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.md)
        .background(DS.Palette.warn.swiftUI.opacity(0.14),
                    in: RoundedRectangle(cornerRadius: DS.Radius.sm))
        .accessibilityElement(children: .combine)
    }

    // MARK: - 检索与筛选

    private var searchField: some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            TextField("搜索标题、关键词、正文", text: $query)
                .font(DS.Typography.rounded(14))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.never)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(DS.Palette.inkDim.swiftUI)
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("清除搜索词")
            }
        }
        .padding(.horizontal, DS.Spacing.md)
        .padding(.vertical, DS.Spacing.sm)
        .background(DS.Palette.surface.swiftUI, in: Capsule())
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Spacing.sm) {
                chip(title: "全部", count: LearningCatalog.totalCount, isSelected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(LearningCategory.allCases) { category in
                    let count = LearningCatalog.categoryCounts[category] ?? 0
                    chip(title: category.displayName, count: count,
                         isSelected: selectedCategory == category) {
                        selectedCategory = category
                    }
                }
            }
        }
    }

    private func chip(title: String, count: Int, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                Text("\(count)")
                    .font(DS.Typography.rounded(11, weight: .semibold))
            }
            .font(DS.Typography.rounded(13, weight: .medium))
            .foregroundStyle(isSelected
                             ? DS.Palette.background.swiftUI
                             : DS.Palette.inkLight.swiftUI)
            .padding(.horizontal, DS.Spacing.md)
            .padding(.vertical, DS.Spacing.sm)
            .background(
                isSelected
                ? DS.Palette.accent.swiftUI
                : DS.Palette.surfaceAlt.swiftUI.opacity(0.6),
                in: Capsule()
            )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("\(title)，\(count) 篇")
    }

    private var favoritesToggle: some View {
        Button {
            favoritesOnly.toggle()
        } label: {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: favoritesOnly ? "star.fill" : "star")
                    .foregroundStyle(favoritesOnly ? DS.Palette.warn.swiftUI : DS.Palette.inkDim.swiftUI)
                Text("只看收藏")
                    .font(DS.Typography.rounded(13, weight: .medium))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                Text("\(store.favorites.count)")
                    .font(DS.Typography.rounded(11, weight: .semibold))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DS.Spacing.md)
            .padding(.vertical, DS.Spacing.sm)
            .background(DS.Palette.surface.swiftUI.opacity(0.7),
                        in: Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(favoritesOnly ? "取消只看收藏" : "只看收藏")
    }

    // MARK: - 最近阅读

    private var recentArticle: LearningArticle? {
        guard let lastID = store.lastReadID else { return nil }
        return LearningCatalog.all.first { $0.id == lastID }
    }

    private func recentSection(_ article: LearningArticle) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("最近阅读")
                .font(DS.Typography.rounded(13, weight: .semibold))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            articleCard(article, isRecent: true)
        }
    }

    // MARK: - 目录列表

    private var articleList: some View {
        LazyVStack(spacing: DS.Spacing.md) {
            ForEach(filtered) { article in
                articleCard(article, isRecent: article.id == store.lastReadID)
            }
        }
    }

    private func articleCard(_ article: LearningArticle, isRecent: Bool) -> some View {
        let read = store.isRead(article.id)
        let favorite = store.isFavorite(article.id)
        let color = Self.categoryColor(for: article.category)

        return HStack(spacing: DS.Spacing.md) {
            Rectangle()
                .fill(color.swiftUI)
                .frame(width: 4)
                .frame(maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: DS.Spacing.sm) {
                    Text(article.title)
                        .font(DS.Typography.rounded(15, weight: .bold))
                        .foregroundStyle(DS.Palette.inkLight.swiftUI)
                        .multilineTextAlignment(.leading)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: DS.Spacing.sm)
                    favoriteButton(for: article, isFavorite: favorite)
                }

                Text(article.conclusion)
                    .font(DS.Typography.rounded(13))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
                    .fixedSize(horizontal: false, vertical: true)

                if let firstPoint = article.points.first {
                    HStack(alignment: .top, spacing: 4) {
                        Text("·")
                        Text(firstPoint)
                    }
                    .font(DS.Typography.rounded(12))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: DS.Spacing.sm) {
                    Text(article.category.displayName)
                        .font(DS.Typography.rounded(11, weight: .semibold))
                        .foregroundStyle(color.swiftUI)
                    if read {
                        Text("已读")
                            .font(DS.Typography.rounded(11))
                            .foregroundStyle(DS.Palette.accent.swiftUI)
                    }
                    if isRecent {
                        Text("最近阅读")
                            .font(DS.Typography.rounded(11, weight: .semibold))
                            .foregroundStyle(DS.Palette.warn.swiftUI)
                    }
                }
            }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.Palette.surface.swiftUI,
                    in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .strokeBorder(
                    isRecent
                    ? DS.Palette.accent.swiftUI.opacity(0.45)
                    : DS.Palette.inkDim.swiftUI.opacity(0.18),
                    lineWidth: 1
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: DS.Radius.md))
        .onTapGesture { path.append(article.id) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(article.title)，\(article.conclusion)")
        .accessibilityHint(read ? "已读，点击查看详情" : "未读，点击查看详情")
    }

    private func favoriteButton(for article: LearningArticle, isFavorite: Bool) -> some View {
        Button {
            store.toggleFavorite(article.id)
        } label: {
            Image(systemName: isFavorite ? "star.fill" : "star")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isFavorite
                                 ? DS.Palette.warn.swiftUI
                                 : DS.Palette.inkDim.swiftUI)
                .frame(width: 32, height: 32)
                .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(isFavorite ? "取消收藏《\(article.title)》" : "收藏《\(article.title)》")
    }

    // MARK: - 筛选计算

    private var filtered: [LearningArticle] {
        let searched = LearningCatalog.search(query)
        let categorized: [LearningArticle]
        if let selectedCategory {
            categorized = LearningCatalog.articles(in: selectedCategory)
        } else {
            categorized = LearningCatalog.all
        }
        var result = categorized.filter { searched.contains($0) }
        if favoritesOnly {
            result = result.filter { store.favorites.contains($0.id) }
        }
        return result
    }

    private func clearFilters() {
        query = ""
        selectedCategory = nil
        favoritesOnly = false
    }

    // MARK: - 读档校验

    private func refresh() {
        phase = .loading
        if let data = UserDefaults.standard.data(forKey: LearningProgressStore.storageKey),
           LearningProgressStore.decode(data) == nil {
            store.load()
            notice = "学习进度存档解析失败，已按可恢复部分重建收藏与已读"
        } else {
            notice = nil
        }
        phase = .ready
    }

    // MARK: - 样式

    private static func categoryColor(for category: LearningCategory) -> DSColor {
        switch category {
        case .floatBasics: return DS.Palette.accent
        case .tuning: return DS.Palette.warn
        case .gear: return DS.Palette.sky
        case .field: return DS.Palette.waterTop
        }
    }

    private var backgroundGradient: some View {
        LinearGradient(
            colors: [DS.Palette.background.swiftUI, DS.Palette.waterDeep.swiftUI],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    private var edgeSwipeToDismiss: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                if value.startLocation.x < 60, value.translation.width > 120 {
                    dismiss()
                }
            }
    }
}
