import XCTest
import Foundation
@testable import FishingGame

/// 议题八「学习资料」知识库确定性单测：
/// 目录固定性、字段与字数边界、术语一致性、检索容错、收藏 / 已读持久化链路。
///
/// 本文件只覆盖数据层与持久化，不涉及任何 SwiftUI 视图。
final class LearningContentTests: XCTestCase {

    // MARK: - 目录结构

    func testCatalogHasFourteenUniqueArticles() {
        let articles = LearningCatalog.all
        XCTAssertEqual(articles.count, 14)

        let ids = articles.map { $0.id }
        XCTAssertEqual(Set(ids).count, 14, "文章 id 必须唯一")
        XCTAssertEqual(LearningCatalog.totalCount, 14)
    }

    func testCategoryDistributionMatchesFixedCatalog() {
        let expected: [LearningCategory: Int] = [
            .floatBasics: 6,
            .tuning: 3,
            .gear: 2,
            .field: 3
        ]
        XCTAssertEqual(LearningCatalog.categoryCounts, expected)
        XCTAssertEqual(LearningCatalog.categoryCounts.values.reduce(0, +), 14)

        // 固定目录：漂相 6、调漂 3、装备 2、实战 3；每一类至少在册。
        for category in LearningCategory.allCases {
            XCTAssertGreaterThanOrEqual(LearningCatalog.articles(in: category).count, 2)
        }
    }

    func testArticlesInCategoryKeepCatalogOrder() {
        for category in LearningCategory.allCases {
            let filtered = LearningCatalog.articles(in: category)
            let expectedOrder = LearningCatalog.all.filter { $0.category == category }
            XCTAssertEqual(filtered.map { $0.id }, expectedOrder.map { $0.id })
        }
    }

    // MARK: - 字段与字数边界

    func testArticleFieldsAreNonEmptyAndWithinLengthBounds() {
        for article in LearningCatalog.all {
            XCTAssertFalse(article.title.isEmpty, "\(article.id) 标题为空")
            XCTAssertFalse(article.conclusion.isEmpty, "\(article.id) 结论为空")
            XCTAssertFalse(article.body.isEmpty, "\(article.id) 正文为空")
            XCTAssertFalse(article.points.isEmpty, "\(article.id) 要点为空")
            XCTAssertFalse(article.mistakes.isEmpty, "\(article.id) 误区为空")
            XCTAssertFalse(article.keywords.isEmpty, "\(article.id) 关键词为空")

            let bodyCJK = Self.cjkCount(article.body)
            XCTAssertGreaterThanOrEqual(bodyCJK, 200, "\(article.id) 正文汉字不足 200")
            XCTAssertLessThanOrEqual(bodyCJK, 400, "\(article.id) 正文汉字超出 400")

            XCTAssert((3...5).contains(article.points.count),
                      "\(article.id) 要点须 3…5 条，实际 \(article.points.count)")
            XCTAssert((2...3).contains(article.mistakes.count),
                      "\(article.id) 误区须 2…3 条，实际 \(article.mistakes.count)")

            XCTAssertFalse(article.points.contains { $0.isEmpty })
            XCTAssertFalse(article.mistakes.contains { $0.isEmpty })
            XCTAssertFalse(article.keywords.contains { $0.isEmpty })
        }
    }

    // MARK: - 术语一致性

    /// 全文不得出现模糊措辞。
    func testNoFuzzyHedgingWords() {
        let forbidden = ["大概", "可能", "也许", "一般来说"]
        for article in LearningCatalog.all {
            let blob = article.title
                + article.conclusion
                + article.body
                + article.points.joined(separator: " ")
                + article.mistakes.joined(separator: " ")
                + article.keywords.joined(separator: " ")
            for word in forbidden {
                XCTAssertFalse(blob.contains(word), "\(article.id) 含模糊措辞「\(word)」")
            }
        }
    }

