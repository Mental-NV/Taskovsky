import Foundation
import XCTest
@testable import TaskovskySync

extension ReplicaTests {
    func testMiniCalendarProjectScopeEventSpansAndEdges() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let profile = ProfileID(origin: try ServerOrigin("https://sidebar.example.invalid"), account: UUID())
        let replica = try ProfileReplica(root: folder, profile: profile, device: UUID(), inbox: "Inbox_A")
        try await replica.stage(fixture("populated"), schema: 3)
        let session = UUID()
        func read() async throws -> AccountWorkspace {
            try await AccountWorkspace(session: session, profile: profile, email: "qa@example.invalid", inbox: "Inbox_A",
                                       state: replica.snapshot(), profileDirectory: folder)
        }
        let owner = try await read()
        let monday = try XCTUnwrap(AccountDay("2026-03-02"))
        let clock = AccountClock(zone: .gmt)
        let lists = AccountCalendarLists(owner, hidden: ["missing"])
        XCTAssertTrue(try XCTUnwrap(lists.rows.first).inbox)
        XCTAssertFalse(lists.rows.contains { $0.id == "A-archive" })
        XCTAssertEqual(lists.state, .all)
        XCTAssertEqual(lists.toggling("missing"), lists.hidden)
        let mixed = AccountCalendarLists(owner, hidden: lists.toggling(owner.inbox))
        XCTAssertEqual(mixed.state, .mixed)
        XCTAssertEqual(mixed.toggling(nil), lists.hidden)
        let none = AccountCalendarLists(owner, hidden: lists.toggling(nil))
        XCTAssertEqual(none.state, .none)
        XCTAssertEqual(none.toggling(nil), lists.hidden)
        let hidden = none.hidden
        XCTAssertTrue(AccountArrange(owner, options: .init(), hidden: hidden).lists.isEmpty)
        func mini(_ owner: AccountWorkspace, _ pivot: AccountDay) -> AccountMiniCalendar {
            AccountMiniCalendar(owner, at: pivot, clock: clock, showFuture: true, hidden: hidden)
        }
        let month = mini(owner, monday)
        XCTAssertEqual(month.days.count, 42)
        XCTAssertEqual(month.days.first?.value, "2026-02-23")
        let birthday = try XCTUnwrap(AccountDay("2026-03-05"))
        XCTAssertEqual(month.scheduled, [birthday])
        let withoutCountdowns = AccountMiniCalendar(owner, at: monday, clock: clock, showFuture: true,
                                                   hidden: hidden, showCountdowns: false)
        XCTAssertTrue(withoutCountdowns.scheduled.isEmpty)
        XCTAssertEqual(mini(owner, try XCTUnwrap(AccountDay("0001-01-01"))).days.first?.value, "0001-01-01")
        XCTAssertEqual(mini(owner, try XCTUnwrap(AccountDay("9999-12-31"))).days.last?.value, "9999-12-31")
        var event = try PersonalCalendarEvent(in: owner, day: monday)
        event.title = "Dock inspection"
        event.date.setMode(.floating, device: .gmt)
        let next = try XCTUnwrap(monday.adding(days: 1))
        let end = try XCTUnwrap(monday.adding(days: 2))
        try event.date.setEventEndpoint(end: true, day: end, second: 0)
        try await replica.saveCalendarEvent(event)
        let latest = try await read()
        XCTAssertEqual(mini(latest, monday).scheduled, [monday, next, birthday])
        for mode in [AccountTimeline.Mode.month, .week, .agenda, .multiWeek] {
            let page = AccountCalendarPage(latest, containing: monday, clock: clock, showFuture: true,
                                           timeline: .init(mode), hidden: hidden)
            XCTAssertEqual(page.entries.map(\.record.calendarID), ["event:" + event.key.id, "countdown:A-count:2026-03-05"])
            let without = AccountCalendarPage(latest, containing: monday, clock: clock, showFuture: true,
                                              timeline: .init(mode), hidden: hidden, showCountdowns: false)
            XCTAssertEqual(without.entries.map(\.id), [event.key])
        }
    }
}
