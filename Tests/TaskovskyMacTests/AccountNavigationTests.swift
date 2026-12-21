import Foundation
import XCTest
@testable import TaskovskySync
@testable import Taskovsky

final class AccountNavigationTests: XCTestCase {
    @MainActor func testWindowBoundsStayVisibleWhenADisplayIsRemoved() {
        let screen = CGRect(x: 0, y: 50, width: 1440, height: 850)
        let left = CGRect(x: -1280, y: 0, width: 1280, height: 720)
        let saved = CGRect(x: -950, y: 100, width: 581, height: 590)
        XCTAssertEqual(AccountWindow.fitted(saved, screens: [left, screen], fallback: screen), saved)
        XCTAssertEqual(AccountWindow.fitted(saved, screens: [screen], fallback: screen),
                       CGRect(x: 0, y: 100, width: 581, height: 590))
        XCTAssertEqual(AccountWindow.fitted(CGRect(x: 100, y: -50, width: 1600, height: 1100),
                                           screens: [screen], fallback: screen), screen)
        XCTAssertNil(AccountWindow.fitted(CGRect(x: 0, y: 0, width: 399, height: 400),
                                         screens: [screen], fallback: screen))
    }

    func testDefaultAndSqueezedPanelGeometry() {
        func layout(_ width: Double, _ sidebar: Double = 242, folded: Bool = false) -> AccountLayout {
            AccountLayout(width: width, folded: folded, requested: sidebar, ratio: 0.8)
        }
        XCTAssertEqual(layout(400).area, 350)
        XCTAssertEqual(layout(581).area, 531)
        XCTAssertTrue(layout(581).compact)
        XCTAssertFalse(layout(582).compact)
        XCTAssertEqual(layout(582).area, 287)
        XCTAssertEqual(layout(582).detail, 287)
        XCTAssertEqual(layout(945).area, 650)
        XCTAssertEqual(layout(945).detail, 310)
        XCTAssertFalse(layout(945, folded: true).docked)
        XCTAssertTrue(layout(946).docked)
        XCTAssertEqual(layout(946).area, 651)
        XCTAssertEqual(layout(946).detail, 312)
        XCTAssertEqual(layout(946, 305).sidebar, 261)
        XCTAssertEqual(layout(1140, 305).sidebar, 305)
        XCTAssertEqual(layout(1140).detail, 375.56, accuracy: 0.01)
        XCTAssertEqual(layout(1140, 10).sidebar, 100)
    }

