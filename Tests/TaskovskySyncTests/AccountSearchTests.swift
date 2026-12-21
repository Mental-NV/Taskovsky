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

    private func fixtureSearch() throws -> AccountSearch {
        let owner = try ProfileID(origin: ServerOrigin("https://search.example.invalid"), account: UUID())
        let contract = try Contract.load(3)
        let images = try XCTUnwrap(WireValue.parse(fixture("populated"))["entities"]?.array)
        let records = try images.map { try AccountRecord(image: $0, profile: owner, contract: contract) }
        let state = ReplicaSnapshot(generation: "qa", sequence: 48, schema: 3, paused: false,
                                    records: Dictionary(uniqueKeysWithValues: records.map { ($0.key, $0) }),
                                    pending: [], drafts: 0)
        return AccountSearch(AccountWorkspace(session: UUID(), profile: owner, email: "qa@example.invalid",
                                               inbox: "Inbox_A", state: state, profileDirectory: FileManager.default.temporaryDirectory))
    }

    func testFiltersCombineExactIDsAndStatusWithoutRequiringWords() throws {
        let index = try fixtureSearch()
        var filters = AccountSearch.Filters()
        XCTAssertTrue(index.projects.contains { $0.id == "A-hidden" })
        XCTAssertFalse(index.projects.contains { $0.id == "A-archive" })
        XCTAssertTrue(index.tags.contains { $0.id == "A-childTag" })
        filters.status = .completed
        func ids(_ query: String = "") -> [String] { index.results(query, filters: filters).map(\.id.id) }
        XCTAssertEqual(ids(), ["A-completed"])
        filters.status = .abandoned
        XCTAssertEqual(ids(), ["A-abandoned"])
        filters.project = "A-board"
        XCTAssertTrue(ids().isEmpty)
        filters.status = .open
        filters.type = .note
        filters.priority = CapturePriority.none
        XCTAssertEqual(ids("FIELD"), ["A-note"])
        filters.type = .task
        filters.priority = .medium
        filters.tag = "A-tag"
        XCTAssertTrue(ids().isEmpty)
        filters.tag = "A-childTag"
        XCTAssertEqual(ids("dawn"), ["A-root"])
        XCTAssertTrue(ids("missing").isEmpty)
        for key in ["me", "assigned", "others", UUID().uuidString] {
            filters.assignee = key
            XCTAssertTrue(ids().isEmpty)
        }
        filters.assignee = "unassigned"
        XCTAssertEqual(ids(), ["A-root"])
        filters.project = "removed"
        XCTAssertTrue(ids().isEmpty)
        XCTAssertEqual(try JSONDecoder().decode(AccountSearch.Filters.self, from: JSONEncoder().encode(filters)), filters)
    }

    func testDateSearchUsesBothBoundsAndDeviceDaysIncludingDueOnlyAndSpans() throws {
        let index = try fixtureSearch()
        var filters = AccountSearch.Filters()
        filters.period = .custom
        func ids(_ zone: TimeZone = .gmt) -> Set<String> {
            Set(index.results("", filters: filters, clock: AccountClock(zone: zone)).map(\.id.id))
        }
        filters.from = "2026-03-02"
        XCTAssertEqual(filters.issue, .incomplete)
        XCTAssertTrue(ids().isEmpty)
        filters.through = "2026-03-99"
        XCTAssertEqual(filters.issue, .incomplete)
        filters.through = "2026-03-01"
        XCTAssertEqual(filters.issue, .reversed)
        XCTAssertTrue(ids().isEmpty)
        filters.through = "2026-03-02"
        XCTAssertNil(filters.issue)
        let daily = try XCTUnwrap(index.results("Daily journal").first?.record)
        XCTAssertEqual(daily.occurrence?.series.id, "A-daily")
        XCTAssertEqual(daily.occurrence?.remaining, 2)
        XCTAssertEqual(ids(), ["A-slot0", "A-slot1", "A-range", "A-due", "A-journal", daily.key.id])
        XCTAssertEqual(try ids(XCTUnwrap(TimeZone(identifier: "Pacific/Auckland"))),
                       ["A-range", "A-due", "A-journal", daily.key.id])
        filters.from = "2026-03-04"
        filters.through = "2026-03-04"
        XCTAssertEqual(ids(), ["A-range"])
        filters.through = "2026-03-05"
        filters.from = "2026-03-05"
        let weekly = try XCTUnwrap(index.results("Weekly journal").first?.record)
        XCTAssertEqual(weekly.occurrence?.series.id, "fd847120-5300-4c16-90fa-ac3d42c98d63")
        XCTAssertEqual(ids(), [weekly.key.id])
        filters.period = .undated
        XCTAssertTrue(ids().contains("A-note"))
        XCTAssertFalse(ids().contains("A-due"))
        XCTAssertEqual(filters.applied.from, "")
        filters.period = nil
        XCTAssertTrue(filters.isEmpty)
        XCTAssertTrue(ids().isEmpty)
    }

    func testSearchIntervalsFollowWeekStartLeapMonthAndYearBoundaries() throws {
        var filters = AccountSearch.Filters()
        func range(_ period: AccountSearch.Filters.Period, _ day: String = "2024-03-03",
                   first: Int = 2) throws -> [String] {
            filters.period = period
            let span = try XCTUnwrap(filters.range(today: XCTUnwrap(AccountDay(day)), firstWeekday: first))
            return [span.lowerBound.value, span.upperBound.value]
        }
        XCTAssertEqual(try range(.thisWeek), ["2024-02-26", "2024-03-03"])
        XCTAssertEqual(try range(.thisWeek, first: 1), ["2024-03-03", "2024-03-09"])
        XCTAssertEqual(try range(.lastWeek), ["2024-02-19", "2024-02-25"])
        XCTAssertEqual(try range(.nextWeek), ["2024-03-04", "2024-03-10"])
        XCTAssertEqual(try range(.thisMonth), ["2024-03-01", "2024-03-31"])
        XCTAssertEqual(try range(.lastMonth), ["2024-02-01", "2024-02-29"])
        XCTAssertEqual(try range(.thisMonth, "9999-12-30"), ["9999-12-01", "9999-12-31"])
        XCTAssertEqual(try range(.tomorrow, "2024-12-31"), ["2025-01-01", "2025-01-01"])
        XCTAssertEqual(try range(.yesterday, "0001-01-01"), ["0001-01-01", "0001-01-01"])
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
