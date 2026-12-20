import XCTest
@testable import TaskovskySync

final class ListIconCatalogTests: XCTestCase {
    func testCategoryAndToneOrderAndRecentLimit() throws {
        let catalog = try XCTUnwrap(ListIconCatalog.shared)
        XCTAssertEqual(catalog.groups.map(\.id), ["PeopleAndBody", "AnimalsAndNature", "FoodAndDrink",
                                                 "Activities", "TravelAndPlaces", "Objects", "Symbols", "Flags"])
        XCTAssertEqual(catalog.groups.map { $0.icons.count }, [437, 120, 112, 76, 203, 218, 205, 6])
        let all = catalog.groups.flatMap(\.icons)
        XCTAssertEqual(Set(all.map(\.glyph)).count, 1377)
        XCTAssertEqual(all.filter { $0.tones != nil }.count, 229)
        XCTAssertEqual(all.first?.glyph, "😀")
        XCTAssertEqual(all.last?.glyph, "🏴‍☠️")
        XCTAssertEqual(catalog.icon("👩‍💻")?.tones, ["👩🏻‍💻", "👩🏼‍💻", "👩🏽‍💻", "👩🏾‍💻", "👩🏿‍💻"])
        XCTAssertEqual(catalog.icon("🦵")?.tones?.last, "🦿")
        for glyph in all.flatMap({ $0.tones ?? [] }) {
            XCTAssertEqual(catalog.icon(glyph)?.glyph, glyph)
        }
        let history = all.prefix(16).map(\.glyph)
        XCTAssertEqual(catalog.recent(["invalid", "😀", "😀", ""] + history).map(\.glyph), Array(history.prefix(12)))
        let random = try XCTUnwrap(catalog.random())
        XCTAssertTrue(all.contains { $0.glyph == random.glyph })
    }

    func testSearchUsesExactGlyphFirstThenPresetsAndAllTerms() throws {
        let catalog = try XCTUnwrap(ListIconCatalog.shared)
        func hits(_ text: String) -> [String] { catalog.search(text).map(\.glyph) }
        XCTAssertEqual(hits("  👩🏽‍💻  "), ["👩🏽‍💻"])
        XCTAssertEqual(hits("🏳️‍🌈"), ["🏳️‍🌈"])
        XCTAssertEqual(hits("  WORK "), ["💼", "🖥️", "💻", "📅", "📝", "📂", "📎", "🎯"])
        for word in ["study", "life", "health", "travel", "entertainment"] {
            XCTAssertEqual(hits(word).count, 8)
        }
        XCTAssertEqual(hits("AnChor"), ["⚓", "🔱"])
        XCTAssertEqual(hits("anchor  TRID"), ["🔱"])
        XCTAssertTrue(hits("an").contains("⚓"))
        XCTAssertFalse(hits("ch").contains("⚓"))
        XCTAssertEqual(hits("woman technologist").first, "👩‍💻")
        XCTAssertTrue(hits("  ").isEmpty)
        XCTAssertTrue(hits("xyzzy12345").isEmpty)
    }
}