    /// 「假口」邻近 12 字内不得出现真口名称作为等价表述。
    func testFakeBiteWindowDoesNotContainTrueBiteNames() {
        let trueNames = ["顿口", "顶漂", "移漂", "黑漂"]
        for article in LearningCatalog.all {
            let text = Array(
                article.title + article.conclusion + article.body
                + article.points.joined() + article.mistakes.joined()
            )
            for index in 0..<text.count - 1 {
                guard text[index] == "假", text[index + 1] == "口" else { continue }
                let lower = max(0, index - 12)
                let upper = min(text.count, index + 14)
                let window = String(text[lower..<upper])
                for name in trueNames {
                    XCTAssertFalse(window.contains(name),
                                   "\(article.id)「假口」邻近 12 字内出现真口「\(name)」")
                }
            }
        }
    }

    /// 漂相篇必须覆盖四真口 + 三假口。
    func testFloatCategoryCoversAllSevenBiteTypes() {
        let floatArticles = LearningCatalog.articles(in: .floatBasics)
        let blob = floatArticles
            .map { $0.title + $0.conclusion + $0.points.joined() }
            .joined()
        let required = ["顿口", "顶漂", "移漂", "黑漂", "轻点", "连点", "乱口"]
        for term in required {
            XCTAssertTrue(blob.contains(term), "漂相篇缺少漂相「\(term)」")
        }
    }

    /// 调漂篇必须覆盖调目 / 钓目 / 露目 / 吃铅 / 灵敏度。
    func testTuningCategoryCoversRequiredTerms() {
        let tuningArticles = LearningCatalog.articles(in: .tuning)
        let blob = tuningArticles
            .map { $0.title + $0.conclusion + $0.body + $0.points.joined() }
            .joined()
        let required = ["调目", "钓目", "露目", "吃铅", "灵敏度"]
        for term in required {
            XCTAssertTrue(blob.contains(term), "调漂篇缺少术语「\(term)」")
        }
    }

    // MARK: - 检索

    func testSearchHitsByKeyword() {
        let lead = LearningCatalog.search("吃铅")
        XCTAssertEqual(lead.map { $0.id }, ["learn.tuning.lead"])

        let black = LearningCatalog.search("黑漂")
        XCTAssertTrue(black.contains { $0.id == "learn.float.black" })

        let species = LearningCatalog.search("青鱼")
        XCTAssertTrue(species.contains { $0.id == "learn.field.species" })
    }

    func testEmptyQueryReturnsAllArticles() {
        XCTAssertEqual(LearningCatalog.search("").count, 14)
        XCTAssertEqual(LearningCatalog.search("   \n ").count, 14)
    }

    func testNoMatchReturnsEmpty() {
        XCTAssertEqual(LearningCatalog.search("不存在的篇目甲庚丙壬"), [])
    }

    func testSearchIsCaseAndWhitespaceInsensitive() {
        // 空白容错：词内空格与首尾空白不影响命中。
        let spaced = LearningCatalog.search(" 调 四 钓 二 ")
        XCTAssertTrue(spaced.contains { $0.id == "learn.tuning.fourTwo" })

        // 大小写容错：正文中的单位字母按小写归一后命中。
        let upperUnit = LearningCatalog.search("KG")
        XCTAssertTrue(upperUnit.contains { $0.id == "learn.gear.rig" })
    }

    // MARK: - 收藏 / 已读持久化

    private let learningMainKey = "taidiao.learning.v1"
    private let learningBackupKey = "taidiao.learning.v1.bak"
    private let legacyStatsKey = "taidiao.stats.v1"
    private let legacyProfileKey = "taidiao.profile.v2"

    override func setUp() {
        super.setUp()
        wipeLearningKeys()
    }

    override func tearDown() {
        wipeLearningKeys()
        UserDefaults.standard.removeObject(forKey: legacyStatsKey)
        UserDefaults.standard.removeObject(forKey: legacyProfileKey)
        super.tearDown()
    }

