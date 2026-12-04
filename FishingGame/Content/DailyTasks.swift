import Foundation

// MARK: - R5 D 段：每日任务纯逻辑层
//
// 本文件只承载任务模型、确定性生成与进度推进，不依赖 UI / 存档 / 随机数。
// 所有时间相关判定均由调用方显式传入 `Date` 或时间戳（`Double` 秒），
// 类型内部不出现裸 `Date()`，保证单测可复现。
//
// 数值唯一来源：`ContentSpec.Task.*` / `ContentSpec.Economy.*`，禁止散落魔法数字。

/// 每日任务类型。
enum DailyTaskKind: String, Codable, CaseIterable {
    /// 累计钓获 N 尾（不限鱼种）。
    case catchCount
    /// 钓获指定鱼种 N 尾。
    case targetSpecies
    /// 限定窗口内入护 N 尾。
    case timedCatch
}

/// 单条每日任务（内存态；持久化镜像见 `TaskRecord`）。
struct DailyTask: Codable, Equatable, Identifiable {

    // MARK: 持久化字段

    var id: String
    var kind: DailyTaskKind
    var target: Int
    var speciesKey: String?
    var windowSeconds: Int?
    var reward: Int
    var progress: Int
    var completedAt: Double?

    // MARK: 派生状态

    var isCompleted: Bool { completedAt != nil }

    /// 中文可读标题。
    var title: String {
        switch kind {
        case .catchCount:
            return "钓获 \(target) 尾"
        case .targetSpecies:
            return "钓获 \(target) 尾\(Self.speciesDisplayName(speciesKey))"
        case .timedCatch:
            return "\(windowSeconds ?? 0) 秒内入护 \(target) 尾"
        }
    }

    /// 进度文案，如「3/5」。
    var progressText: String {
        "\(min(progress, target))/\(target)"
    }

    // MARK: 工具

    private static func speciesDisplayName(_ key: String?) -> String {
        guard let key else { return "" }
        return VisualSpec.FishSpecies(rawValue: key)?.displayName ?? key
    }
}

/// 存档持久化镜像：字段与 `DailyTask` 一一对应，供 `PlayerProfile.tasks` 引用。
/// 解码走宽松路径（E 段 `ProfileStore` 逐字段补默认），本类型只做纯数据搬运。
struct TaskRecord: Codable, Equatable {

    var id: String
    var kind: DailyTaskKind
    var target: Int
    var speciesKey: String?
    var windowSeconds: Int?
    var reward: Int
    var progress: Int
    var completedAt: Double?

    init(task: DailyTask) {
        self.id = task.id
        self.kind = task.kind
        self.target = task.target
        self.speciesKey = task.speciesKey
        self.windowSeconds = task.windowSeconds
        self.reward = task.reward
        self.progress = task.progress
        self.completedAt = task.completedAt
    }

    /// 还原为内存态任务。
    var asTask: DailyTask {
        DailyTask(
            id: id,
            kind: kind,
            target: target,
            speciesKey: speciesKey,
            windowSeconds: windowSeconds,
            reward: reward,
            progress: progress,
            completedAt: completedAt
        )
    }
}

/// 每日任务确定性工厂：同 `dayKey + seed` 生成结果幂等，跨日 / 跨 seed 可复现。
enum DailyTaskFactory {

