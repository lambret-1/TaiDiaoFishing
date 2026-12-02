import Foundation
import Combine
import os

// MARK: - 渔获模型

struct CaughtFish: Codable, Identifiable, Equatable {
    let id: UUID
    let name: String
    let weightText: String
    let isBig: Bool
    let caughtAt: Date
    /// 鱼种键（crucian / carp / grass / black）；旧档缺失时按鲫鱼展示
    var speciesKey: String? = nil
    /// 真实体长（厘米）
    var lengthCM: Double? = nil

    var lengthText: String {
        guard let lengthCM else { return "" }
        return String(format: "体长 %.0fcm", lengthCM)
    }

    /// 写实贴图资源名（V-03）
    var imageName: String {
        "fish_\(speciesKey ?? "crucian")_adult"
    }

    /// 按「鱼种 + 真实体长」生成渔获：体重由体长三次方估算（同种口径统一）
    static func generate(species: VisualSpec.FishSpecies,
                         lengthMeters: Double,
                         isBig: Bool) -> CaughtFish {
        let cm = max(5, lengthMeters * 100)
        let factor: Double
        switch species {
        case .crucian: factor = 0.022
        case .carp: factor = 0.020
        case .grass: factor = 0.016
        case .black: factor = 0.018
        }
        let grams = factor * pow(cm, 3)
        let weightText: String
        if grams >= 500 {
            weightText = String(format: "%.1f 斤", grams / 500)
        } else {
            weightText = String(format: "%.0f 两", max(1, grams / 50))
        }
        let prefix = isBig ? "大" : ""
        return CaughtFish(
            id: UUID(),
            name: prefix + species.displayName,
            weightText: weightText,
            isBig: isBig,
            caughtAt: Date(),
            speciesKey: species.assetKey,
            lengthCM: cm
        )
    }
}

// MARK: - 战绩持久化（B-02：原子写入 + 备份副本 + 解码失败降级恢复）

/// 存档链路：主档 strict → 主档 lenient（逐条降级）→ 备份档 strict → 初始化。
/// 任何一步恢复成功都会把结果回写主档，绝不静默清零；全过程写 os_log 留痕。
final class StatsStore: ObservableObject {

    static let shared = StatsStore()

    @Published private(set) var totalFish = 0
    @Published private(set) var bigFish = 0
    @Published private(set) var bestStreak = 0
    @Published private(set) var recent: [CaughtFish] = []
    /// 最近一次载入是否发生了降级恢复（供 UI 提示，不参与判定）
    @Published private(set) var didRecoverFromDamage = false

    private let storageKey = "taidiao.stats.v1"
    private let backupKey = "taidiao.stats.v1.bak"
    private let logger = Logger(subsystem: "com.taidiao.fishinggame", category: "stats")

    private struct Snapshot: Codable {
        var totalFish: Int = 0
        var bigFish: Int = 0
        var bestStreak: Int = 0
        var recent: [CaughtFish] = []
    }

    /// 宽松解码：任一字段缺失/类型不符时按条目降级，不整档作废
    private struct LenientSnapshot: Decodable {
        var totalFish: Int?
        var bigFish: Int?
        var bestStreak: Int?
        var recent: [FailableDecodable<CaughtFish>]?
    }

    private struct FailableDecodable<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws {
            value = try? T(from: decoder)
        }
    }

    private init() {
        load()
    }

    // MARK: - 写入

    func record(fish: CaughtFish, streak: Int) {
        totalFish += 1
        if fish.isBig { bigFish += 1 }
        bestStreak = max(bestStreak, streak)
        recent.insert(fish, at: 0)
        if recent.count > 50 {
            recent.removeLast(recent.count - 50)
        }
        save()
    }

    func reset() {
        totalFish = 0
        bigFish = 0
        bestStreak = 0
        recent = []
        save()
    }

    // MARK: - 载入

    private func load() {
        let defaults = UserDefaults.standard

        // 1) 主档严格解码
        if let data = defaults.data(forKey: storageKey) {
            if let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) {
                apply(snapshot)
                return
            }
            logger.error("主存档解码失败，尝试逐条降级")
        }

        // 2) 主档逐条降级（保留可解析的字段与条目）
        if let data = defaults.data(forKey: storageKey),
           let lenient = try? JSONDecoder().decode(LenientSnapshot.self, from: data) {
            let snapshot = Snapshot(
                totalFish: max(0, lenient.totalFish ?? 0),
                bigFish: max(0, lenient.bigFish ?? 0),
                bestStreak: max(0, lenient.bestStreak ?? 0),
                recent: (lenient.recent ?? []).compactMap { $0.value }
            )
            apply(snapshot)
            didRecoverFromDamage = true
            logger.notice("主存档部分损坏，已逐条降级恢复")
            save()   // 用降级结果重建主档，避免坏档反复触发
            return
        }

        // 3) 备份档（上一次有效快照）
        if let data = defaults.data(forKey: backupKey) {
            if let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) {
                apply(snapshot)
                didRecoverFromDamage = true
                logger.notice("主存档不可用，已回退到备份快照")
                save()
                return
            }
            logger.error("备份存档同样不可用")
        }

        // 4) 全部失败才允许初始化
        logger.notice("无可用存档，按新档初始化")
    }

    private func apply(_ snapshot: Snapshot) {
        totalFish = max(0, snapshot.totalFish)
        bigFish = max(0, snapshot.bigFish)
        bestStreak = max(0, snapshot.bestStreak)
        recent = Array(snapshot.recent.prefix(50))
    }

    // MARK: - 写入实现（原子替换 + 先备份后主档）

    private func save() {
        let snapshot = Snapshot(
            totalFish: totalFish,
            bigFish: bigFish,
            bestStreak: bestStreak,
            recent: recent
        )
        guard let data = try? JSONEncoder().encode(snapshot) else {
            logger.error("存档编码失败，本次不写入")
            return
        }
        // UserDefaults 单 key set 为原子替换：先落备份副本，再替换主档，
        // 任一时刻至少有一份完整可解码的快照（B-02）
        let defaults = UserDefaults.standard
        if let current = defaults.data(forKey: storageKey),
           (try? JSONDecoder().decode(Snapshot.self, from: current)) != nil {
            defaults.set(current, forKey: backupKey)
        } else if let backup = defaults.data(forKey: backupKey),
                  (try? JSONDecoder().decode(Snapshot.self, from: backup)) == nil {
            // 备份本身已损坏：清掉，避免下次误回退到坏档
            defaults.removeObject(forKey: backupKey)
        }
        defaults.set(data, forKey: storageKey)
        if defaults.data(forKey: storageKey) == nil {
            logger.error("存档写入校验失败")
        }
    }
}
