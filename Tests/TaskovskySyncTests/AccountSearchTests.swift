import Foundation
import XCTest
@testable import TaskovskySync

final class AccountSearchTests: XCTestCase {
    func testRankingConsumesEachTermAndPrefersContiguousText() {
        XCTAssertEqual(AccountSearch.matchRank("Σώμα Field Notes", words: "field notes"), 0)
        XCTAssertEqual(AccountSearch.matchRank("Field\nNotes", words: "notes field"), 1)
        XCTAssertEqual(AccountSearch.matchRank("field\nField", words: "FIELD field"), 1)
        XCTAssertNil(AccountSearch.matchRank("Field", words: "field field"))
        XCTAssertNil(AccountSearch.matchRank("tree", words: "tree ee"))
        XCTAssertEqual(AccountSearch.matchRank("Ёлка 🌲", words: "🌲 ёЛКА"), 1)
    }

    func testSearchUsesCurrentPersonalImagesAndIndependentTextSources() throws {
        let owner = try ProfileID(origin: ServerOrigin("https://search.example.invalid"), account: UUID())
        let contract = try Contract.load(3)
        let input = try WireValue.parse(fixture("populated"))
        let images = try XCTUnwrap(input["entities"]?.array)
        let records = try images.map { try AccountRecord(image: $0, profile: owner, contract: contract) }
        func search(_ omitted: Set<String> = [], profile: ProfileID? = nil) -> AccountSearch {
            let state = ReplicaSnapshot(generation: "qa", sequence: 48, schema: 3, paused: false,
                                        records: Dictionary(uniqueKeysWithValues: records.filter { !omitted.contains($0.key.id) }.map { ($0.key, $0) }),
                                        pending: [], drafts: 0)
            return AccountSearch(AccountWorkspace(session: UUID(), profile: profile ?? owner, email: "qa@example.invalid",
                                                   inbox: "Inbox_A", state: state, profileDirectory: FileManager.default.temporaryDirectory))
        }
        let index = search()
        func ids(_ query: String) -> [String] {
            index.results(query, clock: AccountClock(zone: .gmt), now: Date(timeIntervalSince1970: 0)).map { $0.id.id }
        }
        XCTAssertEqual(ids("FIELD notes "), ["A-root", "A-note"])
        XCTAssertEqual(ids("  Dawn "), ["A-root"])
        XCTAssertEqual(ids("FIELD.bin"), ["A-root"])
        XCTAssertEqual(ids("Съёмка pack"), ["A-root"])
        XCTAssertEqual(ids("**Markdown**"), ["A-note"])
        XCTAssertEqual(ids("inspection"), ["A-slot0", "A-slot1"])
        XCTAssertEqual(ids("LEVEL"), ["A-level1", "A-level2", "A-level3", "A-level4"])
        XCTAssertEqual(ids("completed"), ["A-completed"])
        XCTAssertEqual(ids("abandoned"), ["A-abandoned"])
        XCTAssertEqual(ids("trash"), [])
        XCTAssertEqual(ids(" \t\n"), [])
        XCTAssertTrue(search(["A-file"]).results("field.bin").isEmpty)
        XCTAssertTrue(search(["A-board"]).results("field notes").isEmpty)
        XCTAssertTrue(search(profile: ProfileID(origin: owner.origin, account: UUID())).results("field").isEmpty)
    }
}
