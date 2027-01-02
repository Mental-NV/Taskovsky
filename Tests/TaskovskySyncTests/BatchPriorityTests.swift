import Foundation
import XCTest
@testable import TaskovskySync

final class BatchPriorityTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    private func fixtureAccount() async throws -> (ProfileReplica, AccountWorkspace) {
        let replica = try ProfileReplica(root: root, profile: profile(), device: UUID(), inbox: "Inbox_A")
        try await replica.stage(fixture("populated"), schema: 3)
        let owner = try await AccountWorkspace(session: UUID(), profile: replica.profile, email: "qa@example.invalid",
                                               inbox: replica.inbox, state: replica.snapshot(), profileDirectory: root)
        return (replica, owner)
    }

    private func rows(_ owner: AccountWorkspace, _ ids: String...) throws -> [AccountRecord] {
        try ids.map { id in try XCTUnwrap(owner.state.records.values.first { $0.key.id == id }, id) }
    }

    func testBatchShiftCountsOnlyDatedRowsAndRechecksUndoImages() async throws {
        let (replica, owner) = try await fixtureAccount()
        let selected = try rows(owner, "A-note", "A-slot0", "A-due", "A-range", "A-journal")
        let batch = try XCTUnwrap(PersonalBatchSelection(owner, selection: selected))
        XCTAssertFalse(batch.showsShiftButton)
        let editor = try XCTUnwrap(PersonalBatchShift(batch))
        XCTAssertNil(editor.commonZone)
        XCTAssertTrue(editor.includesAllDay)
        XCTAssertEqual(editor.count, 3)
        var input = editor.initial
        input.preset = 60
        XCTAssertThrowsError(try editor.prepare(input))
        input.preset = nil
        input.unit = .days
        for amount in ["", "0", "-1", "31", "1.5", "x"] {
            input.amount = amount
            XCTAssertThrowsError(try editor.preview(input))
            XCTAssertThrowsError(try editor.prepare(input))
        }
        input.amount = "7"
        guard case .multiple(3, 10080) = try editor.preview(input) else { return XCTFail() }
        let change = try editor.prepare(input)
        XCTAssertEqual(change.keys, Set(selected[1...3].map(\.key)))
        try await replica.shiftTasks(change, undo: false)
        let shifted = try await replica.snapshot()
        XCTAssertEqual(shifted.pending, change.keys)
        let start = shifted.records[selected[1].key]?.payload["schedule"]
        XCTAssertEqual(start?["start"], .string("2026-03-09T13:00:00Z"))
        XCTAssertEqual(start?["due"], .string("2026-03-09T14:00:00Z"))
        XCTAssertEqual(shifted.records[selected[2].key]?.payload["schedule"]?["start"], .null)
        XCTAssertEqual(shifted.records[selected[2].key]?.payload["schedule"]?["due"], .string("2026-03-09"))
        XCTAssertEqual(shifted.records[selected[3].key]?.payload["schedule"]?["due"], .string("2026-03-11"))
        XCTAssertThrowsError(try change.changes(in: shifted, undo: false))
        for (current, restored) in try change.changes(in: shifted, undo: true) {
            XCTAssertEqual(restored, owner.state.records[current.key]?.payload)
        }
        let peer = try XCTUnwrap(shifted.records[selected[3].key])
        let nextOwner = AccountWorkspace(session: owner.session, profile: owner.profile, email: owner.email,
            inbox: owner.inbox, state: shifted, profileDirectory: root)
        let later = try XCTUnwrap(PersonalBatchSelection(nextOwner, selection: [selected[0], peer]))
        try await replica.applyBatch(.priority(.high), to: later)
        let newer = try await replica.snapshot()
        XCTAssertNotEqual(newer.records[peer.key]?.payload, peer.payload)
        do {
            try await replica.shiftTasks(change, undo: true)
            XCTFail("A changed peer must prevent the entire Undo")
        } catch ReplicaError.staleRecord {}
        let latest = try await replica.snapshot()
        XCTAssertEqual(latest.pending, newer.pending)
        for (key, row) in newer.records { XCTAssertEqual(latest.records[key]?.payload, row.payload) }
    }

    func testBatchShiftSinglePreviewAndUndatedSelection() async throws {
        let (_, owner) = try await fixtureAccount()
        let rows = try rows(owner, "A-slot0", "A-note", "A-root")
        let none = try XCTUnwrap(PersonalBatchSelection(owner, selection: Array(rows.suffix(2))))
        XCTAssertNil(PersonalBatchShift(none))
        let pair = try XCTUnwrap(PersonalBatchSelection(owner, selection: [rows[0], rows[2]]))
        XCTAssertTrue(pair.showsShiftButton)
        let editor = try XCTUnwrap(PersonalBatchShift(pair))
        XCTAssertEqual(editor.commonZone, "America/New_York")
        var input = editor.initial
        input.advance = true
        input.preset = 15
        guard case .single(let draft) = try editor.preview(input) else { return XCTFail() }
        let schedule = try draft.schedule()
        XCTAssertEqual(schedule["start"], .string("2026-03-02T13:45:00Z"))
        XCTAssertEqual(schedule["due"], .string("2026-03-02T14:45:00Z"))
        let after = try editor.prepare(input).changes(in: owner.state, undo: false)
        XCTAssertEqual(after.count, 1)
        XCTAssertEqual(after[0].1["schedule"], schedule)
    }

    func testBatchShiftRejectsReversedClockGapEvenIfAnotherRowCanMove() async throws {
        let (_, owner) = try await fixtureAccount()
        var image = try XCTUnwrap(WireValue.parse(fixture("populated"))["entities"]?.array?
            .first { $0["entityId"] == .string("A-slot0") }?.object)
        var fields = try XCTUnwrap(image["payload"]?.object)
        fields["schedule"] = .object(["mode": .string("instant"), "timeZone": .string("America/New_York"),
            "start": .string("2026-03-07T07:30:17Z"), "due": .string("2026-03-07T08:10:17Z")])
        image["payload"] = .object(fields)
        let task = try AccountRecord(image: .object(image), profile: owner.profile, contract: Contract.load(3))
        let pair = try XCTUnwrap(PersonalBatchSelection(owner, selection: rows(owner, "A-range") + [task]))
        let draft = try XCTUnwrap(PersonalBatchShift(pair))
        XCTAssertThrowsError(try draft.prepare(draft.initial)) { error in
            XCTAssertEqual(error as? PersonalTaskDate.Issue, .invalidRange)
        }
    }

    func testBatchDateMovesNotesRangesAndClosedTasksWithoutTouchingOtherFields() async throws {
        let (replica, owner) = try await fixtureAccount()
        let selected = try rows(owner, "A-note", "A-root", "A-due", "A-range", "A-slot0", "A-completed", "A-abandoned",
                                "A-journal", "A-trash")
        let selection = try XCTUnwrap(PersonalBatchSelection(owner, selection: selected))
        XCTAssertEqual(selection.dateKeys, Set(selected.prefix(7).map(\.key)))
        XCTAssertFalse(selection.priorityKeys.contains(selected[0].key))
        let day = try XCTUnwrap(AccountDay("2026-03-09"))
        try await replica.applyBatch(.date(day), to: selection)
        let saved = try await replica.snapshot()
        XCTAssertEqual(saved.pending, selection.dateKeys)
        for (key, item) in owner.state.records {
            var expected = try XCTUnwrap(item.payload.object)
            if selection.dateKeys.contains(key) {
                var schedule: [String: WireValue] = ["start": .string(day.value), "due": .null,
                                                     "mode": .string("allDay"), "timeZone": .null]
                switch key.id {
                case "A-due": schedule["start"] = .null; schedule["due"] = .string(day.value)
                case "A-range": schedule["due"] = .string("2026-03-11")
                case "A-slot0":
                    schedule = ["start": .string("2026-03-09T13:00:00Z"), "due": .string("2026-03-09T14:00:00Z"),
                                "mode": .string("instant"), "timeZone": .string("America/New_York")]
                default: break
                }
                expected["schedule"] = .object(schedule)
            }
            XCTAssertEqual(try saved.records[key]?.payload.encoded(), try WireValue.object(expected).encoded(), key.id)
        }
        do {
            try await replica.applyBatch(.date(nil), to: selection)
            XCTFail("A stale picker must not clear newer dates")
        } catch ReplicaError.staleRecord {}
        let after = try await replica.snapshot()
        XCTAssertEqual(after.pending, saved.pending)
        for key in selection.keys { XCTAssertEqual(after.records[key]?.payload, saved.records[key]?.payload) }
    }

    func testBatchDateUsesSavedZoneAndFirstEndpointAndRejectsOverflowAtomically() async throws {
        let (replica, owner) = try await fixtureAccount()
        let selected = try rows(owner, "A-note", "A-range")
        let batch = try XCTUnwrap(PersonalBatchSelection(owner, selection: selected))
        do {
            try await replica.applyBatch(.date(try XCTUnwrap(AccountDay("9999-12-31"))), to: batch)
            XCTFail("Two days beyond the last representable day")
        } catch PersonalTaskDate.Issue.outsideRange {}
        let state = try await replica.snapshot()
        XCTAssertTrue(state.pending.isEmpty)
        XCTAssertEqual(state.records[selected[0].key]?.payload, selected[0].payload)

        let original = try XCTUnwrap(WireValue.parse(fixture("populated"))["entities"]?.array?
            .first { $0["entityId"] == .string("A-slot0") }?.object)
        func move(_ start: String?, _ due: String?, to day: String) throws -> WireValue {
            var image = original
            var fields = try XCTUnwrap(image["payload"]?.object)
            fields["schedule"] = .object(["mode": .string("instant"), "timeZone": .string("America/New_York"),
                                          "start": start.map(WireValue.string) ?? .null, "due": due.map(WireValue.string) ?? .null])
            fields["reminders"] = .array([.object(["id": .string("bell"), "anchor": .string(start == nil ? "due" : "start"),
                                                  "offsetMinutes": .integer(-15)])])
            image["payload"] = .object(fields)
            let task = try AccountRecord(image: .object(image), profile: owner.profile, contract: Contract.load(3))
            var records = owner.state.records
            records[task.key] = task
            let revised = ReplicaSnapshot(generation: state.generation, sequence: state.sequence, schema: 3, paused: false,
                                          records: records, pending: [], drafts: 0)
            let pair = try XCTUnwrap(PersonalBatchSelection(owner, selection: [task, selected[0]]))
            let moved = try pair.changes(in: revised, edit: .date(try XCTUnwrap(AccountDay(day))))
            let payload = try XCTUnwrap(moved.first?.1)
            XCTAssertEqual(payload["reminders"], fields["reminders"])
            let cleared = try pair.changes(in: revised, edit: .date(nil))
            XCTAssertEqual(cleared.count, 1)
            XCTAssertEqual(cleared.first?.1["schedule"], .null)
            XCTAssertEqual(cleared.first?.1["reminders"], .array([]))
            return try XCTUnwrap(payload["schedule"])
        }
        let overnight = try move("2026-03-07T04:30:17Z", "2026-03-07T06:30:18Z", to: "2026-03-09")
        XCTAssertEqual(overnight["start"], .string("2026-03-10T03:30:17Z"))
        XCTAssertEqual(overnight["due"], .string("2026-03-10T05:30:18Z"))
        let gap = try move("2026-03-07T07:30:17Z", "2026-03-07T08:10:17Z", to: "2026-03-08")
        XCTAssertEqual(gap["start"], .string("2026-03-08T07:30:17Z"))
        XCTAssertEqual(gap["due"], gap["start"])
        let due = try move(nil, "2026-03-07T02:10:00Z", to: "2026-03-09")
        XCTAssertEqual(due["start"], .null)
        XCTAssertEqual(due["due"], .string("2026-03-10T01:10:00Z"))
    }

    func testBatchPriorityTargetsOnlyOrdinaryTasksAndSkipsUnchangedImages() async throws {
        let (replica, owner) = try await fixtureAccount()
        let rows = try rows(owner, "A-root", "A-note", "A-completed", "A-journal", "A-abandoned", "A-trash", "A-due")
        let group = try XCTUnwrap(PersonalBatchSelection(owner, selection: rows))
        XCTAssertEqual(group.keys.count, 7)
        XCTAssertEqual(group.priorityKeys, [rows[0].key, rows[2].key, rows[4].key, rows[6].key])
        XCTAssertNil(group.commonPriority)
        let expected = Set([rows[2].key, rows[4].key, rows[6].key])
        try await replica.applyBatch(.priority(.medium), to: group)
        let written = try await replica.snapshot()
        XCTAssertEqual(written.pending, expected)
        XCTAssertEqual(written.records.count, owner.state.records.count)
        for (key, original) in owner.state.records {
            var payload = original.payload
            if expected.contains(key) {
                var fields = try XCTUnwrap(payload.object)
                fields["priority"] = .integer(3)
                payload = .object(fields)
            }
            XCTAssertEqual(try written.records[key]?.payload.encoded(), try payload.encoded(), key.id)
        }
    }

    func testBatchPriorityChecksEveryImageBeforeEnqueueingAndRetainsEarlierWrites() async throws {
        let (replica, owner) = try await fixtureAccount()
        let selected = try rows(owner, "A-root", "A-note", "A-completed")
        let original = try XCTUnwrap(PersonalBatchSelection(owner, selection: selected))
        let pair = try XCTUnwrap(PersonalBatchSelection(owner, selection: Array(selected.dropFirst())))
        XCTAssertEqual(pair.commonPriority, CapturePriority.none)
        try await replica.applyBatch(.priority(.none), to: pair)
        let unchanged = try await replica.snapshot()
        XCTAssertTrue(unchanged.pending.isEmpty)
        try await replica.applyBatch(.priority(.low), to: pair)
        do {
            try await replica.applyBatch(.priority(.high), to: original)
            XCTFail("A stale second task must reject the whole selection")
        } catch ReplicaError.staleRecord {}
        let after = try await replica.snapshot()
        XCTAssertEqual(after.pending, [selected[2].key])
        XCTAssertEqual(after.records[selected[2].key]?.priority, .low)
        XCTAssertEqual(after.records[selected[0].key]?.priority, .medium)
    }

    func testBatchPriorityRejectsInvalidSelectionAndPermissions() async throws {
        let (replica, owner) = try await fixtureAccount()
        let items = try rows(owner, "A-note", "A-trash", "A-journal")
        XCTAssertNil(PersonalBatchSelection(owner, selection: [items[0]]))
        XCTAssertNil(PersonalBatchSelection(owner, selection: items + [items[0]]))
        let disabled = try XCTUnwrap(PersonalBatchSelection(owner, selection: items))
        XCTAssertTrue(disabled.priorityKeys.isEmpty)
        do {
            try await replica.applyBatch(.priority(.high), to: disabled)
            XCTFail("No writable task")
        } catch ReplicaError.staleRecord {}
        let mixed = try rows(owner, "A-root", "A-note")
        let allowed = try XCTUnwrap(PersonalBatchSelection(owner, selection: mixed))
        let source = owner.state
        let list = try rows(owner, "A-board")[0]
        var records = source.records
        var archived = try XCTUnwrap(list.payload.object)
        archived["archived"] = .bool(true)
        let entities = try XCTUnwrap(WireValue.parse(fixture("populated"))["entities"]?.array)
        var image = try XCTUnwrap(entities.first { $0["entityId"]?.string == list.key.id }?.object)
        image["payload"] = .object(archived)
        records[list.key] = try AccountRecord(image: .object(image), profile: owner.profile, contract: Contract.load(3))
        for (generation, schema, paused, map) in [(source.generation, source.schema, false, records),
                                               ("replacement", 3, false, source.records),
                                               (source.generation, 2, false, source.records),
                                               (source.generation, 3, true, source.records)] {
            let state = ReplicaSnapshot(generation: generation, sequence: source.sequence, schema: schema, paused: paused,
                                        records: map, pending: [], drafts: 0)
            XCTAssertThrowsError(try allowed.changes(in: state, edit: .priority(.medium)))
        }
        let current = try await replica.snapshot()
        XCTAssertTrue(current.pending.isEmpty)
    }
}