    private func wipeLearningKeys() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: learningMainKey)
        defaults.removeObject(forKey: learningBackupKey)
    }

    func testToggleFavoriteAndMarkReadRoundTripAfterReload() {
        let favoriteID = "learn.float.dip"
        let readID = "learn.tuning.eyes"

        let first = LearningProgressStore()
        first.toggleFavorite(favoriteID)
        first.markRead(readID)

        XCTAssertTrue(first.isFavorite(favoriteID))
        XCTAssertTrue(first.isRead(readID))
        XCTAssertEqual(first.lastReadID, readID)

        // 模拟强退重启：新建 store，只从盘上字节装载。
        let second = LearningProgressStore()
        XCTAssertTrue(second.isFavorite(favoriteID), "重载后收藏状态必须一致")
        XCTAssertTrue(second.isRead(readID), "重载后已读状态必须一致")
        XCTAssertEqual(second.lastReadID, readID, "重载后最近阅读篇目必须一致")
        XCTAssertEqual(second.favorites, first.favorites)
        XCTAssertEqual(second.readIDs, first.readIDs)
    }

    func testToggleFavoriteRemovesExistingFavorite() {
        let store = LearningProgressStore()
        let id = "learn.float.rise"

        store.toggleFavorite(id)
        XCTAssertTrue(store.isFavorite(id))
        store.toggleFavorite(id)
        XCTAssertFalse(store.isFavorite(id))
    }

    func testCorruptedArchiveLoadsEmptyProgressWithoutCrashing() {
        // 先落一份有效进度，再把主档与备份档都替换为坏字节。
        let seeded = LearningProgressStore()
        seeded.toggleFavorite("learn.gear.rod")
        seeded.markRead("learn.field.bait")

        let garbage = Data([0xFF, 0x00, 0x13, 0x37, 0xDE, 0xAD, 0x00, 0xFF])
        UserDefaults.standard.set(garbage, forKey: learningMainKey)
        UserDefaults.standard.set(garbage, forKey: learningBackupKey)

        let store = LearningProgressStore()
        XCTAssertTrue(store.favorites.isEmpty, "坏档回落空进度")
        XCTAssertTrue(store.readIDs.isEmpty, "坏档回落空进度")
        XCTAssertNil(store.lastReadID)
    }

    func testResetClearsProgressAndPersistsEmptyState() {
        let seeded = LearningProgressStore()
        seeded.toggleFavorite("learn.float.fake")
        seeded.markRead("learn.field.strike")
        seeded.reset()

        XCTAssertTrue(seeded.favorites.isEmpty)
        XCTAssertTrue(seeded.readIDs.isEmpty)
        XCTAssertNil(seeded.lastReadID)

        let reloaded = LearningProgressStore()
        XCTAssertTrue(reloaded.favorites.isEmpty)
        XCTAssertTrue(reloaded.readIDs.isEmpty)
        XCTAssertNil(reloaded.lastReadID)
    }

    func testStoreDoesNotTouchLegacyStatsOrProfileKeys() throws {
        let statsBytes = Data([0xDE, 0xAD, 0xBE, 0xEF, 0x01, 0x02, 0x03])
        let profileBytes = Data([0xCA, 0xFE, 0xBA, 0xBE, 0x04, 0x05])
        UserDefaults.standard.set(statsBytes, forKey: legacyStatsKey)
        UserDefaults.standard.set(profileBytes, forKey: legacyProfileKey)

        let store = LearningProgressStore()
        store.toggleFavorite("learn.tuning.lead")
        store.markRead("learn.float.black")
        store.reset()

        let statsAfter = try XCTUnwrap(UserDefaults.standard.data(forKey: legacyStatsKey))
        let profileAfter = try XCTUnwrap(UserDefaults.standard.data(forKey: legacyProfileKey))
        XCTAssertEqual(statsAfter, statsBytes, "学习进度不得改动旧统计档字节")
        XCTAssertEqual(profileAfter, profileBytes, "学习进度不得改动旧档案字节")
    }

    // MARK: - 辅助

    private static func cjkCount(_ text: String) -> Int {
        text.reduce(0) { count, character in
            guard let scalar = character.unicodeScalars.first else { return count }
            let isCJK = (0x4E00...0x9FFF).contains(scalar.value)
            return count + (isCJK ? 1 : 0)
        }
    }
}
