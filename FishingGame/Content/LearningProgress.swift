import Foundation
import Combine

// MARK: - 学习进度持久化（议题八，schema v1）
//
// 键空间独立于既有档案：
// - 主档 `taidiao.learning.v1`，备份 `taidiao.learning.v1.bak`
// - 本 store 全程不读、不写、不重置 `taidiao.stats.v1` 与 `taidiao.profile.v2`，
//   既有统计与档案字节原样保留。
//
// 存档链路沿用 `StatsStore` / `ProfileStore` 的稳妥思路：
// 写盘前先把旧主档复制为备份副本；主档损坏回退备份，备份亦不可用才落空进度，
// 坏字节解码失败以 `nil` 返回，不抛到上层崩溃。

/// 学习进度快照：Codable 值类型，与内存态字段一一对应。
private struct LearningSnapshot: Codable, Equatable {
    var favorites: Set<String>
    var readIDs: Set<String>
    var lastReadID: String?
}

final class LearningProgressStore: ObservableObject {

    static let shared = LearningProgressStore()

    static let storageKey = "taidiao.learning.v1"
    static let backupKey = "taidiao.learning.v1.bak"

    /// 既有档案键：不在本 store 管辖范围，刻意不触碰。
    static let legacyStatsKey = "taidiao.stats.v1"
    static let legacyProfileKey = "taidiao.profile.v2"

    @Published private(set) var favorites: Set<String>
    @Published private(set) var readIDs: Set<String>
    @Published private(set) var lastReadID: String?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        favorites = []
        readIDs = []
        lastReadID = nil
        load()
    }

    // MARK: - 业务操作

    /// 收藏取反：已收藏则取消，未收藏则加入。
    func toggleFavorite(_ articleID: String) {
        if favorites.contains(articleID) {
            favorites.remove(articleID)
        } else {
            favorites.insert(articleID)
        }
        save()
    }

    /// 登记已读，并记录为最近阅读篇目。
    func markRead(_ articleID: String) {
        readIDs.insert(articleID)
        lastReadID = articleID
        save()
    }

    func isFavorite(_ articleID: String) -> Bool {
        favorites.contains(articleID)
    }

    func isRead(_ articleID: String) -> Bool {
        readIDs.contains(articleID)
    }

    // MARK: - 载入

    func load() {
        // 1) 主档
        if let data = defaults.data(forKey: Self.storageKey),
           let snapshot = Self.decode(data) {
            apply(snapshot)
            return
        }

        // 2) 备份档（上一份有效快照）
        if let data = defaults.data(forKey: Self.backupKey),
           let snapshot = Self.decode(data) {
            apply(snapshot)
            save()
            return
        }

        // 3) 全部不可用：空进度，不崩溃、不清空既有档案键。
        favorites = []
        readIDs = []
        lastReadID = nil
    }

    // MARK: - 写入

    func save() {
        let snapshot = LearningSnapshot(
            favorites: favorites,
            readIDs: readIDs,
            lastReadID: lastReadID
        )
        guard let data = try? JSONEncoder().encode(snapshot) else { return }

        // 写盘前先把旧主档复制为备份副本；旧主档不可解码时清掉已损坏的备份，
        // 避免下次误回退到坏档。
        if let current = defaults.data(forKey: Self.storageKey),
           Self.decode(current) != nil {
            defaults.set(current, forKey: Self.backupKey)
        } else if let backup = defaults.data(forKey: Self.backupKey),
                  Self.decode(backup) == nil {
            defaults.removeObject(forKey: Self.backupKey)
        }
        defaults.set(data, forKey: Self.storageKey)
    }

    /// 清空收藏与已读，回到空进度并落盘。
    func reset() {
        favorites = []
        readIDs = []
        lastReadID = nil
        save()
    }

    // MARK: - 解码

    /// 宽松解码：坏字节 / 类型整体不可解时返回 nil，不抛到上层。
    static func decode(_ data: Data) -> LearningSnapshot? {
        try? JSONDecoder().decode(LearningSnapshot.self, from: data)
    }

    // MARK: - 私有

    private func apply(_ snapshot: LearningSnapshot) {
        favorites = snapshot.favorites
        readIDs = snapshot.readIDs
        lastReadID = snapshot.lastReadID
    }
}