    /// 固定日历：公历 + Asia/Shanghai 时区（上海无夏令时，兜底 UTC+8）。
    static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")
            ?? TimeZone(secondsFromGMT: 8 * 3600)
            ?? TimeZone.current
        return cal
    }()

    // MARK: - 换日口径

    /// 以 `ContentSpec.Task.resetHour`（04:00）为界的日键，格式 `yyyy-MM-dd`。
    /// 凌晨 00:00–03:59 的钓获计入前一天；04:00 起计入当天。
    static func dayKey(for date: Date) -> String {
        let shifted = date.addingTimeInterval(-Double(ContentSpec.Task.resetHour) * 3600)
        let comps = calendar.dateComponents([.year, .month, .day], from: shifted)
        let year = comps.year ?? 1970
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    // MARK: - 生成

    /// 按日键 + 种子生成恰 `ContentSpec.Task.dailyCount` 条任务。
    /// 模板顺序固定：
    /// 1. `catchCount`：累计 `catchCount` 尾；
    /// 2. `targetSpecies`：钓获 `speciesCount` 尾种子派生鱼种；
    /// 3. `timedCatch`：`timedSeconds` 秒内入护 `timedCount` 尾。
    static func generate(dayKey: String, seed: UInt64) -> [DailyTask] {
        var rng = DeterministicRNG(state: mixSeed(dayKey: dayKey, seed: seed))

        let speciesPool = VisualSpec.FishSpecies.allCases
        let speciesIndex = Int(rng.next() % UInt64(speciesPool.count))
        let species = speciesPool[speciesIndex]

        let reward0 = rewardBand(index: 0, rng: &rng)
        let reward1 = rewardBand(index: 1, rng: &rng)
        let reward2 = rewardBand(index: 2, rng: &rng)

        return [
            DailyTask(
                id: "\(DailyTaskKind.catchCount.rawValue)-\(dayKey)",
                kind: .catchCount,
                target: ContentSpec.Task.catchCount,
                speciesKey: nil,
                windowSeconds: nil,
                reward: reward0,
                progress: 0,
                completedAt: nil
            ),
            DailyTask(
                id: "\(DailyTaskKind.targetSpecies.rawValue)-\(dayKey)",
                kind: .targetSpecies,
                target: ContentSpec.Task.speciesCount,
                speciesKey: species.rawValue,
                windowSeconds: nil,
                reward: reward1,
                progress: 0,
                completedAt: nil
            ),
            DailyTask(
                id: "\(DailyTaskKind.timedCatch.rawValue)-\(dayKey)",
                kind: .timedCatch,
                target: ContentSpec.Task.timedCount,
                speciesKey: nil,
                windowSeconds: ContentSpec.Task.timedSeconds,
                reward: reward2,
                progress: 0,
                completedAt: nil
            )
        ]
    }

    /// 按日期 + 种子生成（日期先经 04:00 换日口径折算为日键）。
    static func generate(for date: Date, seed: UInt64) -> [DailyTask] {
        generate(dayKey: dayKey(for: date), seed: seed)
    }

    // MARK: - 进度推进

    /// 按一次钓获推进任务进度（inout 变体）。
    ///
    /// - Parameters:
    ///   - tasks: 当日任务数组。
    ///   - caughtSpeciesKey: 本次钓获鱼种 rawValue（crucian / carp / grass / black）。
    ///   - now: 本次钓获时间戳（秒，调用方显式传入；禁止裸 `Date()`）。
    ///   - timedWindowAnchor: `timedCatch` 窗口起点时间戳；`nil` 表示窗口尚未开启，
    ///     本次钓获视为窗口首钓并计入，调用方随后应以 `now` 作为锚点继续判定。
    ///
    /// 判定口径：
    /// - `catchCount`：任意钓获计入；
    /// - `targetSpecies`：鱼种与 `speciesKey` 一致才计入；
    /// - `timedCatch`：锚点非空时仅当 `0 ≤ now − anchor ≤ windowSeconds` 计入，
    ///   超出窗口的钓获不计入；窗口重新开启由调用方重置锚点。
    /// 已完成任务不再推进；进度达到目标即落 `completedAt = now`。
    static func advance(
        _ tasks: inout [DailyTask],
        caughtSpeciesKey: String,
        now: Double,
        timedWindowAnchor: Double?
    ) {
        for index in tasks.indices {
            tasks[index] = advanced(
                tasks[index],
                caughtSpeciesKey: caughtSpeciesKey,
                now: now,
                timedWindowAnchor: timedWindowAnchor
            )
        }
    }

    /// 纯函数变体：返回推进后的新任务，不改动入参。
    static func advanced(
        _ task: DailyTask,
        caughtSpeciesKey: String,
        now: Double,
        timedWindowAnchor: Double?
    ) -> DailyTask {
        guard !task.isCompleted else { return task }

        var counted = false
        switch task.kind {
        case .catchCount:
            counted = true
        case .targetSpecies:
            counted = task.speciesKey == caughtSpeciesKey
        case .timedCatch:
            if let anchor = timedWindowAnchor {
                let elapsed = now - anchor
                let window = Double(task.windowSeconds ?? 0)
                counted = elapsed >= 0 && elapsed <= window
            } else {
                counted = true
            }
        }
        guard counted else { return task }

        var task = task
        task.progress = min(task.target, task.progress + 1)
        if task.progress >= task.target {
            task.completedAt = now
        }
        return task
    }

    // MARK: - 私有确定性工具

    /// 日键 + 种子混合为 64 位确定性状态（纯哈希，不调用系统随机源）。
    private static func mixSeed(dayKey: String, seed: UInt64) -> UInt64 {
        var h = seed
        for byte in dayKey.utf8 {
            h = (h &<< 5) &- h
            h = h &+ UInt64(byte)
        }
        return h
    }

    /// 按难度档位取奖励区间，区间内由种子确定性抖动；三档区间首尾相接，
    /// 保证奖励随难度递增且整体落在 `[taskRewardMin, taskRewardMax]`。
    private static func rewardBand(index: Int, rng: inout DeterministicRNG) -> Int {
        // 注意：不要用 min / max 作局部变量名，否则会遮蔽 Swift 的同名函数。
        let lowBound = ContentSpec.Economy.taskRewardMin
        let highBound = ContentSpec.Economy.taskRewardMax
        let span = highBound - lowBound
        let tier = Swift.max(0, Swift.min(index, DailyTaskKind.allCases.count - 1))
        let low = lowBound + span * tier / DailyTaskKind.allCases.count
        let high = lowBound + span * (tier + 1) / DailyTaskKind.allCases.count
        let width = UInt64(Swift.max(0, high - low))
        let jitter = width == 0 ? 0 : rng.next() % (width + 1)
        let raw = low + Int(jitter)
        return Swift.min(highBound, Swift.max(lowBound, raw))
    }
}

/// splitmix64 确定性伪随机状态机：同状态序列输出固定，供任务生成复用。
private struct DeterministicRNG {
    private var state: UInt64

    init(state: UInt64) {
        self.state = state
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
