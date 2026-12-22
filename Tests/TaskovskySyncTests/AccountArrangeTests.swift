import Foundation
import XCTest
@testable import TaskovskySync

final class AccountArrangeTests: XCTestCase {
    func testQuarterHourRoundingAndInvalidTargets() throws {
        let day = try XCTUnwrap(AccountDay("2026-11-30"))
        func at(_ y: Double) -> AccountArrange.Target? {
            AccountArrange.Target.slot(day, y: y, hour: 44)
        }
        XCTAssertEqual(at(0), .timed(day, minute: 0))
        XCTAssertEqual(at(357.49), .timed(day, minute: 480))
        XCTAssertEqual(at(357.5), .timed(day, minute: 495))
        XCTAssertEqual(at(363), .timed(day, minute: 495))
        XCTAssertEqual(at(1055.9), .timed(day, minute: 1425))
        XCTAssertNil(at(1056))
        XCTAssertNil(at(-1))
        XCTAssertNil(at(.nan))
        XCTAssertNil(at(.infinity))
        XCTAssertNil(AccountArrange.Target.slot(day, y: 1, hour: 0))
    }
}

extension ReplicaTests {
    func testCalendarMoveAndResizePreserveWallDurationZoneAndAnchors() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let profile = ProfileID(origin: try ServerOrigin("https://calendar.example.invalid"), account: UUID())
        let replica = try ProfileReplica(root: folder, profile: profile, device: UUID(), inbox: "Inbox_A")
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let owner = AccountWorkspace(session: UUID(), profile: profile, email: "qa@example.invalid", inbox: "Inbox_A",
                                     state: state, profileDirectory: folder)
        let ny = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let moscow = try XCTUnwrap(TimeZone(identifier: "Europe/Moscow"))
        let monday = try XCTUnwrap(AccountDay("2026-03-02"))
        let next = try XCTUnwrap(monday.adding(days: 1))
        let spring = try XCTUnwrap(AccountDay("2026-03-08"))
        let fall = try XCTUnwrap(AccountDay("2026-11-01"))
        func edit(_ id: String, _ target: AccountArrange.Target, resize: Bool = false,
                  device: TimeZone? = nil) throws -> WireValue {
            let item = try XCTUnwrap(state.records.values.first { $0.key.id == id })
            let move = try AccountArrange.Move(item, in: owner, fromTray: false, resize: resize)
            let payload = try move.dropping(on: target, in: owner, device: device ?? ny).applying(to: item)
            for (field, value) in try XCTUnwrap(item.payload.object) where !["schedule", "reminders"].contains(field) {
                XCTAssertEqual(try value.encoded(), try payload[field]?.encoded(), field)
            }
            return try XCTUnwrap(payload["schedule"])
        }
        let moved = try edit("A-slot0", .timed(next, minute: 495), device: moscow)
        XCTAssertEqual(moved["start"], .string("2026-03-03T05:15:00Z"))
        XCTAssertEqual(moved["due"], .string("2026-03-03T06:15:00Z"))
        XCTAssertEqual(moved["timeZone"], .string(ny.identifier))
        let gap = try edit("A-slot0", .timed(spring, minute: 135))
        XCTAssertEqual(gap["start"], .string("2026-03-08T07:15:00Z"))
        XCTAssertEqual(gap["due"], .string("2026-03-08T07:15:00Z"))
        let fold = try edit("A-slot0", .timed(fall, minute: 75))
        XCTAssertEqual(fold["start"], .string("2026-11-01T05:15:00Z"))
        XCTAssertEqual(fold["due"], .string("2026-11-01T07:15:00Z"))
        let clipped = try edit("A-slot0", .timed(monday, minute: 60), resize: true)
        XCTAssertEqual(clipped["start"], .string("2026-03-02T14:00:00Z"))
        XCTAssertEqual(clipped["due"], .string("2026-03-02T14:15:00Z"))
        let midnight = try edit("A-slot0", .timed(monday, minute: 1440), resize: true)
        XCTAssertEqual(midnight["due"], .string("2026-03-03T05:00:00Z"))
        XCTAssertEqual(AccountSchedule(midnight, clock: AccountClock(zone: ny))?.lastDay, monday)
        let day = try edit("A-slot0", .allDay(next))
        XCTAssertEqual(day["mode"], .string("allDay"))
        XCTAssertEqual(day["start"], .string(next.value))
        XCTAssertEqual(day["due"], .string(next.value))
        let month = try edit("A-slot0", .calendarDay(next))
        XCTAssertEqual(month["start"], .string("2026-03-03T14:00:00Z"))
        XCTAssertEqual(month["due"], .string("2026-03-03T15:00:00Z"))
        let shortened = try edit("A-range", .allDay(next), resize: true)
        XCTAssertEqual(shortened["start"], .string(monday.value))
        XCTAssertEqual(shortened["due"], .string(next.value))
        let duration = try edit("A-range", .timed(next, minute: 660))
        XCTAssertEqual(duration["start"], .string("2026-03-03T16:00:00Z"))
        XCTAssertEqual(duration["due"], .string("2026-03-05T16:00:00Z"))
        let anchored = try edit("A-due", .calendarDay(next))
        XCTAssertEqual(anchored["start"], .null)
        XCTAssertEqual(anchored["due"], .string(next.value))
        XCTAssertThrowsError(try edit("A-slot0", .tray, resize: true))
        XCTAssertThrowsError(try edit("A-slot0", .timed(next, minute: 1440)))
        XCTAssertThrowsError(try edit("A-range", .calendarDay(XCTUnwrap(AccountDay("9999-12-31")))))
        let check = try await replica.snapshot()
        XCTAssertTrue(check.pending.isEmpty)
        XCTAssertEqual(check.sequence, state.sequence)

