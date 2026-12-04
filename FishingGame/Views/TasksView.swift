import SwiftUI

/// R5-H：每日任务页（推入设置栈，系统返回按钮 + 边缘左滑返回）。
///
/// 读取 `ProfileStore.shared.profile.tasks`；当日任务为空或日键跨天时，
/// 由 `DailyTaskFactory` 按 04:00 换日口径生成三条并写档。刷新倒计时按
/// `DailyTaskFactory.calendar` 与 `ContentSpec.Task.resetHour` 计算，不裸算时区。
struct TasksView: View {

    @ObservedObject private var store = ProfileStore.shared

    private enum Phase: Equatable {
        case loading
        case loaded
        case error(String)
    }

    @State private var phase: Phase = .loading
    @State private var now = Date()

    private let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private var dayKey: String {
        DailyTaskFactory.dayKey(for: now)
    }

    private var tasks: [DailyTask] {
        store.profile.tasks.map { $0.asTask }
    }

    var body: some View {
        ZStack {
            backgroundGradient
            content
        }
        .navigationTitle("每日任务")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { refresh() }
        .onReceive(timer) { now = $0 }
    }

    // MARK: - 主体状态

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            loadingView
        case .loaded:
            if tasks.isEmpty {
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
            Text("正在读取任务…")
                .font(DS.Typography.rounded(13))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
        }
    }

    private var emptyView: some View {
        VStack(spacing: DS.Spacing.md) {
            Image(systemName: "checklist")
                .font(.system(size: 34))
                .foregroundStyle(DS.Palette.inkDim.swiftUI)
            Text("今日任务还未生成")
                .font(DS.Typography.rounded(15, weight: .semibold))
                .foregroundStyle(DS.Palette.inkLight.swiftUI)
            Button("重新生成") { ensureTasksAndReload() }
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
                LazyVStack(spacing: DS.Spacing.md) {
                    ForEach(tasks) { task in
                        row(for: task)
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
                Text("今日 \(tasks.count) 条任务")
                    .font(DS.Typography.rounded(16, weight: .bold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                Text("距下次刷新 \(countdownText)")
                    .font(DS.Typography.rounded(12))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
            }
            Spacer()
            Image(systemName: "clock")
                .font(.system(size: 26))
                .foregroundStyle(DS.Palette.accent.swiftUI.opacity(0.8))
        }
        .padding(DS.Spacing.lg)
        .background(DS.Palette.surface.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
    }

    private func row(for task: DailyTask) -> some View {
        let progress = min(task.progress, task.target)
        let fraction = task.target > 0 ? Double(progress) / Double(task.target) : 0
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack {
                Text(task.title)
                    .font(DS.Typography.rounded(15, weight: .semibold))
                    .foregroundStyle(DS.Palette.inkLight.swiftUI)
                Spacer()
                if task.isCompleted {
                    Text("已完成")
                        .font(DS.Typography.rounded(11, weight: .semibold))
                        .foregroundStyle(DS.Palette.accent.swiftUI)
                }
            }
            HStack(spacing: DS.Spacing.sm) {
                ProgressView(value: fraction)
                    .tint(task.isCompleted ? DS.Palette.accent.swiftUI : DS.Palette.warn.swiftUI)
                Text(task.progressText)
                    .font(DS.Typography.rounded(12, weight: .medium))
                    .foregroundStyle(DS.Palette.inkDim.swiftUI)
                    .frame(minWidth: 44, alignment: .trailing)
            }
            HStack {
                Text("奖励 \(task.reward) 金币")
                    .font(DS.Typography.rounded(12))
                    .foregroundStyle(DS.Palette.warn.swiftUI)
                Spacer()
                if task.isCompleted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(DS.Palette.accent.swiftUI)
                }
            }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.Palette.surface.swiftUI, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.md)
                .strokeBorder(
                    task.isCompleted
                        ? DS.Palette.accent.swiftUI.opacity(0.35)
                        : DS.Palette.inkDim.swiftUI.opacity(0.18),
                    lineWidth: 1
                )
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - 换日与倒计时

    /// 下一次 04:00（以 `DailyTaskFactory.calendar` 固定上海时区口径）。
    private var nextReset: Date {
        let calendar = DailyTaskFactory.calendar
        var components = calendar.dateComponents([.year, .month, .day], from: now)
        components.hour = ContentSpec.Task.resetHour
        components.minute = 0
        components.second = 0
        guard let todayReset = calendar.date(from: components) else {
            return now.addingTimeInterval(24 * 3600)
        }
        if now < todayReset {
            return todayReset
        }
        return calendar.date(byAdding: .day, value: 1, to: todayReset) ?? todayReset
    }

    private var countdownText: String {
        let interval = max(0, nextReset.timeIntervalSince(now))
        let hours = Int(interval) / 3600
        let minutes = (Int(interval) % 3600) / 60
        return String(format: "%02d:%02d", hours, minutes)
    }

    // MARK: - 任务生成与写档

    private func ensureTasksAndReload() {
        let currentDayKey = dayKey
        let needsGenerate = store.profile.taskDayKey != currentDayKey || store.profile.tasks.isEmpty
        guard needsGenerate else {
            phase = .loaded
            return
        }
        let generated = DailyTaskFactory.generate(for: now, seed: Self.seed(for: currentDayKey))
        var profile = store.profile
        profile.tasks = generated.map { TaskRecord(task: $0) }
        profile.taskDayKey = currentDayKey
        store.apply(profile)
        phase = .loaded
    }

    /// 由日键派生 64 位确定性种子（纯哈希，不调用系统随机源）。
    private static func seed(for dayKey: String) -> UInt64 {
        var h: UInt64 = 0x9E3779B97F4A7C15
        for byte in dayKey.utf8 {
            h = (h &<< 5) &- h
            h = h &+ UInt64(byte)
        }
        return h
    }

    private func refresh() {
        phase = .loading
        if let data = UserDefaults.standard.data(forKey: ProfileStore.storageKey),
           ProfileStore.decode(data) == nil {
            store.load()
            phase = .error("存档解析失败，已按可恢复部分重建渔护")
            return
        }
        ensureTasksAndReload()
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
        TasksView()
    }
}
