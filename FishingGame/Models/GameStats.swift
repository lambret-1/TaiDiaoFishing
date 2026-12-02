import Foundation
import Combine

// MARK: - 渔获模型

struct CaughtFish: Codable, Identifiable, Equatable {
    let id: UUID
    let name: String
    let weightText: String
    let isBig: Bool
    let caughtAt: Date

    static func generate(big: Bool) -> CaughtFish {
        let name: String
        let weightText: String
        if big {
            name = ["大板鲫", "金板鲤", "草鳊"].randomElement() ?? "大板鲫"
            let liang = Double.random(in: 6...14)
            weightText = liang >= 10
                ? String(format: "%.1f 斤", liang / 10)
                : String(format: "%.0f 两", liang)
        } else {
            name = ["瓜子鲫", "小鲫", "白条"].randomElement() ?? "小鲫"
            weightText = String(format: "%.0f 两", Double.random(in: 1...5))
        }
        return CaughtFish(
            id: UUID(),
            name: name,
            weightText: weightText,
            isBig: big,
            caughtAt: Date()
        )
    }
}

// MARK: - 战绩持久化

final class StatsStore: ObservableObject {

    static let shared = StatsStore()

    @Published private(set) var totalFish = 0
    @Published private(set) var bigFish = 0
    @Published private(set) var bestStreak = 0
    @Published private(set) var recent: [CaughtFish] = []

    private let storageKey = "taidiao.stats.v1"

    private struct Snapshot: Codable {
        var totalFish: Int = 0
        var bigFish: Int = 0
        var bestStreak: Int = 0
        var recent: [CaughtFish] = []
    }

    private init() {
        load()
    }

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

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return }
        guard let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        totalFish = snapshot.totalFish
        bigFish = snapshot.bigFish
        bestStreak = snapshot.bestStreak
        recent = snapshot.recent
    }

    private func save() {
        let snapshot = Snapshot(
            totalFish: totalFish,
            bigFish: bigFish,
            bestStreak: bestStreak,
            recent: recent
        )
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}
