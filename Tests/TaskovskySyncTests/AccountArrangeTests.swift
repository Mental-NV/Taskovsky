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
        XCTAssertThrowsError(try clear.dropping(on: slot, in: owner, device: zone))
        let cleared = try clear.dropping(on: .tray, in: owner, device: zone).applying(to: due)
        XCTAssertEqual(cleared["schedule"], .null)
        XCTAssertEqual(cleared["reminders"], .array([]))
        let checked = try await replica.snapshot()
        XCTAssertTrue(checked.pending.isEmpty)
        XCTAssertEqual(checked.sequence, state.sequence)
    }
}