    func testRestoreFoldsNeighborsAndScopeAcrossReplacedSnapshots() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let images = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "TaskovskySyncTests/Fixtures/populated.json")
        let data = try WireValue.parse(Data(contentsOf: images))
        let owner = try ProfileID(origin: ServerOrigin("https://one.example.invalid"), account: UUID())
        let contract = try Contract.load(3)
        let records = try XCTUnwrap(data["entities"]?.array).map {
            // Exercise folds in the hierarchical list, even when the shared
            // fixture uses a board for the project containing the deep branch.
            var image = try XCTUnwrap($0.object)
            if image["entityId"] == .string("A-board") {
                var payload = try XCTUnwrap(image["payload"]?.object)
                payload["layout"] = .string("list")
                image["payload"] = .object(payload)
            }
            return try AccountRecord(image: .object(image), profile: owner, contract: contract)
        }
        func view(_ omitted: Set<String> = [], profile: ProfileID? = nil, generation: String = "one") -> AccountWorkspace {
            let kept = records.filter { !omitted.contains($0.key.id) }
            let state = ReplicaSnapshot(generation: generation, sequence: 48, schema: 3, paused: false,
                                        records: Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0) }),
                                        pending: [], drafts: 0)
            return AccountWorkspace(session: UUID(), profile: profile ?? owner, email: "qa@example.invalid",
                                    inbox: "Inbox_A", state: state, profileDirectory: folder)
        }
        let original = view()
        let lists = PersonalLists(original)
        var nav = AccountNavigation.restore(original)
        nav.open("A-board")
        var rows = nav.reconcile(lists, inbox: original.inbox)
        nav.select("A-level3", in: rows)
        nav.scroll("A-level2", by: 11.5)
        nav.toggle("A-level1", in: rows)
        rows = nav.reconcile(lists, inbox: original.inbox)
        XCTAssertEqual(nav.selected, "A-level1")
        XCTAssertEqual(nav.anchor, "A-level1")
        XCTAssertEqual(nav.offset, 0)
        XCTAssertFalse(rows.contains { $0.id == "A-level3" })
        nav.select("A-note", in: rows)
        nav.scroll("A-root", by: 26.5)
        nav.sidebarWidth = 284
        nav.detailRatio = 0.65
        nav.normalFrame = CGRect(x: 80, y: 200, width: 581, height: 550)
        try nav.persist(original)
        var restored = AccountNavigation.restore(view())
        XCTAssertEqual(restored, nav)
        let next = restored.reconcile(PersonalLists(view(["A-note"])), inbox: original.inbox)
        XCTAssertTrue(next.contains { $0.id == restored.selected })
        XCTAssertEqual(restored.project, "A-board")
        XCTAssertEqual(restored.anchor, "A-root")
        XCTAssertEqual(restored.offset, 26.5)
        _ = restored.reconcile(PersonalLists(view(["A-board"])), inbox: original.inbox)
        XCTAssertEqual(restored.project, original.inbox)
        XCTAssertNil(restored.selected)
        XCTAssertNil(restored.anchor)
        let monday = try XCTUnwrap(AccountDay("2026-03-02"))
        nav.showCalendar(monday)
        for i in 1...10 { nav.remember("row \(i)") }
        nav.rememberIcon("👩🏽‍💻")
        nav.remember(" ROW 5 ")
        nav.remember("  ")
        try nav.persist(original)
        restored = AccountNavigation.restore(view())
        XCTAssertEqual(restored.listIcons, ["👩🏽‍💻"])
        XCTAssertEqual(restored.history, ["ROW 5", "row 10", "row 9", "row 8", "row 7", "row 6", "row 4", "row 3"])
        XCTAssertTrue(restored.inCalendar)
        XCTAssertNil(restored.selected)
        _ = restored.reconcile(PersonalLists(view(["A-board"])), inbox: original.inbox)
        XCTAssertEqual(restored.project, original.inbox)
        XCTAssertTrue(restored.inCalendar)
        XCTAssertEqual(restored.calendarDay, monday)
        restored.open(original.inbox)
        XCTAssertFalse(restored.inCalendar)
        XCTAssertEqual(restored.calendarDay, monday)
        var filters = AccountSearch.Filters()
        filters.project = "A-board"
        filters.tag = "A-childTag"
        nav.search("Field", task: "A-root", filters: filters)
        try nav.persist(original)
        restored = AccountNavigation.restore(view())
        restored.reconcileSearch(AccountSearch(original))
        XCTAssertEqual(restored.searchSelection, "A-root")
        XCTAssertEqual(restored.filters, filters)
        let removed = view(["A-board"])
        _ = restored.reconcile(PersonalLists(removed), inbox: original.inbox)
        restored.reconcileSearch(AccountSearch(removed))
        XCTAssertNil(restored.searchSelection)
        XCTAssertEqual(restored.filters, filters)
        XCTAssertEqual(restored.searchQuery, "Field")
        restored.reconcileSearch(AccountSearch(original))
        XCTAssertNil(restored.searchSelection)
        let other = ProfileID(origin: owner.origin, account: UUID())
        let server = try ProfileID(origin: ServerOrigin("https://two.example.invalid"), account: owner.account)
        for unrelated in [view(profile: other), view(profile: server), view(generation: "after restore")] {
            XCTAssertEqual(AccountNavigation.restore(unrelated), AccountNavigation(unrelated))
            XCTAssertThrowsError(try nav.persist(unrelated))
        }
        XCTAssertTrue(PersonalLists(view(profile: other)).entries.isEmpty)
        try Data("broken".utf8).write(to: folder.appending(path: "mac-navigation.json"))
        XCTAssertEqual(AccountNavigation.restore(original), AccountNavigation(original))
    }
}
