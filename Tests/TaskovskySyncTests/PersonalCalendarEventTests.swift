import Foundation
import XCTest
@testable import TaskovskySync

extension ReplicaTests {
    func testCalendarEventCreationSuccessorsAndStaleEditors() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let profile = ProfileID(origin: try ServerOrigin("https://event.example.invalid"), account: UUID())
        let replica = try ProfileReplica(root: folder, profile: profile, device: UUID(), inbox: "Inbox_A")
        try await replica.stage(fixture("populated"), schema: 3)
        let session = UUID()
        func read() async throws -> AccountWorkspace {
            try await AccountWorkspace(session: session, profile: profile, email: "qa@example.invalid", inbox: "Inbox_A",
                                       state: replica.snapshot(), profileDirectory: folder)
        }
        let owner = try await read()
        let day = try XCTUnwrap(AccountDay("2026-03-08"))
        let course = try XCTUnwrap(owner.state.records.values.first { $0.key.kind == "event" })
        XCTAssertFalse(course.isSingleCalendarEvent)
        XCTAssertThrowsError(try PersonalCalendarEvent(in: owner, day: day, existing: course))
        XCTAssertThrowsError(try AccountArrange.Move(course, in: owner, fromTray: false))
        var draft = try PersonalCalendarEvent(in: owner, day: day)
        let key = draft.key
        XCTAssertNotNil(UUID(uuidString: key.id))
        XCTAssertThrowsError(try draft.payload())
        draft.title = " \t "
        XCTAssertThrowsError(try draft.payload())
        draft.title = String(repeating: "a", count: 1025)
        XCTAssertThrowsError(try draft.payload())
        draft.title = "  Look at the map 🌲 e\u{301}  "
        let fields = try draft.payload()
        XCTAssertEqual(fields["title"], .string(draft.title))
        XCTAssertEqual(fields["sortOrder"], .string("0"))
        XCTAssertNil(fields["details"])
        XCTAssertEqual(fields["schedule"]?["start"], .string("2026-03-08"))
        XCTAssertEqual(fields["schedule"]?["mode"], .string("allDay"))
        XCTAssertEqual(fields["schedule"]?["due"], .null)
        try draft.date.setEventEndpoint(end: false, day: nil, second: 0)
        XCTAssertThrowsError(try draft.payload())
        XCTAssertThrowsError(try draft.date.setEventEndpoint(end: true, day: day, second: 86400))
        try draft.date.setEventEndpoint(end: true, day: day, second: 0)
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        draft.date.setMode(.instant, device: zone)
        try draft.date.setEventEndpoint(end: true, day: day, second: 2 * 3600 + 15 * 60 + 37)
        draft.date.toggleReminder(-15)
        XCTAssertEqual(try draft.payload()["schedule"]?["due"], .string("2026-03-08T07:15:37Z"))
        XCTAssertEqual(draft.date.rules.first?.anchor, .due)
        try await replica.saveCalendarEvent(draft)
        let next = try await read()
        let record = try XCTUnwrap(next.state.records[key])
        XCTAssertTrue(record.isSingleCalendarEvent)
        XCTAssertEqual(try record.payload.encoded(), try draft.payload().encoded())
        XCTAssertThrowsError(try AccountArrange.Move(record, in: next, fromTray: true))
        let move = try AccountArrange.Move(record, in: next, fromTray: false)
        XCTAssertThrowsError(try move.dropping(on: .tray, in: next, device: zone))
        var edit = try PersonalCalendarEvent(in: next, day: day, existing: record)
        try await replica.saveCalendarEvent(edit)
        var stale = edit
        try edit.date.setEventEndpoint(end: false, day: day, second: 3600 * 4)
        XCTAssertThrowsError(try edit.payload())
        try edit.date.setEventEndpoint(end: false, day: day, second: 3600)
        try edit.date.setEventEndpoint(end: true, day: nil, second: 0)
        XCTAssertThrowsError(try edit.payload(), "Orphaned reminder must not be dropped or silently reassigned")
        try edit.date.removeReminder(XCTUnwrap(edit.date.rules.first))
        try await replica.saveCalendarEvent(edit)
        stale.title = "Competing title"
        for rejected in [draft, stale] {
            do {
                try await replica.saveCalendarEvent(rejected)
                XCTFail("Accepted duplicate creation or stale edit")
            } catch ReplicaError.staleRecord {}
        }
        let latest = try await read()
        XCTAssertEqual(try latest.state.records[key]?.payload.encoded(), try edit.payload().encoded())
        XCTAssertEqual(latest.state.pending, [key, key])
        XCTAssertEqual(latest.state.drafts, 0)
    }

    func testCalendarEventFoldDetailsAndReminderIdentity() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let profile = ProfileID(origin: try ServerOrigin("https://event.example.invalid"), account: UUID())
        let replica = try ProfileReplica(root: folder, profile: profile, device: UUID(), inbox: "Inbox_A")
        var data = try XCTUnwrap(WireValue.parse(fixture("populated")).object)
        var entities = try XCTUnwrap(data["entities"]?.array)
        let details: WireValue = .object(["archived": .bool(false), "rule": .null, "segments": .array([]), "exceptions": .array([])])
        let schedule: WireValue = .object(["mode": .string("instant"), "timeZone": .string("America/New_York"),
                                           "start": .string("2026-11-01T06:30:18Z"), "due": .string("2026-11-01T07:30:18Z")])
        let reminder: WireValue = .object(["id": .string("bell"), "anchor": .string("start"), "offsetMinutes": .integer(-15)])
        let payload: WireValue = .object(["title": .string("Harbor"), "sortOrder": .string("-18"),
                                           "details": details, "reminders": .array([reminder]), "schedule": schedule])
        let index = try XCTUnwrap(entities.firstIndex { $0["entityId"] == .string("A-slot0") })
        var task = try XCTUnwrap(entities[index].object)
        var fields = try XCTUnwrap(task["payload"]?.object)
        fields["schedule"] = schedule
        fields["reminders"] = .array([reminder])
        task["payload"] = .object(fields)
        entities[index] = .object(task)
        entities.append(.object(["entityId": .string("A-slot0"), "kind": .string("event"), "deleted": .bool(false),
                                 "schemaVersion": .integer(3), "version": .string("1"), "payload": payload]))
        data["entities"] = .array(entities)
        try await replica.stage(WireValue.object(data).encoded(), schema: 3)
        let state = try await replica.snapshot()
        let owner = AccountWorkspace(session: UUID(), profile: profile, email: "qa@example.invalid", inbox: "Inbox_A",
                                     state: state, profileDirectory: folder)
        let day = try XCTUnwrap(AccountDay("2026-11-01"))
        let key = try RecordKey(profile: profile, scope: .personal, kind: "event", id: "A-slot0")
        let record = try XCTUnwrap(state.records[key])
        var edit = try PersonalCalendarEvent(in: owner, day: day, existing: record)
        XCTAssertEqual(edit.date.start?.second, 5418)
        XCTAssertEqual(try edit.payload().encoded(), try payload.encoded())
        let alerts = PersonalTaskAlert.plan(state, zone: .gmt).filter { $0.key.id == key.id }
        XCTAssertEqual(alerts.count, 2)
        XCTAssertEqual(Set(alerts.map(\.id)).count, 2)
        let alert = try XCTUnwrap(alerts.first { $0.key == key })
        XCTAssertThrowsError(try alert.change(.snoozed(alert.fire), in: owner, zone: .gmt, now: alert.fire))
        edit.date = try alert.change(.snoozed(alert.fire.addingTimeInterval(600)), in: owner, zone: .gmt, now: alert.fire)
        edit.title = "Harbor gate"
        XCTAssertEqual(try edit.payload()["schedule"], schedule)
        XCTAssertNotNil(try edit.payload()["reminders"]?.array?.first?["snooze"])
        try edit.date.setEventEndpoint(end: false, day: day, second: 3600)
        let moved = try edit.payload()
        XCTAssertEqual(moved["schedule"]?["start"], .string("2026-11-01T05:00:00Z"))
        XCTAssertEqual(moved["reminders"], .array([reminder]))
        XCTAssertEqual(moved["details"], details)
        XCTAssertEqual(moved["sortOrder"], .string("-18"))
    }
}
