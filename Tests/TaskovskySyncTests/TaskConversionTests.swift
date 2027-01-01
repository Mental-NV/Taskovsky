import Foundation
import XCTest
@testable import TaskovskySync

final class TaskConversionTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    private func populated(edit: (String, inout [String: WireValue]) -> Void = { _, _ in }) async throws -> ProfileReplica {
        let replica = try ProfileReplica(root: root, profile: profile(), device: UUID(), inbox: "Inbox_A")
        var page = try XCTUnwrap(WireValue.parse(fixture("populated")).object)
        var entities = try XCTUnwrap(page["entities"]?.array)
        for index in entities.indices {
            var entity = try XCTUnwrap(entities[index].object)
            let id = try XCTUnwrap(entity["entityId"]?.string)
            var payload = try XCTUnwrap(entity["payload"]?.object)
            edit(id, &payload)
            entity["payload"] = .object(payload)
            entities[index] = .object(entity)
        }
        page["entities"] = .array(entities)
        try await replica.stage(WireValue.object(page).encoded(), schema: 3)
        return replica
    }

    private func owner(_ replica: ProfileReplica) async throws -> AccountWorkspace {
        try await AccountWorkspace(session: UUID(), profile: replica.profile, email: "qa@example.invalid",
                                   inbox: "Inbox_A", state: replica.snapshot(), profileDirectory: root)
    }

    private func rows(_ workspace: AccountWorkspace, _ ids: String...) throws -> [AccountRecord] {
        try ids.map { id in try XCTUnwrap(workspace.state.records.values.first { $0.key.id == id }, id) }
    }

    func testConversionKeepsMarkdownUsesStableNumericRanksAndReversingIsNotUndo() async throws {
        let content = "**Raw** e\u{301} 🌊\r\n> [soundings](./tide)\r\n  \r\n"
        let replica = try await populated { id, fields in
            if id == "A-completed" {
                fields["priority"] = .integer(5)
                fields["progress"] = .integer(90)
                fields["pinned"] = .bool(true)
                fields["content"] = .string(content)
                fields["checklist"] = .array([("z","10"),("b","2"),("a","2")].map { title, rank in
                    .object(["title": .string(title), "id": .string(title), "sortOrder": .string(rank), "completed": .bool(true)])
                })
            }
        }
        let initial = try await owner(replica)
        let source = try rows(initial, "A-completed")
        let change = try XCTUnwrap(PersonalTaskConversion(initial, selection: source))
        try await replica.convertTasks(change)
        let note = try await owner(replica)
        let item = try rows(note, "A-completed")[0]
        var expected = try XCTUnwrap(source[0].payload.object)
        expected["status"] = .string("open")
        expected["completedAt"] = .null
        expected["itemType"] = .string("note")
        expected["priority"] = .integer(0)
        expected["progress"] = .integer(0)
        expected["checklist"] = .array([])
        expected["content"] = .string(content + "b\r\na\r\nz")
        XCTAssertEqual(try item.payload.encoded(), try WireValue.object(expected).encoded())
        XCTAssertEqual(item.key, source[0].key)
        let reverse = try XCTUnwrap(PersonalTaskConversion(note, selection: [item]))
        try await replica.convertTasks(reverse)
        expected["itemType"] = .string("task")
        let reopened = try await owner(replica)
        XCTAssertEqual(try reopened.state.records[item.key]?.payload.encoded(), try WireValue.object(expected).encoded())
        do { try await replica.convertTasks(change, undo: true); XCTFail("Stale Undo") }
        catch ReplicaError.staleRecord {}
        try await replica.convertTasks(reverse, undo: true)
        try await replica.convertTasks(change, undo: true)
        let restored = try await replica.snapshot()
        XCTAssertEqual(try restored.records[item.key]?.payload.encoded(), try source[0].payload.encoded())
    }

    func testAnchorAndOccurrenceChecksRemoveOnlyObsoleteReminders() throws {
        let base: WireValue = .object(["mode": .string("allDay"), "timeZone": .null,
                                      "start": .string("2026-03-03"), "due": .null])
        for hasStart in [false, true] {
            for hasDue in [false, true] {
                var schedule = try XCTUnwrap(base.object)
                if !hasStart { schedule["start"] = .null }
                if hasDue { schedule["due"] = .string("2026-03-05") }
                let value: WireValue = hasStart || hasDue ? .object(schedule) : .null
                var alarms = [WireValue]()
                if hasStart {
                    let key = PersonalTaskReminder.occurrence(value, anchor: .start, minutes: -5)
                    alarms.append(.object(["id": .string("start"), "anchor": .string("start"), "offsetMinutes": .integer(-5),
                                           "snooze": .object(["occurrence": .string(key), "fireAt": .string("2026-03-03T01:00:00Z")])]))
                }
                if hasDue { alarms.append(.object(["id": .string("end"), "anchor": .string("due"), "offsetMinutes": .integer(0)])) }
                var fields: [String: WireValue] = ["schedule": value, "checklistMode": .bool(true),
                                                    "checklist": .array([]), "reminders": .array(alarms)]
                PersonalTaskConversion.convertToNote(&fields)
                XCTAssertNil(fields["checklistMode"])
                XCTAssertEqual(fields["schedule"], hasStart ? base : .null)
                XCTAssertEqual(fields["reminders"]?.array?.count, hasStart ? 1 : 0)
                if hasStart {
                    XCTAssertEqual(fields["reminders"]?.array?.first?["id"], .string("start"))
                    XCTAssertEqual(fields["reminders"]?.array?.first?["snooze"] != nil, !hasDue)
                }
            }
        }
    }

    func testRefusesIneligibleBatchesAndStaleMemberCannotPartiallyUndo() async throws {
        let replica = try await populated()
        let initial = try await owner(replica)
        for id in ["A-trash","A-completed","A-abandoned","A-note","A-root","A-level4","A-due"] {
            XCTAssertNil(try PersonalTaskConversion(initial, selection: rows(initial, "A-due", id)), id)
        }
        XCTAssertNil(try PersonalTaskConversion(initial, selection: rows(initial, "A-trash")))
        XCTAssertNil(PersonalTaskConversion(initial, selection: []))
        let change = try XCTUnwrap(PersonalTaskConversion(initial, selection: rows(initial, "A-due", "A-slot0")))
        try await replica.convertTasks(change)
        let notes = try await owner(replica)
        let selected = try rows(notes, "A-due", "A-slot0")
        XCTAssertTrue(selected.allSatisfy(\.isNote))
        XCTAssertEqual(selected[0].payload["schedule"], .null)
        XCTAssertNotNil(PersonalTaskConversion(notes, selection: selected))
        try await replica.changeTask(selected[1], generation: notes.state.generation, change: .pin(true))
        let before = try await replica.snapshot()
        do { try await replica.convertTasks(change, undo: true); XCTFail("Edited peer must block Undo") }
        catch ReplicaError.staleRecord {}
        let after = try await replica.snapshot()
        XCTAssertEqual(after.pending, before.pending)
        for key in change.keys { XCTAssertEqual(after.records[key]?.payload, before.records[key]?.payload) }
    }

    func testTooLongCombinedContentRollsBackTheWholeGroup() async throws {
        let replica = try await populated { id, fields in
            if id == "A-due" {
                fields["content"] = .string(String(repeating: "x", count: 32_768))
                fields["checklist"] = .array([.object(["title": .string("a"), "id": .string("a"),
                                                       "sortOrder": .string("0"), "completed": .bool(false)])])
            }
        }
        let initial = try await owner(replica)
        let change = try XCTUnwrap(PersonalTaskConversion(initial, selection: rows(initial, "A-slot0", "A-due")))
        do { try await replica.convertTasks(change); XCTFail("Must not truncate") }
        catch PersonalTaskConversion.Issue.contentTooLong {}
        let after = try await replica.snapshot()
        XCTAssertTrue(after.pending.isEmpty)
        for key in change.keys { XCTAssertEqual(after.records[key]?.payload, initial.state.records[key]?.payload) }
    }
}