        let task = try XCTUnwrap(state.records.values.first { $0.key.id == "A-slot0" })
        let move = try AccountArrange.Move(task, in: owner, fromTray: false, resize: true)
        let change = try move.dropping(on: .timed(monday, minute: 705), in: owner, device: ny)
        try await replica.changeTask(task, generation: state.generation, change: .priority(.high))
        do {
            try await replica.changeTask(task, generation: state.generation, change: change)
            XCTFail("Accepted an outdated resize")
        } catch ReplicaError.staleRecord {}
        let after = try await replica.snapshot()
        XCTAssertEqual(after.records[task.key]?.priority, .high)
        XCTAssertEqual(after.records[task.key]?.payload["schedule"], task.payload["schedule"])
        XCTAssertEqual(after.pending, [task.key])
        XCTAssertEqual(after.drafts, 0)
    }

    func testArrangeScopesAndDropGuards() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let profile = ProfileID(origin: try ServerOrigin("https://arrange.example.invalid"), account: UUID())
        let replica = try ProfileReplica(root: folder, profile: profile, device: UUID(), inbox: "Inbox_A")
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        func workspace() -> AccountWorkspace {
            AccountWorkspace(session: UUID(), profile: profile, email: "qa@example.invalid", inbox: "Inbox_A",
                             state: state, profileDirectory: folder)
        }
        let owner = workspace()
        var options = AccountArrange.Options()
        let tray = AccountArrange(owner, options: options)
        XCTAssertFalse(tray.lists.contains { $0.id == "A-archive" })
        let rows = tray.groups.flatMap(\.rows)
        let task = try XCTUnwrap(rows.first { $0.id == "A-Inbox" }?.task)
        XCTAssertFalse(rows.contains { ["A-completed", "A-trash", "A-abandoned", "A-due"].contains($0.id) })
        XCTAssertTrue(rows.contains { $0.id == "A-note" })
        XCTAssertEqual(rows.first { $0.id == "A-level4" }?.depth, 4)
        options.notes = false
        options.folded.insert("branch-A-root")
        func items() -> [AccountArrange.Row] {
            AccountArrange(owner, options: options).groups.flatMap(\.rows)
        }
        XCTAssertFalse(items().contains { $0.id == "A-note" || $0.id == "A-level2" })
        options.hierarchy = false
        XCTAssertTrue(items().contains { $0.id == "A-level2" && $0.depth == 0 })
        options.list = "Inbox_A"
        XCTAssertEqual(items().map(\.id), ["A-Inbox"])
        options.list = "A-archive"
        XCTAssertNil(AccountArrange(owner, options: options).selectedList)
        options.grouping = .tag
        options.tags = ["A-childTag"]
        XCTAssertFalse(items().contains { $0.id == "A-Inbox" })
        options.grouping = .priority
        XCTAssertTrue(items().contains { $0.id == "A-Inbox" })
        let monday = try XCTUnwrap(AccountDay("2026-11-30"))
        let zone = try XCTUnwrap(TimeZone(identifier: "Europe/Moscow"))
        let move = try AccountArrange.Move(task, in: owner, fromTray: true)
        let slot = AccountArrange.Target.timed(monday, minute: 495)
        let payload = try move.dropping(on: slot, in: owner, device: zone).applying(to: task)
        XCTAssertEqual(payload["schedule"]?["start"], .string("2026-11-30T05:15:00Z"))
        XCTAssertEqual(payload["schedule"]?["timeZone"], .string("Europe/Moscow"))
        XCTAssertEqual(payload["schedule"]?["due"], .null)
        XCTAssertEqual(payload["reminders"], .array([]))
        let allDay = try move.dropping(on: .allDay(monday), in: owner, device: zone).applying(to: task)
        XCTAssertEqual(allDay["schedule"]?["mode"], .string("allDay"))
        XCTAssertEqual(allDay["schedule"]?["start"], .string(monday.value))
        XCTAssertThrowsError(try move.dropping(on: .tray, in: owner, device: zone))
        XCTAssertThrowsError(try move.dropping(on: slot, in: workspace(), device: zone))
        XCTAssertThrowsError(try move.dropping(on: .timed(monday, minute: 17), in: owner, device: zone))
        XCTAssertThrowsError(try AccountArrange.Move(task, in: owner, fromTray: false))
        let due = try XCTUnwrap(state.records.values.first { $0.key.id == "A-due" })
        let clear = try AccountArrange.Move(due, in: owner, fromTray: false)
        let dueMove = try clear.dropping(on: slot, in: owner, device: zone).applying(to: due)
        XCTAssertEqual(dueMove["schedule"]?["start"], .null)
        XCTAssertEqual(dueMove["schedule"]?["due"], .string("2026-11-30T05:15:00Z"))
        let cleared = try clear.dropping(on: .tray, in: owner, device: zone).applying(to: due)
        XCTAssertEqual(cleared["schedule"], .null)
        XCTAssertEqual(cleared["reminders"], .array([]))
        let checked = try await replica.snapshot()
        XCTAssertTrue(checked.pending.isEmpty)
        XCTAssertEqual(checked.sequence, state.sequence)
    }
}
