import Foundation
import XCTest
@testable import TaskovskySync

final class ReplicaTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private let account = UUID()
    private let device = UUID()

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    private func open(_ device: UUID? = nil, account: UUID? = nil, inbox: String = "Inbox_A") throws -> ProfileReplica {
        let owner = try ProfileID(origin: ServerOrigin("https://test.example.invalid"), account: account ?? self.account)
        return try ProfileReplica(root: root, profile: owner, device: device ?? self.device, inbox: inbox)
    }

    private func page(_ edit: (inout [String: WireValue]) throws -> Void) throws -> Data {
        var fields = try XCTUnwrap(WireValue.parse(fixture("populated")).object)
        try edit(&fields)
        return try WireValue.object(fields).encoded()
    }

    private func ownedEventFixture() async throws -> (ProfileReplica, AccountWorkspace, AccountRecord, AccountDay) {
        let replica = try open()
        let data = try page { page in
            var entities = try XCTUnwrap(page["entities"]?.array)
            let rule: WireValue = .object(["frequency": .string("daily"), "interval": .integer(1), "count": .integer(6)])
            let details: WireValue = .object(["archived": .bool(false), "rule": rule,
                                             "segments": .array([]), "exceptions": .array([])])
            let date: WireValue = .object(["start": .string("2026-03-06T14:30:00Z"), "due": .string("2026-03-06T15:00:00Z"),
                                          "mode": .string("instant"), "timeZone": .string("America/New_York")])
            let reminder: WireValue = .object(["anchor": .string("start"), "offsetMinutes": .integer(-30), "id": .string("bell")])
            let payload: WireValue = .object(["title": .string("Harbor"), "schedule": date, "reminders": .array([reminder]),
                                             "sortOrder": .string("-9007199254740993"), "details": details])
            entities.append(.object(["kind": .string("event"), "entityId": .string("E-harbor"), "payload": payload,
                                     "deleted": .bool(false), "schemaVersion": .integer(3), "version": .string("1")]))
            page["entities"] = .array(entities)
        }
        try await replica.stage(data, schema: 3)
        let owner = try await defaultsWorkspace(replica)
        let root = try XCTUnwrap(owner.state.records.values.first { $0.key.id == "E-harbor" })
        return (replica, owner, root, try XCTUnwrap(AccountDay("2026-03-06")))
    }

    func testOwnedEventMovedOverrideNullDeletionAndStaleRejection() async throws {
        let (replica, owner, root, day) = try await ownedEventFixture()
        func rows(_ owner: AccountWorkspace, _ day: AccountDay) -> [AccountRecord] {
            AccountWeek(owner, containing: day, clock: .init(zone: .gmt), timeline: .init(.day))
                .entries.map(\.record).filter { $0.key == root.key }
        }
        let sunday = try XCTUnwrap(day.adding(days: 2))
        let item = try XCTUnwrap(rows(owner, sunday).first)
        XCTAssertEqual(item.eventIndex, 2)
        XCTAssertEqual(item.payload["schedule"]?["start"], .string("2026-03-08T13:30:00Z"))
        XCTAssertEqual(item.payload["schedule"]?["due"], .string("2026-03-08T14:00:00Z"))
        XCTAssertThrowsError(try PersonalCalendarEvent(in: owner, day: day, existing: root))
        var edit = try PersonalCalendarEvent(in: owner, day: day, existing: item)
        XCTAssertNil(try edit.proposal())
        XCTAssertEqual(try edit.payload().encoded(), try root.payload.encoded())
        try await replica.saveCalendarEvent(edit)
        let clean = try await replica.snapshot()
        XCTAssertTrue(clean.pending.isEmpty)
        let monday = try XCTUnwrap(day.adding(days: 3))
        try edit.date.setEventEndpoint(end: false, day: monday, second: 9 * 3600)
        XCTAssertThrowsError(try edit.proposal())
        try edit.date.setEventEndpoint(end: true, day: monday, second: 10 * 3600)
        XCTAssertEqual(try edit.proposal()?.scopes, [.this, .future])
        XCTAssertThrowsError(try edit.choosing(.all).payload())
        XCTAssertThrowsError(try edit.payload())
        try await replica.saveCalendarEvent(edit.choosing(.this))
        let changed = try await defaultsWorkspace(replica)
        XCTAssertTrue(rows(changed, sunday).isEmpty)
        XCTAssertEqual(rows(changed, monday).compactMap(\.eventIndex), [2, 3])
        XCTAssertEqual(Set(rows(changed, monday).map(\.calendarID)).count, 2)
        let value = try XCTUnwrap(changed.state.records[root.key]?.payload)
        XCTAssertEqual(value["details"]?["exceptions"]?.array?.first?["fields"]?["reminders"], root.payload["reminders"])
        XCTAssertEqual(value["sortOrder"], root.payload["sortOrder"])
        do {
            try await replica.saveCalendarEvent(edit.archiving())
            XCTFail("Stale archive replaced an edited occurrence")
        } catch ReplicaError.staleRecord {}
        let newRow = try XCTUnwrap(rows(changed, monday).first)
        let remove = try PersonalCalendarEvent(in: changed, day: monday, existing: newRow)
        try await replica.saveCalendarEvent(remove.removingOccurrence())
        let restored = try await defaultsWorkspace(open())
        XCTAssertEqual(rows(restored, monday).compactMap(\.eventIndex), [3])
        XCTAssertTrue(rows(restored, sunday).isEmpty)
        let exceptions = restored.state.records[root.key]?.payload["details"]?["exceptions"]
        XCTAssertEqual(exceptions, .array([.object(["index": .integer(2), "fields": .null])]))
        XCTAssertTrue(PersonalCalendarEvent.archived(in: restored).isEmpty)
    }

    func testOwnedEventRuleChangeSplitStopAndPreserveAdjacentParts() async throws {
        let (replica, owner, root, day) = try await ownedEventFixture()
        func draft(_ index: Int, _ workspace: AccountWorkspace) throws -> PersonalCalendarEvent {
            let page = AccountWeek(workspace, containing: day, clock: .init(zone: .gmt), timeline: .init(.agenda))
            let record = try XCTUnwrap(page.entries.first { $0.id == root.key && $0.record.eventIndex == index })
            return try PersonalCalendarEvent(in: workspace, day: day, existing: record.record)
        }
        var tail = try draft(4, owner)
        tail.title = "Night watch"
        try await replica.saveCalendarEvent(tail.choosing(.future))
        let split = try await defaultsWorkspace(replica)
        var replacement = try draft(2, split)
        replacement.repetition = try PersonalTaskRepeat(.weekly, interval: 1, count: 3)
        XCTAssertEqual(try replacement.proposal()?.scopes, [.future, .all])
        XCTAssertThrowsError(try replacement.choosing(.this).payload())
        let week = try replacement.choosing(.future).payload()
        XCTAssertEqual(week["details"]?["segments"]?.array?.first?["rule"]?["count"], .integer(3))
        replacement.repetition = nil
        let stop = replacement.choosing(.future)
        try await replica.saveCalendarEvent(stop)
        let stopped = try await defaultsWorkspace(open())
        let data = try XCTUnwrap(stopped.state.records[root.key]?.payload)
        let series = try PersonalEventSeries(data)
        XCTAssertEqual(series.parts.map(\.start), [0, 2, 4])
        XCTAssertEqual(series.parts.last?.rule?.count, 2)
        XCTAssertEqual(series.parts[1].raw, .null)
        XCTAssertNil(series.at(3))
        XCTAssertEqual(series.at(2)?["schedule"], replacement.original?.payload["schedule"])
        XCTAssertEqual(series.at(0), try PersonalEventSeries.fields(root.payload))
        XCTAssertEqual(series.at(5)?["title"], .string("Night watch"))
        XCTAssertNil(series.at(6))
        var last = try draft(5, stopped)
        try last.date.setEventEndpoint(end: false, day: day.adding(days: 5), second: 9 * 3600)
        let shifted = try last.choosing(.all).payload()
        let shiftedPart = try PersonalEventSeries(shifted)
        XCTAssertEqual(shiftedPart.at(4)?["schedule"]?["start"], .string("2026-03-10T13:00:00Z"))
        XCTAssertEqual(shiftedPart.at(5)?["schedule"]?["start"], .string("2026-03-11T13:00:00Z"))
        XCTAssertEqual(shiftedPart.at(1), series.at(1))
        let batch = try await replica.prepare()
        let retry = try await open().prepare()
        XCTAssertEqual(batch.body, retry.body)
        let conflict: WireValue = .object(["mutationId": .string(retry.ids[0]), "status": .string("conflict"), "current": .null])
        _ = try await replica.apply(response(retry, results: [conflict], groups: [], through: owner.state.sequence, more: false), to: retry)
        let after = try await open().snapshot()
        XCTAssertTrue(after.pending.isEmpty)
        XCTAssertEqual(after.drafts, 2)
        XCTAssertEqual(after.records[root.key]?.payload, root.payload)
    }

    private func occurrenceFixture() async throws -> (ProfileReplica, AccountWorkspace, PersonalOccurrenceSkip, PersonalOccurrenceSkip, AccountDay) {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let workspace = try await defaultsWorkspace(replica)
        let date = try XCTUnwrap(AccountDay("2026-03-02"))
        let head = try XCTUnwrap(workspace.inboxTasks.first { $0.occurrence?.series.id == "A-daily" })
        let week = AccountWeek(workspace, containing: date, clock: .init(zone: .gmt), showFuture: true)
        let preview = try XCTUnwrap(week.entries.first { $0.preview?.series.id == "A-daily" && $0.preview?.index == 2 })
        return (replica, workspace, try XCTUnwrap(PersonalOccurrenceSkip(head, in: workspace)),
                try XCTUnwrap(PersonalOccurrenceSkip(preview, in: workspace)), date)
    }

    func testOccurrenceEditChoicesRejectUnavailableScopeAndKeepTheDraftLocal() async throws {
        let (replica, workspace, head, future, date) = try await occurrenceFixture()
        XCTAssertThrowsError(try PersonalOccurrenceEdit(head))
        var title = PersonalTaskText(future.task)
        title.title = " \t "
        XCTAssertThrowsError(try PersonalOccurrenceEdit(future, text: title))
        title.title = "Inspect only the Friday mooring"
        let proposal = try PersonalOccurrenceEdit(future, text: title)
        XCTAssertEqual(proposal.scopes, [.this, .future, .all])
        let clear = try PersonalOccurrenceEdit(future, change: .clearDate)
        XCTAssertEqual(clear.scopes, [.this])
        let single = try clear.plan(in: workspace.state, scope: .this, now: date.utcMidnight)
        XCTAssertEqual(single.effects.first?.1["schedule"], .null)
        XCTAssertEqual(single.next["excludedIndexes"], .array([.integer(1), .integer(2)]))
        XCTAssertNil(single.body["rule"])
        var shift = try PersonalTaskDate(occurrence: future, in: workspace, today: date)
        try shift.move(to: XCTUnwrap(date.adding(days: 3)))
        let moved = try PersonalOccurrenceEdit(future, change: .date(shift))
        XCTAssertEqual(moved.before?.value, "2026-03-04")
        XCTAssertEqual(moved.after?.value, "2026-03-05")
        XCTAssertEqual(moved.scopes, [.this, .future])
        do {
            try await replica.editOccurrence(moved, scope: .all, now: date.utcMidnight)
            XCTFail("Future day move allowed invalid All scope")
        } catch PersonalOccurrenceEdit.Issue.scope {}
        let replacement = try PersonalTaskRepeat(.weekly, interval: 2, count: 5)
        let updated = try PersonalOccurrenceEdit(future, change: .date(shift), rule: .replace(replacement))
        XCTAssertEqual(updated.scopes, [.future])
        let change = try updated.plan(in: workspace.state, scope: .future, now: date.utcMidnight)
        XCTAssertEqual(change.body["rule"]?["frequency"], .string("weekly"))
        XCTAssertEqual(change.effects.first?.1["originStart"], .string("2026-03-05"))
        XCTAssertEqual(change.effects.first?.1["endBeforeIndex"], .integer(1))
        let stop = try PersonalOccurrenceEdit(head, rule: .stop)
        XCTAssertEqual(stop.scopes, [.all])
        let cut = try stop.plan(in: workspace.state, scope: .all, now: date.utcMidnight)
        XCTAssertEqual(cut.body["rule"], .null)
        XCTAssertEqual(cut.next["finished"], .bool(true))
        XCTAssertEqual(cut.effects.first?.0.key, head.task.key)
        let before = try await replica.snapshot()
        XCTAssertTrue(before.pending.isEmpty)
        XCTAssertEqual(before.sequence, workspace.state.sequence)
    }

    func testOccurrenceEditFutureSplitReplaysAndParksWithoutLeavingSuccessor() async throws {
        let (replica, owner, _, target, date) = try await occurrenceFixture()
        var text = PersonalTaskText(target.task)
        text.title = "Inspect winter moorings"
        let edit = try PersonalOccurrenceEdit(target, text: text)
        try await replica.editOccurrence(edit, scope: .future, now: date.utcMidnight)
        let batch = try await open().prepare()
        let message = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array?.first)
        XCTAssertEqual(message["operation"], .string("editOccurrence"))
        let successor = try XCTUnwrap(message["payload"]?["successorId"]?.string)
        XCTAssertEqual(message["payload"]?["scope"], .string("future"))
        XCTAssertNil(message["payload"]?["rule"])
        XCTAssertEqual(message["payload"]?["changedAt"], .string("2026-03-02T00:00:00Z"))
        let pending = try await replica.snapshot()
        let child = try XCTUnwrap(pending.records.values.first { $0.key.id == successor })
        XCTAssertEqual(child.payload["template"]?["title"], .string(text.title))
        XCTAssertEqual(child.payload["count"], .integer(3))
        XCTAssertEqual(child.payload["endBeforeIndex"], .integer(1))
        XCTAssertNil(child.payload["excludedIndexes"])
        XCTAssertEqual(pending.records[target.series]?.payload["excludedIndexes"], .array([.integer(1)]))
        XCTAssertEqual(pending.records[target.series]?.payload["endBeforeIndex"], .integer(2))
        do {
            try await replica.editOccurrence(edit, scope: .this, now: date.utcMidnight)
            XCTFail("An obsolete preview was accepted")
        } catch ReplicaError.staleRecord {}
        let retry = try await open().prepare()
        XCTAssertEqual(retry.body, batch.body)
        let conflict = WireValue.object(["mutationId": .string(retry.ids[0]), "status": .string("conflict"), "current": .null])
        _ = try await replica.apply(response(retry, results: [conflict], groups: [], through: owner.state.sequence, more: false), to: retry)
        let after = try await open().snapshot()
        XCTAssertTrue(after.pending.isEmpty)
        XCTAssertEqual(after.drafts, 1)
        XCTAssertNil(after.records[child.key])
        XCTAssertEqual(after.records[target.series]?.payload, owner.state.records[target.series]?.payload)
    }

    func testOccurrenceEditLinkedDetachAndStopPreserveIdentityAndPendingEffects() async throws {
        let (replica, workspace, _, _, date) = try await occurrenceFixture()
        let task = try XCTUnwrap(workspace.inboxTasks.first { $0.occurrence?.series.id == "A-evening" })
        let linked = try XCTUnwrap(PersonalOccurrenceSkip(task, in: workspace))
        var text = PersonalTaskText(task)
        text.title = "Just this evening"
        let edit = try PersonalOccurrenceEdit(linked, text: text)
        XCTAssertEqual(edit.scopes, [.this, .all])
        let stop = try PersonalOccurrenceEdit(linked, text: text, rule: .stop)
        let cut = try stop.plan(in: workspace.state, scope: .all, now: date.utcMidnight)
        XCTAssertNil(cut.next["linkedTaskId"])
        XCTAssertEqual(cut.effects.first?.0.key, task.key)
        let foreign = try await defaultsWorkspace(replica)
        XCTAssertThrowsError(try PersonalTaskDate(occurrence: linked, in: foreign, today: date))
        try await replica.editOccurrence(edit, scope: .this, now: date.utcMidnight)
        let restored = try await defaultsWorkspace(open())
        let row = try XCTUnwrap(restored.state.records[linked.series])
        XCTAssertNil(row.payload["linkedTaskId"])
        XCTAssertEqual(row.payload["nextIndex"], .integer(1))
        XCTAssertEqual(restored.state.records[task.key]?.title, text.title)
        XCTAssertEqual(restored.state.records.count, workspace.state.records.count)
        let next = try XCTUnwrap(restored.inboxTasks.first { $0.occurrence?.series == linked.series })
        XCTAssertNotEqual(next.key, task.key)
        XCTAssertEqual(next.title, task.title)
    }

    func testSkipOccurrenceValidatesTheSelectedPreviewAndParksDependentChangesOnConflict() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await defaultsWorkspace(replica)
        let head = try XCTUnwrap(before.inboxTasks.first { $0.occurrence?.series.id == "A-daily" })
        let original = try XCTUnwrap(PersonalOccurrenceSkip(head, in: before))
        let ordinary = try XCTUnwrap(before.inboxTasks.first { $0.key.id == "A-Inbox" })
        XCTAssertNil(PersonalOccurrenceSkip(ordinary, in: before))
        let day = try XCTUnwrap(AccountDay("2026-03-02"))
        let week = AccountWeek(before, containing: day, clock: .init(zone: .gmt), showFuture: true)
        XCTAssertFalse(week.entries.contains { $0.preview?.series == original.series && $0.preview?.index == 1 })
        let preview = try XCTUnwrap(week.entries.first { $0.preview?.series == original.series && $0.preview?.index == 2 })
        let future = try XCTUnwrap(PersonalOccurrenceSkip(preview, in: before))
        XCTAssertNil(PersonalOccurrenceSkip(preview.record, in: before))
        XCTAssertTrue(future.future)
        let state = before.state
        func modified(_ records: [RecordKey: AccountRecord], paused: Bool = false, generation: String? = nil) -> ReplicaSnapshot {
            ReplicaSnapshot(generation: generation ?? state.generation, sequence: state.sequence, schema: state.schema,
                            paused: paused, records: records, pending: [], drafts: 0)
        }
        XCTAssertThrowsError(try future.plan(in: modified(state.records, paused: true), resolvedAt: day.utcMidnight))
        XCTAssertThrowsError(try future.plan(in: modified(state.records, generation: "obsolete"), resolvedAt: day.utcMidnight))
        var records = state.records
        let list = try XCTUnwrap(records.values.first { $0.key.kind == "project" && $0.key.id == head.projectID })
        records[list.key] = nil
        XCTAssertThrowsError(try original.plan(in: modified(records), resolvedAt: day.utcMidnight))
        var fields = try XCTUnwrap(list.payload.object)
        fields["archived"] = .bool(true)
        records[list.key] = try AccountRecord(image: .object([
            "kind": .string("project"), "entityId": .string(list.key.id), "version": .string("2"),
            "deleted": .bool(false), "schemaVersion": .integer(3), "payload": .object(fields)
        ]), profile: before.profile, contract: Contract.load(3))
        XCTAssertThrowsError(try future.plan(in: modified(records), resolvedAt: day.utcMidnight))
        try await replica.skipOccurrence(future, now: day.utcMidnight)
        let updated = try await defaultsWorkspace(open())
        XCTAssertNil(PersonalOccurrenceSkip(preview, in: updated))
        XCTAssertNil(PersonalOccurrenceSkip(head, in: updated))
        XCTAssertEqual(updated.state.records[future.series]?.payload["excludedIndexes"], .array([.integer(1), .integer(2)]))
        for stale in [future, original] {
            do {
                try await replica.skipOccurrence(stale, now: day.utcMidnight)
                XCTFail("Accepted an obsolete action")
            } catch ReplicaError.staleRecord {}
        }
        let frozen = try await replica.prepare()
        let command = try XCTUnwrap(WireValue.parse(frozen.body)["mutations"]?.array?.first)
        XCTAssertEqual(command["operation"], .string("skipOccurrence"))
        XCTAssertEqual(command["payload"], .object(["occurrenceKey": .string("2"),
                                                     "skippedAt": .string("2026-03-02T00:00:00Z")]))
        let current = try XCTUnwrap(updated.inboxTasks.first { $0.key == head.key })
        try await replica.skipOccurrence(XCTUnwrap(PersonalOccurrenceSkip(current, in: updated)), now: day.utcMidnight)
        let projected = try await open().snapshot()
        XCTAssertNil(projected.records[future.series]?.payload["excludedIndexes"])
        XCTAssertEqual(projected.records[future.series]?.payload["nextIndex"], .integer(3))
        XCTAssertEqual(projected.records.count, before.state.records.count)
        let retry = try await open().prepare()
        XCTAssertEqual(frozen.body, retry.body)
        let conflict = WireValue.object(["mutationId": .string(retry.ids[0]), "status": .string("conflict"), "current": .null])
        _ = try await replica.apply(response(retry, results: [conflict], groups: [], through: state.sequence, more: false), to: retry)
        let restored = try await open().snapshot()
        XCTAssertTrue(restored.pending.isEmpty)
        XCTAssertEqual(restored.drafts, 2)
        XCTAssertEqual(restored.records[original.series]?.payload, before.state.records[original.series]?.payload)
        let drafts = try await replica.parkedDrafts()
        XCTAssertTrue(drafts.allSatisfy { $0.savedFields.contains("skippedAt") })
    }

    func testLinkedSeriesArmsOnlyCurrentRulesAcrossRestartAndTerminalCompletion() async throws {
        let replica = try open()
        let (initial, task) = try await alertFixture(replica)
        let before = try await defaultsWorkspace(replica)
        let day = try XCTUnwrap(AccountDay("2027-03-08"))
        let draft = try PersonalTaskDate(task, in: before, today: day)
        let rule = try PersonalTaskRepeat(.daily, interval: 1, count: 2)
        try await replica.startTaskRepeat(task, generation: initial.generation, date: draft, rule: rule)
        let owner = try await defaultsWorkspace(open())
        let linked = try XCTUnwrap(owner.inboxTasks.first { $0.key == task.key })
        let series = try XCTUnwrap(linked.occurrence?.series)
        let zone = AccountClock(zone: .gmt)
        let week = AccountWeek(owner, containing: day, clock: zone, showFuture: true)
        let preview = try XCTUnwrap(week.timed[try XCTUnwrap(day.adding(days: 1))]?.first { $0.preview?.series == series })
        XCTAssertNotEqual(preview.id, linked.key)
        XCTAssertNil(preview.record.occurrence)
        XCTAssertNil(owner.state.records[preview.id])
        XCTAssertFalse(owner.canToggleCompletion(preview.record))
        let plan = PersonalTaskAlert.plan(owner.state, zone: .gmt).filter(\.repeats)
        XCTAssertEqual(plan.count, 4)
        XCTAssertTrue(plan.allSatisfy { $0.key == task.key })
        let latest = try XCTUnwrap(plan.last)
        XCTAssertThrowsError(try latest.change(.skipped, in: owner, zone: .gmt, now: latest.fire))
        let sweep = try await replica.claimTaskAlerts(generation: initial.generation, now: latest.fire, zone: .gmt)
        XCTAssertEqual(sweep.deliveries.filter(\.repeats), [latest])
        let repeated = try await open().claimTaskAlerts(generation: initial.generation, now: latest.fire, zone: .gmt)
        XCTAssertTrue(repeated.deliveries.isEmpty)
        try await replica.completeOccurrence(linked, generation: initial.generation, now: latest.fire)
        let next = try await defaultsWorkspace(open())
        let last = try XCTUnwrap(next.inboxTasks.first { $0.key == linked.key })
        let newPlan = PersonalTaskAlert.plan(next.state, zone: .gmt).filter(\.repeats)
        XCTAssertEqual(newPlan.map(\.fire), plan.map { $0.fire.addingTimeInterval(86400) })
        XCTAssertTrue(newPlan.allSatisfy { $0.key == task.key })
        XCTAssertTrue(Set(newPlan.map(\.id)).isDisjoint(with: plan.map(\.id)))
        try await replica.completeOccurrence(last, generation: initial.generation, now: latest.fire.addingTimeInterval(86400))
        let final = try await open().snapshot()
        XCTAssertTrue(PersonalTaskAlert.plan(final, zone: .gmt).filter(\.repeats).isEmpty)
    }

    func testLinkedRepeatRejectsStaleAndDuplicateSetupAndRecoversBothCommands() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await defaultsWorkspace(replica)
        let day = try XCTUnwrap(AccountDay("2026-03-15"))
        let now = day.utcMidnight
        let rule = try PersonalTaskRepeat(.daily, interval: 1, count: 2)
        let original = try XCTUnwrap(before.inboxTasks.first { $0.key.id == "A-Inbox" })
        let date = try PersonalTaskDate(original, in: before, today: day)
        let generation = before.state.generation
        do {
            try await replica.startTaskRepeat(original, generation: "old", date: date, rule: rule)
            XCTFail("Generation changed")
        } catch ReplicaError.staleRequest {}
        let due = try XCTUnwrap(before.inboxTasks.first { $0.key.id == "A-due" })
        let dueOnly = try PersonalTaskDate(due, in: before, today: day)
        XCTAssertNil(dueOnly.start)
        do {
            try await replica.startTaskRepeat(due, generation: generation, date: dueOnly, rule: rule)
            XCTFail("No start")
        } catch PersonalTaskRepeat.Issue.missingStart {}
        let unchanged = try await replica.snapshot()
        XCTAssertTrue(unchanged.pending.isEmpty)
        try await replica.startTaskRepeat(original, generation: generation, date: date, rule: rule)
        let started = try await defaultsWorkspace(replica)
        let linked = try XCTUnwrap(started.inboxTasks.first { $0.key == original.key })
        let series = try XCTUnwrap(linked.occurrence?.series)
        XCTAssertEqual(started.state.pending, [original.key])
        XCTAssertEqual(started.state.records[series]?.payload["linkedTaskId"], .string(original.key.id))
        XCTAssertEqual(linked.occurrence?.remaining, 2)
        XCTAssertTrue(linked.occurrence?.linked == true)
        XCTAssertFalse(started.canEditTitle(linked))
        XCTAssertFalse(started.canToggleCompletion(linked))
        do {
            try await replica.startTaskRepeat(original, generation: generation, date: date, rule: rule)
            XCTFail("Duplicate link")
        } catch ReplicaError.staleRecord {}
        do {
            _ = try await replica.toggleCompletion(linked, generation: generation)
            XCTFail("No physical task completion")
        } catch ReplicaError.staleRecord {}
        let write = try await replica.prepare()
        let proposed = try XCTUnwrap(WireValue.parse(write.body)["mutations"]?.array?.first)
        XCTAssertEqual(proposed["operation"], .string("startTaskRepeat"))
        XCTAssertEqual(proposed["entityId"], .string(original.key.id))
        XCTAssertEqual(proposed["payload"]?["seriesId"], .string(series.id))
        try await replica.completeOccurrence(linked, generation: generation, now: now)
        let next = try await defaultsWorkspace(open())
        let last = try XCTUnwrap(next.inboxTasks.first { $0.key == original.key })
        XCTAssertEqual(last.occurrence?.remaining, 1)
        XCTAssertEqual(last.payload["schedule"]?["start"], .string("2026-03-16"))
        do {
            try await replica.completeOccurrence(linked, generation: generation, now: now)
            XCTFail("Stale linked date")
        } catch ReplicaError.staleRecord {}
        try await replica.completeOccurrence(last, generation: generation, now: now)
        let ended = try await open().snapshot()
        XCTAssertEqual(ended.records.count, before.state.records.count + 2)
        XCTAssertTrue(ended.records[original.key]?.isCompleted == true)
        XCTAssertNil(ended.records[series]?.payload["linkedTaskId"])
        let retry = try await open().prepare()
        XCTAssertEqual(retry.body, write.body)
        let conflict = WireValue.object(["mutationId": .string(write.ids[0]), "status": .string("conflict"), "current": .null])
        _ = try await replica.apply(response(retry, results: [conflict], groups: [], through: before.state.sequence, more: false), to: retry)
        let restored = try await open().snapshot()
        XCTAssertEqual(restored.records.count, before.state.records.count)
        XCTAssertEqual(restored.records[original.key]?.payload, original.payload)
        XCTAssertTrue(restored.pending.isEmpty)
        XCTAssertEqual(restored.drafts, 3)
        let drafts = try await replica.parkedDrafts()
        XCTAssertTrue(drafts.allSatisfy { $0.savedFields.contains("repeatCommand") })
        XCTAssertTrue(drafts[0].savedFields.contains("startTaskRepeat"))
    }

    func testLinkedRepeatRejectsChangedSourceAndStopsOnSingleDateWithoutExtraHistory() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await defaultsWorkspace(replica)
        let rule = try PersonalTaskRepeat(.weekly, interval: 2, count: 1)
        let day = try XCTUnwrap(AccountDay("2026-05-01"))
        let initial = try XCTUnwrap(before.inboxTasks.first { $0.key.id == "A-Inbox" })
        let date = try PersonalTaskDate(initial, in: before, today: day)
        let generation = before.state.generation
        try await replica.retitle(initial, generation: generation, title: "Latest")
        do {
            try await replica.startTaskRepeat(initial, generation: generation, date: date, rule: rule)
            XCTFail("Stale task")
        } catch ReplicaError.staleRecord {}
        let changed = try await defaultsWorkspace(replica)
        let latest = try XCTUnwrap(changed.state.records[initial.key])
        let updated = try PersonalTaskDate(latest, in: changed, today: day)
        try await replica.startTaskRepeat(latest, generation: generation, date: updated, rule: rule)
        let linked = try await defaultsWorkspace(replica)
        let first = try XCTUnwrap(linked.inboxTasks.first { $0.key == initial.key })
        let series = try XCTUnwrap(first.occurrence?.series)
        try await replica.completeOccurrence(first, generation: generation, now: day.utcMidnight)
        let final = try await open().snapshot()
        XCTAssertEqual(final.records.count, before.state.records.count + 1)
        XCTAssertEqual(final.records[initial.key]?.title, "Latest")
        XCTAssertTrue(final.records[initial.key]?.isCompleted == true)
        XCTAssertEqual(final.records[series]?.payload["finished"], .bool(true))
        XCTAssertNil(final.records[series]?.payload["linkedTaskId"])
    }


    func testRepeatRejectsNotesAndOldSchemasAndUsesTodayEvenWithoutDefaultDate() async throws {
        let rule = try PersonalTaskRepeat(.weekly, interval: 3, count: nil)
        let old = try open(account: UUID())
        try await old.stage(fixture("v1"), schema: 1)
        do {
            _ = try await old.createInboxTask(title: "Invalid", repetition: rule)
            XCTFail("No v1 series")
        } catch PersonalTaskRepeat.Issue.unsupported {}
        let earlier = try await old.snapshot()
        XCTAssertTrue(earlier.pending.isEmpty)
        let replica = try open()
        let notes = try page { page in
            var rows = try XCTUnwrap(page["entities"]?.array)
            let i = try XCTUnwrap(rows.firstIndex { $0["entityId"] == .string("A-empty") })
            var entity = try XCTUnwrap(rows[i].object)
            var fields = try XCTUnwrap(entity["payload"]?.object)
            fields["listType"] = .string("note")
            entity["payload"] = .object(fields)
            rows[i] = .object(entity)
            page["entities"] = .array(rows)
        }
        try await replica.stage(notes, schema: 3)
        let owner = try await defaultsWorkspace(replica)
        let note = try XCTUnwrap(owner.captureLists(russian: false).first { $0.key.id == "A-empty" })
        do {
            _ = try await replica.createInboxTask(title: "Not a note", references: [note], repetition: rule)
            XCTFail("Notes cannot repeat")
        } catch PersonalTaskRepeat.Issue.unsupported {}
        let moment = CaptureMoment(now: Date(timeIntervalSince1970: 1_767_225_600), zone: .gmt)
        let key = try await replica.createInboxTask(title: "Water", moment: moment, ignoresDefaultDay: true, repetition: rule)
        let saved = try await open().snapshot()
        XCTAssertEqual(saved.pending, [key])
        XCTAssertEqual(saved.records[key]?.payload["originStart"], .string(moment.today.value))
        let head = try XCTUnwrap(saved.planningRecords.first { $0.occurrence?.series == key })
        XCTAssertNil(head.occurrence?.remaining)
        XCTAssertThrowsError(try head.retitled("Must not become a real task"))
        let stale = try XCTUnwrap(owner.inboxTasks.first { $0.occurrence?.series.id == "A-daily" })
        let reset = try page { page in page["generation"] = .string(UUID().uuidString.lowercased()) }
        try await replica.stage(reset, schema: 3)
        do {
            try await replica.completeOccurrence(stale, generation: owner.state.generation, now: Date())
            XCTFail("Changed account generation")
        } catch ReplicaError.staleRequest {}
    }

    func testRepeatCaptureQueuesTwoAdvancesInOrderAndParksAfterConflict() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let initial = try await replica.snapshot()
        let raw = "Keep **Markdown**\r\n\n[link](route) 🌲"
        let rule = try PersonalTaskRepeat(.daily, interval: 3, count: 2)
        let series = try await replica.createInboxTask(title: "Measure", content: raw, priority: .high,
                                                       day: AccountDay("2028-02-28"), alarm: true, repetition: rule)
        let saved = try await replica.snapshot()
        XCTAssertEqual(series.kind, "series")
        XCTAssertEqual(saved.records.count, initial.records.count + 1)
        XCTAssertEqual(saved.pending, [series])
        let original = try XCTUnwrap(saved.records[series])
        let first = try XCTUnwrap(saved.planningRecords.first { $0.occurrence?.series == series })
        XCTAssertNil(saved.records[first.key])
        XCTAssertEqual(first.content, raw)
        XCTAssertEqual(first.occurrence?.remaining, 2)
        XCTAssertEqual(first.priority, .high)
        XCTAssertEqual(first.payload["reminders"]?.array?.count, 1)
        let capture = try await replica.prepare()
        let wire = try XCTUnwrap(WireValue.parse(capture.body)["mutations"]?.array?.first)
        XCTAssertEqual(wire["operation"], .string("put"))
        XCTAssertEqual(wire["kind"], .string("series"))
        XCTAssertEqual(wire["payload"], original.payload)
        try await replica.convertToEighthFormat()
        let reopened = try open()
        let retry = try await reopened.prepare()
        XCTAssertEqual(capture.body, retry.body)
        let now = Date(timeIntervalSince1970: 1_767_225_600)
        do {
            try await reopened.completeOccurrence(first, generation: "old", now: now)
            XCTFail("Stale generation")
        } catch ReplicaError.staleRequest {}
        try await reopened.completeOccurrence(first, generation: saved.generation, now: now)
        do {
            try await reopened.completeOccurrence(first, generation: saved.generation, now: now)
            XCTFail("Duplicate completion")
        } catch ReplicaError.staleRecord {}
        let after = try await open().snapshot()
        let second = try XCTUnwrap(after.planningRecords.first { $0.occurrence?.series == series })
        XCTAssertEqual(second.occurrence?.remaining, 1)
        XCTAssertEqual(second.payload["schedule"]?["start"], .string("2028-03-02"))
        XCTAssertNotEqual(second.key, first.key)
        XCTAssertTrue(after.records[first.key]?.isCompleted == true)
        XCTAssertEqual(after.records[first.key]?.content, raw)
        try await reopened.completeOccurrence(second, generation: saved.generation, now: now)
        let last = try await open().snapshot()
        XCTAssertFalse(last.planningRecords.contains { $0.occurrence?.series == series })
        XCTAssertEqual(last.records[series]?.payload["finished"], .bool(true))
        XCTAssertTrue(last.records[second.key]?.isCompleted == true)
        let held = try await reopened.prepare()
        XCTAssertEqual(held.body, capture.body)
        let sequence = initial.sequence + 1
        let accepted: WireValue = .object(["status": .string("accepted"), "mutationId": .string(capture.ids[0]),
                                           "sequence": .string(String(sequence)), "version": .string("1")])
        let echo: WireValue = .object(["kind": .string("series"), "entityId": .string(series.id),
                                      "version": .string("1"), "schemaVersion": .integer(3),
                                      "deleted": .bool(false), "payload": original.payload])
        let group: WireValue = .object(["sequence": .string(String(sequence)), "entities": .array([echo])])
        _ = try await reopened.apply(response(held, results: [accepted], groups: [group], through: sequence, more: false), to: held)
        let queued = try await open().prepare()
        let commands = try XCTUnwrap(WireValue.parse(queued.body)["mutations"]?.array)
        XCTAssertEqual(commands.count, 1)
        XCTAssertEqual(commands[0]["operation"], .string("completeOccurrence"))
        XCTAssertEqual(commands[0]["payload"]?["occurrenceKey"], .string("0"))
        XCTAssertEqual(commands[0]["baseVersion"], .string("1"))
        let conflict = WireValue.object(["mutationId": .string(queued.ids[0]), "status": .string("conflict"), "current": .null])
        _ = try await reopened.apply(response(queued, results: [conflict], groups: [], through: sequence, more: false), to: queued)
        let restored = try await open().snapshot()
        XCTAssertTrue(restored.pending.isEmpty)
        XCTAssertEqual(restored.records[series]?.payload, original.payload)
        XCTAssertNil(restored.records[first.key])
        XCTAssertNil(restored.records[second.key])
        let drafts = try await reopened.parkedDrafts()
        XCTAssertEqual(drafts.count, 2)
        XCTAssertTrue(drafts.allSatisfy { $0.savedFields.contains("repeatCommand") && $0.savedFields.contains("occurrenceKey") })
    }

    func testListCopyRejectsStaleAndProtectedSourcesAndRetainsPendingHierarchy() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await replica.snapshot()
        let (_, board, line) = try folderRecords(before)
        for id in ["A-folder", "Inbox_A", "A-archive", "A-root"] {
            let item = try XCTUnwrap(before.records.values.first { $0.key.id == id })
            do {
                _ = try await replica.duplicate(item, generation: before.generation, policy: .incomplete)
                XCTFail("Protected row")
            } catch ReplicaError.staleRecord {}
        }
        do {
            _ = try await replica.duplicate(board, generation: "expired", policy: .keep)
            XCTFail("Generation changed")
        } catch ReplicaError.staleRequest {}
        let move = try XCTUnwrap(PersonalListMove(moving: line, relativeTo: board, after: false))
        try await replica.move(move, generation: before.generation)
        do {
            _ = try await replica.duplicate(line, generation: before.generation, policy: .reset)
            XCTFail("Stale list")
        } catch ReplicaError.staleRecord {}
        let root = try XCTUnwrap(before.records.values.first { $0.key.id == "A-root" })
        try await replica.saveTaskTitle(root, generation: before.generation, title: "Тест 🌲")
        let key = try await replica.duplicate(board, generation: before.generation, policy: .incomplete)
        let local = try await open().snapshot()
        let children = local.records.values.filter { $0.projectID == key.id }
        XCTAssertEqual(children.filter { $0.key.kind == "task" }.count, 6)
        let column = try XCTUnwrap(children.first { $0.key.kind == "column" })
        let task = try XCTUnwrap(children.first { $0.title == "Тест 🌲" })
        let note = try XCTUnwrap(children.first { $0.payload["itemType"] == .string("note") })
        XCTAssertEqual(task.payload["columnId"], .string(column.key.id))
        XCTAssertEqual(task.content?.utf8.map { $0 }, root.content?.utf8.map { $0 })
        XCTAssertNotEqual(task.payload["checklist"]?.array?.first?["id"], root.payload["checklist"]?.array?.first?["id"])
        let view = try XCTUnwrap(local.records.values.first { $0.key.id == digest("project/" + key.id) })
        XCTAssertEqual(view.payload["manualOrder"], .array([.string(task.key.id), .string(note.key.id)]))
        XCTAssertFalse(local.pending.contains { $0.kind == "attachment" || $0.kind == "comment" })
        let batch = try await open().prepare()
        let replay = try await open().prepare()
        XCTAssertEqual(batch.body, replay.body)
        let items = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        let project = try XCTUnwrap(items.first { $0["entityId"] == .string(key.id) }?["mutationId"])
        for item in items where item["payload"]?["projectId"] == .string(key.id) {
            XCTAssertEqual(item["dependsOn"], .array([project]))
        }
    }

    func testCopyConflictParksSubmittedChildrenWithTheirOwnReceipts() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let (_, board, _) = try folderRecords(state)
        _ = try await replica.duplicate(board, generation: state.generation, policy: .reset)
        let batch = try await replica.prepare()
        let results = batch.ids.map { WireValue.object(["mutationId": .string($0), "status": .string("conflict"), "current": .null]) }
        _ = try await replica.apply(response(batch, results: results, groups: [], through: state.sequence, more: false), to: batch)
        let after = try await open().snapshot()
        XCTAssertEqual(after.records.count, state.records.count)
        XCTAssertTrue(after.pending.isEmpty)
        let drafts = try await open().parkedDrafts()
        XCTAssertEqual(drafts.count, results.count)
        for draft in drafts {
            let fields = try WireValue.parse(Data(draft.savedFields.utf8))
            XCTAssertEqual(fields["evidence"]?["mutationId"], .string(draft.id))
        }
    }

    func testCopyNameUsesOrdinalCollisionsAndNeverSplitsSurrogates() {
        let stem = String(repeating: "x", count: 250)
        XCTAssertEqual(PersonalListCopy.name(stem + "🧭", excluding: []), stem + " Copy")
        XCTAssertEqual(PersonalListCopy.name("e\u{301}  ", excluding: ["é Copy"]), "e\u{301} Copy")
        XCTAssertEqual(PersonalListCopy.name("Map", excluding: ["map Copy", "Map Copy", "Map Copy 2"]), "Map Copy 3")
    }

    func testCopyMigrationKeepsFrozenFolderEffectsAndPendingMove() async throws {
        let replica = try open()
        try await replica.stage(folderFixture(), schema: 3)
        let state = try await replica.snapshot()
        let (folder, board, _) = try folderRecords(state)
        try await replica.removeFolder(folder, generation: state.generation)
        let request = try await replica.prepare()
        let removed = try await replica.snapshot()
        let current = try XCTUnwrap(removed.records[board.key])
        let target = try XCTUnwrap(removed.records.values.first { $0.key.id == "A-empty" })
        let move = try XCTUnwrap(PersonalListMove(moving: current, relativeTo: target, after: true))
        try await replica.move(move, generation: state.generation)
        let before = try await replica.snapshot()
        try await replica.convertToFourthFormat()
        let upgraded = try open()
        let replay = try await upgraded.prepare()
        XCTAssertEqual(request.body, replay.body)
        let after = try await upgraded.snapshot()
        XCTAssertEqual(after.pending, before.pending)
        for (key, row) in before.records {
            XCTAssertEqual(try after.records[key]?.payload.encoded(), try row.payload.encoded())
        }
        let files = try FileManager.default.contentsOfDirectory(atPath: upgraded.directory.path)
        XCTAssertEqual(files.filter { $0.contains("before-upgrade") }.count, 1)
    }

    func testFileReadinessRequiresMatchingLengthAndValidTransferState() throws {
        let file = try CopiedFile(.object(["sha256": .string(digest("example")), "byteLength": .integer(7)]))
        func ready(_ value: WireValue, length: WireValue, chunks: [WireValue] = []) throws -> Bool {
            try file.ready(WireValue.object(["ready": value, "byteLength": length, "chunks": .array(chunks)]).encoded())
        }
        XCTAssertFalse(try ready(.bool(false), length: .null))
        XCTAssertTrue(try ready(.bool(true), length: .integer(7)))
        XCTAssertThrowsError(try ready(.bool(true), length: .null))
        XCTAssertThrowsError(try ready(.bool(true), length: .integer(8)))
        XCTAssertThrowsError(try ready(.bool(false), length: .integer(7), chunks: [.integer(0), .integer(1)]))
        XCTAssertThrowsError(try ready(.integer(1), length: .integer(7)))
    }

    func testCopyRejectsACycleInsteadOfSilentlyDroppingDescendants() async throws {
        let replica = try open()
        let invalid = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let i = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string("A-root") })
            var root = try XCTUnwrap(images[i].object)
            var payload = try XCTUnwrap(root["payload"]?.object)
            payload["parentId"] = .string("A-level1")
            root["payload"] = .object(payload)
            images[i] = .object(root)
            page["entities"] = .array(images)
        }
        try await replica.stage(invalid, schema: 3)
        let state = try await replica.snapshot()
        let (_, board, _) = try folderRecords(state)
        do {
            _ = try await replica.duplicate(board, generation: state.generation, policy: .keep)
            XCTFail("Broken copy")
        } catch ReplicaError.staleRecord {}
        let after = try await open().snapshot()
        XCTAssertEqual(after.records.count, state.records.count)
        XCTAssertTrue(after.pending.isEmpty)
    }

    func testBoardColumnRenameWithSavedListGroupingProtectsAllCardsAndRejectsStaleHeading() async throws {
        let replica = try open()
        try await replica.stage(sortedSections(), schema: 3)
        let state = try await replica.snapshot()
        let order = try XCTUnwrap(sectionLists(state, replica).orders["A-board"])
        try await replica.changeOrder(order, to: .group(.priority))
        try await replica.changeList(order.project, generation: state.generation, change: .layout(.board))
        let owner = try await defaultsWorkspace(replica)
        let board = try XCTUnwrap(PersonalLists(owner).boards["A-board"])
        let heading = try XCTUnwrap(board.lanes.first { $0.id == "A-column" })
        let other = try XCTUnwrap(board.lanes.first { $0.id == "S-south" })
        var rename = try XCTUnwrap(PersonalListSection(renaming: heading, in: owner))
        XCTAssertEqual(rename.order.group, .priority)
        XCTAssertTrue(rename.isBoardRename)
        XCTAssertTrue(rename.unchanged)
        try await replica.saveSection(rename)
        for (text, problem) in [(" ", PersonalListSection.Issue.empty), ("a/b", .invalidName),
                                (String(repeating: "🌐", count: 33), .invalidName), (try XCTUnwrap(other.name), .duplicate)] {
            rename.name = text
            XCTAssertEqual(rename.issue, problem)
            do { try await replica.saveSection(rename); XCTFail() }
            catch let issue as PersonalListSection.Issue { XCTAssertEqual(issue, problem) }
        }
        let unchanged = try await replica.snapshot()
        XCTAssertEqual(unchanged.pending, owner.state.pending)
        rename.name = "  Survey team  "
        try await replica.saveSection(rename)
        let reopened = try await defaultsWorkspace(open())
        XCTAssertNil(PersonalListSection(renaming: heading, in: reopened))
        let renamed = try XCTUnwrap(PersonalLists(reopened).boards["A-board"]?.lanes.first { $0.id == heading.id })
        XCTAssertEqual(renamed.name, "Survey team")
        XCTAssertEqual(renamed.cards.map(\.id), heading.cards.map(\.id))
        for (key, image) in owner.state.records {
            if key == rename.key {
                var expected = try XCTUnwrap(image.payload.object)
                expected["name"] = .string("Survey team")
                XCTAssertEqual(try reopened.state.records[key]?.payload.encoded(), try WireValue.object(expected).encoded())
            } else {
                XCTAssertEqual(try reopened.state.records[key]?.payload.encoded(), try image.payload.encoded())
            }
        }
        rename.name = "Lost update"
        do { try await replica.saveSection(rename); XCTFail() } catch ReplicaError.staleRecord {}
        var late = try XCTUnwrap(PersonalListSection(renaming: renamed, in: reopened))
        late.name = "Late heading"
        try await replica.changeList(late.order.project, generation: state.generation, change: .layout(.list))
        do { try await replica.saveSection(late); XCTFail() } catch ReplicaError.staleRecord {}
    }

    func testBoardMoveRejectsSeriesHeadsBeforeEnqueuingAnyRankChanges() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let original = try await replica.snapshot()
        let inbox = try XCTUnwrap(original.records.values.first(where: \.isInbox))
        try await replica.changeList(inbox, generation: original.generation, change: .layout(.board))
        let owner = try await defaultsWorkspace(replica)
        let lane = try XCTUnwrap(PersonalLists(owner).boards[inbox.key.id]?.lanes.first)
        let heads = lane.cards.filter { $0.record.occurrence != nil }
        XCTAssertFalse(heads.isEmpty)
        let first = try XCTUnwrap(lane.cards.first { $0.record.occurrence == nil })
        for head in heads {
            do {
                _ = try await replica.moveBoardCard(.init(head.record, to: lane.target, anchor: first.record, after: false))
                XCTFail("Cannot treat a repeating head as an ordinary task")
            } catch PersonalBoardMove.Issue.repeatingCard {}
        }
        let unchanged = try await replica.snapshot()
        XCTAssertEqual(unchanged.pending, [inbox.key])
        for (key, record) in owner.state.records {
            XCTAssertEqual(try unchanged.records[key]?.payload.encoded(), try record.payload.encoded())
        }
    }

    func testBoardMoveRebalancesDenseRanksWithoutEditingSiblingOrderOrBody() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let owner = try await defaultsWorkspace(replica)
        let board = try XCTUnwrap(PersonalLists(owner).boards["A-board"])
        let lane = try XCTUnwrap(board.lanes.first)
        let root = try XCTUnwrap(lane.cards.first { $0.id == "A-root" }?.record)
        let anchor = try XCTUnwrap(lane.cards.first { $0.id == "A-level2" }?.record)
        let noOp = PersonalBoardMove(root, to: lane.target, anchor: root, after: false)
        let ignored = try await replica.moveBoardCard(noOp)
        XCTAssertFalse(ignored)
        let move = PersonalBoardMove(root, to: lane.target, anchor: anchor, after: false)
        let saved = try await replica.moveBoardCard(move)
        XCTAssertTrue(saved)
        let restored = try await defaultsWorkspace(open())
        let cards = try XCTUnwrap(PersonalLists(restored).boards["A-board"]?.lanes.first?.cards)
        XCTAssertEqual(cards.map(\.id), ["A-level1", "A-root", "A-level2", "A-note", "A-level3", "A-level4"])
        let ranks = ["0", "134217728", "268435456", "536870912", "805306368", "1073741824"]
        XCTAssertEqual(cards.compactMap { $0.record.payload["cardOrder"]?.string }, ranks)
        XCTAssertEqual(restored.state.pending, Set(cards.map(\.record.key)))
        for (index, row) in cards.enumerated() {
            var expected = try XCTUnwrap(owner.state.records[row.record.key]?.payload.object)
            expected["cardOrder"] = .string(ranks[index])
            XCTAssertEqual(try row.record.payload.encoded(), try WireValue.object(expected).encoded())
        }
        do {
            _ = try await replica.moveBoardCard(move)
            XCTFail("Old card should be stale")
        } catch ReplicaError.staleRecord {}
    }

    func testBoardMoveUsesHiddenPeersAndPreservesUnassignedCardsInTheFirstLane() async throws {
        let replica = try open()
        let data = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            func update(_ id: String, _ changes: [String: WireValue]) throws {
                let index = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string(id) })
                var image = try XCTUnwrap(images[index].object)
                var fields = try XCTUnwrap(image["payload"]?.object)
                fields.merge(changes) { _, new in new }
                image["payload"] = .object(fields)
                images[index] = .object(image)
            }
            try update("A-root", ["columnId": .null])
            try update("A-level1", ["cardOrder": .string("-100")])
            try update("A-level2", ["cardOrder": .string("-50"), "status": .string("completed"),
                                    "completedAt": .string("2026-03-04T08:00:00Z")])
            var column = try XCTUnwrap(images.first { $0["entityId"] == .string("A-column") }?.object)
            column["entityId"] = .string("B-next")
            var fields = try XCTUnwrap(column["payload"]?.object)
            fields["name"] = .string("Next watch")
            fields["sortOrder"] = .string("50")
            column["payload"] = .object(fields)
            images.append(.object(column))
            page["entities"] = .array(images)
        }
        try await replica.stage(data, schema: 3)
        let owner = try await defaultsWorkspace(replica)
        let board = try XCTUnwrap(PersonalLists(owner).boards["A-board"]).showingCompleted(false)
        let first = try XCTUnwrap(board.lanes.first)
        let last = try XCTUnwrap(board.lanes.last)
        let source = try XCTUnwrap(first.cards.first { $0.id == "A-root" }?.record)
        let one = try XCTUnwrap(first.cards.first { $0.id == "A-level1" }?.record)
        XCTAssertFalse(first.cards.contains { $0.id == "A-level2" })
        do {
            _ = try await replica.moveBoardCard(.init(source, to: last.target, anchor: one, after: false))
            XCTFail("Anchor belongs to another lane")
        } catch ReplicaError.staleRecord {}
        let move = PersonalBoardMove(source, to: first.target, anchor: one, after: true)
        _ = try await replica.moveBoardCard(move)
        let middle = try await replica.snapshot()
        let same = try XCTUnwrap(middle.records[source.key])
        XCTAssertEqual(middle.pending, [source.key])
        XCTAssertEqual(same.payload["columnId"], .null)
        XCTAssertEqual(same.payload["cardOrder"], .string("-75"))
        _ = try await replica.moveBoardCard(.init(same, to: last.target, anchor: nil, after: true))
        let result = try await open().snapshot()
        var fields = try XCTUnwrap(source.payload.object)
        fields["cardOrder"] = .string("0")
        fields["columnId"] = .string("B-next")
        XCTAssertEqual(try result.records[source.key]?.payload.encoded(), try WireValue.object(fields).encoded())
        do {
            _ = try await replica.moveBoardCard(.init(one, to: first.target, anchor: same, after: false))
            XCTFail("Anchor moved out of the column")
        } catch ReplicaError.staleRecord {}
        let final = try await replica.snapshot()
        XCTAssertEqual(final.pending, [source.key])
    }

    func testProjectLayoutChangesOnlyOneFieldAndRejectsStaleArchivedAndNoteChoices() async throws {
        let replica = try open()
        let source = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            var note = try XCTUnwrap(images.first { $0["entityId"] == .string("A-board") }?.object)
            var fields = try XCTUnwrap(note["payload"]?.object)
            fields["name"] = .string("Manuals")
            fields["listType"] = .string("note")
            fields["layout"] = .string("list")
            note["entityId"] = .string("L-note")
            note["payload"] = .object(fields)
            images.append(.object(note))
            page["entities"] = .array(images)
        }
        try await replica.stage(source, schema: 3)
        let state = try await replica.snapshot()
        let inbox = try XCTUnwrap(state.records.values.first(where: \.isInbox))
        let note = try XCTUnwrap(state.records.values.first { $0.key.id == "L-note" })
        let archived = try XCTUnwrap(state.records.values.first { $0.key.id == "A-archive" })
        try await replica.changeList(inbox, generation: state.generation, change: .layout(.list))
        do {
            try await replica.changeList(note, generation: state.generation, change: .layout(.timeline))
            XCTFail("A note list cannot use Timeline")
        } catch PersonalListDraft.Issue.invalidLayout {}
        do {
            try await replica.changeList(archived, generation: state.generation, change: .layout(.board))
            XCTFail("Archived list cannot change layout")
        } catch ReplicaError.staleRecord {}
        let clean = try await replica.snapshot()
        XCTAssertTrue(clean.pending.isEmpty)
        try await replica.changeList(inbox, generation: state.generation, change: .layout(.board))
        do {
            try await replica.changeList(inbox, generation: state.generation, change: .layout(.timeline))
            XCTFail("Stale layout")
        } catch ReplicaError.staleRecord {}
        let board = try await open().snapshot()
        let changed = try XCTUnwrap(board.records[inbox.key])
        var expected = try XCTUnwrap(inbox.payload.object)
        expected["layout"] = .string("board")
        XCTAssertEqual(try changed.payload.encoded(), try WireValue.object(expected).encoded())
        XCTAssertEqual(Array(board.pending), [inbox.key])
        try await replica.changeList(changed, generation: state.generation, change: .layout(.timeline))
        let restored = try await defaultsWorkspace(open())
        let lists = PersonalLists(restored)
        XCTAssertNil(lists.boards[replica.inbox])
        XCTAssertNotNil(lists.timelines[replica.inbox])
        for (key, value) in state.records where key != inbox.key {
            XCTAssertEqual(try restored.state.records[key]?.payload.encoded(), try value.payload.encoded())
        }
    }

    func testTimelineTrayRejectsAnArchivedProjectDuringDrop() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let (_, board, _) = try folderRecords(state)
        try await replica.changeList(board, generation: state.generation, change: .layout(.timeline))
        let owner = try await defaultsWorkspace(replica)
        let note = try XCTUnwrap(owner.state.records.values.first { $0.key.id == "A-note" })
        let source = try XCTUnwrap(PersonalProjectTimeline.Placement(note, in: owner))
        let date = try XCTUnwrap(AccountDay("2026-03-03"))
        try await replica.changeList(source.project, generation: state.generation, change: .archive(true))
        let archived = try await defaultsWorkspace(replica)
        XCTAssertNil(PersonalProjectTimeline.Placement(note, in: archived))
        do {
            try await replica.changeTask(note, generation: state.generation, change: .timelinePlacement(source, date))
            XCTFail("The project was archived")
        } catch ReplicaError.staleRecord {}
        let unchanged = try await replica.snapshot()
        XCTAssertEqual(unchanged.pending, [board.key])
        XCTAssertEqual(unchanged.records[note.key]?.payload, note.payload)
    }

    func testTimelineTrayAcceptsOnlyTheOriginalUnscheduledTaskAndProject() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let initial = try await defaultsWorkspace(replica)
        let inbox = try XCTUnwrap(initial.state.records.values.first(where: \.isInbox))
        let task = try XCTUnwrap(initial.state.records.values.first { $0.key.id == "A-Inbox" })
        typealias Placement = PersonalProjectTimeline.Placement
        XCTAssertNil(Placement(task, in: initial))
        try await replica.changeList(inbox, generation: initial.state.generation, change: .layout(.timeline))
        let owner = try await defaultsWorkspace(replica)
        let source = try XCTUnwrap(Placement(task, in: owner))
        let trashed = try XCTUnwrap(owner.state.records.values.first { $0.key.id == "A-trash" })
        XCTAssertNil(Placement(trashed, in: owner))
        for id in ["A-completed", "A-abandoned"] {
            let closed = try XCTUnwrap(owner.state.records.values.first { $0.key.id == id })
            XCTAssertNotNil(Placement(closed, in: owner))
        }
        let day = try XCTUnwrap(AccountDay("2026-03-03"))
        let change = PersonalTaskChange.timelinePlacement(source, day)
        XCTAssertTrue(source.isCurrent(in: owner))
        let anotherSession = try await defaultsWorkspace(replica)
        XCTAssertFalse(source.isCurrent(in: anotherSession))
        let paused = ReplicaSnapshot(generation: source.generation, sequence: owner.state.sequence, schema: 3, paused: true,
                                     records: owner.state.records, pending: [], drafts: 0)
        let frozen = AccountWorkspace(session: owner.session, profile: owner.profile, email: owner.email,
                                      inbox: owner.inbox, state: paused, profileDirectory: root)
        XCTAssertNil(Placement(task, in: frozen))
        XCTAssertFalse(source.isCurrent(in: frozen))
        do {
            try await replica.changeTask(task, generation: "stale", change: change)
            XCTFail("Wrong generation")
        } catch ReplicaError.staleRecord {}
        try await replica.changeList(source.project, generation: source.generation, change: .layout(.board))
        do {
            try await replica.changeTask(task, generation: source.generation, change: change)
            XCTFail("Layout changed while dragging")
        } catch ReplicaError.staleRecord {}
        let board = try await replica.snapshot()
        XCTAssertEqual(board.pending, [inbox.key])
        try await replica.changeList(XCTUnwrap(board.records[inbox.key]), generation: source.generation, change: .layout(.timeline))
        try await replica.changeTask(task, generation: source.generation, change: change)
        do {
            try await replica.changeTask(task, generation: source.generation, change: change)
            XCTFail("Second release of a scheduled task")
        } catch ReplicaError.staleRecord {}
        let reopened = try await defaultsWorkspace(open())
        let placed = try XCTUnwrap(reopened.state.records[task.key])
        XCTAssertNil(Placement(placed, in: reopened))
        var expected = try XCTUnwrap(task.payload.object)
        expected["schedule"] = .object(["mode": .string("allDay"), "start": .string(day.value), "due": .null, "timeZone": .null])
        XCTAssertEqual(try placed.payload.encoded(), try WireValue.object(expected).encoded())
        let timeline = try XCTUnwrap(PersonalLists(reopened).timelines[inbox.key.id])
        let block = try XCTUnwrap(timeline.page(.init(day), includingCompleted: false).scheduled.first { $0.row.record.key == task.key })
        XCTAssertEqual(block.start, 0)
        XCTAssertEqual(block.length, 1)
    }

    func testProjectTimelineBlockRetainsWallTimeDueOnlyAndProjectGuards() async throws {
        let replica = try open()
        let source = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let sample = try XCTUnwrap(images.first { $0["entityId"] == .string("A-Inbox") }?.object)
            func add(_ id: String, _ start: String?, _ due: String, instant: Bool = false) throws {
                var image = sample
                var fields = try XCTUnwrap(sample["payload"]?.object)
                fields["schedule"] = .object(["mode": .string(instant ? "instant" : "floating"),
                    "start": start.map(WireValue.string) ?? .null, "due": .string(due),
                    "timeZone": instant ? .string("Asia/Tokyo") : .null])
                fields["reminders"] = .array([.object(["id": .string("alarm"), "anchor": .string("due"),
                                                       "offsetMinutes": .integer(-30)])])
                image["entityId"] = .string(id)
                image["payload"] = .object(fields)
                images.append(.object(image))
            }
            try add("T-instant", "2026-03-06T13:00:00Z", "2026-03-07T21:00:00Z", instant: true)
            try add("T-due", nil, "2026-03-03T09:15:24")
            try add("T-clip", "2026-02-28T11:30:00", "2026-03-05T00:00:00")
            page["entities"] = .array(images)
        }
        try await replica.stage(source, schema: 3)
        let state = try await replica.snapshot()
        let inbox = try XCTUnwrap(state.records.values.first(where: \.isInbox))
        try await replica.changeList(inbox, generation: state.generation, change: .layout(.timeline))
        let owner = try await defaultsWorkspace(replica)
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let lists = PersonalLists(owner, clock: AccountClock(zone: zone))
        let timeline = try XCTUnwrap(lists.timelines[replica.inbox])
        let day = try XCTUnwrap(AccountDay("2026-03-02"))
        let blocks = timeline.page(.init(day), includingCompleted: true).scheduled
        typealias Placement = PersonalProjectTimeline.Placement
        func placement(_ id: String, end: Bool = false) throws -> Placement {
            try XCTUnwrap(Placement(XCTUnwrap(blocks.first { $0.id == id }), in: owner, resizing: end))
        }
        func apply(_ source: Placement, _ day: AccountDay, _ start: String?, _ due: String) throws {
            let effective = source.resizing ? source.range(at: day, grip: 0).upperBound : day
            let result = try PersonalTaskChange.timelinePlacement(source, effective).applying(to: source.task)
            var expected = try XCTUnwrap(source.task.payload.object)
            var fields = try XCTUnwrap(expected["schedule"]?.object)
            fields["start"] = start.map(WireValue.string) ?? .null
            fields["due"] = .string(due)
            expected["schedule"] = .object(fields)
            XCTAssertEqual(try result.encoded(), try WireValue.object(expected).encoded())
        }
        let clipped = try placement("T-clip")
        XCTAssertEqual(blocks.first { $0.id == "T-clip" }?.length, 3)
        let span = clipped.range(at: day, grip: 3)
        XCTAssertEqual(span.lowerBound.value, "2026-02-27")
        XCTAssertEqual(span.upperBound.value, "2026-03-03")
        try apply(clipped, span.lowerBound, "2026-02-27T11:30:00", "2026-03-04T00:00:00")
        let due = try placement("T-due")
        try apply(due, day, nil, "2026-03-02T09:15:24")
        try apply(placement("T-due", end: true), day, "2026-03-03T09:15:24", "2026-03-03T09:15:24")
        let instant = try placement("T-instant")
        let march8 = try XCTUnwrap(day.adding(days: 6))
        try apply(instant, march8, "2026-03-08T12:00:00Z", "2026-03-09T20:00:00Z")
        try apply(placement("T-instant", end: true), day, "2026-03-06T13:00:00Z", "2026-03-06T21:00:00Z")
        XCTAssertThrowsError(try PersonalTaskChange.timelinePlacement(clipped, XCTUnwrap(AccountDay("9999-12-31")))
            .applying(to: clipped.task))
        XCTAssertThrowsError(try PersonalTaskChange.timelinePlacement(due, day).applying(to: instant.task))
        let change = PersonalTaskChange.timelinePlacement(instant, march8)
        try await replica.changeTask(instant.task, generation: owner.state.generation, change: change)
        do {
            try await replica.changeTask(instant.task, generation: owner.state.generation, change: change)
            XCTFail("A stale bar cannot overwrite a prior drop")
        } catch ReplicaError.staleRecord {}
        try await replica.changeList(due.project, generation: owner.state.generation, change: .layout(.list))
        do {
            try await replica.changeTask(due.task, generation: owner.state.generation, change: .timelinePlacement(due, day))
            XCTFail("Timeline no longer active")
        } catch ReplicaError.staleRecord {}
        let updated = try await replica.snapshot()
        XCTAssertEqual(updated.pending, [inbox.key, instant.task.key])
    }

    func testProjectTimelineDisplayKeepsOwnersOutsideDateRangeAndSkipsUndatedChecks() async throws {
        let replica = try open()
        let source = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let sample = try XCTUnwrap(images.first { $0["entityId"] == .string("A-Inbox") }?.object)
            func on(_ day: String) -> WireValue {
                .object(["start": .string(day), "due": .null, "mode": .string("allDay"), "timeZone": .null])
            }
            func check(_ index: Int, date: WireValue?, completed: Bool = false) -> WireValue {
                var values: [String: WireValue] = ["id": .string("row-\(index)"), "title": .string("Step \(index)"),
                                                  "completed": .bool(completed), "sortOrder": .string(String(index))]
                values["schedule"] = date
                return .object(values)
            }
            for closed in [true, false] {
                var image = sample
                var fields = try XCTUnwrap(sample["payload"]?.object)
                fields["schedule"] = on("2026-05-02")
                fields["tagIds"] = .array([.string("A-childTag"), .string("A-tag")])
                fields["checklist"] = .array([check(1, date: on("2026-03-03")), check(2, date: nil),
                                              check(3, date: on("2026-03-04"), completed: true),
                                              check(4, date: on("2026-04-01"))])
                if closed {
                    fields["status"] = .string("completed")
                    fields["completedAt"] = .string("2026-03-04T08:00:00Z")
                }
                image["entityId"] = .string(closed ? "T-closed" : "T-open")
                image["payload"] = .object(fields)
                images.append(.object(image))
            }
            page["entities"] = .array(images)
        }
        try await replica.stage(source, schema: 3)
        let state = try await replica.snapshot()
        let inbox = try XCTUnwrap(state.records.values.first(where: \.isInbox))
        try await replica.changeList(inbox, generation: state.generation, change: .layout(.timeline))
        let lists = PersonalLists(try await defaultsWorkspace(replica))
        let timeline = try XCTUnwrap(lists.timelines[replica.inbox])
        let day = try XCTUnwrap(AccountDay("2026-03-02"))
        XCTAssertFalse(timeline.page(.init(day), includingCompleted: true).rows.contains { $0.id.hasPrefix("T-") })
        let all = timeline.page(.init(day), includingCompleted: true, group: .tag, checklist: true)
        let group = try XCTUnwrap(all.sections.first { $0.id == .tag("Spring") })
        XCTAssertEqual(group.blocks.map(\.title), ["Step 1", "Step 1", "Step 3", "Step 3"])
        XCTAssertEqual(group.blocks.map(\.done), [false, false, true, true])
        XCTAssertEqual(all.rows.filter { $0.id.hasPrefix("T-") }.count, 2)
        XCTAssertFalse(all.unscheduled.contains { $0.id.hasPrefix("T-") })
        let active = timeline.page(.init(day), includingCompleted: false, checklist: true)
        let visible = active.scheduled.filter { $0.row.id.hasPrefix("T-") }
        XCTAssertEqual(visible.map(\.id), ["checklist:T-open:row-1"])
        XCTAssertEqual(visible.first?.start, 1)
    }

    func testProjectLayoutTimelineClipsRangesAndKeepsLooseTasksAtCalendarBounds() async throws {
        let replica = try open()
        let source = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let sample = try XCTUnwrap(images.first { $0["entityId"] == .string("A-Inbox") }?.object)
            func add(_ id: String, _ start: String, _ due: String?, closed: Bool = false) throws {
                var image = sample
                var fields = try XCTUnwrap(sample["payload"]?.object)
                fields["schedule"] = .object(["mode": .string("floating"), "timeZone": .null, "start": .string(start),
                                               "due": due.map(WireValue.string) ?? .null])
                if closed {
                    fields["status"] = .string("completed")
                    fields["completedAt"] = .string("2026-03-04T08:00:00Z")
                }
                image["entityId"] = .string(id)
                image["payload"] = .object(fields)
                images.append(.object(image))
            }
            try add("L-a", "2026-02-28T12:00:00", "2026-03-04T00:00:00")
            try add("L-b", "2026-03-29T11:00:00", "2026-04-04T23:00:00", closed: true)
            try add("L-c", "2026-03-30T09:00:00", nil)
            page["entities"] = .array(images)
        }
        try await replica.stage(source, schema: 3)
        let state = try await replica.snapshot()
        let inbox = try XCTUnwrap(state.records.values.first(where: \.isInbox))
        try await replica.changeList(inbox, generation: state.generation, change: .layout(.timeline))
        let lists = PersonalLists(try await defaultsWorkspace(replica))
        let timeline = try XCTUnwrap(lists.timelines[replica.inbox])
        let date = try XCTUnwrap(AccountDay("2026-03-02"))
        let all = timeline.page(.init(date), includingCompleted: true)
        XCTAssertEqual(all.days.last?.value, "2026-03-29")
        XCTAssertTrue(all.unscheduled.contains { $0.id == "A-Inbox" })
        let blocks = all.scheduled.filter { $0.id.hasPrefix("L-") }
        XCTAssertEqual(blocks.map(\.id), ["L-a", "L-b"])
        XCTAssertEqual(blocks.map(\.start), [0, 27])
        XCTAssertEqual(blocks.map(\.length), [2, 1])
        XCTAssertFalse(timeline.page(.init(date), includingCompleted: false).rows.contains { $0.id == "L-b" })
        let scales = PersonalProjectTimeline.Scale.allCases
        XCTAssertEqual(scales.map { timeline.page(.init(date, scale: $0), includingCompleted: false).days.count }, [28, 84, 180, 730])
        let last = try XCTUnwrap(AccountDay("9999-12-31"))
        XCTAssertEqual(timeline.page(.init(last, scale: .years), includingCompleted: true).days, [last])
    }

    func testListEditKeepsUntouchedFieldsAndProtectsInboxAcrossRestart() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await replica.snapshot()
        let (_, board, line) = try folderRecords(before)
        let inbox = try XCTUnwrap(before.records.values.first(where: \.isInbox))
        var draft = PersonalListDraft(editing: board)
        let catalog = PersonalListCatalog(Array(before.records.values))
        XCTAssertNil(catalog.issue(draft, editing: board))
        try await replica.changeList(board, generation: before.generation, change: .edit(draft))
        draft.name = "Expeditions"
        do {
            try await replica.changeList(board, generation: before.generation, change: .edit(draft))
            XCTFail("Another list already has that name in this folder")
        } catch PersonalListDraft.Issue.duplicate {}
        draft.folder = nil
        XCTAssertNil(catalog.issue(draft, editing: board))
        draft.name = " Harbor safety "
        draft.order = "9223372036854775808"
        do {
            try await replica.changeList(board, generation: before.generation, change: .edit(draft))
            XCTFail("Cannot represent the rank")
        } catch PersonalListDraft.Issue.invalidOrder {}
        let pristine = try await replica.snapshot()
        XCTAssertTrue(pristine.pending.isEmpty)
        draft.order = " +0042 "
        draft.pinned = true
        draft.showInSmartLists = false
        draft.kind = .note
        try await replica.changeList(board, generation: before.generation, change: .edit(draft))
        do {
            try await replica.changeList(board, generation: before.generation, change: .edit(draft))
            XCTFail("Stale editor")
        } catch ReplicaError.staleRecord {}
        var color = PersonalListDraft(editing: inbox)
        color.color = "#4CA1FF"
        color.name = "Ignored"
        color.archived = true
        color.kind = .note
        color.layout = .board
        try await replica.changeList(inbox, generation: before.generation, change: .edit(color))
        let after = try await open().snapshot()
        XCTAssertEqual(after.pending, [board.key, inbox.key])
        var expected = try XCTUnwrap(board.payload.object)
        expected["name"] = .string("Harbor safety")
        expected["groupId"] = .null
        expected["sortOrder"] = .string("42")
        expected["pinned"] = .bool(true)
        expected["showInSmartLists"] = .bool(false)
        expected["listType"] = .string("note")
        XCTAssertEqual(after.records[board.key]?.payload, .object(expected))
        var original = try XCTUnwrap(inbox.payload.object)
        original["color"] = .string("#4CA1FF")
        XCTAssertEqual(after.records[inbox.key]?.payload, .object(original))
        XCTAssertEqual(after.records[line.key]?.payload, line.payload)
        for (key, row) in before.records where key.kind == "task" {
            XCTAssertEqual(try after.records[key]?.payload.encoded(), try row.payload.encoded())
        }
    }

    func testDeleteListProtectsEveryTaskSeriesSectionAndInbox() async throws {
        for id in ["A-root", "A-completed", "A-abandoned", "A-trash", "A-daily", "A-column"] {
            let replica = try open(account: UUID())
            let data = try page { page in
                var rows = try XCTUnwrap(page["entities"]?.array)
                let i = try XCTUnwrap(rows.firstIndex { $0["entityId"] == .string(id) })
                var entity = try XCTUnwrap(rows[i].object)
                var fields = try XCTUnwrap(entity["payload"]?.object)
                fields["projectId"] = .string("A-empty")
                entity["payload"] = .object(fields)
                rows[i] = .object(entity)
                page["entities"] = .array(rows)
            }
            try await replica.stage(data, schema: 3)
            let state = try await replica.snapshot()
            let target = try XCTUnwrap(state.records.values.first { $0.key.id == "A-empty" })
            let inbox = try XCTUnwrap(state.records.values.first(where: \.isInbox))
            do {
                try await replica.changeList(inbox, generation: state.generation, change: .delete)
                XCTFail("Cannot delete Inbox")
            } catch ReplicaError.staleRecord {}
            do {
                try await replica.changeList(target, generation: state.generation, change: .delete)
                XCTFail("Protected child")
            } catch let error as PersonalListChange.Issue {
                XCTAssertEqual(error, id == "A-column" ? .hasSections : .hasTasks)
            }
            let after = try await replica.snapshot()
            XCTAssertTrue(after.pending.isEmpty)
        }
    }

    func testDeleteListRechecksDefaultAndTombstonesOnlyMatchingView() async throws {
        let replica = try open()
        let data = try page { page in
            var rows = try XCTUnwrap(page["entities"]?.array)
            var sort = try XCTUnwrap(rows.first { $0["kind"] == .string("viewSort") }?.object)
            var fields = try XCTUnwrap(sort["payload"]?.object)
            fields["targetId"] = .string("A-empty")
            fields["manualOrder"] = .array([])
            sort["entityId"] = .string(String(repeating: "e", count: 64))
            sort["payload"] = .object(fields)
            rows.append(.object(sort))
            page["entities"] = .array(rows)
        }
        try await replica.stage(data, schema: 3)
        let state = try await replica.snapshot()
        let target = try XCTUnwrap(state.records.values.first { $0.key.id == "A-empty" })
        let sort = try XCTUnwrap(state.records.values.first { $0.payload["targetId"] == .string("A-empty") })
        let inbox = try XCTUnwrap(state.records.values.first(where: \.isInbox))
        try PersonalListChange.checkDeletion(target, in: state)
        try await replica.changeList(target, generation: state.generation, change: .makeDefault(replacing: replica.inbox))
        do {
            try await replica.changeList(target, generation: state.generation, change: .delete)
            XCTFail("Default changed during confirmation")
        } catch PersonalListChange.Issue.defaultList {}
        try await replica.changeList(inbox, generation: state.generation, change: .makeDefault(replacing: target.key.id))
        try await replica.changeList(target, generation: state.generation, change: .delete)
        let local = try await open().snapshot()
        XCTAssertEqual(local.records[target.key]?.deleted, true)
        XCTAssertEqual(local.records[sort.key]?.deleted, true)
        XCTAssertFalse(local.pending.contains(sort.key))
        for (key, record) in state.records where key != sort.key && key != target.key {
            XCTAssertEqual(local.records[key]?.payload, record.payload)
        }
        let batch = try await replica.prepare()
        let pending = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(pending.map { $0["entityId"] }, [.string("captureDefaults")])
    }

    func testPinDefaultAndArchiveUsePendingImagesAndRecheckConfirmation() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let (_, board, line) = try folderRecords(state)
        func workspace(_ snapshot: ReplicaSnapshot) -> AccountWorkspace {
            AccountWorkspace(session: UUID(), profile: replica.profile, email: "qa@example.invalid",
                             inbox: replica.inbox, state: snapshot, profileDirectory: replica.directory)
        }
        let lists = PersonalLists(workspace(state))
        XCTAssertEqual(lists.defaultProjectID, replica.inbox)
        XCTAssertFalse(lists.defaultCandidates.contains { $0.archived || $0.kind == .note })
        let inbox = try XCTUnwrap(lists.projectsByID[replica.inbox])
        let old = try XCTUnwrap(lists.projectsByID["A-archive"])
        for (row, change) in [(inbox, PersonalListChange.pin(true)), (inbox, .archive(true)),
                              (old, .pin(true)), (old, .makeDefault(replacing: replica.inbox)),
                              (board, .makeDefault(replacing: "somewhere"))] {
            do {
                try await replica.changeList(row, generation: state.generation, change: change)
                XCTFail("Invalid list operation")
            } catch ReplicaError.staleRecord {}
        }
        try await replica.changeList(board, generation: state.generation, change: .pin(true))
        let pinned = try await open().snapshot()
        let top = PersonalLists(workspace(pinned))
        XCTAssertEqual(top.ungrouped.prefix(2).map(\.id), [replica.inbox, board.key.id])
        let next = try XCTUnwrap(pinned.records[board.key])
        XCTAssertEqual(next.payload["groupId"], board.payload["groupId"])
        do {
            try await replica.changeList(board, generation: state.generation, change: .archive(true))
            XCTFail("Stale list confirmation")
        } catch ReplicaError.staleRecord {}
        try await replica.changeList(next, generation: state.generation, change: .pin(false))
        try await replica.changeList(board, generation: state.generation, change: .makeDefault(replacing: replica.inbox))
        let current = try await open().snapshot()
        XCTAssertEqual(PersonalLists(workspace(current)).defaultProjectID, board.key.id)
        XCTAssertEqual(current.records[board.key]?.payload, board.payload)
        do {
            try await replica.changeList(board, generation: state.generation, change: .archive(true))
            XCTFail("Archived capture destination")
        } catch PersonalListChange.Issue.defaultList {}
        try await replica.changeList(line, generation: state.generation, change: .makeDefault(replacing: board.key.id))
        try await replica.changeList(board, generation: state.generation, change: .archive(true))
        let changed = try await open().snapshot()
        let archived = try XCTUnwrap(changed.records[board.key])
        let archivedWorkspace = workspace(changed)
        let visible = PersonalLists(archivedWorkspace)
        XCTAssertEqual(visible.defaultProjectID, line.key.id)
        XCTAssertTrue(visible.archived.contains { $0.id == board.key.id })
        XCTAssertEqual(visible.rows(in: board.key.id, folded: []).count, 6)
        XCTAssertTrue(AccountSearch(archivedWorkspace).results("Field notes").isEmpty)
        let task = try XCTUnwrap(changed.records.values.first { $0.key.id == "A-root" })
        do {
            try await replica.saveTaskTitle(task, generation: state.generation, title: "Not now")
            XCTFail("Archived task remains read only")
        } catch ReplicaError.staleRecord {}
        try await replica.changeList(archived, generation: state.generation, change: .archive(false))
        let restored = try await open().snapshot()
        XCTAssertEqual(restored.records[board.key]?.payload, board.payload)
        XCTAssertFalse(AccountSearch(workspace(restored)).results("Field notes").isEmpty)
        XCTAssertEqual(PersonalLists(workspace(restored)).entries, lists.entries)
    }

    func testChangingDefaultPreservesPreferencesAndFallsBackForInactiveTargets() async throws {
        let replica = try open()
        var fields: [String: WireValue] = [
            "projectId": .string("A-archive"), "date": .string("tomorrow"), "recognizeDate": .bool(false),
            "timedReminder": .null, "allDayReminder": .null, "tagIds": .array([.string("A-childTag")]),
            "placement": .string("bottom"), "durationMinutes": .null, "dateMode": .string("date")
        ]
        let data = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            images.append(.object(["entityId": .string("captureDefaults"), "kind": .string("preference"),
                "schemaVersion": .integer(3), "version": .string("1"), "deleted": .bool(false),
                "payload": .object(["key": .string("captureDefaults"), "value": .object(fields)])]))
            page["entities"] = .array(images)
        }
        try await replica.stage(data, schema: 3)
        let state = try await replica.snapshot()
        let (_, board, _) = try folderRecords(state)
        let preference = try XCTUnwrap(state.records.values.first { $0.key.id == "captureDefaults" })
        try await replica.changeList(board, generation: state.generation, change: .makeDefault(replacing: replica.inbox))
        fields["projectId"] = .string(board.key.id)
        let updated = try await open().snapshot()
        XCTAssertEqual(updated.records[preference.key]?.payload["value"], .object(fields))
        let frozen = try await replica.prepare()
        XCTAssertEqual(frozen.ids.count, 1)
        try await replica.changeList(board, generation: state.generation, change: .pin(true))
        let replay = try await open().prepare()
        XCTAssertEqual(try WireValue.parse(frozen.body)["mutations"]?.array?.first,
                       try WireValue.parse(replay.body)["mutations"]?.array?.first)
    }

    func testFailedDefaultReplacementAlsoParksQueuedArchive() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            images.append(.object(["entityId": .string("captureDefaults"), "kind": .string("preference"),
                "schemaVersion": .integer(3), "version": .string("1"), "deleted": .bool(false),
                "payload": PersonalListChange.captureDefaults(nil, target: "A-board")]))
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let state = try await replica.snapshot()
        let (_, board, line) = try folderRecords(state)
        try await replica.changeList(line, generation: state.generation, change: .makeDefault(replacing: board.key.id))
        try await replica.changeList(board, generation: state.generation, change: .archive(true))
        let batch = try await open().prepare()
        XCTAssertEqual(batch.ids.count, 1)
        let id = try XCTUnwrap(batch.ids.first)
        let receipt = WireValue.object(["mutationId": .string(id), "status": .string("conflict"), "current": .null])
        let data = try response(batch, results: [receipt], groups: [], through: state.sequence, more: false)
        _ = try await replica.apply(data, to: batch)
        let after = try await open().snapshot()
        XCTAssertEqual(after.records[board.key]?.payload, board.payload)
        XCTAssertTrue(after.pending.isEmpty)
        let drafts = try await replica.parkedDrafts()
        XCTAssertEqual(drafts.count, 2)
        let archive = try XCTUnwrap(drafts.last)
        XCTAssertEqual(try WireValue.parse(Data(archive.savedFields.utf8))["dependency"], .string(id))
        var draft = PersonalListDraft()
        draft.kind = .note
        draft.name = "Notes"
        let key = try await replica.createList(draft, generation: state.generation)
        let created = try await replica.snapshot()
        do {
            try await replica.changeList(XCTUnwrap(created.records[key]), generation: state.generation,
                                         change: .makeDefault(replacing: board.key.id))
            XCTFail("A note-only list cannot be the default")
        } catch ReplicaError.staleRecord {}
    }

    func testArchiveRejectsMoreThan63SnoozedTasksWithoutPartialEdits() async throws {
        let replica = try open()
        let data = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            var image = try XCTUnwrap(images.first { $0["entityId"] == .string("A-slot0") }?.object)
            var fields = try XCTUnwrap(image["payload"]?.object)
            fields["reminders"] = .array([.object([
                "id": .string("alarm"), "anchor": .string("start"), "offsetMinutes": .integer(-5),
                "snooze": .object(["occurrence": .string(digest("alarm")), "fireAt": .string("2026-03-02T14:00:00Z")])
            ])])
            image["payload"] = .object(fields)
            for i in 0..<64 {
                image["entityId"] = .string("snooze-\(i)")
                images.append(.object(image))
            }
            page["entities"] = .array(images)
        }
        try await replica.stage(data, schema: 3)
        let state = try await replica.snapshot()
        let (_, _, line) = try folderRecords(state)
        do {
            try await replica.changeList(line, generation: state.generation, change: .archive(true))
            XCTFail("Too many related records")
        } catch PersonalListChange.Issue.tooManySnoozes {}
        let after = try await open().snapshot()
        XCTAssertTrue(after.pending.isEmpty)
        for (key, item) in state.records { XCTAssertEqual(item.payload, after.records[key]?.payload) }
    }

    private func folderFixture(extraMembers count: Int = 0) throws -> Data {
        try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            var sort = try XCTUnwrap(images.first { $0["kind"] == .string("viewSort") }?.object)
            var payload = try XCTUnwrap(sort["payload"]?.object)
            payload["view"] = .string("folder")
            payload["targetId"] = .string("A-folder")
            sort["entityId"] = .string(digest("folder/A-folder"))
            sort["payload"] = .object(payload)
            images.append(.object(sort))
            var member = try XCTUnwrap(images.first { $0["entityId"] == .string("A-line") }?.object)
            for i in 0..<count {
                member["entityId"] = .string("extra-\(i)")
                images.append(.object(member))
            }
            page["entities"] = .array(images)
        }
    }

    private func folderRecords(_ state: ReplicaSnapshot) throws -> (AccountRecord, AccountRecord, AccountRecord) {
        func row(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(state.records.values.first { $0.key.id == id })
        }
        return try (row("A-folder"), row("A-board"), row("A-line"))
    }

    func testFolderRemovalQueuesOneDeleteAndRestoresMembershipAndViewOnConflict() async throws {
        let replica = try open()
        try await replica.stage(folderFixture(), schema: 3)
        let before = try await replica.snapshot()
        let (group, board, line) = try folderRecords(before)
        do { try await replica.removeFolder(group, generation: "old"); XCTFail() } catch ReplicaError.staleRequest {}
        do { try await replica.removeFolder(board, generation: before.generation); XCTFail() } catch ReplicaError.staleRecord {}
        try await replica.removeFolder(group, generation: before.generation)
        do { try await replica.removeFolder(group, generation: before.generation); XCTFail() } catch ReplicaError.staleRecord {}
        let queued = try await open().snapshot()
        XCTAssertEqual(queued.pending, [group.key])
        for (key, original) in before.records {
            let item = try XCTUnwrap(queued.records[key])
            if key == group.key || key.id == digest("folder/A-folder") {
                XCTAssertTrue(item.deleted)
            } else if key == board.key || key == line.key {
                var fields = try XCTUnwrap(original.payload.object)
                fields["groupId"] = .null
                XCTAssertEqual(item.payload, .object(fields))
            } else {
                XCTAssertEqual(item.payload, original.payload)
            }
        }
        let anchor = try XCTUnwrap(queued.records.values.first { $0.key.id == "A-hidden" })
        for item in [board, line] {
            let current = try XCTUnwrap(queued.records[item.key])
            let move = try XCTUnwrap(PersonalListMove(moving: current, relativeTo: anchor, after: true))
            try await replica.move(move, generation: before.generation)
        }
        let batch = try await open().prepare()
        let mutations = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(mutations.count, 1)
        XCTAssertEqual(mutations.first?["operation"], .string("delete"))
        XCTAssertEqual(mutations.first?["entityId"], .string("A-folder"))
        XCTAssertEqual(mutations.first?["payload"], .null)
        XCTAssertEqual(mutations.first?["baseVersion"], .string(String(group.version)))
        let replay = try await open().prepare()
        XCTAssertEqual(batch.body, replay.body)
        let receipt = WireValue.object(["status": .string("conflict"), "mutationId": .string(batch.ids[0]), "current": .null])
        let data = try response(batch, results: [receipt], groups: [], through: before.sequence, more: false)
        _ = try await replica.apply(data, to: batch)
        let restored = try await open().snapshot()
        XCTAssertTrue(restored.pending.isEmpty)
        XCTAssertEqual(restored.drafts, 3)
        for (key, original) in before.records { XCTAssertEqual(restored.records[key]?.payload, original.payload) }
    }

    func testFolderRemovalReleasesOnlyUnchangedMembersAfterTheFeed() async throws {
        let replica = try open()
        try await replica.stage(folderFixture(), schema: 3)
        let before = try await replica.snapshot()
        let (group, board, line) = try folderRecords(before)
        try await replica.removeFolder(group, generation: before.generation)
        let queued = try await replica.snapshot()
        let first = try await replica.prepare()
        let sort = try XCTUnwrap(before.records.values.first { $0.key.id == digest("folder/A-folder") })
        func image(_ old: AccountRecord, _ value: WireValue, increment: Int64 = 1) -> WireValue {
            .object(["entityId": .string(old.key.id), "kind": .string(old.key.kind),
                     "version": .string(String(old.version + increment)), "schemaVersion": .integer(3),
                     "deleted": .bool(value == .null), "payload": value])
        }
        let anchor = try XCTUnwrap(before.records.values.first { $0.key.id == "A-hidden" })
        for item in [board, line] {
            let current = try XCTUnwrap(queued.records[item.key])
            let move = try XCTUnwrap(PersonalListMove(moving: current, relativeTo: anchor, after: true))
            try await replica.move(move, generation: before.generation)
        }
        let sequence = before.sequence + 1
        let accepted: WireValue = .object(["status": .string("accepted"), "mutationId": .string(first.ids[0]),
                                          "sequence": .string(String(sequence)), "version": .string(String(group.version + 1))])
        let boardFields = try XCTUnwrap(queued.records[board.key]?.payload)
        let lineFields = try XCTUnwrap(queued.records[line.key]?.payload)
        let removed: WireValue = .object(["sequence": .string(String(sequence)), "entities": .array([
            image(board, boardFields), image(line, lineFields), image(group, .null), image(sort, .null)
        ])])
        var fields = try XCTUnwrap(boardFields.object)
        fields["name"] = .string("Changed elsewhere")
        let remote: WireValue = .object(["sequence": .string(String(sequence + 1)), "entities": .array([
            image(board, .object(fields), increment: 2)
        ])])
        let data = try response(first, results: [accepted], groups: [removed, remote], through: sequence + 1, more: false)
        _ = try await replica.apply(data, to: first)
        let restored = try await open().snapshot()
        XCTAssertEqual(restored.pending, [line.key])
        XCTAssertEqual(restored.drafts, 1)
        XCTAssertEqual(restored.records[board.key]?.payload["name"], .string("Changed elsewhere"))
        let second = try await open().prepare()
        let mutation = try XCTUnwrap(WireValue.parse(second.body)["mutations"]?.array?.first)
        XCTAssertEqual(mutation["entityId"], .string(line.key.id))
        XCTAssertEqual(mutation["baseVersion"], .string(String(line.version + 1)))
        XCTAssertEqual(mutation["payload"]?["groupId"], .null)
    }

    func testFolderRemovalLimitCountsTheViewAndRollsBackAllEffects() async throws {
        let replica = try open()
        try await replica.stage(folderFixture(extraMembers: 61), schema: 3)
        let before = try await replica.snapshot()
        let (group, _, _) = try folderRecords(before)
        do { try await replica.removeFolder(group, generation: before.generation); XCTFail() }
        catch FolderRemovalError.tooManyRelatedRecords {}
        let after = try await open().snapshot()
        XCTAssertTrue(after.pending.isEmpty)
        for (key, original) in before.records { XCTAssertEqual(after.records[key]?.payload, original.payload) }
        let edge = try open(account: UUID())
        try await edge.stage(folderFixture(extraMembers: 60), schema: 3)
        let allowed = try await edge.snapshot()
        let (edgeGroup, _, _) = try folderRecords(allowed)
        try await edge.removeFolder(edgeGroup, generation: allowed.generation)
        let changed = try await edge.snapshot()
        XCTAssertEqual(changed.pending, [edgeGroup.key])
        XCTAssertFalse(changed.records.values.contains { $0.payload["groupId"] == .string("A-folder") })
    }

    func testFolderEffectsMigrationKeepsFrozenParentAndQueuedSuccessor() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await replica.snapshot()
        let (_, board, _) = try folderRecords(before)
        let move = try XCTUnwrap(PersonalListMove(assigning: board, folder: nil))
        try await replica.move(move, generation: before.generation)
        let frozen = try await replica.prepare()
        let state = try await replica.snapshot()
        let (folder, loose, _) = try folderRecords(state)
        let back = try XCTUnwrap(PersonalListMove(assigning: loose, folder: folder))
        try await replica.move(back, generation: before.generation)
        try await replica.convertToThirdFormat()
        let upgraded = try open()
        let fresh = try await upgraded.prepare()
        XCTAssertEqual(fresh.body, frozen.body)
        let restored = try await upgraded.snapshot()
        XCTAssertEqual(restored.records[board.key]?.payload, board.payload)
        XCTAssertEqual(restored.pending, [board.key])
        let files = try FileManager.default.contentsOfDirectory(atPath: upgraded.directory.path)
        XCTAssertEqual(files.filter { $0.contains("before-upgrade") }.count, 1)
    }

    func testListMovesRetainUnrelatedFieldsAndRejectStaleOrIllegalDestinations() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await replica.snapshot()
        func row(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(before.records.values.first { $0.key.id == id })
        }
        let board = try row("A-board"), line = try row("A-line"), folder = try row("A-folder")
        let empty = try row("A-empty"), hidden = try row("A-hidden")
        for record in [try row("Inbox_A"), try row("A-archive"), try row("A-note")] {
            XCTAssertNil(PersonalListMove(moving: record, relativeTo: folder, after: true))
            XCTAssertNil(PersonalListMove(moving: board, relativeTo: record, after: true))
            XCTAssertNil(PersonalListMove(assigning: record, folder: folder))
            XCTAssertNil(PersonalListMove(moving: record, down: false))
        }
        XCTAssertNil(PersonalListMove(moving: board, relativeTo: board, after: false))
        XCTAssertNil(PersonalListMove(moving: folder, relativeTo: empty, after: true))
        XCTAssertNil(PersonalListMove(assigning: board, folder: line))
        let out = try XCTUnwrap(PersonalListMove(moving: board, relativeTo: empty, after: true))
        do { try await replica.move(out, generation: "stale"); XCTFail() } catch ReplicaError.staleRequest {}
        try await replica.move(out, generation: before.generation)
        let moved = try await open().snapshot()
        let outside = try XCTUnwrap(moved.records[board.key])
        XCTAssertEqual(outside.payload["groupId"], .null)
        XCTAssertEqual(outside.rank, 4)
        XCTAssertEqual(moved.pending, [board.key])
        do { try await replica.move(out, generation: before.generation); XCTFail() } catch ReplicaError.staleRecord {}
        let back = try XCTUnwrap(PersonalListMove(moving: outside, relativeTo: folder, after: false))
        try await open().move(back, generation: before.generation)
        let returned = try await replica.snapshot()
        let inside = try XCTUnwrap(returned.records[board.key])
        var expected = try XCTUnwrap(board.payload.object)
        expected["sortOrder"] = .string("268435458")
        XCTAssertEqual(inside.payload, .object(expected))
        for (key, original) in before.records where key != board.key {
            XCTAssertEqual(returned.records[key]?.payload, original.payload)
        }
        let assign = try XCTUnwrap(PersonalListMove(assigning: hidden, folder: folder))
        try await replica.move(assign, generation: before.generation)
        let assigned = try await replica.snapshot()
        expected = try XCTUnwrap(hidden.payload.object)
        expected["groupId"] = .string(folder.key.id)
        XCTAssertEqual(assigned.records[hidden.key]?.payload, .object(expected))
        let first = try await replica.prepare()
        XCTAssertEqual(first.ids.count, 1)
        let retry = try await open().prepare()
        XCTAssertEqual(first.body, retry.body)
    }

    func testListMovesRejectAnotherProfilePinnedBoundaryAndStaleTarget() async throws {
        let replica = try open()
        let data = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let index = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string("A-empty") })
            var row = try XCTUnwrap(images[index].object)
            var fields = try XCTUnwrap(row["payload"]?.object)
            fields["pinned"] = .bool(true)
            row["payload"] = .object(fields)
            images[index] = .object(row)
            page["entities"] = .array(images)
        }
        try await replica.stage(data, schema: 3)
        let other = try open(account: UUID())
        try await other.stage(data, schema: 3)
        let local = try await replica.snapshot()
        let foreign = try await other.snapshot()
        func row(_ state: ReplicaSnapshot, _ id: String) throws -> AccountRecord {
            try XCTUnwrap(state.records.values.first { $0.key.id == id })
        }
        let pinned = try row(local, "A-empty"), loose = try row(local, "A-hidden")
        let folder = try row(local, "A-folder"), board = try row(local, "A-board")
        XCTAssertNil(PersonalListMove(moving: loose, relativeTo: pinned, after: true))
        XCTAssertNil(PersonalListMove(moving: pinned, relativeTo: board, after: true))
        XCTAssertNil(PersonalListMove(assigning: loose, folder: try row(foreign, "A-folder")))
        let stale = try XCTUnwrap(PersonalListMove(moving: board, relativeTo: loose, after: false))
        let assign = try XCTUnwrap(PersonalListMove(assigning: loose, folder: folder))
        do { try await other.move(assign, generation: foreign.generation); XCTFail() } catch ReplicaError.staleRecord {}
        try await replica.move(assign, generation: local.generation)
        do { try await replica.move(stale, generation: local.generation); XCTFail() } catch ReplicaError.staleRecord {}
        let after = try await replica.snapshot()
        XCTAssertEqual(after.pending, [loose.key])
        let untouched = try await other.snapshot()
        XCTAssertTrue(untouched.pending.isEmpty)
    }

    func testListMoveRenumbersOnlyCrowdedPeersAndUsesFullSignedRange() async throws {
        XCTAssertEqual(PersonalListMove.rank(between: .min, and: .max), -1)
        XCTAssertEqual(PersonalListMove.rank(between: .min, and: .min + 3), .min + 1)
        XCTAssertEqual(PersonalListMove.rank(between: .max - 3, and: .max), .max - 2)
        XCTAssertNil(PersonalListMove.rank(between: .max - 1, and: .max))
        XCTAssertNil(PersonalListMove.rank(between: nil, and: .min))
        XCTAssertNil(PersonalListMove.rank(between: .max, and: nil))
        XCTAssertEqual(PersonalListMove.rank(between: nil, and: nil), 0)
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await replica.snapshot()
        let empty = try XCTUnwrap(before.records.values.first { $0.key.id == "A-empty" })
        let first = try XCTUnwrap(before.records.values.first { $0.key.id == "A-board" })
        let second = try XCTUnwrap(before.records.values.first { $0.key.id == "A-line" })
        let noOp = try XCTUnwrap(PersonalListMove(moving: first, down: false))
        try await replica.move(noOp, generation: before.generation)
        let noChange = try await replica.snapshot()
        XCTAssertTrue(noChange.pending.isEmpty)
        let between = try XCTUnwrap(PersonalListMove(moving: empty, relativeTo: second, after: false))
        try await replica.move(between, generation: before.generation)
        let moved = try await open().snapshot()
        XCTAssertEqual(moved.pending, [first.key, empty.key, second.key])
        XCTAssertEqual(moved.records[first.key]?.rank, 0)
        XCTAssertEqual(moved.records[second.key]?.rank, 268_435_456)
        XCTAssertEqual(moved.records[empty.key]?.rank, 134_217_728)
        XCTAssertEqual(moved.records[empty.key]?.payload["groupId"], .string("A-folder"))
        let staleTarget = try XCTUnwrap(PersonalListMove(moving: first, relativeTo: second, after: true))
        do { try await replica.move(staleTarget, generation: before.generation); XCTFail() } catch ReplicaError.staleRecord {}
        for (key, original) in before.records where !moved.pending.contains(key) {
            XCTAssertEqual(moved.records[key]?.payload, original.payload)
        }
    }

    func testNewFolderIsIndependentAndItsIDSurvivesReopeningBeforeListCreation() async throws {
        let replica = try open()
        var folder = PersonalFolderDraft()
        folder.icon = "⚓"
        folder.name = "Dockyard"
        try await replica.stage(fixture("v2"), schema: 2)
        let old = try await replica.snapshot()
        do { _ = try await replica.createFolder(folder, generation: old.generation); XCTFail() }
        catch WireError.unsupported("folder creation") {}
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await replica.snapshot()
        do { _ = try await replica.createFolder(folder, generation: "stale"); XCTFail() }
        catch ReplicaError.staleRequest {}
        for (text, issue): (String, PersonalFolderDraft.Issue) in [
            (" \t ", .empty), ("", .empty), (String(repeating: "🌊", count: 33), .tooLong)
        ] {
            folder.name = text
            do { _ = try await replica.createFolder(folder, generation: before.generation); XCTFail() }
            catch let problem as PersonalFolderDraft.Issue { XCTAssertEqual(problem, issue) }
        }
        folder.name = "Dockyard  "
        folder.icon = "⚓🌊"
        XCTAssertEqual(folder.issue, .invalidIcon)
        folder.icon = "⚓"
        let untouched = try await replica.snapshot()
        XCTAssertTrue(untouched.pending.isEmpty)
        let group = try await replica.createFolder(folder, generation: before.generation)
        XCTAssertNotNil(UUID(uuidString: group.id))
        XCTAssertEqual(group.kind, "listGroup")
        let reopened = try await open().snapshot()
        XCTAssertEqual(reopened.pending, [group])
        XCTAssertEqual(reopened.records[group]?.payload,
                       .object(["name": .string("⚓Dockyard"), "sortOrder": .string("-268435456")]))
        var draft = PersonalListDraft(folder: group.id)
        draft.name = "Inspection log"
        let project = try await open().createList(draft, generation: before.generation)
        let queued = try await replica.snapshot()
        XCTAssertEqual(queued.pending, [group, project])
        XCTAssertEqual(queued.records[project]?.payload["groupId"], .string(group.id))
        XCTAssertEqual(queued.records[project]?.rank, -536_870_912)
        let batch = try await replica.prepare()
        let rows = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(rows.map { $0["kind"] }, [.string("listGroup"), .string("project")])
        XCTAssertEqual(rows[1]["payload"]?["groupId"], rows[0]["entityId"])
        let retry = try await open().prepare()
        XCTAssertEqual(retry.body, batch.body)
        for (key, original) in before.records { XCTAssertEqual(queued.records[key]?.payload, original.payload) }
    }

    func testFolderNameValidationDoesNotApplyListNameRestrictions() {
        var draft = PersonalFolderDraft()
        draft.name = "#Field: notes"
        XCTAssertNil(draft.issue)
        draft.icon = "🏳️‍🌈"
        draft.name = String(repeating: "🌊", count: 32)
        XCTAssertNil(draft.issue)
        draft.name = "  E\u{301}cole   "
        XCTAssertEqual(Array(draft.title.utf8), Array("🏳️‍🌈  E\u{301}cole".utf8))
    }

    func testListValidationScopesNamesAndRetainsDraftChoices() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let catalog = PersonalListCatalog(Array(state.records.values))
        XCTAssertEqual(catalog.folders.map(\.id), ["A-folder"])
        var draft = PersonalListDraft(folder: "A-folder")
        draft.kind = .mixed
        draft.layout = .timeline
        draft.color = "#4CA1FF"
        draft.showInSmartLists = false
        for (name, issue): (String, PersonalListDraft.Issue) in [
            (" \t ", .empty), (" ＃name", .leadingHash), ("#️⃣", .leadingHash),
            (String(repeating: "🌊", count: 33), .tooLong), ("No:way", .punctuation),
            ("a\\b", .punctuation), ("a\nb", .punctuation), (" Observations ", .duplicate)
        ] {
            draft.name = name
            XCTAssertEqual(catalog.issue(draft), issue)
            do { _ = try await replica.createList(draft, generation: state.generation); XCTFail(name) }
            catch let problem as PersonalListDraft.Issue { XCTAssertEqual(problem, issue) }
        }
        let untouched = try await replica.snapshot()
        XCTAssertTrue(untouched.pending.isEmpty)
        XCTAssertEqual(untouched.records.mapValues(\.payload), state.records.mapValues(\.payload))
        draft.name = "observations"
        XCTAssertNil(catalog.issue(draft))
        draft.name = "Observations"
        draft.folder = nil
        XCTAssertNil(catalog.issue(draft))
        draft.name = "Previous seasons"
        XCTAssertEqual(catalog.issue(draft), .duplicate)
        draft.name = "Inbox"
        XCTAssertNil(catalog.issue(draft))
        draft.folder = "gone"
        XCTAssertEqual(catalog.issue(draft), .missingFolder)
        draft.folder = "A-folder"
        draft.name = String(repeating: "🌊", count: 32)
        XCTAssertNil(catalog.issue(draft))
        draft.kind = .note
        XCTAssertEqual(draft.layout, .list)
        XCTAssertFalse(draft.allows(.timeline))
        draft.layout = .timeline
        XCTAssertEqual(catalog.issue(draft), .invalidLayout)
        draft.layout = .board
        draft.color = "#zz8877"
        XCTAssertEqual(catalog.issue(draft), .invalidColor)
        draft.color = "#4CA1FF"
        let image = try catalog.payload(draft)
        XCTAssertEqual(image["listType"], .string("note"))
        XCTAssertEqual(image["layout"], .string("board"))
        XCTAssertEqual(image["color"], .string("#4CA1FF"))
        XCTAssertEqual(image["showInSmartLists"], .bool(false))
    }

    func testListIconsValidateVisibleNameAndReopenWithoutResubmitting() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await replica.snapshot()
        let catalog = PersonalListCatalog(Array(before.records.values))
        var draft = PersonalListDraft(folder: "A-folder")
        for invalid in ["x", "🌍🌍", "👩‍", " 🌍", String(repeating: "🌊", count: 40)] {
            draft.emoji = invalid
            XCTAssertEqual(catalog.issue(draft), .invalidIcon)
            do { _ = try await replica.createList(draft, generation: before.generation); XCTFail() }
            catch PersonalListDraft.Issue.invalidIcon {}
        }
        let icon = "👩🏽‍💻"
        draft.emoji = icon
        XCTAssertEqual(draft.nameLimit, 64 - icon.utf16.count)
        draft.name = String(repeating: "a", count: draft.nameLimit)
        XCTAssertNil(catalog.issue(draft))
        draft.name += "b"
        XCTAssertEqual(catalog.issue(draft), .tooLong)
        draft.emoji = ""
        draft.name = String(repeating: "a", count: 64)
        draft.emoji = icon
        XCTAssertNil(catalog.issue(draft))
        XCTAssertEqual(draft.name.utf16.count, 64)
        draft.name = " #Field"
        XCTAssertNil(catalog.issue(draft))
        draft.name = " :Field"
        XCTAssertEqual(catalog.issue(draft), .punctuation)
        draft.name = "  Observations  "
        let named = try await replica.createList(draft, generation: before.generation)
        draft.name = "  "
        let iconOnly = try await replica.createList(draft, generation: before.generation)
        let reopened = try await open().snapshot()
        XCTAssertEqual(reopened.pending, [named, iconOnly])
        XCTAssertEqual(reopened.records[named]?.payload["emoji"], .string(icon))
        XCTAssertEqual(reopened.records[named]?.payload["name"], .string("Observations"))
        XCTAssertEqual(reopened.records[iconOnly]?.payload["emoji"], .string(""))
        XCTAssertEqual(reopened.records[iconOnly]?.payload["name"], .string(icon))
        draft.emoji = ""
        for name in [icon, icon + "Observations"] {
            draft.name = name
            do { _ = try await open().createList(draft, generation: before.generation); XCTFail() }
            catch PersonalListDraft.Issue.duplicate {}
        }
        for (key, original) in before.records {
            XCTAssertEqual(reopened.records[key]?.payload, original.payload)
        }
    }

    func testListCreateRechecksPendingNamesAndRanksAcrossReopen() async throws {
        let replica = try open()
        try await replica.stage(fixture("v2"), schema: 2)
        var draft = PersonalListDraft(folder: "A-folder")
        draft.name = "  E\u{301}cole 🌿  "
        let old = try await replica.snapshot()
        do { _ = try await replica.createList(draft, generation: old.generation); XCTFail() }
        catch WireError.unsupported("list creation") {}
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await replica.snapshot()
        do { _ = try await replica.createList(draft, generation: "stale"); XCTFail() }
        catch ReplicaError.staleRequest {}
        let one = try await replica.createList(draft, generation: before.generation)
        do { _ = try await open().createList(draft, generation: before.generation); XCTFail() }
        catch PersonalListDraft.Issue.duplicate {}
        // Ordinal name matching must not normalize the user's text.
        draft.name = "École 🌿"
        let two = try await open().createList(draft, generation: before.generation)
        let after = try await open().snapshot()
        XCTAssertEqual(after.pending, [one, two])
        XCTAssertEqual(after.records[one]?.rank, -268_435_456)
        XCTAssertEqual(after.records[two]?.rank, -536_870_912)
        XCTAssertEqual(after.records[one]?.payload["name"]?.string.map { Array($0.utf8) }, Array("E\u{301}cole 🌿".utf8))
        for (key, record) in before.records {
            XCTAssertEqual(after.records[key]?.payload, record.payload)
        }
        let batch = try await replica.prepare()
        let retry = try await open().prepare()
        XCTAssertEqual(batch.body, retry.body)
        XCTAssertEqual(batch.ids.count, 2)
    }

    func testProjectedListOrderHierarchyAndFoldsLeaveStoredRecordsIntact() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let workspace = AccountWorkspace(session: UUID(), profile: replica.profile, email: "qa@example.invalid",
                                         inbox: replica.inbox, state: state, profileDirectory: replica.directory)
        let projection = PersonalLists(workspace)
        XCTAssertEqual(projection.entries.map(\.id), ["Inbox_A", "A-empty", "A-hidden", "A-board", "A-line", "A-archive"])
        XCTAssertEqual(projection.entries[3].folderName, "Field trips")
        XCTAssertEqual(projection.entries.last?.archived, true)
        XCTAssertEqual(projection.rows(in: "A-empty", folded: []).count, 0)
        let rows = projection.rows(in: "A-board", folded: [])
        let branch = try XCTUnwrap(rows.firstIndex { $0.id == "A-root" })
        XCTAssertEqual(rows.dropFirst(branch).prefix(5).map(\.depth), [0, 1, 2, 3, 4])
        let collapsed = projection.rows(in: "A-board", folded: ["A-level1"])
        XCTAssertEqual(collapsed.first(where: { $0.id == "A-level1" })?.expanded, false)
        XCTAssertEqual(collapsed.count + 3, rows.count)
        let inbox = projection.rows(in: "Inbox_A", folded: [])
        XCTAssertFalse(inbox.contains { ["A-completed", "A-abandoned", "A-trash"].contains($0.id) })
        XCTAssertEqual(rows.filter(\.isNote).map(\.id), ["A-note"])
        XCTAssertFalse(inbox.contains(where: \.isNote))
        let after = try await replica.snapshot()
        XCTAssertEqual(after.sequence, state.sequence)
        XCTAssertEqual(after.records.mapValues(\.payload), state.records.mapValues(\.payload))
        XCTAssertTrue(after.pending.isEmpty)
    }

    func testCaptureChecksReferencesInTheCurrentGenerationAndPreservesTagCreation() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        func ref(_ id: String, _ generation: String? = nil) throws -> CaptureReference {
            let item = try XCTUnwrap(state.records.values.first { $0.key.id == id })
            return try XCTUnwrap(CaptureReference(item, generation: generation ?? state.generation, russian: false))
        }
        let board = try ref("A-board")
        let nested = try ref("A-childTag")
        let tag = try await replica.createCaptureTag(name: "watchkeeping", generation: state.generation)
        let again = try await replica.createCaptureTag(name: "WATCHKEEPING", generation: state.generation)
        XCTAssertEqual(again, tag)
        do {
            _ = try await replica.createCaptureTag(name: "two words", generation: state.generation)
            XCTFail("Invalid tag committed")
        } catch CaptureIssue.invalidTag {}
        let tagOnly = try await open().snapshot()
        XCTAssertEqual(tagOnly.pending, [tag.key])
        XCTAssertEqual(tagOnly.records[tag.key]?.payload["parentTagId"], .null)
        XCTAssertEqual(tagOnly.records[tag.key]?.payload["name"], .string("watchkeeping"))
        let staleList = try ref("A-board", "older")
        let staleTag = try ref("A-childTag", "older")
        let missing = try await replica.createCaptureTag(name: "withdrawn", generation: state.generation)
        try await replica.changeList(try XCTUnwrap(state.records[board.key]), generation: state.generation, change: .archive(true))
        for target in [board, staleList, staleTag] {
            do {
                _ = try await replica.createInboxTask(title: "Do not move to Inbox", references: [target])
                XCTFail("Stale capture saved")
            } catch let error as CaptureIssue {
                XCTAssertEqual(error, target.isTag ? .deletedTag : .unavailableList)
            }
        }
        let generation = try await replica.snapshot().generation
        let fresh = try ProfileReplica(root: root.appending(path: "fresh"), profile: tag.key.profile,
                                       device: UUID(), inbox: "Inbox_A")
        try await fresh.stage(fixture("populated"), schema: 3)
        do {
            _ = try await fresh.createInboxTask(title: "Unknown", references: [missing])
            XCTFail("Unknown tag saved")
        } catch CaptureIssue.deletedTag {}
        let other = try ProfileReplica(root: root.appending(path: "other"),
                                       profile: ProfileID(origin: tag.key.profile.origin, account: UUID()),
                                       device: UUID(), inbox: "Inbox_A")
        try await other.stage(fixture("populated"), schema: 3)
        do {
            _ = try await other.createInboxTask(title: "Different owner", references: [nested])
            XCTFail("Foreign tag saved")
        } catch CaptureIssue.deletedTag {}
        let target = try ref("A-empty")
        let task = try await replica.createInboxTask(title: "Tides", references: [target, tag, nested, nested], placement: .top)
        let next = try await open().snapshot()
        XCTAssertEqual(next.generation, generation)
        XCTAssertEqual(next.records[task]?.projectID, target.key.id)
        XCTAssertEqual(next.records[task]?.payload["tagIds"], .array([.string(tag.key.id), .string(nested.key.id)]))
        XCTAssertEqual(next.records[nested.key]?.payload, state.records[nested.key]?.payload)
        XCTAssertEqual(next.records.values.filter { $0.title == "Do not move to Inbox" }.count, 0)
    }

    func testNoteDestinationDropsPriorityAndDueAndMergesDefaultTagsOnce() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            images.append(.object(["entityId": .string("captureDefaults"), "kind": .string("preference"),
                "schemaVersion": .integer(3), "version": .string("1"), "deleted": .bool(false),
                "payload": .object(["key": .string("captureDefaults"), "value": .object([
                    "projectId": .null, "date": .string("none"), "durationMinutes": .integer(2880),
                    "timedReminder": .null, "allDayReminder": .null, "recognizeDate": .bool(false),
                    "tagIds": .array([.string("A-childTag"), .string("gone")])])])]))
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let before = try await replica.snapshot()
        var draft = PersonalListDraft()
        draft.name = "Inspection journal"
        draft.kind = .note
        let project = try await replica.createList(draft, generation: before.generation)
        let state = try await replica.snapshot()
        let list = try XCTUnwrap(state.records[project])
        let target = try XCTUnwrap(CaptureReference(list, generation: state.generation, russian: false))
        let tag = try XCTUnwrap(state.records.values.first { $0.key.id == "A-childTag" })
        let ref = try XCTUnwrap(CaptureReference(tag, generation: state.generation, russian: false))
        let task = try await replica.createInboxTask(title: "Photo", priority: .high, day: AccountDay("2026-03-07"),
                                                    references: [ref, target], placement: .top)
        let result = try await open().snapshot()
        let record = try XCTUnwrap(result.records[task])
        XCTAssertEqual(record.payload["itemType"], .string("note"))
        XCTAssertEqual(record.projectID, project.id)
        XCTAssertEqual(record.payload["priority"], .integer(0))
        XCTAssertEqual(record.payload["schedule"]?["start"], .string("2026-03-07"))
        XCTAssertEqual(record.payload["schedule"]?["due"], .null)
        XCTAssertEqual(record.payload["tagIds"], .array([.string("A-childTag")]))
        let batch = try await replica.prepare()
        let replay = try await open().prepare()
        XCTAssertEqual(batch.body, replay.body)
        XCTAssertEqual(batch.ids.count, 2)
    }

    private func defaultsWorkspace(_ replica: ProfileReplica, supports: Bool = true) async throws -> AccountWorkspace {
        try await AccountWorkspace(session: UUID(), profile: replica.profile, email: "qa@example.invalid", inbox: "Inbox_A",
                                   state: replica.snapshot(), profileDirectory: root, supportsPlacement: supports,
                                   supportsCaptureDateMode: supports)
    }

    func testCaptureDefaultsRejectStaleInputsAndRetainUneditedPreferenceFields() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            images.append(.object(["entityId": .string("captureDefaults"), "kind": .string("preference"),
                "schemaVersion": .integer(3), "version": .string("1"), "deleted": .bool(false),
                "payload": .object(["key": .string("captureDefaults"), "value": .object([
                    "projectId": .null, "date": .string("none"), "durationMinutes": .null,
                    "timedReminder": .null, "allDayReminder": .null, "recognizeDate": .bool(false),
                    "tagIds": .array([])])])]))
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let before = try await defaultsWorkspace(replica, supports: false)
        var draft = try XCTUnwrap(CaptureDefaults(before))
        let original = draft
        draft.usesDuration = true
        for invalid in ["", " 12", "1.5", "+1", "-2", "0", "525601", "９", "999999999999999999999999999999"] {
            draft.minutes = invalid
            do { try await replica.saveCaptureDefaults(draft); XCTFail(invalid) } catch CaptureDefaults.Issue.duration {}
        }
        for valid in ["1", "0005", "525600"] {
            draft.minutes = valid
            XCTAssertEqual(try draft.duration(), Int64(valid))
        }
        draft.minutes = "30"
        draft.priority = .medium
        draft.destination = "A-archive"
        do { try await replica.saveCaptureDefaults(draft); XCTFail("archived") } catch CaptureIssue.unavailableList {}
        draft.destination = "A-board"
        draft.tags = ["missing"]
        do { try await replica.saveCaptureDefaults(draft); XCTFail("missing") } catch CaptureIssue.deletedTag {}
        draft.tags = []
        let failed = try await replica.snapshot()
        XCTAssertTrue(failed.pending.isEmpty)
        try await replica.saveCaptureDefaults(draft)
        do { try await replica.saveCaptureDefaults(original); XCTFail("stale") } catch CaptureDefaults.Issue.stale {}
        let after = try await defaultsWorkspace(open(), supports: false)
        XCTAssertEqual(Set(after.state.pending.map(\.id)), ["captureDefaults", "defaultPriority"])
        let fields = try XCTUnwrap(after.preferencePayload("captureDefaults")?["value"])
        XCTAssertNil(fields["placement"])
        XCTAssertNil(fields["dateMode"])
        XCTAssertEqual(fields["recognizeDate"], .bool(false))
        XCTAssertEqual(after.defaultPriority, .medium)
        let unchanged = try XCTUnwrap(CaptureDefaults(after))
        try await replica.saveCaptureDefaults(unchanged)
        let next = try await replica.snapshot()
        XCTAssertEqual(next.pending.count, 2)
        for (key, row) in before.state.records where key.id != "captureDefaults" {
            XCTAssertEqual(next.records[key]?.payload, row.payload)
        }
    }

    func testCaptureDefaultsOverridesResetPlacementDatesAndTagsAfterReopen() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await defaultsWorkspace(replica)
        var draft = try XCTUnwrap(CaptureDefaults(before))
        draft.destination = "A-board"
        draft.date = .tomorrow
        draft.usesDuration = true
        draft.minutes = "90"
        draft.timedReminder = -15
        draft.allDayReminder = 540
        draft.priority = .high
        draft.tags = ["A-tag"]
        draft.placement = .bottom
        draft.overduePlacement = .bottom
        try await replica.saveCaptureDefaults(draft)
        let active = try await defaultsWorkspace(open())
        let restored = try XCTUnwrap(CaptureDefaults(active))
        XCTAssertEqual(restored.dateMode, .duration)
        XCTAssertNil(active.preferencePayload("captureDefaults")?["value"]?["dateMode"])
        XCTAssertEqual(restored.priority, .high)
        XCTAssertEqual(restored.destination, "A-board")
        let day = try XCTUnwrap(AccountDay("2026-03-07"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-07T06:35:12Z"))
        let moment = CaptureMoment(now: now, zone: try XCTUnwrap(TimeZone(identifier: "America/New_York")))
        let project = try XCTUnwrap(active.captureLists(russian: false).first { $0.key.id == restored.destination })
        let first = try await replica.createInboxTask(title: "First", moment: moment, references: [project], placement: .top)
        let tag = try XCTUnwrap(active.inheritedTags.first)
        let other = try XCTUnwrap(active.captureTags.first { $0.key.id == "A-childTag" })
        let input = CaptureDraft("Override").togglingTag(tag, in: active).togglingTag(other, in: active)
            .selectingPriority(.low).settingDay(nil)
        XCTAssertNil(active.captureDay(input, today: day))
        XCTAssertEqual(input.selectedTags(in: active), [other])
        XCTAssertEqual(input.changingText(to: "Edited").selectedTags(in: active), [other])
        let override = try await replica.createInboxTask(title: input.title, priority: input.effectivePriority, moment: moment,
            references: input.destinations, placement: .top, ignoresDefaultDay: input.ignoresDefaultDay,
            excludedTags: input.excludedTags, alarm: input.alarm)
        let second = try await replica.createInboxTask(title: "Second", moment: moment, references: [project], placement: .top)
        let state = try await open().snapshot()
        for key in [first, second] {
            let item = try XCTUnwrap(state.records[key])
            XCTAssertEqual(item.projectID, "A-board")
            XCTAssertEqual(item.priority, .high)
            XCTAssertEqual(item.payload["schedule"]?["start"], .string("2026-03-08T07:00:00Z"))
            XCTAssertEqual(item.payload["schedule"]?["due"], .string("2026-03-08T08:30:00Z"))
            XCTAssertEqual(item.payload["reminders"]?.array?.first?["offsetMinutes"], .integer(-15))
            XCTAssertEqual(item.payload["tagIds"], .array([.string("A-tag")]))
        }
        XCTAssertGreaterThan(try XCTUnwrap(state.records[second]?.rank), try XCTUnwrap(state.records[first]?.rank))
        let item = try XCTUnwrap(state.records[override])
        XCTAssertEqual(item.projectID, "Inbox_A")
        XCTAssertEqual(item.priority, .low)
        XCTAssertEqual(item.payload["schedule"], .null)
        XCTAssertEqual(item.payload["reminders"], .array([]))
        XCTAssertEqual(item.payload["tagIds"], .array([.string("A-childTag")]))
        var reset = restored
        reset.reset()
        try await replica.saveCaptureDefaults(reset)
        let clean = try await defaultsWorkspace(open())
        let prefs = try XCTUnwrap(CaptureDefaults(clean))
        XCTAssertEqual(prefs.priority, CapturePriority.none)
        XCTAssertEqual(prefs.destination, "Inbox_A")
        XCTAssertEqual(prefs.placement, .top)
        XCTAssertEqual(prefs.overduePlacement, .bottom)
        XCTAssertFalse(prefs.usesDuration)
        XCTAssertEqual(prefs.timedReminder, 0)
        XCTAssertTrue(prefs.tags.isEmpty)
        XCTAssertEqual(clean.preferencePayload("captureDefaults")?["value"]?["dateMode"], .string("date"))
        do { _ = try await replica.createInboxTask(title: "No date", alarm: true); XCTFail("alarm needs date") }
        catch CaptureIssue.missingDate {}
        let fresh = try await replica.createInboxTask(title: "Reset", placement: .top)
        let final = try await open().snapshot()
        XCTAssertLessThan(try XCTUnwrap(final.records[fresh]?.rank), try XCTUnwrap(item.rank))
        XCTAssertEqual(final.records[fresh]?.payload["schedule"], .null)
        let batch = try await replica.prepare()
        let retry = try await open().prepare()
        XCTAssertEqual(batch.body, retry.body)
    }

    func testBoardCaptureReservesBothOrdersWithoutAssigningUnassignedCards() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            func copy(_ id: String, _ replacement: String, _ values: [String: WireValue]) throws -> WireValue {
                var image = try XCTUnwrap(images.first { $0["entityId"] == .string(id) }?.object)
                var payload = try XCTUnwrap(image["payload"]?.object)
                payload.merge(values) { _, value in value }
                image["payload"] = .object(payload)
                image["entityId"] = .string(replacement)
                return .object(image)
            }
            let low = WireValue.string(String(Int64.min))
            let root = try copy("A-root", "A-root", ["cardOrder": low, "siblingOrder": low])
            images.removeAll { $0["entityId"] == .string("A-root") }
            images.append(root)
            images.append(try copy("A-column", "B-column", ["sortOrder": .string("5")]))
            images.append(try copy("A-note", "B-loose", ["columnId": .null]))
            images.append(try copy("A-note", "B-other", ["columnId": .string("B-column"), "cardOrder": low]))
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let before = try await defaultsWorkspace(replica)
        let board = try XCTUnwrap(PersonalLists(before).boards["A-board"])
        XCTAssertEqual(board.lanes.map(\.id), ["A-column", "B-column"])
        let first = board.lanes[0]
        XCTAssertEqual(first.cards.first?.id, "A-root")
        XCTAssertTrue(first.cards.contains { $0.id == "B-loose" })
        let one = try await replica.createInboxTask(title: "Reading", day: AccountDay("2026-03-07"), placement: .top, board: first.target)
        let two = try await replica.createInboxTask(title: "Visibility", placement: .top, board: first.target)
        let after = try await defaultsWorkspace(open())
        let updated = try XCTUnwrap(PersonalLists(after).boards["A-board"])
        XCTAssertEqual(updated.lanes[0].cards.map(\.id), [two.id, one.id] + first.cards.map(\.id))
        XCTAssertEqual(updated.lanes[1].cards.map(\.id), ["B-other"])
        let reading = try XCTUnwrap(after.state.records[one])
        XCTAssertEqual(reading.payload["columnId"], .string("A-column"))
        XCTAssertEqual(reading.payload["schedule"]?["start"], .string("2026-03-07"))
        for key in ["siblingOrder", "cardOrder", "sortOrder"] {
            XCTAssertEqual(reading.payload[key], .string("-134217728"))
            XCTAssertEqual(after.state.records[two]?.payload[key], .string("-402653184"))
        }
        XCTAssertEqual(after.state.records[two]?.payload["schedule"], .null)
        for (key, old) in before.state.records {
            var fields = try XCTUnwrap(old.payload.object)
            if let index = first.cards.firstIndex(where: { $0.id == key.id }), key.kind == "task" {
                fields["cardOrder"] = .string(String(index * 268_435_456))
                if key.id == "A-root" { fields["siblingOrder"] = .string("0") }
                if key.id == "A-note" { fields["siblingOrder"] = .string("268435456") }
            }
            XCTAssertEqual(try after.state.records[key]?.payload.encoded(), try WireValue.object(fields).encoded(), key.id)
        }
        let batch = try await replica.prepare()
        let retry = try await open().prepare()
        XCTAssertEqual(batch.body, retry.body)
        XCTAssertEqual(batch.ids.count, first.cards.count + 2)
    }

    func testBoardTargetIsScopedAndAnExplicitDestinationDropsTheSection() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let workspace = try await defaultsWorkspace(replica)
        let lists = PersonalLists(workspace)
        let lane = try XCTUnwrap(lists.boards["A-board"]?.lanes.first)
        let other = try XCTUnwrap(workspace.captureLists(russian: false).first { $0.key.id == "A-line" })
        let wrong = try RecordKey(profile: workspace.profile, scope: .personal, kind: "column", id: "missing")
        let old = try XCTUnwrap(CaptureReference(try XCTUnwrap(lists.projectsByID["A-board"]), generation: "old", russian: false))
        for target in [PersonalBoard.Target(project: lane.target.project, column: wrong),
                       .init(project: lane.target.project, column: nil), .init(project: other, column: lane.target.column),
                       .init(project: old, column: lane.target.column)] {
            do {
                _ = try await replica.createInboxTask(title: "Stale", placement: .top, board: target)
                XCTFail("Stale target accepted")
            } catch is ReplicaError {}
        }
        let key = try await replica.createInboxTask(title: "Elsewhere", references: [other], placement: .top, board: lane.target)
        let state = try await replica.snapshot()
        XCTAssertEqual(state.pending, [key])
        XCTAssertEqual(state.records[key]?.projectID, "A-line")
        XCTAssertEqual(state.records[key]?.payload["columnId"], .null)
    }

    func testEmptyBoardUsesANullColumnAndSupportsBottomAndLegacyCapture() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await defaultsWorkspace(replica)
        var list = PersonalListDraft()
        list.name = "No columns"
        list.layout = .board
        let key = try await replica.createList(list, generation: before.state.generation)
        let workspace = try await defaultsWorkspace(replica)
        let target = try XCTUnwrap(PersonalLists(workspace).boards[key.id]?.lanes.first?.target)
        XCTAssertNil(target.column)
        let one = try await replica.createInboxTask(title: "One", board: target)
        let two = try await replica.createInboxTask(title: "Two", board: target)
        let last = try await replica.createInboxTask(title: "Last", placement: .bottom, board: target)
        let result = try await defaultsWorkspace(open())
        let cards = try XCTUnwrap(PersonalLists(result).boards[key.id]?.lanes.first?.cards)
        XCTAssertEqual(cards.map(\.id), [two.id, one.id, last.id])
        XCTAssertTrue(cards.allSatisfy { $0.record.payload["columnId"] == .null })
        XCTAssertEqual(result.state.records[two]?.rank, 0)
        XCTAssertEqual(result.state.records[last]?.rank, 268_435_456)
    }

    func testCaptureUsesSavedPriorityAndPlacementFromTheSameProjection() async throws {
        let replica = try open()
        let defaults = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            func preference(_ name: String, _ value: WireValue) -> WireValue {
                .object(["entityId": .string(name), "kind": .string("preference"), "schemaVersion": .integer(3),
                         "version": .string("1"), "deleted": .bool(false),
                         "payload": .object(["key": .string(name), "value": value])])
            }
            images.append(preference("defaultPriority", .integer(5)))
            images.append(preference("captureDefaults", .object([
                "projectId": .null, "date": .string("none"), "durationMinutes": .null, "timedReminder": .null,
                "allDayReminder": .null, "tagIds": .array([]), "recognizeDate": .bool(true), "placement": .string("bottom")
            ])))
            page["entities"] = .array(images)
        }
        try await replica.stage(defaults, schema: 3)
        let one = try await replica.createInboxTask(title: "First", placement: .top)
        let two = try await replica.createInboxTask(title: "Second", placement: .top)
        let state = try await open().snapshot()
        XCTAssertEqual(state.records[one]?.payload["priority"], .integer(5))
        XCTAssertGreaterThan(try XCTUnwrap(state.records[two]?.rank), try XCTUnwrap(state.records[one]?.rank))
        XCTAssertEqual(state.pending, [one, two])
        let explicit = try await replica.createInboxTask(title: "None", priority: CapturePriority.none)
        let next = try await replica.createInboxTask(title: "Still high")
        let reopened = try await open().snapshot()
        XCTAssertEqual(reopened.records[explicit]?.payload["priority"], .integer(0))
        XCTAssertEqual(reopened.records[next]?.payload["priority"], .integer(5))
        XCTAssertEqual(reopened.records[next]?.payload["title"], .string("Still high"))
    }

    func testEveryContractReopensAndBacksUpOnUpgrade() async throws {
        for (name, schema) in [("v1", Int64(1)), ("v2", 2), ("populated", 3)] {
            let replica = try open()
            try await replica.stage(fixture(name), schema: schema)
            let state = try await open().snapshot()
            XCTAssertEqual(state.schema, schema)
            XCTAssertEqual(state.records.values.filter(\.isInbox).map(\.key.id), ["Inbox_A"])
            XCTAssertEqual(state.records.count, schema == 3 ? 41 : 1)
        }
        let files = try XCTUnwrap(FileManager.default.enumerator(atPath: root.path)?.allObjects as? [String])
        XCTAssertEqual(files.filter { $0.contains("before-upgrade") }.count, 2)
        XCTAssertThrowsError(try open(UUID()))
        XCTAssertThrowsError(try open(inbox: "other"))
        do { _ = try await open(account: UUID()).snapshot(); XCTFail("foreign account exposed") }
        catch ReplicaError.notReady {}
    }

    func testStageRejectsReorderedRepeatedAndInconsistentPagesAndRegression() async throws {
        let replica = try open()
        try await replica.stage(fixture("v1"), schema: 1)
        let first = try page { fields in
            fields["entities"] = .array(Array(try XCTUnwrap(fields["entities"]?.array).prefix(20)))
            fields["nextPageToken"] = .string("more")
        }
        let second = try page { fields in
            fields["entities"] = .array(Array(try XCTUnwrap(fields["entities"]?.array).dropFirst(20)))
        }
        let token = try await replica.stage(first, schema: 3)
        XCTAssertEqual(token, "more")
        let before = try await open().snapshot()
        XCTAssertEqual(before.schema, 1)
        let changed = try page { $0["cursor"] = .string("different") }
        let cycle = try page { fields in
            fields["entities"] = .array(Array(try XCTUnwrap(fields["entities"]?.array).dropFirst(20)))
            fields["nextPageToken"] = .string("more")
        }
        for (data, token) in [(second, "unknown"), (first, "more"), (changed, "more"), (cycle, "more")] {
            do { try await replica.stage(data, schema: 3, requestedToken: token); XCTFail("invalid page installed") }
            catch {}
            let current = try await replica.snapshot()
            XCTAssertEqual(current.records.count, 1)
            XCTAssertEqual(current.sequence, before.sequence)
        }
        try await open().stage(second, schema: 3, requestedToken: token)
        let installed = try await replica.snapshot()
        XCTAssertEqual(installed.records.count, 41)
        do { try await replica.stage(page { $0["asOfSequence"] = .string("0") }, schema: 3); XCTFail() }
        catch WireError.invalidPosition {}
        do { try await replica.stage(page { $0["entities"] = .array([]) }, schema: 3); XCTFail() }
        catch ReplicaError.invalidInbox {}
        let final = try await replica.snapshot()
        XCTAssertEqual(final.sequence, installed.sequence)
        XCTAssertEqual(final.records.count, 41)
    }

    func testUnknownShapePausesAndPreservesPendingUntilVerifiedSnapshot() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let task = try await replica.createInboxTask(title: "Offline", placement: .top)
        let frozen = try await replica.prepare()
        let unknown = try page { fields in
            var items = try XCTUnwrap(fields["entities"]?.array)
            var image = try XCTUnwrap(items[0].object)
            var payload = try XCTUnwrap(image["payload"]?.object)
            payload["future"] = .bool(false)
            image["payload"] = .object(payload)
            items[0] = .object(image)
            fields["entities"] = .array(items)
        }
        do { try await replica.stage(unknown, schema: 3); XCTFail() }
        catch WireError.unsupported {}
        let reopened = try open()
        let state = try await reopened.snapshot()
        XCTAssertTrue(state.paused)
        XCTAssertEqual(state.pending, [task])
        XCTAssertEqual(state.records[task]?.title, "Offline")
        XCTAssertEqual(state.records[task]?.rank, -268435457)
        do { _ = try await reopened.prepare(); XCTFail() } catch ReplicaError.paused {}
        do { _ = try await reopened.createInboxTask(title: "blocked"); XCTFail() } catch ReplicaError.paused {}
        try await reopened.stage(fixture("populated"), schema: 3)
        let replay = try await reopened.prepare()
        XCTAssertEqual(replay.body, frozen.body)
        let reset = try page { $0["generation"] = .string(UUID().uuidString.lowercased()) }
        try await reopened.stage(reset, schema: 3)
        let restored = try await reopened.snapshot()
        XCTAssertEqual(restored.drafts, 1)
        XCTAssertTrue(restored.pending.isEmpty)
        XCTAssertNil(restored.records[task])
        do { _ = try await reopened.apply(Data(), to: replay); XCTFail() } catch ReplicaError.staleRequest {}
    }

    private func response(_ batch: SyncBatch, results: [WireValue], groups: [WireValue], through: Int64, more: Bool) throws -> Data {
        try WireValue.object([
            "generation": .string(batch.generation), "nextCursor": .string("cursor-\(through)"),
            "throughSequence": .string(String(through)), "hasMore": .bool(more),
            "results": .array(results), "changes": .array(groups)
        ]).encoded()
    }

    func testReceiptAheadOfFeedSurvivesRestartAndPartialApplyRollsBack() async throws {
        let replica = try open()
        try await replica.stage(fixture("v1"), schema: 1)
        let key = try await replica.createInboxTask(title: "March")
        let request = try await replica.prepare()
        let body = try WireValue.parse(request.body)
        let mutation = try XCTUnwrap(body["mutations"]?.array?.first)
        let receipt = WireValue.object(["status": .string("accepted"), "mutationId": try XCTUnwrap(mutation["mutationId"]),
                                        "sequence": .string("3"), "version": .string("1")])
        func group(_ n: Int, _ id: String) throws -> WireValue {
            let image = WireValue.object(["kind": .string("task"), "entityId": .string(id), "version": .string("1"),
                                         "schemaVersion": .integer(1), "deleted": .bool(false), "payload": try XCTUnwrap(mutation["payload"])])
            return .object(["sequence": .string(String(n)), "entities": .array([image])])
        }
        let broken = try response(request, results: [receipt], groups: [group(2, "a"), group(4, "b")], through: 4, more: false)
        do { _ = try await replica.apply(broken, to: request); XCTFail() } catch WireError.invalidPosition {}
        let unchanged = try await replica.snapshot()
        XCTAssertEqual(unchanged.records.count, 2)
        XCTAssertEqual(unchanged.sequence, 1)
        let retry = try await open().prepare()
        XCTAssertEqual(retry.body, request.body)
        let first = try response(request, results: [receipt], groups: [group(2, "a")], through: 2, more: true)
        let more = try await replica.apply(first, to: request)
        XCTAssertTrue(more)
        let before = try await open().snapshot()
        XCTAssertEqual(before.pending, [key])
        XCTAssertEqual(before.sequence, 2)
        let drain = try await open().prepare()
        XCTAssertTrue(drain.ids.isEmpty)
        let last = try response(drain, results: [], groups: [group(3, key.id)], through: 3, more: false)
        let again = try await replica.apply(last, to: drain)
        XCTAssertFalse(again)
        let final = try await replica.snapshot()
        XCTAssertTrue(final.pending.isEmpty)
        XCTAssertEqual(final.sequence, 3)
        XCTAssertEqual(final.records.count, 3)
        XCTAssertEqual(final.records[key]?.title, "March")
    }

    func testQueuedTitleWaitsForItsReceiptAndFeedAcrossRestart() async throws {
        let replica = try open()
        try await replica.stage(fixture("v1"), schema: 1)
        let key = try await replica.createInboxTask(title: "One", content: "**raw**\r\n🌲")
        let frozen = try await replica.prepare()
        let first = try await replica.snapshot()
        let one = try XCTUnwrap(first.records[key])
        try await replica.retitle(one, generation: first.generation, title: "Two")
        do { try await replica.retitle(one, generation: first.generation, title: "Stale"); XCTFail() }
        catch ReplicaError.staleRecord {}
        let second = try await open().snapshot()
        let two = try XCTUnwrap(second.records[key])
        try await replica.retitle(two, generation: first.generation, title: "Three")
        let other = try await replica.createInboxTask(title: "Four")
        let retry = try await open().prepare()
        XCTAssertEqual(retry.body, frozen.body)
        let receipt = WireValue.object(["status": .string("accepted"), "mutationId": .string(frozen.ids[0]),
                                        "sequence": .string("3"), "version": .string("1")])
        let partial = try response(retry, results: [receipt], groups: [taskChange(one, sequence: 2, id: "other")],
                                   through: 2, more: true)
        _ = try await replica.apply(partial, to: retry)
        let drain = try await open().prepare()
        XCTAssertTrue(drain.ids.isEmpty)
        let last = try response(drain, results: [], groups: [taskChange(one, sequence: 3)], through: 3, more: false)
        _ = try await replica.apply(last, to: drain)
        let middle = try await open().prepare()
        let submissions = try XCTUnwrap(WireValue.parse(middle.body)["mutations"]?.array)
        XCTAssertEqual(submissions.count, 1)
        XCTAssertEqual(submissions.first?["payload"]?["title"], .string("Two"))
        XCTAssertEqual(submissions.first?["baseVersion"], .string("1"))
        XCTAssertNotEqual(middle.ids, frozen.ids)
        let visible = try await replica.snapshot()
        XCTAssertEqual(visible.records[key]?.title, "Three")
        XCTAssertEqual(visible.records[key]?.content, one.content)
        XCTAssertEqual(visible.pending, [key, other])
        let accepted = WireValue.object(["status": .string("accepted"), "mutationId": .string(middle.ids[0]),
                                          "sequence": .string("4"), "version": .string("2")])
        let page = try response(middle, results: [accepted], groups: [taskChange(two, sequence: 4, version: 2)],
                                through: 4, more: false)
        _ = try await replica.apply(page, to: middle)
        let remaining = try await open().prepare()
        let items = try XCTUnwrap(WireValue.parse(remaining.body)["mutations"]?.array)
        XCTAssertEqual(items.map { $0["payload"]?["title"] }, [.string("Three"), .string("Four")])
        XCTAssertEqual(items.first?["baseVersion"], .string("2"))
    }

    private func taskChange(_ item: AccountRecord, sequence: Int, version: Int = 1, id: String? = nil) -> WireValue {
        let image = WireValue.object(["kind": .string("task"), "entityId": .string(id ?? item.key.id),
                                      "version": .string(String(version)), "schemaVersion": .integer(item.schema),
                                      "deleted": .bool(false), "payload": item.payload])
        return .object(["sequence": .string(String(sequence)), "entities": .array([image])])
    }

    func testInterveningVersionParksAllLaterTitlesAndLeavesOtherWorkReady() async throws {
        let replica = try open()
        try await replica.stage(fixture("v1"), schema: 1)
        let key = try await replica.createInboxTask(title: "Initial")
        let first = try await replica.snapshot()
        let one = try XCTUnwrap(first.records[key])
        let batch = try await replica.prepare()
        for title in ["Later", "Последняя"] {
            let state = try await replica.snapshot()
            try await replica.retitle(XCTUnwrap(state.records[key]), generation: first.generation, title: title)
        }
        let other = try await replica.createInboxTask(title: "Unrelated")
        let receipt = WireValue.object(["status": .string("accepted"), "mutationId": .string(batch.ids[0]),
                                        "sequence": .string("2"), "version": .string("1")])
        let page = try response(batch, results: [receipt],
                                groups: [taskChange(one, sequence: 2), taskChange(one, sequence: 3, version: 2)],
                                through: 3, more: false)
        _ = try await replica.apply(page, to: batch)
        let result = try await open().snapshot()
        XCTAssertEqual(result.records[key]?.version, 2)
        XCTAssertEqual(result.records[key]?.title, "Initial")
        XCTAssertEqual(result.pending, [other])
        let drafts = try await open().parkedDrafts()
        XCTAssertEqual(drafts.map(\.title), ["Later", "Последняя"])
        XCTAssertEqual(drafts.map(\.reason), ["intervening_version", "intervening_version"])
        let child = try WireValue.parse(Data(XCTUnwrap(drafts.last).savedFields.utf8))
        XCTAssertEqual(child["predecessor"], .string(try XCTUnwrap(drafts.first).id))
        let next = try await replica.prepare()
        XCTAssertEqual(next.ids.count, 1)
    }

    private func branchRows(_ state: ReplicaSnapshot, in replica: ProfileReplica, project: String = "A-line",
                            folded: Set<String> = []) -> [PersonalLists.Row] {
        let owner = AccountWorkspace(session: UUID(), profile: replica.profile, email: "branch@example.invalid",
                                     inbox: replica.inbox, state: state, profileDirectory: replica.directory)
        return PersonalLists(owner).rows(in: project, folded: folded)
    }

    private func branchItem(_ id: String, _ state: ReplicaSnapshot) throws -> AccountRecord {
        try XCTUnwrap(state.records.values.first { $0.key.kind == "task" && $0.key.id == id })
    }

    private func parentLink(_ id: String, _ state: ReplicaSnapshot, _ replica: ProfileReplica) throws -> PersonalParentLink {
        let owner = AccountWorkspace(session: UUID(), profile: replica.profile, email: "parents@example.invalid",
                                     inbox: replica.inbox, state: state, profileDirectory: replica.directory)
        return try PersonalParentLink(branchItem(id, state), in: owner)
    }

    func testParentLinkKeywordExclusionsRecentCreationsAndInvalidTargets() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let first = try await replica.createInboxTask(title: "Trail camera")
        let second = try await replica.createInboxTask(title: "Field maps")
        let state = try await replica.snapshot()
        let pick = try parentLink("A-level1", state, replica)
        XCTAssertEqual(pick.current?.key.id, "A-root")
        XCTAssertEqual(pick.results(" ").prefix(2).map(\.id), [second, first])
        XCTAssertLessThanOrEqual(pick.results("").count, 15)
        XCTAssertEqual(pick.results("visit site").first?.projectName, "Expeditions")
        XCTAssertEqual(pick.results("CAMERA").count, 2)
        XCTAssertTrue(pick.results("Field notes").isEmpty)
        XCTAssertTrue(pick.results("level").isEmpty)
        for id in ["A-root", "A-level1", "A-level4", "A-note", "A-journal", "A-trash", "A-completed", "A-abandoned"] {
            let item = try branchItem(id, state)
            XCTAssertThrowsError(try pick.plan(item.key, flatten: true, in: state), id)
        }
        for id in ["A-note", "A-journal", "A-trash"] {
            XCTAssertThrowsError(try parentLink(id, state, replica))
        }
        for id in ["A-completed", "A-abandoned"] {
            let source = try parentLink(id, state, replica)
            let plan = try source.plan(first, flatten: false, in: state)
            XCTAssertEqual(plan.edits.first?.1["status"], source.root.payload["status"])
        }
        let root = try parentLink("A-due", state, replica)
        XCTAssertThrowsError(try root.plan(nil, flatten: false, in: state))
        XCTAssertEqual(root.results("Check lens").map(\.id.id), ["A-root"])
        let after = try await replica.snapshot()
        XCTAssertEqual(after.pending, [first, second])
    }

    func testParentLinkOverflowReopensThenParksRootAndChildOnRejection() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let initial = try await replica.snapshot()
        let link = try parentLink("A-root", initial, replica)
        let target = try branchItem("A-due", initial)
        XCTAssertTrue(try link.needsConfirmation(target.key))
        do {
            _ = try await replica.linkParent(link, to: target.key, flatten: false)
            XCTFail("Exceeded five levels without approval")
        } catch PersonalParentLink.Issue.needsConfirmation {}
        let cancelled = try await open().snapshot()
        XCTAssertTrue(cancelled.pending.isEmpty)
        let changed = try await replica.linkParent(link, to: target.key, flatten: true)
        XCTAssertTrue(changed)
        let local = try await open().snapshot()
        XCTAssertEqual(Set(local.pending.map(\.id)), ["A-root", "A-level4"])
        for (key, old) in initial.records {
            var expected = old.payload
            if key.id == "A-root" || key.id.hasPrefix("A-level"), var fields = expected.object {
                fields["projectId"] = .string(replica.inbox)
                fields["columnId"] = .null
                if key.id == "A-root" {
                    fields["parentId"] = .string("A-due")
                    fields["siblingOrder"] = .string("0")
                }
                if key.id == "A-level4" {
                    fields["parentId"] = .string("A-level2")
                    fields["siblingOrder"] = .string("268435459")
                }
                expected = .object(fields)
            }
            XCTAssertEqual(try local.records[key]?.payload.encoded(), try expected.encoded(), key.id)
        }
        let batch = try await replica.prepare()
        XCTAssertEqual(batch.ids.count, 1)
        let replay = try await open().prepare()
        XCTAssertEqual(batch.body, replay.body)
        let conflict = WireValue.object(["mutationId": .string(batch.ids[0]), "status": .string("conflict"), "current": .null])
        let data = try response(batch, results: [conflict], groups: [], through: initial.sequence, more: false)
        _ = try await replica.apply(data, to: batch)
        let final = try await open().snapshot()
        XCTAssertTrue(final.pending.isEmpty)
        XCTAssertEqual(final.drafts, 2)
        for (key, old) in initial.records {
            XCTAssertEqual(try final.records[key]?.payload.encoded(), try old.payload.encoded())
        }
    }

    func testParentLinkFifthLevelAttachmentExactLimitAndUnlink() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let link = try parentLink("A-due", state, replica)
        let fifth = try branchItem("A-level4", state)
        let fourth = try branchItem("A-level3", state)
        XCTAssertFalse(try link.needsConfirmation(fourth.key))
        XCTAssertTrue(try link.needsConfirmation(fifth.key))
        let exact = try link.plan(fourth.key, flatten: false, in: state)
        let adjusted = try link.plan(fifth.key, flatten: true, in: state)
        XCTAssertEqual(exact.edits.first?.1, adjusted.edits.first?.1)
        XCTAssertEqual(adjusted.edits.first?.1["parentId"], .string(fourth.key.id))
        XCTAssertEqual(adjusted.edits.first?.1["columnId"], .string("A-column"))
        _ = try await replica.linkParent(link, to: fifth.key, flatten: true)
        let linked = try await open().snapshot()
        let unlink = try parentLink("A-due", linked, replica)
        XCTAssertEqual(unlink.current?.key, fourth.key)
        let noChange = try await replica.linkParent(unlink, to: fifth.key, flatten: true)
        XCTAssertFalse(noChange)
        _ = try await replica.linkParent(unlink, to: nil, flatten: false)
        let final = try await open().snapshot()
        let source = try branchItem("A-due", final)
        XCTAssertEqual(source.payload["parentId"], .null)
        XCTAssertNil(source.taskSectionID)
        XCTAssertEqual(source.projectID, "A-board")
        XCTAssertEqual(source.payload["schedule"], link.root.payload["schedule"])
    }

    func testParentLinkFlattensSeveralDescendantsInOrderAndRespacesSaturatedPeer() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let i = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string("A-level4") })
            var image = try XCTUnwrap(images[i].object)
            var fields = try XCTUnwrap(image["payload"]?.object)
            fields["siblingOrder"] = .string(String(Int64.max))
            image["payload"] = .object(fields)
            images[i] = .object(image)
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let state = try await replica.snapshot()
        let root = try branchItem("A-range", state)
        let first = try await replica.insertRelativeTask(PersonalRelativeTask(root, child: true, in: state), title: "First")
        let nested = try await replica.snapshot()
        let second = try await replica.insertRelativeTask(
            PersonalRelativeTask(XCTUnwrap(nested.records[first]), child: true, in: nested), title: "Second")
        let local = try await replica.snapshot()
        let pick = try parentLink("A-range", local, replica)
        let target = try branchItem("A-level4", local)
        let plan = try pick.plan(target.key, flatten: true, in: local)
        XCTAssertEqual(plan.edits.map { $0.0.key }, [target.key, root.key, first, second])
        XCTAssertEqual(plan.edits.map { $0.1["siblingOrder"]?.string }, ["0", "134217728", "402653184", "671088640"])
        XCTAssertEqual(plan.effects.count, 2)
        for (_, fields) in plan.edits {
            XCTAssertEqual(fields["parentId"], .string("A-level3"))
            XCTAssertEqual(fields["columnId"], .string("A-column"))
            XCTAssertEqual(fields["projectId"], .string("A-board"))
        }
    }

    func testParentLinkAcceptsOnlyMatchingAcknowledgmentOfPendingSource() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let root = try branchItem("A-range", state)
        let target = try branchItem("A-due", state)
        let initial = try parentLink("A-range", state, replica)
        try await replica.saveTaskTitle(root, generation: state.generation, title: "Read the tide table")
        let local = try await replica.snapshot()
        let source = try branchItem("A-range", local)
        let picker = try parentLink("A-range", local, replica)
        func withSource(_ task: AccountRecord, increment: Int64 = 1, parked: Bool = false) throws -> ReplicaSnapshot {
            var records = local.records
            let image = WireValue.object(["kind": .string("task"), "entityId": .string(root.key.id),
                                          "schemaVersion": .integer(3), "version": .string(String(root.version + increment)),
                                          "deleted": .bool(false), "payload": task.payload])
            records[root.key] = try AccountRecord(image: image, profile: root.key.profile, contract: Contract.load(3))
            return ReplicaSnapshot(generation: local.generation, sequence: local.sequence + 1, schema: 3, paused: false,
                                   records: records, pending: [], drafts: parked ? 1 : 0)
        }
        XCTAssertThrowsError(try initial.plan(target.key, flatten: true, in: withSource(root)))
        XCTAssertThrowsError(try picker.plan(target.key, flatten: true, in: withSource(root)))
        XCTAssertThrowsError(try picker.plan(target.key, flatten: true, in: withSource(source, increment: 2)))
        XCTAssertThrowsError(try picker.plan(target.key, flatten: true, in: withSource(source, parked: true)))
        let plan = try picker.plan(target.key, flatten: true, in: withSource(source))
        XCTAssertEqual(plan.edits.first?.0.version, root.version + 1)
        XCTAssertEqual(plan.edits.first?.1["title"], .string("Read the tide table"))
    }

    func testParentLinkRejectsStaleTargetAndNewDescendantsWithoutPartialMoves() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let source = try branchItem("A-range", state)
        let target = try branchItem("A-due", state)
        let link = try parentLink("A-range", state, replica)
        try await replica.saveTaskTitle(target, generation: state.generation, title: "Taken")
        do {
            _ = try await replica.linkParent(link, to: target.key, flatten: true)
            XCTFail("Accepted changed target")
        } catch ReplicaError.staleRecord {}
        let changed = try await replica.snapshot()
        let retry = try parentLink("A-range", changed, replica)
        let added = try await replica.insertRelativeTask(PersonalRelativeTask(source, child: true, in: changed), title: "New")
        do {
            _ = try await replica.linkParent(retry, to: target.key, flatten: true)
            XCTFail("Accepted changed branch")
        } catch ReplicaError.staleRecord {}
        let final = try await replica.snapshot()
        XCTAssertEqual(final.pending, [target.key, added])
        XCTAssertEqual(final.records[source.key]?.payload, source.payload)
    }

    private func sortedSections(group: String = "section") throws -> Data {
        try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let column = try XCTUnwrap(images.first { $0["entityId"] == .string("A-column") }?.object)
            for (id, name, rank) in [("S-south", "South", "1"), ("S-empty", "Spare", "2")] {
                var image = column
                var fields = try XCTUnwrap(column["payload"]?.object)
                fields["name"] = .string(name)
                fields["sortOrder"] = .string(rank)
                image["entityId"] = .string(id)
                image["payload"] = .object(fields)
                images.append(.object(image))
            }
            for i in images.indices {
                var image = try XCTUnwrap(images[i].object)
                guard var fields = image["payload"]?.object else { continue }
                if image["kind"] == .string("viewSort") {
                    fields["groupBy"] = .string(group)
                    fields["orderBy"] = .string("title")
                } else if image["entityId"] == .string("A-board") {
                    fields["layout"] = .string("list")
                } else if let id = image["entityId"]?.string, id.hasPrefix("A-slot") {
                    fields["projectId"] = .string("A-board")
                    fields["columnId"] = .string("S-south")
                    fields["title"] = .string(id == "A-slot0" ? "Zeta peer" : "Alpha peer")
                    if group == "priority" { fields["priority"] = .integer(id == "A-slot0" ? 5 : 1) }
                }
                image["payload"] = .object(fields)
                images[i] = .object(image)
            }
            page["entities"] = .array(images)
        }
    }

    private func sectionLists(_ state: ReplicaSnapshot, _ replica: ProfileReplica, capable: Bool = true) -> PersonalLists {
        PersonalLists(AccountWorkspace(session: UUID(), profile: replica.profile, email: "sections@example.invalid",
                                       inbox: replica.inbox, state: state, profileDirectory: replica.directory,
                                       supportsListPresentation: capable))
    }

    func testGroupPriorityUsesInheritedHeadingAndChangesOnlyTheRoot() async throws {
        let replica = try open()
        try await replica.stage(sortedSections(group: "priority"), schema: 3)
        let state = try await replica.snapshot()
        let lists = sectionLists(state, replica)
        let order = try XCTUnwrap(lists.orders["A-board"])
        let groups = order.headings(lists.rows(in: "A-board", folded: []))
        XCTAssertEqual(groups.map(\.id), [.priority(.high), .priority(.low), .priority(.medium), .priority(.none)])
        let rows = groups.flatMap(\.rows)
        let source = try branchItem("A-root", state)
        let tree = try PersonalTaskBranch(source, in: state)
        XCTAssertEqual(Set(groups.first { $0.id == .priority(.medium) }?.rows.map(\.id) ?? []), tree.members)
        let child = try PersonalTaskBranch(branchItem("A-level1", state), in: state)
        XCTAssertNil(child.placement(rows: rows, target: "A-slot0", below: true, requested: 0))
        XCTAssertNil(child.placement(heading: .priority(.none)))
        XCTAssertNil(tree.placement(heading: .priority(.medium)))
        XCTAssertNil(tree.placement(heading: .due(nil)))
        XCTAssertNil(tree.placement(heading: .column("S-south")))
        let point = try XCTUnwrap(tree.placement(rows: rows, target: "A-slot0", below: true, requested: 4))
        XCTAssertEqual(point.group, .priority(.high))
        XCTAssertNil(point.before)
        XCTAssertEqual(point.depth, 0)
        _ = try await replica.moveBranch(tree, to: point)
        let local = try await open().snapshot()
        XCTAssertEqual(local.pending, [source.key])
        var expected = try XCTUnwrap(source.payload.object)
        expected["priority"] = .integer(5)
        XCTAssertEqual(try local.records[source.key]?.payload.encoded(), try WireValue.object(expected).encoded())
        for (key, original) in state.records where key != source.key {
            XCTAssertEqual(try local.records[key]?.payload.encoded(), try original.payload.encoded())
        }
        let moved = try PersonalTaskBranch(branchItem("A-root", local), in: local)
        let clear = try XCTUnwrap(moved.placement(heading: .priority(.none)))
        try await replica.changeOrder(order, to: .group(.due))
        do {
            _ = try await replica.moveBranch(moved, to: clear)
            XCTFail("Accepted an obsolete priority heading")
        } catch ReplicaError.staleRecord {}
    }

    func testGroupDateHeadingCreatesAllDayStartAndClearsScheduleWithoutDetachingChildren() async throws {
        let replica = try open()
        try await replica.stage(sortedSections(group: "due"), schema: 3)
        let state = try await replica.snapshot()
        let source = try branchItem("A-root", state)
        let tree = try PersonalTaskBranch(source, in: state)
        let other = try branchItem("A-slot0", state)
        let day = try XCTUnwrap(other.schedule(clock: AccountClock(zone: .gmt))?.listDate.day)
        XCTAssertNil(tree.placement(heading: .due(nil)))
        XCTAssertNil(tree.placement(heading: .due(day.adding(days: 1))))
        let point = try XCTUnwrap(tree.placement(heading: .due(day)))
        _ = try await replica.moveBranch(tree, to: point)
        let local = try await open().snapshot()
        let item = try branchItem("A-root", local)
        XCTAssertEqual(item.payload["schedule"], .object(["mode": .string("allDay"), "timeZone": .null,
                                                         "start": .string(day.value), "due": .null]))
        let moved = try PersonalTaskBranch(item, in: local)
        let clear = try XCTUnwrap(moved.placement(heading: .due(nil)))
        _ = try await replica.moveBranch(moved, to: clear)
        let final = try await open().snapshot()
        XCTAssertEqual(try final.records[source.key]?.payload.encoded(), try source.payload.encoded())
        XCTAssertEqual(try branchItem("A-level1", final).payload["parentId"], .string("A-root"))
        XCTAssertEqual(Set(final.pending), [source.key])
    }

    func testGroupDateEndpointsStayInTheirZoneAcrossGapsAndOverlaps() throws {
        let owner = try ProfileID(origin: ServerOrigin("https://test.example.invalid"), account: account)
        let images = try XCTUnwrap(WireValue.parse(fixture("populated"))["entities"]?.array)
        let image = try XCTUnwrap(images.first { $0["entityId"] == .string("A-root") }?.object)
        func shift(_ mode: String, _ start: String?, _ due: String?, _ from: String, _ to: String) throws -> WireValue {
            var fields = try XCTUnwrap(image["payload"]?.object)
            var record = image
            fields["schedule"] = .object(["mode": .string(mode), "start": start.map(WireValue.string) ?? .null,
                                          "due": due.map(WireValue.string) ?? .null,
                                          "timeZone": mode == "instant" ? .string("America/New_York") : .null])
            fields["reminders"] = .array([.object(["id": .string("alarm"), "anchor": .string(due == nil ? "start" : "due"),
                                                  "offsetMinutes": .integer(-5)])])
            record["payload"] = .object(fields)
            let item = try AccountRecord(image: .object(record), profile: owner, contract: Contract.load(3))
            XCTAssertEqual(PersonalListOrder.Group.due.fieldSection(of: item), .due(AccountDay(from)))
            let cleared = try PersonalListOrder.Section.due(nil).applying(to: item)
            XCTAssertEqual(cleared["reminders"], .array([]))
            XCTAssertEqual(cleared["schedule"], .null)
            let fieldsAfter = try PersonalListOrder.Section.due(AccountDay(to)).applying(to: item)
            XCTAssertEqual(fieldsAfter["reminders"], fields["reminders"])
            return try XCTUnwrap(fieldsAfter["schedule"])
        }
        let gap = try shift("instant", "2026-03-07T07:30:17Z", "2026-03-07T08:10:17Z", "2026-03-07", "2026-03-08")
        XCTAssertEqual(gap["start"], .string("2026-03-08T07:30:17Z"))
        XCTAssertEqual(gap["due"], gap["start"])
        let fall = try shift("instant", "2026-10-31T05:30:07Z", nil, "2026-10-31", "2026-11-01")
        XCTAssertEqual(fall["start"], .string("2026-11-01T05:30:07Z"))
        let overnight = try shift("instant", nil, "2026-03-07T02:10:00Z", "2026-03-06", "2026-03-09")
        XCTAssertEqual(overnight["start"], .null)
        XCTAssertEqual(overnight["due"], .string("2026-03-10T01:10:00Z"))
        let span = try shift("floating", "2026-03-05T13:02:11", "2026-03-07T06:30:00", "2026-03-07", "2026-03-10")
        XCTAssertEqual(span["start"], .string("2026-03-08T13:02:11"))
        XCTAssertEqual(span["due"], .string("2026-03-10T06:30:00"))
        XCTAssertThrowsError(try shift("allDay", "2026-03-05", "2026-03-07", "2026-03-07", "0001-01-01"))
    }

    func testSortedSectionFoldedBranchPreservesRanksOnRowAndHeadingDrop() async throws {
        let replica = try open()
        try await replica.stage(sortedSections(), schema: 3)
        let state = try await replica.snapshot()
        let lists = sectionLists(state, replica)
        let order = try XCTUnwrap(lists.orders["A-board"])
        let sections = order.headings(lists.rows(in: "A-board", folded: ["A-root"]))
        XCTAssertEqual(sections.map(\.id), [.column("A-column"), .column("S-south"), .column("S-empty")])
        XCTAssertEqual(sections[1].rows.map(\.id), ["A-slot1", "A-slot0"])
        XCTAssertTrue(sections[2].rows.isEmpty)
        let rows = sections.flatMap(\.rows)
        let first = try PersonalTaskBranch(branchItem("A-root", state), in: state)
        XCTAssertNil(first.placement(rows: rows, target: "A-note", below: false, requested: 0))
        XCTAssertNil(first.placement(heading: .column("A-column")))
        XCTAssertNil(first.placement(heading: .column("missing")))
        XCTAssertNil(first.placement(heading: .pinned))
        XCTAssertNotNil(first.placement(heading: .column("S-empty")))
        let point = try XCTUnwrap(first.placement(rows: rows, target: "A-slot1", below: false, requested: 0))
        XCTAssertEqual(point.before, "A-slot1")
        XCTAssertEqual(point.section, "S-south")
        XCTAssertFalse(point.isHeading)
        _ = try await replica.moveBranch(first, to: point)
        let local = try await open().snapshot()
        XCTAssertEqual(Set(local.pending.map(\.id)), first.members)
        for (key, original) in state.records {
            var fields = original.payload
            if first.members.contains(key.id), var values = fields.object {
                values["columnId"] = .string("S-south")
                fields = .object(values)
            }
            XCTAssertEqual(try local.records[key]?.payload.encoded(), try fields.encoded(), key.id)
        }
        let batch = try await replica.prepare()
        XCTAssertEqual(batch.ids.count, 5)
        let pick = try PersonalTaskBranch(branchItem("A-root", local), in: local)
        let back = try XCTUnwrap(pick.placement(heading: .column("A-column")))
        XCTAssertTrue(back.isHeading)
        _ = try await replica.moveBranch(pick, to: back)
        let final = try await open().snapshot()
        for (key, original) in state.records {
            XCTAssertEqual(try final.records[key]?.payload.encoded(), try original.payload.encoded())
        }
        let replay = try await open().prepare()
        XCTAssertEqual(replay.body, batch.body)
    }

    func testSortedSectionViewChangesInvalidatePlacementAndRetainManualOrder() async throws {
        let replica = try open()
        try await replica.stage(sortedSections(), schema: 3)
        let state = try await replica.snapshot()
        let order = try XCTUnwrap(sectionLists(state, replica).orders["A-board"])
        let branch = try PersonalTaskBranch(branchItem("A-slot1", state), in: state)
        let spot = try XCTUnwrap(branch.placement(heading: .column("A-column")))
        let initial = try XCTUnwrap(order.original)
        try await replica.changeOrder(order, to: .sort(.title))
        let same = try await replica.snapshot()
        XCTAssertTrue(same.pending.isEmpty)
        try await replica.changeOrder(order, to: .group(.none))
        let local = try await open().snapshot()
        XCTAssertEqual(local.pending, [initial.key])
        XCTAssertEqual(local.records[initial.key]?.payload["groupBy"], .string("none"))
        XCTAssertEqual(local.records[initial.key]?.payload["manualOrder"], initial.payload["manualOrder"])
        do {
            _ = try await replica.moveBranch(branch, to: spot)
            XCTFail("Accepted an obsolete section after ungrouping")
        } catch ReplicaError.staleRecord {}
        do {
            try await replica.changeOrder(order, to: .sort(.manual))
            XCTFail("Overwrote a newer view")
        } catch ReplicaError.staleRecord {}
        let none = try XCTUnwrap(sectionLists(local, replica).orders["A-board"])
        XCTAssertFalse(none.showsSections)
        let flat = try PersonalTaskBranch(branchItem("A-slot1", local), in: local)
        XCTAssertNil(flat.placement(heading: .column("S-south")))
        let limited = try XCTUnwrap(sectionLists(local, replica, capable: false).orders["A-board"])
        XCTAssertThrowsError(try limited.change(.group(.section), in: local))
        try await replica.changeOrder(none, to: .sort(.manual))
        let final = try await open().snapshot()
        var expected = try XCTUnwrap(initial.payload.object)
        expected["groupBy"] = .string("none")
        expected["orderBy"] = .string("manual")
        XCTAssertEqual(final.records[initial.key]?.payload, .object(expected))
        for (key, original) in state.records where key != initial.key {
            XCTAssertEqual(final.records[key]?.payload, original.payload)
        }
    }

    func testSortedSectionNewOrderUsesScopedKeyAndReplaysAcrossRestart() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let order = try XCTUnwrap(sectionLists(state, replica).orders[replica.inbox])
        XCTAssertNil(order.original)
        XCTAssertFalse(order.showsSections)
        try await replica.changeOrder(order, to: .sort(.title))
        let next = try await open().snapshot()
        let key = try XCTUnwrap(next.pending.first)
        XCTAssertEqual(key.kind, "viewSort")
        XCTAssertEqual(key.id, digest("project/" + replica.inbox))
        XCTAssertEqual(next.records[key]?.payload["orderBy"], .string("title"))
        XCTAssertEqual(next.records[key]?.payload["groupBy"], .string("section"))
        let batch = try await replica.prepare()
        let edits = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(edits.count, 1)
        XCTAssertEqual(edits.first?["baseVersion"], .null)
        let replay = try await open().prepare()
        XCTAssertEqual(batch.body, replay.body)
    }

    func testBranchMoveInsideThenOutdentRetainsContentAcrossReopenAndReplay() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let initial = try await replica.snapshot()
        let rows = branchRows(initial, in: replica)
        XCTAssertEqual(rows.map(\.id), ["A-range", "A-slot0", "A-slot1"])
        let source = try branchItem("A-slot0", initial)
        let pick = try PersonalTaskBranch(source, in: initial)
        let same = try XCTUnwrap(pick.placement(rows: rows, target: "A-slot0", below: true, requested: 0))
        let unchanged = try await replica.moveBranch(pick, to: same)
        XCTAssertFalse(unchanged)
        let inside = try XCTUnwrap(pick.placement(rows: rows, target: "A-slot0", below: true, requested: 5))
        XCTAssertEqual(inside.parent, "A-range")
        XCTAssertEqual(inside.depth, 1)
        XCTAssertNil(inside.before)
        let changed = try await replica.moveBranch(pick, to: inside)
        XCTAssertTrue(changed)
        let nested = try await open().snapshot()
        let child = try branchItem("A-slot0", nested)
        XCTAssertEqual(child.payload["parentId"], .string("A-range"))
        XCTAssertEqual(child.payload["siblingOrder"], .string("0"))
        XCTAssertEqual(nested.pending, [source.key])
        let first = try await replica.prepare()
        let next = try PersonalTaskBranch(child, in: nested)
        let root = try XCTUnwrap(next.placement(rows: branchRows(nested, in: replica), target: "A-slot0", below: false, requested: 0))
        XCTAssertEqual(root.before, "A-slot1")
        XCTAssertNil(root.parent)
        _ = try await replica.moveBranch(next, to: root)
        let final = try await open().snapshot()
        var expected = try XCTUnwrap(source.payload.object)
        expected["siblingOrder"] = .string("2")
        XCTAssertEqual(try final.records[source.key]?.payload.encoded(), try WireValue.object(expected).encoded())
        for (key, original) in initial.records where key != source.key {
            XCTAssertEqual(try final.records[key]?.payload.encoded(), try original.payload.encoded())
        }
        let replay = try await open().prepare()
        XCTAssertEqual(replay.body, first.body)
        let rejected = WireValue.object(["mutationId": .string(first.ids[0]), "status": .string("conflict"), "current": .null])
        _ = try await replica.apply(response(first, results: [rejected], groups: [], through: initial.sequence, more: false), to: first)
        let rolledBack = try await open().snapshot()
        XCTAssertEqual(rolledBack.drafts, 2)
        XCTAssertTrue(rolledBack.pending.isEmpty)
        XCTAssertEqual(rolledBack.records[source.key]?.payload, source.payload)
    }

    func testBranchMoveRebalancesAdjacentRanksAndChainsEveryWrite() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let rows = branchRows(state, in: replica)
        let move = try PersonalTaskBranch(branchItem("A-range", state), in: state)
        let point = try XCTUnwrap(move.placement(rows: rows, target: "A-slot0", below: true, requested: 0))
        XCTAssertEqual(point.before, "A-slot1")
        _ = try await replica.moveBranch(move, to: point)
        let saved = try await open().snapshot()
        XCTAssertEqual(branchRows(saved, in: replica).map(\.id), ["A-slot0", "A-range", "A-slot1"])
        for (id, rank) in [("A-slot0", "0"), ("A-range", "134217728"), ("A-slot1", "268435456")] {
            let item = try branchItem(id, saved)
            var expected = try XCTUnwrap(state.records[item.key]?.payload.object)
            expected["siblingOrder"] = .string(rank)
            XCTAssertEqual(try WireValue.object(expected).encoded(), try item.payload.encoded())
        }
        let batch = try await replica.prepare()
        let edits = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(edits.count, 3)
        for (earlier, later) in zip(edits, edits.dropFirst()) {
            XCTAssertEqual(later["dependsOn"], .array([try XCTUnwrap(earlier["mutationId"])]))
        }
    }

    func testBranchMoveRejectsCycleDepthStaleAndProtectedRowsWithoutWriting() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        for id in ["A-note", "A-journal", "A-trash", "A-completed", "A-abandoned"] {
            let task = try branchItem(id, state)
            XCTAssertThrowsError(try PersonalTaskBranch(task, in: state))
        }
        let root = try branchItem("A-root", state)
        let move = try PersonalTaskBranch(root, in: state)
        XCTAssertEqual(move.height, 4)
        XCTAssertEqual(move.members.count, 5)
        let board = branchRows(state, in: replica, project: "A-board")
        XCTAssertNil(move.placement(rows: board, target: "A-level4", below: false, requested: 3))
        for parent in ["A-level1", "A-note", "A-due"] {
            let cycle = PersonalTaskBranch.Position(parent: parent, section: root.taskSectionID, before: nil,
                                                     depth: 1, target: "A-root", below: false)
            XCTAssertThrowsError(try move.plan(cycle, in: state))
        }
        let first = try branchItem("A-range", state)
        let next = try PersonalTaskBranch(first, in: state)
        let rows = branchRows(state, in: replica)
        let spot = try XCTUnwrap(next.placement(rows: rows, target: "A-slot0", below: true, requested: 1))
        let prior = try await replica.snapshot()
        XCTAssertTrue(prior.pending.isEmpty)
        let unrelated = try branchItem("A-slot1", state)
        try await replica.saveTaskTitle(unrelated, generation: state.generation, title: "Concurrent change")
        do {
            _ = try await replica.moveBranch(next, to: spot)
            XCTFail("Accepted stale tree")
        } catch ReplicaError.staleRecord {}
        let after = try await replica.snapshot()
        XCTAssertEqual(after.pending, [unrelated.key])
        XCTAssertEqual(after.records[first.key]?.payload, first.payload)
    }

    func testBranchMoveCarriesFoldedDescendantsAndDependsOnNewParent() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let initial = try await replica.snapshot()
        let root = try branchItem("A-range", initial)
        let child = try await replica.insertRelativeTask(PersonalRelativeTask(root, child: true, in: initial), title: "Keep")
        let nested = try await replica.snapshot()
        let parent = try await replica.insertRelativeTask(PersonalRelativeTask(branchItem("A-slot1", nested), child: false, in: nested),
                                                          title: "Destination")
        let first = try await replica.snapshot()
        let pick = try PersonalTaskBranch(root, in: first)
        let folded = branchRows(first, in: replica, folded: [root.key.id])
        XCTAssertFalse(folded.contains { $0.id == child.id })
        XCTAssertTrue(pick.members.contains(child.id))
        let point = try XCTUnwrap(pick.placement(rows: folded, target: parent.id, below: true, requested: 1))
        _ = try await replica.moveBranch(pick, to: point)
        let final = try await open().snapshot()
        XCTAssertEqual(final.records[root.key]?.payload["parentId"], .string(parent.id))
        XCTAssertEqual(final.records[child]?.payload, first.records[child]?.payload)
        let batch = try await replica.prepare()
        let edits = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        let owner = try XCTUnwrap(edits.first { $0["entityId"] == .string(parent.id) })
        XCTAssertEqual(edits.last?["dependsOn"], .array([try XCTUnwrap(owner["mutationId"])]))
    }

    func testBranchMoveChecksPinnedBoundarySortedListsAndClosedTargets() async throws {
        let replica = try open()
        let sorted = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let i = try XCTUnwrap(images.firstIndex { $0["kind"] == .string("viewSort") })
            var image = try XCTUnwrap(images[i].object)
            var fields = try XCTUnwrap(image["payload"]?.object)
            fields["orderBy"] = .string("title")
            image["payload"] = .object(fields)
            images[i] = .object(image)
            page["entities"] = .array(images)
        }
        try await replica.stage(sorted, schema: 3)
        let state = try await replica.snapshot()
        XCTAssertFalse(PersonalTaskBranch.supports("A-board", in: state))
        XCTAssertThrowsError(try PersonalTaskBranch(branchItem("A-root", state), in: state))
        let item = try branchItem("A-slot0", state)
        try await replica.changeTask(item, generation: state.generation, change: .pin(true))
        let pinned = try await replica.snapshot()
        let pick = try PersonalTaskBranch(branchItem("A-range", pinned), in: pinned)
        let rows = branchRows(pinned, in: replica)
        XCTAssertNil(pick.placement(rows: rows, target: item.key.id, below: false, requested: 0))
        let inbox = try PersonalTaskBranch(branchItem("A-Inbox", pinned), in: pinned)
        let list = branchRows(pinned, in: replica, project: replica.inbox)
        let linked = try XCTUnwrap(inbox.placement(rows: list, target: "A-journal", below: true, requested: 1))
        XCTAssertNil(linked.parent)
        let closed = PersonalTaskBranch.Position(parent: "A-completed", section: nil, before: nil,
                                                 depth: 1, target: "A-due", below: true)
        XCTAssertThrowsError(try inbox.plan(closed, in: pinned))
        let snapshot = try await open().snapshot()
        XCTAssertEqual(snapshot.pending, [item.key])
    }

    func testRelativeTaskSignedMidpointsAndExclusiveUpperLimit() {
        XCTAssertEqual(PersonalRelativeTask.rank(after: .min, before: .max), -1)
        XCTAssertEqual(PersonalRelativeTask.rank(after: -6, before: -1), -4)
        XCTAssertEqual(PersonalRelativeTask.rank(after: -1024, before: nil), 0)
        XCTAssertEqual(PersonalRelativeTask.rank(after: .max - 2047, before: nil), .max - 1023)
        XCTAssertEqual(PersonalRelativeTask.rank(after: .max - 1, before: nil), .max)
        XCTAssertNil(PersonalRelativeTask.rank(after: .max, before: nil))
        XCTAssertNil(PersonalRelativeTask.rank(after: 2, before: 2))
        XCTAssertNil(PersonalRelativeTask.rank(after: 2, before: 3))
    }

    func testRelativeTaskCreationUsesLivePeersAndParentDependenciesAndRetainsOtherImages() async throws {
        let replica = try open()
        let data = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            images.append(.object(["entityId": .string("defaultPriority"), "kind": .string("preference"),
                "schemaVersion": .integer(3), "version": .string("1"), "deleted": .bool(false),
                "payload": .object(["key": .string("defaultPriority"), "value": .integer(5)])]))
            page["entities"] = .array(images)
        }
        try await replica.stage(data, schema: 3)
        let before = try await replica.snapshot()
        let root = try XCTUnwrap(before.records.values.first { $0.key.id == "A-root" })
        let insert = try PersonalRelativeTask(root, child: true, in: before)
        let key = try await replica.insertRelativeTask(insert, title: "  Фонарь e\u{301} 🌿  ")
        let local = try await open().snapshot()
        let added = try XCTUnwrap(local.records[key])
        XCTAssertEqual(added.title, "Фонарь e\u{301} 🌿")
        XCTAssertEqual(added.priority, .high)
        XCTAssertEqual(added.payload["parentId"], .string("A-root"))
        XCTAssertEqual(added.payload["columnId"], .string("A-column"))
        XCTAssertEqual(added.payload["siblingOrder"], .string("1025"))
        XCTAssertEqual(added.payload["tagIds"], .array([]))
        XCTAssertEqual(added.payload["cardOrder"], .string("0"))
        XCTAssertEqual(added.payload["sortOrder"], .string("0"))
        XCTAssertEqual(added.payload["schedule"], .null)
        XCTAssertNil(added.payload["focusEstimate"])
        let next = try PersonalRelativeTask(added, child: true, in: local)
        let nested = try await replica.insertRelativeTask(next, title: "Measure")
        let sibling = try await replica.insertRelativeTask(insert, title: "Signal")
        let state = try await open().snapshot()
        XCTAssertEqual(state.records[sibling]?.payload["siblingOrder"], .string("2049"))
        XCTAssertEqual(state.records[nested]?.payload["siblingOrder"], .string("0"))
        XCTAssertEqual(state.records[nested]?.payload["parentId"], .string(key.id))
        for (original, record) in before.records {
            XCTAssertEqual(try state.records[original]?.payload.encoded(), try record.payload.encoded())
        }
        let batch = try await replica.prepare()
        let edits = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(edits.count, 3)
        XCTAssertEqual(edits[1]["dependsOn"], .array([try XCTUnwrap(edits[0]["mutationId"])]))
        let retry = try await open().prepare()
        XCTAssertEqual(batch.body, retry.body)
        let results = batch.ids.map { WireValue.object(["mutationId": .string($0), "status": .string("conflict"), "current": .null]) }
        _ = try await replica.apply(response(batch, results: results, groups: [], through: before.sequence, more: false), to: batch)
        let after = try await open().snapshot()
        XCTAssertEqual(after.records.count, before.records.count)
        XCTAssertEqual(after.drafts, 3)
        XCTAssertTrue(after.pending.isEmpty)
    }

    func testRelativeTaskSpacingAndRejectedStaleOrUnsupportedEditsAreAtomic() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        func row(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(state.records.values.first { $0.key.id == id })
        }
        for id in ["A-note", "A-trash", "A-completed", "A-abandoned", "A-journal", "A-board"] {
            XCTAssertThrowsError(try PersonalRelativeTask(row(id), child: false, in: state))
        }
        XCTAssertThrowsError(try PersonalRelativeTask(row("A-level4"), child: true, in: state)) {
            XCTAssertEqual($0 as? PersonalRelativeTask.Issue, .depth)
        }
        let last = try PersonalRelativeTask(row("A-level4"), child: false, in: state)
        XCTAssertEqual(try last.plan("Level 5", in: state).fields["parentId"], .string("A-level3"))
        let anchor = try row("A-slot0")
        let add = try PersonalRelativeTask(anchor, child: false, in: state)
        for value in [" \r\n", String(repeating: "🌿", count: 1025)] {
            do {
                _ = try await replica.insertRelativeTask(add, title: value)
                XCTFail("Accepted invalid title")
            } catch { XCTAssertEqual(error as? PersonalRelativeTask.Issue, .title) }
        }
        let untouched = try await replica.snapshot()
        XCTAssertTrue(untouched.pending.isEmpty)
        let new = try await replica.insertRelativeTask(add, title: String(repeating: "🌿", count: 1024))
        let saved = try await open().snapshot()
        for (i, key) in [try row("A-range").key, anchor.key, new, try row("A-slot1").key].enumerated() {
            let item = try XCTUnwrap(saved.records[key])
            XCTAssertEqual(item.payload["siblingOrder"], .string(String(i * 1024)))
            if let original = state.records[key] {
                var fields = try XCTUnwrap(original.payload.object)
                fields["siblingOrder"] = item.payload["siblingOrder"]
                XCTAssertEqual(try item.payload.encoded(), try WireValue.object(fields).encoded())
            }
        }
        XCTAssertEqual(saved.pending.count, 4)
        let batch = try await replica.prepare()
        let edits = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(edits.count, 4)
        for (prior, next) in zip(edits, edits.dropFirst()) {
            XCTAssertEqual(next["dependsOn"], .array([try XCTUnwrap(prior["mutationId"])]))
        }
        let root = try row("A-Inbox")
        let stale = try PersonalRelativeTask(root, child: true, in: state)
        _ = try await replica.toggleCompletion(root, generation: state.generation)
        do {
            _ = try await replica.insertRelativeTask(stale, title: "Cancelled")
            XCTFail("Created under a closed anchor")
        } catch { XCTAssertEqual(error as? ReplicaError, .staleRecord) }
        let final = try await open().snapshot()
        XCTAssertEqual(final.records.count, saved.records.count)
        XCTAssertEqual(final.drafts, 0)
    }

    func testTaskCopyKeepsParentAndFreshDescendantsThroughRestartAndConflict() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await replica.snapshot()
        let child = try XCTUnwrap(before.records.values.first { $0.key.id == "A-level1" })
        let copy = try PersonalTaskCopy(child, in: before)
        XCTAssertFalse(copy.asksForStatus)
        let key = try await replica.duplicateTask(copy, keep: false, suffix: "Копия")
        let local = try await open().snapshot()
        XCTAssertEqual(local.records[key]?.title, "Level 2 Копия")
        XCTAssertEqual(local.records[key]?.payload["parentId"], .string("A-root"))
        XCTAssertEqual(local.pending.count, 4)
        XCTAssertEqual(local.records.count, before.records.count + 4)
        for (original, record) in before.records {
            XCTAssertEqual(try local.records[original]?.payload.encoded(), try record.payload.encoded())
        }
        let batch = try await replica.prepare()
        let replay = try await open().prepare()
        XCTAssertEqual(batch.body, replay.body)
        let edits = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(edits.count, 4)
        for (parent, child) in zip(edits, edits.dropFirst()) {
            XCTAssertEqual(child["dependsOn"], .array([try XCTUnwrap(parent["mutationId"])]))
            XCTAssertEqual(child["payload"]?["parentId"], parent["entityId"])
        }
        let results = batch.ids.map { WireValue.object(["mutationId": .string($0), "status": .string("conflict"), "current": .null]) }
        _ = try await replica.apply(response(batch, results: results, groups: [], through: before.sequence, more: false), to: batch)
        let after = try await open().snapshot()
        XCTAssertEqual(after.records.count, before.records.count)
        XCTAssertEqual(after.drafts, 4)
        XCTAssertTrue(after.pending.isEmpty)
    }

    func testTaskCopyStatusChoicesPreserveProgressAndRekeyChecklistAndFiles() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let checks = try XCTUnwrap(images.first { $0["entityId"] == .string("A-root") }?["payload"]?["checklist"])
            func revise(_ id: String, _ changes: [String: WireValue]) throws {
                let index = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string(id) })
                var image = try XCTUnwrap(images[index].object)
                var fields = try XCTUnwrap(image["payload"]?.object)
                fields.merge(changes) { _, value in value }
                image["payload"] = .object(fields)
                images[index] = .object(image)
            }
            try revise("A-root", ["pinned": .bool(true), "progress": .integer(72),
                "content": .string("A-file **Лес** e\u{301}\r\n[map](attachment:A-file)"),
                "status": .string("abandoned")])
            try revise("A-level1", ["status": .string("completed"), "progress": .integer(61),
                "checklist": checks, "completedAt": .string("2026-03-01T04:05:06Z")])
            try revise("A-file", ["commentId": .null])
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let state = try await replica.snapshot()
        let root = try XCTUnwrap(state.records.values.first { $0.key.id == "A-root" })
        let request = try PersonalTaskCopy(root, in: state)
        XCTAssertTrue(request.asksForStatus)
        for keep in [true, false] {
            let plan = try request.creations(in: state, keep: keep, suffix: "Copy")
            let start = try XCTUnwrap(plan.first)
            XCTAssertEqual(start.payload["title"], .string("Field notes Copy"))
            XCTAssertEqual(start.payload["pinned"], .bool(true))
            XCTAssertEqual(start.payload["status"], .string("open"))
            XCTAssertEqual(start.payload["completedAt"], .null)
            XCTAssertEqual(start.payload["progress"], .integer(72))
            XCTAssertEqual(start.payload["checklist"]?.array?.first?["completed"], .bool(keep))
            XCTAssertNotEqual(start.payload["checklist"]?.array?.first?["id"], root.payload["checklist"]?.array?.first?["id"])
            XCTAssertEqual(start.payload["cardOrder"], root.payload["cardOrder"])
            XCTAssertEqual(start.payload["tagIds"], root.payload["tagIds"])
            let nested = plan.filter { $0.payload["parentId"] == .string(start.key.id) }
            XCTAssertEqual(nested.count, keep ? 2 : 1)
            XCTAssertEqual(nested.first?.payload["status"], .string("open"))
            XCTAssertEqual(nested.last?.payload["status"], .string(keep ? "completed" : "open"))
            XCTAssertEqual(nested.last?.payload["progress"], .integer(61))
            XCTAssertEqual(nested.last?.payload["checklist"]?.array?.first?["completed"], .bool(false))
            let file = try XCTUnwrap(plan.last)
            XCTAssertEqual(file.key.kind, "attachment")
            XCTAssertEqual(file.payload["taskId"], .string(start.key.id))
            let content = "A-file **Лес** e\u{301}\r\n[map](attachment:\(file.key.id))"
            XCTAssertEqual(start.payload["content"]?.string.map { Data($0.utf8) }, Data(content.utf8))
        }
    }

    func testTaskCopyRejectsChangedTreeProtectedRowsAndTooLongNameAtomically() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        func record(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(state.records.values.first { $0.key.id == id })
        }
        for id in ["A-trash", "A-board", "A-journal", "A-file"] {
            XCTAssertThrowsError(try PersonalTaskCopy(record(id), in: state)) { error in
                XCTAssertEqual(error as? ReplicaError, .staleRecord)
            }
        }
        let root = try record("A-root")
        let request = try PersonalTaskCopy(root, in: state)
        let stale = ReplicaSnapshot(generation: "earlier", sequence: state.sequence, schema: 3, paused: false,
                                    records: state.records, pending: [], drafts: 0)
        let expired = try PersonalTaskCopy(root, in: stale)
        do { _ = try await replica.duplicateTask(expired, keep: false, suffix: "Copy"); XCTFail() }
        catch ReplicaError.staleRequest {}
        try await replica.changeTask(record("A-level4"), generation: state.generation, change: .pin(true))
        do { _ = try await replica.duplicateTask(request, keep: true, suffix: "Copy"); XCTFail() }
        catch ReplicaError.staleRecord {}
        try await replica.saveTaskTitle(root, generation: state.generation, title: String(repeating: "🌿", count: 1024))
        let changed = try await replica.snapshot()
        let long = try PersonalTaskCopy(XCTUnwrap(changed.records[root.key]), in: changed)
        do { _ = try await replica.duplicateTask(long, keep: false, suffix: "Copy"); XCTFail() }
        catch WireError.unsupported("task") {}
        let after = try await open().snapshot()
        XCTAssertEqual(after.pending, changed.pending)
        XCTAssertEqual(after.records.count, state.records.count)
        XCTAssertEqual(after.drafts, 0)
    }

    func testTaskCopyUsesExactFloorAcrossSignedLimitsAndAdjacentRanks() {
        XCTAssertEqual(PersonalTaskCopy.rank(before: Int64.min, lower: nil), Int64.min)
        XCTAssertEqual(PersonalTaskCopy.rank(before: Int64.min + 3, lower: nil), Int64.min + 1)
        XCTAssertEqual(PersonalTaskCopy.rank(before: Int64.max, lower: Int64.min), -1)
        XCTAssertEqual(PersonalTaskCopy.rank(before: Int64.max, lower: Int64.max - 1), Int64.max - 1)
        XCTAssertEqual(PersonalTaskCopy.rank(before: -4, lower: -11), -8)
        XCTAssertEqual(PersonalTaskCopy.rank(before: 7, lower: nil), 7 - 268_435_456)
    }

    func testTrashAndRestoreRetainProtectedDataAndClearOnlySnoozes() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let i = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string("A-slot0") })
            var image = try XCTUnwrap(images[i].object)
            var fields = try XCTUnwrap(image["payload"]?.object)
            fields["reminders"] = .array([.object([
                "id": .string("alarm"), "anchor": .string("start"), "offsetMinutes": .integer(-5),
                "snooze": .object(["occurrence": .string(digest("alarm")), "fireAt": .string("2026-03-02T14:00:00Z")])
            ])])
            image["payload"] = .object(fields)
            images[i] = .object(image)
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let before = try await defaultsWorkspace(replica)
        for id in ["A-root", "A-slot0", "A-completed", "A-note"] {
            let item = try XCTUnwrap(before.state.records.values.first { $0.key.id == id })
            try await replica.changeLifecycle(PersonalTaskLifecycle(item, action: .trash, in: before))
        }
        let batch = try await replica.prepare()
        XCTAssertEqual(batch.ids.count, 4)
        let middle = try await defaultsWorkspace(open())
        let history = try XCTUnwrap(PersonalLists(middle).history)
        XCTAssertEqual(Set(history.trash.map(\.id)), ["A-root", "A-slot0", "A-completed", "A-note", "A-trash"])
        XCTAssertTrue(history.sections.isEmpty)
        for row in history.trash where row.id != "A-trash" {
            let item = row.record
            XCTAssertFalse(middle.canEditTitle(item))
            XCTAssertFalse(middle.canToggleCompletion(item))
            XCTAssertNil(middle.taskAddress(item))
            XCTAssertThrowsError(try PersonalTaskLifecycle(item, action: .trash, in: middle))
            let project = try XCTUnwrap(item.projectID)
            try await replica.changeLifecycle(PersonalTaskLifecycle(item, action: .restore(project), in: middle))
        }
        let after = try await open().snapshot()
        for (key, row) in before.state.records {
            var fields = try XCTUnwrap(row.payload.object)
            if key.id == "A-slot0" {
                fields["reminders"] = .array([.object([
                    "id": .string("alarm"), "anchor": .string("start"), "offsetMinutes": .integer(-5)
                ])])
            }
            XCTAssertEqual(try after.records[key]?.payload.encoded(), try WireValue.object(fields).encoded(), key.id)
        }
        let replay = try await open().prepare()
        XCTAssertEqual(replay.body, batch.body)
    }

    func testTrashRestoreMovesBranchAndProtectsStaleAndArchivedDestinations() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await defaultsWorkspace(replica)
        let row = try XCTUnwrap(before.state.records.values.first { $0.key.id == "A-level1" })
        XCTAssertThrowsError(try PersonalTaskLifecycle(row, action: .purge, in: before))
        let trash = try PersonalTaskLifecycle(row, action: .trash, in: before)
        try await replica.changeLifecycle(trash)
        do { try await replica.changeLifecycle(trash); XCTFail() } catch ReplicaError.staleRecord {}
        let middle = try await defaultsWorkspace(replica)
        let task = try XCTUnwrap(middle.state.records[row.key])
        for project in ["unknown", "A-archive"] {
            let restore = try PersonalTaskLifecycle(task, action: .restore(project), in: middle)
            do { try await replica.changeLifecycle(restore); XCTFail() } catch PersonalTaskMove.Issue.missingList {}
        }
        let purge = try PersonalTaskLifecycle(task, action: .purge, in: middle)
        try await replica.changeLifecycle(PersonalTaskLifecycle(task, action: .restore("A-empty"), in: middle))
        do { try await replica.changeLifecycle(purge); XCTFail() } catch ReplicaError.staleRecord {}
        let after = try await open().snapshot()
        XCTAssertEqual(after.pending, [row.key])
        for (key, old) in before.state.records {
            var expected = old.payload
            if key.id.hasPrefix("A-level"), var fields = expected.object {
                fields["projectId"] = .string("A-empty")
                fields["columnId"] = .null
                if key == row.key { fields["parentId"] = .null }
                expected = .object(fields)
            }
            XCTAssertEqual(try after.records[key]?.payload.encoded(), try expected.encoded(), key.id)
        }
    }

    func testTrashPurgeProjectsSingleDeleteAndParksDependentChildOnConflict() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let i = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string("A-root") })
            var image = try XCTUnwrap(images[i].object)
            var fields = try XCTUnwrap(image["payload"]?.object)
            fields["lifecycle"] = .string("trash")
            image["payload"] = .object(fields)
            images[i] = .object(image)
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let before = try await defaultsWorkspace(replica)
        let task = try XCTUnwrap(before.state.records.values.first { $0.key.id == "A-root" })
        let purge = try PersonalTaskLifecycle(task, action: .purge, in: before)
        try await replica.changeLifecycle(purge)
        let batch = try await replica.prepare()
        XCTAssertEqual(batch.ids.count, 1)
        XCTAssertEqual(try WireValue.parse(batch.body)["mutations"]?.array?.first?["operation"], .string("delete"))
        let local = try await open().snapshot()
        XCTAssertEqual(local.pending, [task.key])
        for (key, row) in before.state.records {
            var fields = try XCTUnwrap(row.payload.object)
            if ["A-root", "A-comment", "A-file"].contains(key.id) {
                XCTAssertTrue(local.records[key]?.deleted == true, key.id)
                continue
            }
            if ["A-history", "A-clock"].contains(key.id) { fields["taskId"] = .null }
            if key.id == "A-level1" { fields["parentId"] = .null }
            XCTAssertEqual(try local.records[key]?.payload.encoded(), try WireValue.object(fields).encoded(), key.id)
        }
        let child = try XCTUnwrap(local.records.values.first { $0.key.id == "A-level1" })
        try await replica.changeTask(child, generation: local.generation, change: .pin(true))
        let replay = try await open().prepare()
        XCTAssertEqual(replay.body, batch.body)
        let conflict = WireValue.object(["status": .string("conflict"), "mutationId": .string(batch.ids[0]), "current": .null])
        _ = try await replica.apply(response(batch, results: [conflict], groups: [], through: local.sequence, more: false), to: batch)
        let after = try await open().snapshot()
        XCTAssertTrue(after.pending.isEmpty)
        XCTAssertEqual(after.drafts, 2)
        for (key, old) in before.state.records {
            XCTAssertEqual(try after.records[key]?.payload.encoded(), try old.payload.encoded())
        }
    }

    func testTrashIncludesHiddenAndArchivedListsButProtectsLinkedTasks() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            var image = try XCTUnwrap(images.first { $0["entityId"] == .string("A-trash") }?.object)
            var fields = try XCTUnwrap(image["payload"]?.object)
            for project in ["A-hidden", "A-archive"] {
                image["entityId"] = .string("removed-" + project)
                fields["projectId"] = .string(project)
                image["payload"] = .object(fields)
                images.append(.object(image))
            }
            let series = try XCTUnwrap(images.first { $0["entityId"] == .string("A-evening") })
            let linked = try XCTUnwrap(series["payload"]?["linkedTaskId"])
            let i = try XCTUnwrap(images.firstIndex { $0["entityId"] == linked && $0["kind"] == .string("task") })
            var related = try XCTUnwrap(images[i].object)
            var payload = try XCTUnwrap(related["payload"]?.object)
            payload["lifecycle"] = .string("trash")
            related["payload"] = .object(payload)
            images[i] = .object(related)
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let before = try await defaultsWorkspace(replica)
        let rows = try XCTUnwrap(PersonalLists(before).history?.trash)
        XCTAssertEqual(rows.count, 4)
        let linked = try XCTUnwrap(rows.first { !$0.id.hasPrefix("removed-") && $0.id != "A-trash" }?.record)
        XCTAssertFalse(before.canManageTrash(linked))
        XCTAssertThrowsError(try PersonalTaskLifecycle(linked, action: .purge, in: before))
        let archived = try XCTUnwrap(rows.first { $0.id == "removed-A-archive" }?.record)
        let invalid = try PersonalTaskLifecycle(archived, action: .restore("A-archive"), in: before)
        do { try await replica.changeLifecycle(invalid); XCTFail() } catch PersonalTaskMove.Issue.missingList {}
        let restore = try PersonalTaskLifecycle(archived, action: .restore(before.inbox), in: before)
        try await replica.changeLifecycle(restore)
        let after = try await defaultsWorkspace(open())
        XCTAssertEqual(after.state.pending, [archived.key])
        XCTAssertEqual(after.state.records[archived.key]?.projectID, before.inbox)
        XCTAssertEqual(PersonalLists(after).history?.count(.trash), 3)
    }

    func testTrashPurgeRejectsChangedChildrenAndOversizedEffects() async throws {
        for count in [1, 64] {
            let replica = try open(account: UUID())
            let input = try page { page in
                var images = try XCTUnwrap(page["entities"]?.array)
                var item = try XCTUnwrap(images.first { $0["entityId"] == .string("A-Inbox") }?.object)
                var payload = try XCTUnwrap(item["payload"]?.object)
                payload["parentId"] = .string("A-trash")
                item["payload"] = .object(payload)
                for i in 0..<count {
                    item["entityId"] = .string("child-\(i)")
                    images.append(.object(item))
                }
                page["entities"] = .array(images)
            }
            try await replica.stage(input, schema: 3)
            let before = try await defaultsWorkspace(replica)
            let task = try XCTUnwrap(before.state.records.values.first { $0.key.id == "A-trash" })
            if count > 63 {
                XCTAssertThrowsError(try PersonalTaskLifecycle(task, action: .purge, in: before)) {
                    XCTAssertEqual($0 as? PersonalTaskLifecycle.Issue, .tooManyRelated)
                }
                continue
            }
            let purge = try PersonalTaskLifecycle(task, action: .purge, in: before)
            let child = try XCTUnwrap(before.state.records.values.first { $0.key.id == "child-0" })
            try await replica.changeTask(child, generation: before.state.generation, change: .pin(true))
            do { try await replica.changeLifecycle(purge); XCTFail() } catch PersonalTaskLifecycle.Issue.changedRelated {}
            let after = try await replica.snapshot()
            XCTAssertEqual(after.pending, [child.key])
            XCTAssertTrue(after.records[task.key]?.isTrashed == true)
        }
    }

    func testTaskMovePredictsTheBranchAndParksEditsOnRejectedMove() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await replica.snapshot()
        let row = try XCTUnwrap(before.records.values.first { $0.key.id == "A-level1" })
        let move = PersonalTaskMove(row, project: "A-empty", section: nil)
        let changed = try await replica.moveTask(move, generation: before.generation)
        XCTAssertTrue(changed)
        let local = try await open().snapshot()
        XCTAssertEqual(local.pending, [row.key])
        for (key, old) in before.records {
            var expected = old.payload
            if key.id.hasPrefix("A-level"), var fields = expected.object {
                fields["projectId"] = .string("A-empty")
                fields["columnId"] = .null
                if key == row.key { fields["parentId"] = .null }
                expected = .object(fields)
            }
            XCTAssertEqual(try local.records[key]?.payload.encoded(), try expected.encoded(), key.id)
        }
        let batch = try await replica.prepare()
        XCTAssertEqual(batch.ids.count, 1)
        let child = try XCTUnwrap(local.records.values.first { $0.key.id == "A-level3" })
        try await replica.changeTask(child, generation: before.generation, change: .pin(true))
        let replay = try await open().prepare()
        XCTAssertEqual(replay.body, batch.body)
        let conflict = WireValue.object(["status": .string("conflict"), "mutationId": .string(batch.ids[0]), "current": .null])
        let data = try response(batch, results: [conflict], groups: [], through: before.sequence, more: false)
        _ = try await replica.apply(data, to: batch)
        let after = try await open().snapshot()
        XCTAssertTrue(after.pending.isEmpty)
        XCTAssertEqual(after.drafts, 2)
        for (key, old) in before.records {
            XCTAssertEqual(try after.records[key]?.payload.encoded(), try old.payload.encoded())
        }
    }

    func testSectionMoveKeepsParentWhenUnchangedAndQueuesDependentDescendantsOtherwise() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await replica.snapshot()
        let task = try XCTUnwrap(before.records.values.first { $0.key.id == "A-level1" })
        let unchanged = PersonalTaskMove(task, project: "A-board", section: "A-column")
        let same = try await replica.moveTask(unchanged, generation: before.generation)
        XCTAssertFalse(same)
        let step = try await replica.snapshot()
        XCTAssertTrue(step.pending.isEmpty)
        XCTAssertEqual(step.records[task.key]?.payload["parentId"], .string("A-root"))
        let move = PersonalTaskMove(task, project: "A-board", section: nil)
        let changed = try await replica.moveTask(move, generation: before.generation)
        XCTAssertTrue(changed)
        let local = try await open().snapshot()
        XCTAssertEqual(local.pending.count, 4)
        XCTAssertEqual(local.records[task.key]?.payload["parentId"], .null)
        let batch = try await replica.prepare()
        let changes = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(changes.map { $0["entityId"]?.string }, (1...4).map { "A-level" + String($0) })
        for (i, request) in changes.enumerated() {
            XCTAssertEqual(request["payload"]?["columnId"], .null)
            XCTAssertEqual(request["payload"]?["parentId"], i == 0 ? .null : .string("A-level" + String(i)))
            XCTAssertEqual(request["dependsOn"], .array(i == 0 ? [] : [.string(batch.ids[0])]))
        }
        do { _ = try await replica.moveTask(unchanged, generation: before.generation); XCTFail() }
        catch ReplicaError.staleRecord {}
        let failed = batch.ids.enumerated().map { index, id in
            index == 0 ? WireValue.object(["status": .string("conflict"), "mutationId": .string(id), "current": .null])
                : .object(["status": .string("rejected"), "mutationId": .string(id), "error": .object([
                    "code": .string("dependency_failed"), "message": .string("dependency failed.")])])
        }
        let data = try response(batch, results: failed, groups: [], through: before.sequence, more: false)
        _ = try await replica.apply(data, to: batch)
        let restored = try await open().snapshot()
        XCTAssertEqual(restored.drafts, 4)
        XCTAssertTrue(restored.pending.isEmpty)
        for (key, old) in before.records { XCTAssertEqual(restored.records[key]?.payload, old.payload) }
    }

    func testTaskMoveRejectsStaleAndForeignSectionsAndOversizedBranch() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            var child = try XCTUnwrap(images.first { $0["entityId"] == .string("A-level1") }?.object)
            for i in 1...60 {
                child["entityId"] = .string("more-\(i)")
                images.append(.object(child))
            }
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let state = try await replica.snapshot()
        let root = try XCTUnwrap(state.records.values.first { $0.key.id == "A-root" })
        let move = PersonalTaskMove(root, project: "A-empty", section: nil)
        do { _ = try await replica.moveTask(move, generation: "stale"); XCTFail() }
        catch ReplicaError.staleRequest {}
        for (project, section, issue) in [("A-archive", nil, PersonalTaskMove.Issue.missingList),
                                          ("missing", nil, .missingList), ("A-empty", "A-column", .missingSection),
                                          ("A-board", "missing", .missingSection), ("A-empty", nil, .tooManyRelated)] {
            let action = PersonalTaskMove(root, project: project, section: section)
            do { _ = try await replica.moveTask(action, generation: state.generation); XCTFail() }
            catch let error as PersonalTaskMove.Issue { XCTAssertEqual(error, issue) }
        }
        for id in ["A-journal", "A-trash", "A-column", "A-board"] {
            let item = try XCTUnwrap(state.records.values.first { $0.key.id == id })
            let action = PersonalTaskMove(item, project: "A-empty", section: nil)
            do { _ = try await replica.moveTask(action, generation: state.generation); XCTFail(id) }
            catch ReplicaError.staleRecord {}
        }
        let stable = try await replica.snapshot()
        XCTAssertTrue(stable.pending.isEmpty)
        XCTAssertEqual(stable.drafts, 0)
    }

    func testProgressAndPriorityPreserveChecklistSourceAndOpenStatusAcrossReplay() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let root = try XCTUnwrap(state.records.values.first { $0.key.id == "A-root" })
        XCTAssertFalse(root.supportsDescriptionEdit)
        XCTAssertEqual(root.payload["checklist"]?.array?.map { $0["completed"] }, [.bool(true), .bool(false)])
        XCTAssertEqual(root.taskProgress, 0)
        XCTAssertNil(root.visibleProgress)
        try await replica.changeTask(root, generation: state.generation, change: .properties(pinned: true, progress: "040"))
        let head = try await replica.prepare()
        var expected = try XCTUnwrap(root.payload.object)
        expected["progress"] = .integer(40)
        expected["pinned"] = .bool(true)
        for level in [CapturePriority.high, .low, .none, .medium] {
            let previous = try await replica.snapshot()
            let current = try XCTUnwrap(previous.records[root.key])
            XCTAssertEqual(current.visibleProgress, 40)
            XCTAssertTrue(current.taskPinned)
            try await replica.changeTask(current, generation: state.generation, change: .priority(level))
            let next = try await open().snapshot()
            expected["priority"] = .integer(level.rawValue)
            XCTAssertEqual(try next.records[root.key]?.payload.encoded(), try WireValue.object(expected).encoded())
        }
        let latest = try await replica.snapshot()
        let current = try XCTUnwrap(latest.records[root.key])
        try await replica.changeTask(current, generation: state.generation, change: .properties(pinned: false, progress: "100"))
        let restarted = try open()
        let replay = try await restarted.prepare()
        XCTAssertEqual(replay.body, head.body)
        let saved = try await restarted.snapshot()
        let full = try XCTUnwrap(saved.records[root.key])
        XCTAssertEqual(full.visibleProgress, 100)
        XCTAssertFalse(full.isClosed)
        XCTAssertFalse(full.taskPinned)
        let undo = try await restarted.toggleCompletion(full, generation: state.generation)
        let after = try await restarted.snapshot()
        let closed = try XCTUnwrap(after.records[root.key])
        XCTAssertNil(closed.visibleProgress)
        XCTAssertEqual(closed.taskProgress, 100)
        try await restarted.undoCompletion(undo)
        let restored = try await restarted.snapshot()
        XCTAssertEqual(try restored.records[root.key]?.payload.encoded(), try full.payload.encoded())
        for (key, original) in state.records where key != root.key {
            XCTAssertEqual(try restored.records[key]?.payload.encoded(), try original.payload.encoded())
        }
    }

    func testProgressRejectionIsAtomicAndStalePropertiesNeverOverrideAnotherEdit() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let task = try XCTUnwrap(state.records.values.first { $0.key.id == "A-Inbox" })
        for text: String? in [nil, "", "-1", "+1", " 3", "5 ", "00.1", "1e2", "10%", "101", "999", "0000", "５０", "٥"] {
            do {
                try await replica.changeTask(task, generation: state.generation, change: .properties(pinned: true, progress: text))
                XCTFail("Accepted invalid progress")
            } catch PersonalTaskChange.Issue.invalidProgress {}
        }
        for id in ["A-journal", "A-trash", "A-note", "A-board", "A-column"] {
            let other = try XCTUnwrap(state.records.values.first { $0.key.id == id })
            for change in [PersonalTaskChange.priority(.high), .properties(pinned: true, progress: "40")] {
                do { try await replica.changeTask(other, generation: state.generation, change: change); XCTFail(id) }
                catch ReplicaError.staleRecord {}
            }
        }
        do { try await replica.changeTask(task, generation: "old", change: .pin(true)); XCTFail() }
        catch ReplicaError.staleRecord {}
        try await replica.changeTask(task, generation: state.generation, change: .properties(pinned: false, progress: "0"))
        let untouched = try await replica.snapshot()
        XCTAssertTrue(untouched.pending.isEmpty)
        XCTAssertEqual(try untouched.records[task.key]?.payload.encoded(), try task.payload.encoded())
        try await replica.changeTask(task, generation: state.generation, change: .priority(.high))
        do {
            try await replica.changeTask(task, generation: state.generation, change: .properties(pinned: true, progress: "80"))
            XCTFail("Stale properties overwrote priority")
        } catch ReplicaError.staleRecord {}
        let note = try XCTUnwrap(state.records.values.first { $0.key.id == "A-note" })
        try await replica.changeTask(note, generation: state.generation, change: .properties(pinned: true, progress: nil))
        let after = try await open().snapshot()
        let latest = try XCTUnwrap(after.records[task.key])
        XCTAssertEqual(latest.priority, .high)
        XCTAssertFalse(latest.taskPinned)
        XCTAssertNil(latest.visibleProgress)
        XCTAssertNil(after.records[note.key]?.taskProgress)
        var pinned = try XCTUnwrap(note.payload.object)
        pinned["pinned"] = .bool(true)
        XCTAssertEqual(try after.records[note.key]?.payload.encoded(), try WireValue.object(pinned).encoded())
        XCTAssertEqual(after.drafts, 0)
    }

    func testAbandonSwitchCompleteAndUndoUseExactImages() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let root = try XCTUnwrap(state.records.values.first { $0.key.id == "A-root" })
        let generation = state.generation
        let now = Date(timeIntervalSince1970: 1_767_225_600)
        let abandoned = try await replica.toggleCompletion(root, generation: generation, action: .abandon)
        XCTAssertEqual(abandoned.outcome, .abandoned)
        XCTAssertFalse(abandoned.completed)
        var expected = try XCTUnwrap(root.payload.object)
        expected["status"] = .string("abandoned")
        XCTAssertEqual(try abandoned.after.encoded(), try WireValue.object(expected).encoded())
        let restored = try await open().snapshot()
        let current = try XCTUnwrap(restored.records[root.key])
        XCTAssertTrue(current.isAbandoned)
        let unchanged = try await replica.toggleCompletion(current, generation: generation, action: .abandon)
        XCTAssertEqual(unchanged.outcome, .unchanged)
        let switched = try await replica.toggleCompletion(current, generation: generation, now: now, action: .complete)
        XCTAssertEqual(switched.outcome, .completed)
        expected["status"] = .string("completed")
        expected["completedAt"] = .string("2026-01-01T00:00:00Z")
        XCTAssertEqual(try switched.after.encoded(), try WireValue.object(expected).encoded())
        let closed = try await open().snapshot()
        let completed = try XCTUnwrap(closed.records[root.key])
        let repeated = try await replica.toggleCompletion(completed, generation: generation, action: .complete)
        XCTAssertEqual(repeated.outcome, .unchanged)
        XCTAssertTrue(repeated.matches(completed))
        let reverse = try await replica.toggleCompletion(completed, generation: generation, action: .abandon)
        XCTAssertTrue(reverse.matches(current))
        try await replica.undoCompletion(reverse)
        try await replica.undoCompletion(switched)
        try await replica.undoCompletion(abandoned)
        let after = try await open().snapshot()
        XCTAssertEqual(try after.records[root.key]?.payload.encoded(), try root.payload.encoded())
        let offline = try await replica.prepare()
        let frozen = try await open().prepare()
        XCTAssertEqual(offline.body, frozen.body)
        XCTAssertEqual(offline.ids.count, 1)
    }

    func testCompletionDayReplacesOnlyLocalDateAndRejectsFutureStaleAndOpen() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let original = try XCTUnwrap(state.records.values.first { $0.key.id == "A-completed" })
        let active = try XCTUnwrap(state.records.values.first { $0.key.id == "A-Inbox" })
        let generation = state.generation
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-10T00:10:00Z"))
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let originalDay = try XCTUnwrap(AccountDay("2026-03-02"))
        let target = try XCTUnwrap(AccountDay("2026-03-09"))
        let tomorrow = try XCTUnwrap(AccountDay("2026-03-10"))
        func correct(_ task: AccountRecord, day: AccountDay) async throws -> PersonalTaskCompletion {
            try await replica.toggleCompletion(task, generation: generation, now: now, action: .correct(day), zone: zone)
        }
        let same = try await correct(original, day: originalDay)
        XCTAssertEqual(same.outcome, .unchanged)
        do { _ = try await correct(original, day: tomorrow); XCTFail() }
        catch PersonalTaskCompletion.Issue.futureDay {}
        do { _ = try await correct(active, day: target); XCTFail() }
        catch ReplicaError.staleRecord {}
        let stable = try await replica.snapshot()
        XCTAssertTrue(stable.pending.isEmpty)
        let change = try await correct(original, day: target)
        XCTAssertEqual(change.outcome, .corrected)
        var expected = try XCTUnwrap(original.payload.object)
        expected["completedAt"] = .string("2026-03-09T13:00:00Z")
        XCTAssertEqual(try change.after.encoded(), try WireValue.object(expected).encoded())
        let restored = try await open().snapshot()
        XCTAssertTrue(change.matches(try XCTUnwrap(restored.records[original.key])))
        do { _ = try await correct(original, day: target); XCTFail() }
        catch ReplicaError.staleRecord {}
        try await replica.undoCompletion(change)
        let final = try await open().snapshot()
        XCTAssertEqual(try final.records[original.key]?.payload.encoded(), try original.payload.encoded())
    }

    func testCompletionDayResolvesGapOverlapMidnightAndSkippedDay() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let root = try XCTUnwrap(state.records.values.first { $0.key.id == "A-root" })
        func shift(_ timestamp: String, _ date: String, in name: String) async throws -> WireValue? {
            let time = try XCTUnwrap(ISO8601DateFormatter().date(from: timestamp))
            let zone = try XCTUnwrap(TimeZone(identifier: name))
            let completed = try await replica.toggleCompletion(root, generation: state.generation, now: time)
            let updated = try await replica.snapshot()
            let item = try XCTUnwrap(updated.records[root.key])
            try await replica.undoCompletion(completed)
            let target = try XCTUnwrap(AccountDay(date))
            let change = try PersonalTaskCompletion(item, generation: state.generation, now: .distantFuture,
                                                    action: .correct(target), zone: zone)
            return change.after["completedAt"]
        }
        let gap = try await shift("2026-03-07T07:30:12Z", "2026-03-08", in: "America/New_York")
        XCTAssertEqual(gap, .string("2026-03-08T07:30:12Z"))
        let overlap = try await shift("2026-11-02T06:35:29Z", "2026-11-01", in: "America/New_York")
        XCTAssertEqual(overlap, .string("2026-11-01T05:35:29Z"))
        let crossing = try await shift("2026-02-28T22:15:21Z", "2024-02-29", in: "Europe/Moscow")
        XCTAssertEqual(crossing, .string("2024-02-28T22:15:21Z"))
        do { _ = try await shift("2011-12-29T20:30:17Z", "2011-12-30", in: "Pacific/Apia"); XCTFail() }
        catch PersonalTaskCompletion.Issue.missingDay {}
    }

    func testCompletionAndUndoQueueInOrderAndRestoreTheOriginalSource() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            var image = try XCTUnwrap(images.first { $0["entityId"] == .string("A-slot0") }?.object)
            var fields = try XCTUnwrap(image["payload"]?.object)
            fields["reminders"] = .array([.object([
                "id": .string("alarm"), "anchor": .string("start"), "offsetMinutes": .integer(-5),
                "snooze": .object(["occurrence": .string(digest("alarm")), "fireAt": .string("2026-03-02T14:00:00Z")])
            ])])
            image["payload"] = .object(fields)
            image["entityId"] = .string("snoozed")
            images.append(.object(image))
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let before = try await defaultsWorkspace(replica)
        let original = try XCTUnwrap(before.state.records.values.first { $0.key.id == "A-root" })
        let snoozed = try XCTUnwrap(before.state.records.values.first { $0.key.id == "snoozed" })
        let now = Date(timeIntervalSince1970: 1_767_225_600)
        let revoke = try await replica.toggleCompletion(original, generation: before.state.generation, now: now)
        let clear = try await replica.toggleCompletion(snoozed, generation: before.state.generation, now: now)
        let frozen = try await replica.prepare()
        let middle = try await defaultsWorkspace(open())
        let done = try XCTUnwrap(middle.state.records[original.key])
        XCTAssertTrue(revoke.matches(done))
        XCTAssertTrue(done.isCompleted)
        var expected = try XCTUnwrap(original.payload.object)
        expected["status"] = .string("completed")
        expected["completedAt"] = .string("2026-01-01T00:00:00Z")
        XCTAssertEqual(try done.payload.encoded(), try WireValue.object(expected).encoded())
        let board = try XCTUnwrap(PersonalLists(middle).boards["A-board"])
        XCTAssertTrue(board.lanes[0].cards.contains { $0.id == original.key.id })
        XCTAssertFalse(board.showingCompleted(false).lanes[0].cards.contains { $0.id == original.key.id })
        let reminder = try XCTUnwrap(middle.state.records[snoozed.key]?.payload["reminders"]?.array?.first)
        XCTAssertNil(reminder["snooze"])
        XCTAssertEqual(reminder["offsetMinutes"], .integer(-5))
        try await replica.undoCompletion(revoke)
        try await replica.undoCompletion(clear)
        let replay = try await open().prepare()
        XCTAssertEqual(replay.body, frozen.body)
        let restored = try await open().snapshot()
        for (key, initial) in before.state.records {
            XCTAssertEqual(try restored.records[key]?.payload.encoded(), try initial.payload.encoded(), key.id)
        }
        do { try await replica.undoCompletion(revoke); XCTFail("Undo ran twice") }
        catch ReplicaError.staleRecord {}
    }

    func testCompletionRejectsIneligibleAndStaleTargetsAndUndoAfterRetitle() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        for id in ["A-journal", "A-trash", "A-note", "A-board", "A-column"] {
            let item = try XCTUnwrap(state.records.values.first { $0.key.id == id })
            do { _ = try await replica.toggleCompletion(item, generation: state.generation); XCTFail(id) }
            catch ReplicaError.staleRecord {}
        }
        let task = try XCTUnwrap(state.records.values.first { $0.key.id == "A-completed" })
        do { _ = try await replica.toggleCompletion(task, generation: "old"); XCTFail() }
        catch ReplicaError.staleRecord {}
        let undo = try await replica.toggleCompletion(task, generation: state.generation)
        XCTAssertFalse(undo.completed)
        do { _ = try await replica.toggleCompletion(task, generation: state.generation); XCTFail() }
        catch ReplicaError.staleRecord {}
        let reopened = try await replica.snapshot()
        let current = try XCTUnwrap(reopened.records[task.key])
        XCTAssertEqual(current.payload["completedAt"], .null)
        XCTAssertFalse(current.isClosed)
        try await replica.saveTaskTitle(current, generation: state.generation, title: "Later change")
        do { try await replica.undoCompletion(undo); XCTFail() }
        catch ReplicaError.staleRecord {}
        let kept = try await open().snapshot()
        XCTAssertEqual(kept.records[task.key]?.title, "Later change")
        XCTAssertEqual(kept.pending, [task.key])
        XCTAssertEqual(kept.drafts, 0)
    }

    func testScopedOrderRetainsHiddenRanksAndResetsWithoutChangingTasks() async throws {
        let replica = try open()
        try await replica.stage(sortedSections(), schema: 3)
        let state = try await replica.snapshot()
        let lists = sectionLists(state, replica)
        let order = try XCTUnwrap(lists.orders["A-board"])
        let rows = lists.rows(in: "A-board", folded: ["A-root"])
        let root = try XCTUnwrap(rows.first { $0.id == "A-root" })
        let peer = try XCTUnwrap(rows.first { $0.id == "A-slot0" })
        var draft = try XCTUnwrap(PersonalViewOrderDraft(order, rows: [root, peer]))
        draft.move(root.id, up: true)
        XCTAssertNil(try draft.change(in: state))
        draft.move(peer.id, up: true)
        XCTAssertEqual(draft.sort, .manual)
        XCTAssertFalse(draft.descending)
        let key = try XCTUnwrap(order.original?.key)
        try await replica.saveViewOrder(draft)
        let after = try await open().snapshot()
        XCTAssertEqual(after.records[key]?.payload["manualOrder"], .array([.string(peer.id), .string("A-note"), .string(root.id)]))
        XCTAssertThrowsError(try draft.change(in: after))
        let updated = try XCTUnwrap(sectionLists(after, replica).orders["A-board"])
        var reset = try XCTUnwrap(PersonalViewOrderDraft(updated, rows: rows))
        reset.descending = true
        reset.reset()
        XCTAssertEqual(reset.group, .none)
        XCTAssertFalse(reset.descending)
        try await replica.saveViewOrder(reset)
        let result = try await open().snapshot()
        XCTAssertEqual(result.records[key]?.payload["manualOrder"], .array([]))
        XCTAssertEqual(result.records[key]?.payload["groupBy"], .string("none"))
        XCTAssertEqual(result.records[key]?.payload["orderBy"], .string("default"))
        for (id, image) in state.records where id != key {
            XCTAssertEqual(try result.records[id]?.payload.encoded(), try image.payload.encoded(), id.id)
        }
    }

    func testScopedOrderRejectsForeignRowsChangedListsAndUnsupportedGrouping() async throws {
        let replica = try open()
        try await replica.stage(sortedSections(), schema: 3)
        let state = try await replica.snapshot()
        let lists = sectionLists(state, replica)
        let project = try XCTUnwrap(lists.orders["A-board"])
        let other = try XCTUnwrap(lists.rows(in: replica.inbox, folded: []).first { $0.id == "A-Inbox" })
        let task = try XCTUnwrap(lists.rows(in: "A-board", folded: []).first)
        for rows in [[task, other], [task, task]] {
            var draft = try XCTUnwrap(PersonalViewOrderDraft(project, rows: rows))
            draft.move(task.id, up: false)
            XCTAssertThrowsError(try draft.change(in: state))
        }
        var draft = try XCTUnwrap(PersonalViewOrderDraft(project, rows: [task]))
        draft.choose(.sort(.priority))
        XCTAssertTrue(draft.descending)
        let withoutList = ReplicaSnapshot(generation: state.generation, sequence: state.sequence, schema: 3, paused: false,
                                          records: state.records.filter { $0.key != project.project.key }, pending: [], drafts: 0)
        XCTAssertThrowsError(try draft.change(in: withoutList))
        var smart = PersonalViewOrderDraft(try XCTUnwrap(lists.smartOrders[.tasks(.today)]), rows: [])
        smart.group = .section
        XCTAssertThrowsError(try smart.change(in: state))
        let all = PersonalSmartRoute.tasks(.all)
        let rows = lists.rows(all, includingCompleted: true)
        XCTAssertTrue(rows.contains { $0.record.occurrence?.linked == false })
        var generated = PersonalViewOrderDraft(try XCTUnwrap(lists.smartOrders[all]), rows: rows)
        generated.move(try XCTUnwrap(rows.first?.id), up: false)
        XCTAssertThrowsError(try generated.change(in: state)) { error in
            XCTAssertEqual(error as? PersonalViewOrderDraft.Issue, .generatedOccurrence)
        }
        let untouched = try await replica.snapshot()
        XCTAssertTrue(untouched.pending.isEmpty)
    }

    func testScopedOrderUsesScheduleZoneForGroupAndKeepsMissingDatesLast() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            for i in images.indices {
                var image = try XCTUnwrap(images[i].object)
                guard image["entityId"] == .string("A-Inbox") else { continue }
                var undated = image
                undated["entityId"] = .string("O-undated")
                images.append(.object(undated))
                var fields = try XCTUnwrap(image["payload"]?.object)
                fields["schedule"] = .object(["mode": .string("instant"), "start": .null,
                    "due": .string("2026-03-03T01:30:00Z"), "timeZone": .string("America/New_York")])
                image["payload"] = .object(fields)
                images[i] = .object(image)
            }
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let owner = try await defaultsWorkspace(replica)
        let route = PersonalSmartRoute.tasks(.all)
        let lists = PersonalLists(owner, clock: AccountClock(zone: .gmt))
        let original = try XCTUnwrap(lists.smartOrders[route])
        var draft = PersonalViewOrderDraft(original, rows: lists.rows(route, includingCompleted: true))
        draft.sort = .due
        draft.descending = true
        draft.group = .due
        try await replica.saveViewOrder(draft)
        let reopened = try await defaultsWorkspace(open())
        let after = PersonalLists(reopened, clock: AccountClock(zone: .gmt))
        let groups = after.headings(route, includingCompleted: true)
        XCTAssertEqual(groups.last?.id, .due(nil))
        XCTAssertEqual(groups.first { $0.rows.contains { $0.id == "A-Inbox" } }?.id, .due(AccountDay("2026-03-02")))
        XCTAssertEqual(groups.flatMap(\.rows).map(\.id), after.rows(route, includingCompleted: true).map(\.id))
        XCTAssertEqual(after.smartOrders[.tasks(.today)]?.group, PersonalListOrder.Group.none)
        let inbox = try XCTUnwrap(after.orders[replica.inbox])
        var project = try XCTUnwrap(PersonalViewOrderDraft(inbox, rows: []))
        project.sort = .due
        project.descending = true
        try await replica.saveViewOrder(project)
        let final = try await defaultsWorkspace(open())
        let rows = PersonalLists(final).rows(in: replica.inbox, folded: [])
        XCTAssertEqual(rows.last?.id, "O-undated")
        XCTAssertEqual(rows.last?.record.payload["schedule"], .null)
        XCTAssertEqual(final.state.records[original.key]?.payload, reopened.state.records[original.key]?.payload)
    }

    func testSmartViewOrderKeepsHiddenManualRanksAndRejectsStaleSettings() async throws {
        let replica = try open()
        let key = try PersonalSmartRoute.closed(.completed).key(replica.profile)
        XCTAssertEqual(key.id, digest("completed/"))
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            var one = try XCTUnwrap(images.first { $0["entityId"] == .string("A-completed") }?.object)
            var fields = try XCTUnwrap(one["payload"]?.object)
            one["entityId"] = .string("C-next")
            fields["title"] = .string("Anemometer")
            fields["priority"] = .integer(5)
            fields["completedAt"] = .string("2026-03-04T00:00:00Z")
            one["payload"] = .object(fields)
            images.append(.object(one))
            images.append(.object(["entityId": .string(key.id), "kind": .string("viewSort"), "schemaVersion": .integer(3),
                "version": .string("1"), "deleted": .bool(false), "payload": .object([
                    "view": .string("completed"), "targetId": .null, "orderBy": .string("manual"),
                    "direction": .string("ascending"), "groupBy": .string("none"),
                    "manualOrder": .array([.string("A-completed"), .string("hidden"), .string("C-next")])])]))
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let before = try await defaultsWorkspace(replica)
        let projection = PersonalLists(before)
        let order = try XCTUnwrap(projection.smartOrders[.closed(.completed)])
        let rows = projection.rows(order.route, includingCompleted: false, foldedDates: ["2026-03-04"])
        XCTAssertEqual(rows.map(\.id), ["A-completed", "C-next"])
        var draft = PersonalViewOrderDraft(order, rows: rows)
        draft.move("C-next", up: false)
        XCTAssertNil(try draft.change(in: before.state))
        draft.move("C-next", up: true)
        XCTAssertEqual(draft.sort, .manual)
        XCTAssertEqual(draft.rows.map(\.id), ["C-next", "A-completed"])
        let expected = WireValue.array([.string("C-next"), .string("hidden"), .string("A-completed")])
        XCTAssertEqual(try draft.change(in: before.state)?["manualOrder"], expected)
        try await replica.saveViewOrder(draft)
        let next = try await defaultsWorkspace(open())
        XCTAssertEqual(next.state.pending, [key])
        XCTAssertEqual(next.state.records[key]?.payload["manualOrder"], expected)
        XCTAssertEqual(PersonalLists(next).rows(order.route, includingCompleted: true).map(\.id), ["C-next", "A-completed"])
        for (id, prior) in before.state.records where id != key {
            XCTAssertEqual(next.state.records[id]?.payload, prior.payload)
        }
        draft.reset()
        do { try await replica.saveViewOrder(draft); XCTFail() } catch ReplicaError.staleRecord {}
        let after = try XCTUnwrap(PersonalLists(next).smartOrders[order.route])
        var reset = PersonalViewOrderDraft(after, rows: draft.rows)
        reset.reset()
        XCTAssertEqual(try reset.change(in: next.state)?["manualOrder"], .array([]))
        XCTAssertEqual(try reset.change(in: next.state)?["orderBy"], .string("default"))
    }

    func testSmartOrderSortsPriorityTitleTagsDueAndListsWithoutChangingProjectRows() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        var owner = try await defaultsWorkspace(replica)
        owner.supportsListPresentation = true
        let route = PersonalSmartRoute.tasks(.all)
        let original = PersonalLists(owner)
        let project = original.rows(in: "A-board", folded: []).map(\.id)
        for sort in [PersonalSmartOrder.Sort.priority, .title, .tag, .due, .project] {
            let source = PersonalLists(owner)
            let order = try XCTUnwrap(source.smartOrders[route])
            var draft = PersonalViewOrderDraft(order, rows: source.rows(route, includingCompleted: true))
            draft.sort = sort
            draft.descending = sort == .priority
            try await replica.saveViewOrder(draft)
            owner = try await defaultsWorkspace(replica)
            owner.supportsListPresentation = true
            let lists = PersonalLists(owner)
            let rows = lists.rows(route, includingCompleted: true)
            XCTAssertEqual(lists.rows(in: "A-board", folded: []).map(\.id), project)
            XCTAssertEqual(lists.smartOrders[route]?.sort, sort)
            XCTAssertEqual(lists.smartOrders[.tasks(.week)]?.sort, .standard)
            switch sort {
            case .priority, .tag: XCTAssertEqual(rows.first?.id, "A-root")
            case .title:
                let titles = rows.compactMap { $0.record.title }
                XCTAssertEqual(titles, titles.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) })
            case .due:
                let scheduled = try XCTUnwrap(rows.firstIndex { $0.id == "A-range" })
                XCTAssertLessThan(try XCTUnwrap(rows.firstIndex { $0.id == "A-slot1" }), scheduled)
                XCTAssertEqual(rows.last?.record.payload["schedule"], .null)
            case .project:
                let names = rows.map { lists.projectsByID[$0.record.projectID ?? ""]?.payload["name"]?.string ?? "" }
                XCTAssertEqual(names, names.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) })
            default: XCTFail()
            }
        }
    }

    func testDatedSmartViewsUseLocalEndpointsAndStableFlatOrder() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            func append(_ id: String, _ mode: String, _ start: String?, _ due: String?, project: String = "A-board",
                        status: String = "open", order: String = "0") throws {
                var image = try XCTUnwrap(images.first { $0["entityId"] == .string("A-Inbox") }?.object)
                var fields = try XCTUnwrap(image["payload"]?.object)
                fields["projectId"] = .string(project)
                fields["sortOrder"] = .string(order)
                fields["status"] = .string(status)
                if status == "completed" { fields["completedAt"] = .string("2026-11-29T08:00:00Z") }
                fields["schedule"] = .object(["mode": .string(mode), "start": start.map(WireValue.string) ?? .null,
                    "due": due.map(WireValue.string) ?? .null, "timeZone": mode == "instant" ? .string("America/New_York") : .null])
                image["entityId"] = .string("S-" + id)
                image["payload"] = .object(fields)
                images.append(.object(image))
            }
            try append("old", "allDay", "2026-11-27", nil)
            try append("closed", "allDay", "2026-11-27", nil, status: "completed")
            try append("midnight", "floating", "2026-11-28T15:00:00", "2026-11-29T00:00:00")
            try append("span", "floating", "2026-11-28T15:00:00", "2026-11-29T00:00:01")
            try append("B", "allDay", nil, "2026-11-29")
            try append("A", "allDay", "2026-11-29", nil)
            try append("Z", "allDay", "2026-11-29", nil, order: "-1")
            try append("ship", "instant", "2026-11-29T22:15:00Z", nil)
            try append("next", "floating", nil, "2026-11-30T00:15:00")
            try append("limit", "allDay", "2026-12-05", nil)
            try append("out", "allDay", "2026-12-06", nil)
            try append("hidden", "allDay", "2026-11-29", nil, project: "A-hidden")
            try append("archive", "allDay", "2026-11-29", nil, project: "A-archive")
            try append("abandoned", "allDay", "2026-11-29", nil, status: "abandoned")
            var defaults = try XCTUnwrap(PersonalListChange.captureDefaults(nil, target: "A-board").object)
            var fields = try XCTUnwrap(defaults["value"]?.object)
            fields["overduePlacement"] = .string("bottom")
            defaults["value"] = .object(fields)
            images.append(.object(["entityId": .string("captureDefaults"), "kind": .string("preference"),
                "schemaVersion": .integer(3), "version": .string("1"), "deleted": .bool(false), "payload": .object(defaults)]))
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let workspace = try await defaultsWorkspace(replica)
        let moscow = try XCTUnwrap(TimeZone(identifier: "Europe/Moscow"))
        let now = try XCTUnwrap(AccountDay("2026-11-29")).utcMidnight.addingTimeInterval(21 * 3600 - 1)
        func snapshot(_ zone: TimeZone, _ at: Date) throws -> PersonalSmartLists {
            try XCTUnwrap(PersonalLists(workspace, clock: AccountClock(zone: zone), now: at).smart)
        }
        func ids(_ smart: PersonalSmartLists, _ view: PersonalSmartView, show: Bool = true) -> [String] {
            let rows = smart.rows(view, includingCompleted: show)
            XCTAssertTrue(rows.allSatisfy { $0.parent == nil && $0.depth == 0 && $0.expanded == nil })
            XCTAssertEqual(smart.count(view), rows.filter { !$0.record.isClosed }.count)
            return rows.map(\.id).filter { $0.hasPrefix("S-") }.map { String($0.dropFirst(2)) }
        }
        let first = try snapshot(moscow, now)
        let current = ["closed", "span", "Z", "A", "B"]
        XCTAssertEqual(ids(first, .today), current + ["old", "midnight"])
        XCTAssertEqual(ids(first, .today, show: false), Array(current.dropFirst()) + ["old", "midnight"])
        XCTAssertEqual(ids(first, .tomorrow), ["next", "ship"])
        XCTAssertEqual(ids(first, .week), current + ["next", "ship", "limit", "old", "midnight"])
        XCTAssertEqual(ids(first, .all), ["closed", "old", "midnight", "span", "Z", "A", "B", "next", "ship", "limit", "out"])
        XCTAssertTrue(first.rows(.all, includingCompleted: true).suffix(1).allSatisfy { $0.record.payload["schedule"] == .null })
        let utc = try snapshot(.gmt, now)
        XCTAssertEqual(ids(utc, .tomorrow), ["next"])
        XCTAssertEqual(ids(utc, .today), current + ["ship", "old", "midnight"])
        let midnight = try snapshot(moscow, now.addingTimeInterval(1))
        XCTAssertEqual(ids(midnight, .tomorrow), [])
        XCTAssertEqual(ids(midnight, .today), ["closed", "next", "ship", "old", "midnight", "span", "Z", "A", "B"])
        XCTAssertTrue(ids(midnight, .week).contains("out"))
        XCTAssertTrue(workspace.state.pending.isEmpty)
    }

    func testSmartListOrdersInstantsOutsideTheDisplayCalendarWithoutFoldingThemIntoTheLastDay() throws {
        let clock = AccountClock(zone: try XCTUnwrap(TimeZone(secondsFromGMT: 3 * 3600)))
        let last = try XCTUnwrap(AccountDay("9999-12-31"))
        let a = clock.wallSeconds("9999-12-31T22:30:00Z", mode: "instant")
        let b = clock.wallSeconds("9999-12-31T23:15:00Z", mode: "instant")
        XCTAssertEqual(clock.display(a), clock.display(b))
        XCTAssertEqual(clock.display(a).day, last)
        XCTAssertLessThan(a, b)
        XCTAssertFalse(PersonalSmartView.today.includes(a, on: last))
        XCTAssertTrue(PersonalSmartView.tomorrow.includes(a, on: last))
        XCTAssertTrue(PersonalSmartView.week.includes(b, on: last))
        let west = AccountClock(zone: try XCTUnwrap(TimeZone(secondsFromGMT: -5 * 3600)))
        let early = west.wallSeconds("0001-01-01T01:00:00Z", mode: "instant")
        XCTAssertLessThan(early, 0)
        XCTAssertEqual(west.display(early).day, AccountDay("0001-01-01"))
    }

    func testSmartInlineDayPrecedesAccountDefaultAndRespectsClear() throws {
        let today = try XCTUnwrap(AccountDay("2028-02-28"))
        let draft = CaptureDraft("Listen for the buoy")
        XCTAssertNil(PersonalSmartView.all.captureDay(draft, today: today))
        XCTAssertEqual(PersonalSmartView.today.captureDay(draft, today: today), today)
        XCTAssertEqual(PersonalSmartView.week.captureDay(draft, today: today), today)
        XCTAssertEqual(PersonalSmartView.tomorrow.captureDay(draft, today: today)?.value, "2028-02-29")
        for view in PersonalSmartView.allCases {
            XCTAssertNil(view.captureDay(draft.settingDay(nil), today: today))
            XCTAssertEqual(view.captureDay(draft.settingDay(today), today: today), today)
        }
    }

    func testClosedViewsSeparateDatesVisibilityAndUnpagedChildMembership() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            func append(_ name: String, _ id: String, _ changes: [String: WireValue]) throws {
                var image = try XCTUnwrap(images.first { $0["entityId"] == .string(name) }?.object)
                var fields = try XCTUnwrap(image["payload"]?.object)
                fields.merge(changes) { _, value in value }
                image["entityId"] = .string(id)
                image["payload"] = .object(fields)
                images.append(.object(image))
            }
            for i in 0..<7 {
                try append("A-completed", "C-\(i)", ["projectId": .string("A-board"), "parentId": .string("A-root"),
                    "tagIds": .array([.string("A-childTag")]), "completedAt": .string("2026-03-02T22:15:00Z")])
            }
            for id in ["A-hidden", "A-archive"] {
                try append("A-completed", "\(id)-done", ["projectId": .string(id)])
                try append("A-abandoned", "\(id)-cancel", ["projectId": .string(id)])
            }
            try append("A-completed", "trashed", ["lifecycle": .string("trash")])
            try append("A-abandoned", "previous", ["sortOrder": .string("-17")])
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let workspace = try await defaultsWorkspace(replica)
        let zone = try XCTUnwrap(TimeZone(identifier: "Europe/Moscow"))
        let lists = PersonalLists(workspace, clock: AccountClock(zone: zone))
        let history = try XCTUnwrap(lists.history)
        XCTAssertEqual(history.sidebar, [.completed, .abandoned, .trash])
        XCTAssertEqual(history.count(.completed), 8)
        XCTAssertEqual(history.count(.abandoned), 2)
        XCTAssertEqual(history.sections.map(\.id), ["2026-03-03", "2026-03-02"])
        XCTAssertEqual(history.sections.first?.rows.map(\.id), (0..<7).map { "C-\($0)" })
        XCTAssertTrue(history.sections.first?.rows.allSatisfy {
            $0.parent == nil && $0.depth == 0 && $0.expanded == nil && $0.tagSummary == "Spring"
        } == true)
        XCTAssertEqual(history.rows(.completed, folded: ["2026-03-03"]).map(\.id), ["A-completed"])
        XCTAssertEqual(history.rows(.abandoned, folded: ["2026-03-03"]).map(\.id), ["previous", "A-abandoned"])
        XCTAssertEqual(lists.page(in: "A-board", folded: []).limit, 5)
        let utc = try XCTUnwrap(PersonalLists(workspace, clock: AccountClock(zone: .gmt)).history)
        XCTAssertEqual(utc.sections.map(\.id), ["2026-03-02"])
        XCTAssertEqual(utc.sections[0].rows.count, 8)
        XCTAssertFalse(lists.rows(in: workspace.inbox, folded: []).contains { $0.record.isClosed })
    }

    func testClosedViewsTrackOfflineStatusChangesAndAutoVisibility() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let session = try await defaultsWorkspace(replica)
        let task = try XCTUnwrap(session.state.records.values.first { $0.key.id == "A-abandoned" })
        let change = try await replica.toggleCompletion(task, generation: session.state.generation, action: .complete)
        let next = try await defaultsWorkspace(open())
        let history = try XCTUnwrap(PersonalLists(next).history)
        XCTAssertEqual(history.sidebar, [.completed, .trash])
        XCTAssertEqual(history.count(.completed), 2)
        XCTAssertTrue(history.rows(.completed, folded: []).contains { $0.record.key == task.key })
        XCTAssertTrue(history.abandoned.isEmpty)
        try await replica.undoCompletion(change)
        let restored = try await defaultsWorkspace(open())
        XCTAssertEqual(PersonalLists(restored).history?.abandoned.map(\.id), ["A-abandoned"])
        XCTAssertEqual(PersonalLists(restored).history?.count(.completed), 1)
    }

    func testSidebarCountsCanExcludeNotesWithoutFilteringTasksOrHistory() async throws {
        let replica = try open()
        let data = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            var note = try XCTUnwrap(images.first { $0["entityId"] == .string("A-note") }?.object)
            var fields = try XCTUnwrap(note["payload"]?.object)
            fields["lifecycle"] = .string("trash")
            note["entityId"] = .string("trashed-note")
            note["payload"] = .object(fields)
            images.append(.object(note))
            page["entities"] = .array(images)
        }
        try await replica.stage(data, schema: 3)
        let lists = PersonalLists(try await defaultsWorkspace(replica))
        let project = try XCTUnwrap(lists.entries.first { $0.id == "A-board" })
        XCTAssertGreaterThan(project.count, project.taskCount)
        let smart = try XCTUnwrap(lists.smart)
        let open = smart.rows(.all, includingCompleted: false)
        XCTAssertTrue(open.contains { $0.id == "A-note" })
        XCTAssertEqual(smart.count(.all, includingNotes: false), open.count { !$0.isNote })
        XCTAssertEqual(smart.count(.all), open.count)
        let history = try XCTUnwrap(lists.history)
        XCTAssertEqual(history.count(.trash, includingNotes: false), history.trash.count { !$0.isNote })
        XCTAssertGreaterThan(history.count(.trash), history.count(.trash, includingNotes: false))
        XCTAssertTrue(history.trash.contains { $0.id == "trashed-note" })
    }

    func testCompletedPagesRetainAnOlderSelectionAndKeepOpenRowsSeparate() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            var sample = try XCTUnwrap(images.first { $0["entityId"] == .string("A-completed") }?.object)
            var payload = try XCTUnwrap(sample["payload"]?.object)
            for i in 0..<57 {
                sample["entityId"] = .string("older-\(i)")
                payload["completedAt"] = .string(String(format: "2025-03-04T18:24:%02dZ", i))
                sample["payload"] = .object(payload)
                images.append(.object(sample))
            }
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let workspace = try await defaultsWorkspace(replica)
        let projection = PersonalLists(workspace)
        let open = projection.rows(in: workspace.inbox, folded: [])
        XCTAssertEqual(projection.completedCount(in: workspace.inbox), 58)
        let first = projection.page(in: workspace.inbox, folded: [])
        XCTAssertTrue(first.hasMore)
        XCTAssertEqual(first.completedCount, 5)
        XCTAssertEqual(first.nextID, "older-52")
        XCTAssertEqual(first.rows.map(\.id).prefix(open.count), open.map(\.id)[...])
        XCTAssertEqual(Set(first.rows.suffix(5).map(\.id)), ["A-completed", "older-56", "older-55", "older-54", "older-53"])
        let second = projection.page(in: workspace.inbox, folded: [], limit: 55)
        XCTAssertTrue(second.hasMore)
        XCTAssertEqual(second.completedCount, 55)
        XCTAssertEqual(second.nextID, "older-2")
        XCTAssertEqual(second.rows.count, open.count + 55)
        let selected = projection.page(in: workspace.inbox, folded: [], selected: "older-0")
        XCTAssertFalse(selected.hasMore)
        XCTAssertEqual(selected.limit, 58)
        XCTAssertNil(selected.nextID)
        XCTAssertEqual(selected.completedCount, 58)
        XCTAssertTrue(selected.rows.contains { $0.id == "older-0" })
        XCTAssertFalse(selected.rows.contains { $0.id == "A-abandoned" || $0.id == "A-trash" })
    }

    private func checklistFixture(_ replica: ProfileReplica, body: String? = nil) async throws -> (ReplicaSnapshot, AccountRecord) {
        let data = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let i = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string("A-root") })
            var image = try XCTUnwrap(images[i].object)
            var fields = try XCTUnwrap(image["payload"]?.object)
            if let body { fields["content"] = .string(body) }
            fields["checklistMode"] = .bool(true)
            fields["progress"] = .integer(40)
            fields["checklist"] = .array([
                .object(["id": .string("dated"), "title": .string("🌿Log e\u{301}"), "sortOrder": .string("-7"),
                         "completed": .bool(false), "schedule": .object(["mode": .string("floating"),
                            "start": .string("2027-03-17T15:00:00"), "due": .null, "timeZone": .null])]),
                .object(["id": .string("checked"), "title": .string("Signal"), "completed": .bool(true),
                         "sortOrder": .string("9007199254740993")])
            ])
            image["payload"] = .object(fields)
            images[i] = .object(image)
            page["entities"] = .array(images)
        }
        try await replica.stage(data, schema: 3)
        let state = try await replica.snapshot()
        return (state, try XCTUnwrap(state.records.values.first { $0.key.id == "A-root" }))
    }

    func testChecklistTransferMatchesSystemTextJSONAndGuidVectors() throws {
        // .NET 10 JsonArray.ToJsonString and Guid(byte[]) with all non-null
        // ASCII, a surrogate pair, Cyrillic and a decomposed mark.
        let text = String((1...127).compactMap { UnicodeScalar($0).map(Character.init) }) + "🌿Привет\u{301}"
        let value: WireValue = .array([.array([.string("A-1"), .object(["b": .bool(true), "a": .string(text)])])])
        let source = String(decoding: try value.encoded(forStamp: true), as: UTF8.self)
        XCTAssertEqual(digest(source), "180cacbc2c2529e4b5dc543436dbdd21b9547d4f7d302610f1174a35d30f0e05")
        XCTAssertEqual(try WireValue.parse(Data(source.utf8)), value)
        XCTAssertEqual(PersonalChecklistTransfer.entryID(seed: "76543210-0001-4f34-8fed-000000000123", index: 0),
                       "3929b4bc-cfd8-2094-6799-94a3e960a656")
    }

    private func transferWorkspace(_ replica: ProfileReplica) async throws -> AccountWorkspace {
        try await AccountWorkspace(session: UUID(), profile: replica.profile, email: "qa@example.invalid", inbox: "Inbox_A",
                                   state: replica.snapshot(), profileDirectory: root, supportsChecklistTransfers: true)
    }

    func testChecklistTransferReplaysOneCommandAndParksSuccessorOnConflict() async throws {
        let replica = try open()
        let (state, target) = try await checklistFixture(replica)
        let owner = try await transferWorkspace(replica)
        let branch = try XCTUnwrap(state.records.values.first { $0.key.id == "A-level1" })
        let first = try PersonalChecklistTransfer(roots: [branch], destination: target, anchor: "checked", above: true, in: owner)
        try await replica.transferToChecklist(first)
        let batch = try await replica.prepare()
        let requests = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?["operation"], .string("moveTaskBranchToChecklist"))
        XCTAssertEqual(requests.first?["entityId"], .string(target.key.id))
        XCTAssertEqual(requests.first?["payload"], try first.plan(in: state).request)
        let local = try await open().snapshot()
        let result = try XCTUnwrap(local.records[target.key])
        XCTAssertEqual(local.pending, [target.key])
        XCTAssertEqual(PersonalChecklist(result)?.entries.map(\.title),
                       ["🌿Log e\u{301}", "Level 2", "Level 3", "Level 4", "Level 5", "Signal"])
        XCTAssertEqual(result.content, target.content)
        XCTAssertEqual(result.taskProgress, 40)
        let members = local.records.values.filter { $0.key.id.hasPrefix("A-level") }
        XCTAssertEqual(members.count, 4)
        XCTAssertTrue(members.allSatisfy(\.isTrashed))
        try await replica.changeTask(result, generation: state.generation, change: .priority(.high))
        let retry = try await open().prepare()
        XCTAssertEqual(retry.body, batch.body)
        let conflict = WireValue.object(["status": .string("conflict"), "mutationId": .string(batch.ids[0]), "current": .null])
        let data = try response(batch, results: [conflict], groups: [], through: state.sequence, more: false)
        _ = try await replica.apply(data, to: batch)
        let final = try await open().snapshot()
        XCTAssertTrue(final.pending.isEmpty)
        XCTAssertEqual(final.drafts, 2)
        for (key, old) in state.records {
            XCTAssertEqual(try final.records[key]?.payload.encoded(), try old.payload.encoded())
        }
        let drafts = try await replica.parkedDrafts()
        XCTAssertEqual(try WireValue.parse(Data(drafts[0].savedFields.utf8))["checklistMove"], requests.first?["payload"])
    }

    func testChecklistTransferRejectsMissingCapabilityOverlapSelfAndChangedDescendant() async throws {
        let replica = try open()
        let (state, target) = try await checklistFixture(replica)
        let owner = try await transferWorkspace(replica)
        func row(_ id: String) throws -> AccountRecord { try XCTUnwrap(state.records.values.first { $0.key.id == id }) }
        let source = try row("A-level1")
        let child = try row("A-level2")
        func move(_ selection: [AccountRecord], _ workspace: AccountWorkspace, anchor: String = "dated") throws -> PersonalChecklistTransfer {
            try PersonalChecklistTransfer(roots: selection, destination: target, anchor: anchor, above: false, in: workspace)
        }
        var older = owner
        older.supportsChecklistTransfers = false
        XCTAssertThrowsError(try move([source], older))
        XCTAssertThrowsError(try move([source], owner, anchor: "missing"))
        for selection in [[], [target], [source, child], [source, source], [try row("A-note")], [try row("A-Inbox")]] {
            XCTAssertThrowsError(try move(selection, owner))
        }
        let proposal = try move([source], owner)
        let plan = try proposal.plan(in: state)
        XCTAssertEqual(plan.destination["checklist"]?.array?.prefix(2).compactMap { $0["title"]?.string }, ["🌿Log e\u{301}", "Level 2"])
        try await replica.changeTask(child, generation: state.generation, change: .priority(.high))
        do {
            try await replica.transferToChecklist(proposal)
            XCTFail("Stale stamp")
        } catch PersonalChecklistTransfer.Issue.changedBranch {}
        let after = try await replica.snapshot()
        XCTAssertEqual(after.pending, [child.key])
        XCTAssertEqual(after.records[target.key]?.payload, target.payload)
        XCTAssertFalse(try XCTUnwrap(after.records[source.key]).isTrashed)
    }

    func testChecklistTransferEnforcesBranchEntryTagAndTextLimitsWithoutPartialWrites() async throws {
        for variant in ["63", "64", "largeTitle", "fullList", "tags", "cycle", "repeat"] {
            let replica = try open(account: UUID())
            let input = try page { page in
                var images = try XCTUnwrap(page["entities"]?.array)
                func modify(_ id: String, edit: (inout [String: WireValue]) throws -> Void) throws {
                    let i = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string(id) })
                    var row = try XCTUnwrap(images[i].object)
                    var fields = try XCTUnwrap(row["payload"]?.object)
                    try edit(&fields)
                    row["payload"] = .object(fields)
                    images[i] = .object(row)
                }
                switch variant {
                case "63", "64":
                    var image = try XCTUnwrap(images.first { $0["entityId"] == .string("A-level4") }?.object)
                    for i in 4..<(Int(variant) ?? 0) {
                        image["entityId"] = .string("extra-\(i)")
                        images.append(.object(image))
                    }
                case "largeTitle":
                    try modify("A-level2") { $0["content"] = .string(String(repeating: "🌿", count: 513)) }
                case "fullList":
                    try modify("A-root") { fields in
                        var rows = try XCTUnwrap(fields["checklist"]?.array)
                        while rows.count < 200 {
                            rows.append(.object(["id": .string("r\(rows.count)"), "title": .string("Item"),
                                                 "sortOrder": .string(String(rows.count)), "completed": .bool(false)]))
                        }
                        fields["checklist"] = .array(rows)
                    }
                case "tags":
                    try modify("A-level1") { $0["tagIds"] = .array((0..<64).map { .string("tag-\($0)") }) }
                case "cycle":
                    try modify("A-level1") { $0["parentId"] = .string("A-level4") }
                default:
                    try modify("A-daily") { fields in
                        var template = try XCTUnwrap(fields["template"]?.object)
                        template["parentId"] = .string("A-level1")
                        fields["template"] = .object(template)
                    }
                }
                page["entities"] = .array(images)
            }
            try await replica.stage(input, schema: 3)
            let owner = try await transferWorkspace(replica)
            let target = try XCTUnwrap(owner.state.records.values.first { $0.key.id == "A-root" })
            let branch = try XCTUnwrap(owner.state.records.values.first { $0.key.id == "A-level1" })
            let anchor = try XCTUnwrap(PersonalChecklist(target)?.entries.first?.id)
            func command() throws -> PersonalChecklistTransfer {
                try PersonalChecklistTransfer(roots: [branch], destination: target, anchor: anchor, above: true, in: owner)
            }
            if variant == "63" {
                XCTAssertEqual(try command().plan(in: owner.state).effects.count, 63)
            } else {
                XCTAssertThrowsError(try command(), variant) { error in
                    switch variant {
                    case "64": XCTAssertEqual(error as? PersonalChecklistTransfer.Issue, .tooManyTasks)
                    case "tags": XCTAssertEqual(error as? PersonalChecklistTransfer.Issue, .tooManyTags)
                    case "cycle": XCTAssertEqual(error as? PersonalChecklistTransfer.Issue, .invalidBranch)
                    case "repeat": XCTAssertEqual(error as? PersonalChecklistTransfer.Issue, .repeating)
                    default: XCTAssertEqual(error as? PersonalChecklistConversion.Issue, .entryLimit)
                    }
                }
            }
            let after = try await replica.snapshot()
            XCTAssertTrue(after.pending.isEmpty)
            XCTAssertEqual(after.records[branch.key]?.isTrashed, false)
            XCTAssertEqual(after.records[target.key]?.payload, target.payload)
        }
    }

    private func sharedDetail(_ task: AccountRecord, list: String, role: String = "read") throws -> WireValue {
        var payload = try XCTUnwrap(task.payload.object)
        payload["projectId"] = .string(list)
        payload["tagIds"] = .array([.string("A-childTag")])
        payload["content"] = .string("**Shared**\n[keep](attachment:abc)")
        let me = WireValue.string(account.uuidString.lowercased())
        let owner = WireValue.string("aa100000-0000-0000-0000-000000000001")
        let person = WireValue.object(["accountId": me, "email": .string("me@example.invalid"),
                                       "joined": .bool(true), "permission": .string(role)])
        let id = WireValue.string(task.key.id)
        return .object([
            "id": .string(list), "name": .string("Log"), "permission": .string(role),
            "inviteLink": .object(["token": .string("private-token")]),
            "members": .array([person, .object(["accountId": owner, "email": .string("a@example.invalid"),
                                               "joined": .bool(true), "permission": .string("owner")]),
                               .object(["joined": .bool(false), "email": .string("private-invite@example.invalid")])]),
            "tasks": .array([.object(["id": id, "version": .string("2"), "payload": .object(payload), "assigneeId": me])]),
            "comments": .array([.object(["taskId": id, "body": .string("early"), "createdAt": .string("2025-11-26")]),
                                .object(["taskId": id, "body": .string("late"), "createdAt": .string("2025-11-28")])]),
            "files": .array([.object(["taskId": id, "name": .string("track.log")]),
                             .object(["taskId": .null, "name": .string("series.log")])]),
            "activity": .array([.string("private-activity")])
        ])
    }

    func testAssignedRowsRequireCurrentMembershipVisibilityAndCapability() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let personal = try XCTUnwrap(state.records.values.first { $0.key.id == "A-Inbox" })
        let done = try XCTUnwrap(state.records.values.first { $0.key.id == "A-completed" })
        let ids = (0...2).map { _ in UUID().uuidString.lowercased() }.sorted()
        let route = PersonalSmartRoute.tasks(.assigned)
        let first = try sharedDetail(personal, list: ids[0])
        var hidden = try XCTUnwrap(sharedDetail(personal, list: ids[1]).object)
        hidden["workspace"] = .object(["project": .object(["showInSmartLists": .bool(false)])])
        try await replica.receiveReview(first, id: ids[0])
        try await replica.receiveReview(.object(hidden), id: ids[1])
        try await replica.receiveReview(sharedDetail(done, list: ids[2], role: "write"), id: ids[2])
        var owner = try await defaultsWorkspace(open())
        XCTAssertTrue(PersonalLists(owner).rows(route, includingCompleted: true).isEmpty)
        owner.supportsTeamFilters = true
        let lists = PersonalLists(owner)
        XCTAssertNil(lists.smartOrders[route])
        XCTAssertEqual(lists.smart?.count(.assigned), 1)
        let rows = lists.rows(route, includingCompleted: false)
        XCTAssertEqual(rows.map(\.id), ["shared/" + ids[0] + "/A-Inbox"])
        XCTAssertTrue(rows.first?.tagSummary.isEmpty == true)
        XCTAssertEqual(rows.first?.joinedList, "Log")
        XCTAssertEqual(Set(lists.rows(route, includingCompleted: true).map(\.id)),
                       Set(["shared/" + ids[0] + "/A-Inbox", "shared/" + ids[2] + "/A-completed"]))
        XCTAssertNil(PersonalSmartView.assigned.captureDay(CaptureDraft("Watch"), today: try XCTUnwrap(AccountDay("2026-03-04"))))
        var previous = try XCTUnwrap(SharedReview.projection(first).object)
        previous["showInSmartLists"] = nil
        let old = try SharedReview(.object(previous), id: ids[0], profile: replica.profile)
        XCTAssertFalse(old.showInSmartLists)
        try await replica.retainReviews([ids[0]: .comment, ids[1]: .read])
        var changed = try await defaultsWorkspace(open())
        changed.supportsTeamFilters = true
        XCTAssertEqual(PersonalLists(changed).smart?.count(.assigned), 0)
        XCTAssertTrue(PersonalLists(changed).rows(route, includingCompleted: true).isEmpty)
        XCTAssertEqual(changed.state.records[personal.key]?.payload, personal.payload)
        XCTAssertTrue(changed.state.pending.isEmpty)
    }

    func testAssignedManualOrderUsesBothScopesAndRechecksMembershipBeforeSaving() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let task = try XCTUnwrap(state.records.values.first { $0.key.id == "A-Inbox" })
        let ids = (0...1).map { _ in UUID().uuidString.lowercased() }.sorted()
        let keys = ids.map { "shared/" + $0 + "/A-Inbox" }
        for id in ids {
            try await replica.receiveReview(sharedDetail(task, list: id), id: id)
        }
        let route = PersonalSmartRoute.tasks(.assigned)
        var owner = try await defaultsWorkspace(replica)
        owner.supportsTeamFilters = true
        owner.supportsSmartRanks = true
        let lists = PersonalLists(owner)
        let order = try XCTUnwrap(lists.smartOrders[route])
        XCTAssertEqual(order.key.id, digest("assigned/"))
        let rows = lists.rows(route, includingCompleted: true)
        XCTAssertEqual(rows.map(\.id), keys)
        var draft = PersonalViewOrderDraft(order, rows: rows)
        draft.move(keys[1], up: true)
        let reversed = Array(keys.reversed())
        XCTAssertEqual(try draft.change(in: owner.state)?["manualOrder"], .array(reversed.map(WireValue.string)))
        try await replica.retainReviews([ids[1]: .read])
        do { try await replica.saveViewOrder(draft); XCTFail() } catch ReplicaError.staleRecord {}
        let after = try await replica.snapshot()
        XCTAssertTrue(after.pending.isEmpty)
        try await replica.receiveReview(sharedDetail(task, list: ids[0]), id: ids[0])
        try await replica.saveViewOrder(draft)
        var fresh = try await defaultsWorkspace(open())
        fresh.supportsTeamFilters = true
        fresh.supportsSmartRanks = true
        XCTAssertEqual(fresh.state.pending, [order.key])
        XCTAssertEqual(PersonalLists(fresh).rows(route, includingCompleted: false).map(\.id), reversed)
        XCTAssertEqual(fresh.state.records[task.key]?.payload, task.payload)
    }

    func testFilterRemovalConflictRestoresOnlyFilterAndMatchingSort() async throws {
        let replica = try open()
        let data = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            var order = try XCTUnwrap(images.first { $0["kind"] == .string("viewSort") }?.object)
            var fields = try XCTUnwrap(order["payload"]?.object)
            fields["view"] = .string("filter")
            fields["targetId"] = .string("A-filter")
            order["entityId"] = .string(digest("filter/A-filter"))
            order["payload"] = .object(fields)
            images.append(.object(order))
            page["entities"] = .array(images)
        }
        try await replica.stage(data, schema: 3)
        var owner = try await defaultsWorkspace(replica)
        let item = try XCTUnwrap(PersonalSavedFilter.all(in: owner).first)
        XCTAssertNil(PersonalFilterRemoval(item, in: owner))
        owner.supportsFilterEditor = true
        let removal = try XCTUnwrap(PersonalFilterRemoval(item, in: owner))
        owner.supportsFilterEditor = false
        XCTAssertFalse(removal.isCurrent(in: owner))
        try await replica.deleteFilter(removal)
        do { try await replica.deleteFilter(removal); XCTFail() } catch ReplicaError.staleRecord {}
        let state = try await open().snapshot()
        XCTAssertEqual(state.pending, [item.key])
        for (key, original) in owner.state.records {
            let row = try XCTUnwrap(state.records[key])
            if key == item.key || key.id == digest("filter/A-filter") { XCTAssertTrue(row.deleted) }
            else { XCTAssertEqual(row.payload, original.payload) }
        }
        let batch = try await replica.prepare()
        let mutations = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(mutations.count, 1)
        XCTAssertEqual(mutations.first?["kind"], .string("savedFilter"))
        XCTAssertEqual(mutations.first?["operation"], .string("delete"))
        XCTAssertEqual(mutations.first?["payload"], .null)
        let receipt = WireValue.object(["status": .string("conflict"), "mutationId": .string(batch.ids[0]), "current": .null])
        let response = try response(batch, results: [receipt], groups: [], through: state.sequence, more: false)
        _ = try await replica.apply(response, to: batch)
        let restored = try await open().snapshot()
        XCTAssertTrue(restored.pending.isEmpty)
        XCTAssertEqual(restored.drafts, 1)
        for (key, row) in owner.state.records { XCTAssertEqual(restored.records[key]?.payload, row.payload) }
    }

    func testFilterRemovalRechecksDefinitionAndWaitsForPendingPut() async throws {
        let replica = try open()
        try await replica.stage(page { _ in }, schema: 3)
        var owner = try await defaultsWorkspace(replica)
        owner.supportsFilterEditor = true
        let original = try XCTUnwrap(PersonalSavedFilter.all(in: owner).first)
        let removal = try XCTUnwrap(PersonalFilterRemoval(original, in: owner))
        var draft = try XCTUnwrap(PersonalFilterDraft(owner, editing: original))
        draft.rule = PersonalFilterRule(words: "Replacement")
        let applied = try await replica.saveFilter(draft)
        XCTAssertTrue(applied)
        do { try await replica.deleteFilter(removal); XCTFail() } catch ReplicaError.staleRecord {}
        var refreshed = try await defaultsWorkspace(replica)
        refreshed.supportsFilterEditor = true
        XCTAssertNil(PersonalFilterRemoval(original, in: refreshed))
        let current = try XCTUnwrap(PersonalSavedFilter.all(in: refreshed).first)
        XCTAssertEqual(current.name, original.name)
        try await replica.deleteFilter(XCTUnwrap(PersonalFilterRemoval(current, in: refreshed)))
        let batch = try await open().prepare()
        let mutations = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(mutations.map { $0["operation"] }, [.string("put")])
        let state = try await open().snapshot()
        XCTAssertTrue(try XCTUnwrap(state.records[original.key]).deleted)
        XCTAssertEqual(state.pending, [original.key])
    }

    func testFilterPreviewOrdersGroupsAndBranchesWithoutBroadeningMatches() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let owner = try await defaultsWorkspace(replica)
        let index = AccountSearch(owner)
        let clock = AccountClock(zone: .gmt)
        let today = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-02T12:00:00Z"))
        let rule = PersonalFilterRule()
        let full = index.preview(rule, completed: true, clock: clock, now: today)
        XCTAssertEqual(full.map(\.id), ["Inbox_A", "A-board", "A-line"])
        let line = try XCTUnwrap(full.first { $0.id == "A-line" })
        XCTAssertEqual(line.rows.map(\.id.id), ["A-slot0", "A-slot1", "A-range"])
        let inbox = try XCTUnwrap(full.first { $0.id == "Inbox_A" })
        XCTAssertEqual(inbox.rows.suffix(2).map(\.id.id), ["A-completed", "A-abandoned"])
        let visible = index.preview(rule, completed: false, clock: clock, now: today)
        let live = Set(visible.flatMap(\.rows).map(\.id))
        XCTAssertEqual(Set(full.flatMap(\.rows).map(\.id)).subtracting(live).map(\.id), ["A-completed"])
        XCTAssertEqual(Set(index.results(for: rule, completed: false, clock: clock, now: today).map(\.id)), live)
        XCTAssertFalse(live.contains { $0.id == "A-trash" })
        let alone = index.preview(PersonalFilterRule(words: "Level 4"), completed: true, clock: clock, now: today)
        XCTAssertEqual(alone.flatMap(\.rows).map(\.id.id), ["A-level3"])
        XCTAssertEqual(alone.flatMap(\.rows).map(\.depth), [0])
        var nested = PersonalFilterRule()
        nested.advanced = AdvancedFilter(terms: [.choice(.project("A-board")), .not(.choice(.priority(3)))])
        let board = try XCTUnwrap(index.preview(nested, completed: true, clock: clock, now: today).first)
        XCTAssertEqual(board.rows.map(\.id.id), ["A-level1", "A-level2", "A-level3", "A-level4", "A-note"])
        XCTAssertEqual(board.rows.map(\.depth), [0, 1, 2, 3, 0])
        XCTAssertEqual(board.visibleRows(folded: [board.rows[0].id]).map(\.id.id), ["A-level1", "A-note"])
        let state = try await replica.snapshot()
        XCTAssertTrue(state.pending.isEmpty)
        XCTAssertEqual(state.drafts, 0)
    }

    func testAdvancedFilterGroupingGapsLimitsAndCategoryRoundTrip() async throws {
        typealias Term = AdvancedFilter.Expression
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        var owner = try await defaultsWorkspace(replica)
        owner.supportsFilterEditor = true
        var draft = try XCTUnwrap(PersonalFilterDraft(owner))
        draft.name = "Station"
        let check = Term.keyword("Check"), open = Term.choice(.status("open")), priority = Term.choice(.priority(0))
        var cards = AdvancedFilter()
        XCTAssertEqual(cards.issue, .incomplete)
        cards.add()
        cards.add()
        XCTAssertEqual(cards.cards.count, 3)
        cards.replace(0, with: check)
        cards.replace(2, with: priority.toggled)
        cards.connect(.any, before: 2)
        XCTAssertEqual(cards.issue, .incomplete)
        cards.replace(1, with: open)
        XCTAssertEqual(cards.issue, .incomplete)
        cards.connect(.all, before: 1)
        draft.rule.advanced = cards
        let image = try draft.change(in: owner.state)
        XCTAssertEqual(image["editorMode"], .string("advanced"))
        XCTAssertEqual(image["match"], .string("any"))
        let nested = Term.group(.all, [check, open])
        XCTAssertEqual(image["conditions"], .array([nested.wire, Term.not(priority).wire]))
        var loaded = try XCTUnwrap(PersonalFilterRule(image)?.advanced)
        XCTAssertEqual(loaded.cards, [nested, .not(priority)])
        loaded.replace(0, with: .not(nested))
        loaded.replace(0, path: [1], with: .choice(.status("completed")))
        XCTAssertEqual(loaded.cards[0], .not(.group(.all, [check, .choice(.status("completed"))])))
        loaded.replace(0, path: [1], with: nil)
        XCTAssertEqual(loaded.cards[0], .not(check))
        loaded.replace(0, with: nil)
        XCTAssertEqual(loaded.cards, [.not(priority), nil])
        XCTAssertEqual(loaded.operators, [nil])
        XCTAssertNil(loaded.issue)
        loaded.connect(.all, before: 1)
        XCTAssertEqual(loaded.issue, .incomplete)
        loaded.connect(nil, before: 1)
        XCTAssertNil(loaded.issue)
        var alternating = AdvancedFilter(terms: [check, open, priority, open])
        alternating.connect(.any, before: 2)
        XCTAssertEqual(alternating.query?.terms, [.group(.any, [nested, priority]), open])
        let options = FilterChoices(owner)
        var chosen = [PersonalFilterRule.Choice]()
        for value: Int64 in [5, 3, 1, 0] { options.toggle(.priority(value), in: &chosen, normal: false) }
        XCTAssertEqual(chosen.count, 4)
        let group = try XCTUnwrap(Term.combine(chosen.map(Term.choice)))
        XCTAssertEqual(group.selection, chosen)
        draft.rule.advanced = AdvancedFilter(terms: [group, check])
        let both = try XCTUnwrap(PersonalFilterRule(draft.change(in: owner.state)))
        XCTAssertEqual(both[.priority], chosen)
        XCTAssertEqual(both.words, "Check")
        XCTAssertEqual(both.advanced, draft.rule.advanced)
        var deep = priority
        for _ in 0..<5 { deep = .not(deep) }
        let valid = [deep, .group(.any, Array(repeating: open, count: 25))]
        draft.rule.advanced = AdvancedFilter(terms: valid)
        XCTAssertNil(draft.issue)
        XCTAssertNoThrow(try draft.change(in: owner.state))
        for terms in [valid + [open], [.not(deep)], [.keyword(" ")], [.keyword(String(repeating: "a", count: 257))]] {
            draft.rule.advanced = AdvancedFilter(terms: terms)
            XCTAssertEqual(draft.issue, .invalid)
            XCTAssertThrowsError(try draft.change(in: owner.state))
            XCTAssertTrue(AccountSearch(owner).results(for: draft.rule, completed: true).isEmpty)
        }
        draft.rule.advanced = AdvancedFilter(terms: [.not(.group(.all, [.choice(.tag("missing")), open]))])
        XCTAssertThrowsError(try draft.change(in: owner.state)) { XCTAssertEqual($0 as? PersonalFilterDraft.Issue, .reference) }
        XCTAssertNil(PersonalFilterRule(.object(["conditions": .array([.object(["not": .object(["unknown": .string("x")])])]),
                                                  "editorMode": .string("advanced"), "match": .string("any")])))
    }

    func testAdvancedFilterPreservesRankAndParksStaleEditBehindPendingWrite() async throws {
        let replica = try open()
        let data = try page { page in
            var rows = try XCTUnwrap(page["entities"]?.array)
            let index = try XCTUnwrap(rows.firstIndex { $0["entityId"] == .string("A-filter") })
            var row = try XCTUnwrap(rows[index].object)
            var payload = try XCTUnwrap(row["payload"]?.object)
            payload["sortOrder"] = .string("-307")
            row["payload"] = .object(payload)
            rows[index] = .object(row)
            page["entities"] = .array(rows)
        }
        try await replica.stage(data, schema: 3)
        var owner = try await defaultsWorkspace(replica)
        let prior = try XCTUnwrap(PersonalSavedFilter.all(in: owner).first)
        XCTAssertNil(PersonalFilterDraft(owner, editing: prior))
        owner.supportsFilterEditor = true
        var fresh = try XCTUnwrap(PersonalFilterDraft(owner, editing: prior))
        var stale = fresh
        fresh.name = "Caf\u{00e9}"
        stale.name = "Other inspection"
        fresh.rule.advanced = AdvancedFilter(terms: [.not(.choice(.tag("A-childTag")))])
        let applied = try await replica.saveFilter(fresh)
        XCTAssertTrue(applied)
        stale.rule.advanced = AdvancedFilter(terms: [.keyword("Check")])
        let matched = try await replica.saveFilter(stale)
        XCTAssertFalse(matched)
        let reopened = try await defaultsWorkspace(open())
        XCTAssertEqual(reopened.state.pending, [prior.key])
        XCTAssertEqual(reopened.state.records[prior.key]?.payload["sortOrder"], .string("-307"))
        XCTAssertEqual(reopened.state.records[prior.key]?.payload["name"], .string(fresh.name))
        let drafts = try await open().parkedDrafts()
        XCTAssertEqual(drafts.map(\.reason), ["editor_base_changed"])
        let fields = try WireValue.parse(Data(try XCTUnwrap(drafts.first).savedFields.utf8))
        XCTAssertEqual(fields["desired"]?["payload"], try stale.change(in: owner.state))
        XCTAssertEqual(fields["evidence"]?["expected"], fresh.original?.payload)
        XCTAssertEqual(fields["evidence"]?["current"], reopened.state.records[prior.key]?.payload)
        XCTAssertNotNil(fields["predecessor"]?.string)
        for (key, row) in owner.state.records where key != prior.key {
            XCTAssertEqual(reopened.state.records[key]?.payload, row.payload)
        }
    }

    func testNormalFilterMembershipFolderAndStaleReferenceAfterRemoval() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let initial = try await replica.snapshot()
        let row = try XCTUnwrap(initial.records.values.first { $0.key.id == "A-journal" })
        let id = UUID().uuidString.lowercased(), other = UUID().uuidString.lowercased()
        var detail = try XCTUnwrap(sharedDetail(row, list: id, role: "owner").object)
        detail["workspace"] = .object(["project": .object(["groupId": .string("A-folder")])])
        try await replica.receiveReview(.object(detail), id: id)
        try await replica.receiveReview(sharedDetail(row, list: other), id: other)
        var owner = try await defaultsWorkspace(open())
        owner.supportsFilterEditor = true
        let folder = PersonalFilterRule.Choice.folder("A-folder")
        let linked = PersonalFilterRule.Choice.project("shared/" + id)
        var rule = PersonalFilterRule(words: "track.log")
        rule[.lists] = [folder]
        rule[.assignee] = [.assignee("me"), .assignee("others")]
        XCTAssertNil(PersonalFilterDraft(owner, seed: rule))
        XCTAssertTrue(AccountSearch(owner).results(for: rule, completed: true).isEmpty)
        owner.supportsTeamFilters = true
        let options = FilterChoices(owner)
        XCTAssertEqual(options.state(of: linked, in: [folder]), .checked)
        XCTAssertEqual(options.state(of: .project("shared/" + other), in: [folder]), .off)
        XCTAssertEqual(AccountSearch(owner).results(for: rule, completed: true).map(\.id.searchID), ["shared/" + id + "/A-journal"])
        var repeating = PersonalFilterRule()
        repeating[.dates] = [.period("recurring")]
        let occurrences = AccountSearch(owner).results(for: repeating, completed: true).map(\.id.searchID)
        XCTAssertTrue(occurrences.contains("A-journal"))
        XCTAssertFalse(occurrences.contains("shared/" + id + "/A-journal"))
        rule[.lists] = [linked]
        rule[.assignee] = [.assignee(account.uuidString.lowercased())]
        var draft = try XCTUnwrap(PersonalFilterDraft(owner, seed: rule))
        draft.name = "My inspections"
        let image = try draft.change(in: owner.state)
        XCTAssertEqual(image["conditions"]?.array?.first, .object(["sharedListId": .string(id)]))
        XCTAssertEqual(PersonalFilterRule(image), rule)
        try await replica.retainReviews([:])
        var after = try await defaultsWorkspace(open())
        after.supportsTeamFilters = true
        XCTAssertTrue(AccountSearch(after).results(for: rule, completed: true).isEmpty)
        do { try await replica.saveFilter(draft); XCTFail("Revoked project") }
        catch PersonalFilterDraft.Issue.reference {}
        draft.rule[.lists] = []
        do { try await replica.saveFilter(draft); XCTFail("Revoked member") }
        catch PersonalFilterDraft.Issue.reference {}
        let clean = try await replica.snapshot()
        XCTAssertTrue(clean.pending.isEmpty)
        XCTAssertEqual(clean.records[row.key]?.payload, row.payload)
    }

    func testNormalFilterInheritanceMixedChoicesLimitsAndDates() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        var owner = try await defaultsWorkspace(replica)
        owner.supportsFilterEditor = true
        let index = AccountSearch(owner), options = FilterChoices(owner)
        typealias Choice = PersonalFilterRule.Choice
        let folder = Choice.folder("A-folder"), board = Choice.project("A-board"), line = Choice.project("A-line")
        let inbox = Choice.project("Inbox_A")
        XCTAssertFalse(options.lists.contains { $0.choice == .project("A-archive") })
        var selected = [Choice]()
        options.toggle(folder, in: &selected)
        XCTAssertEqual(selected, [folder])
        XCTAssertEqual(options.state(of: board, in: selected), .checked)
        options.toggle(board, in: &selected)
        XCTAssertEqual(selected, [line])
        XCTAssertEqual(options.state(of: folder, in: selected), .mixed)
        options.toggle(inbox, in: &selected)
        var draft = try XCTUnwrap(PersonalFilterDraft(owner))
        draft.name = "Shift review"
        draft.rule[.lists] = selected
        draft.rule[.tags] = [.tagged(false), .tag("A-childTag")]
        draft.rule[.dates] = [.relative(nil, 3)]
        draft.rule[.priority] = [.priority(5), .priority(3)]
        draft.rule.words = "Check"
        draft.rule[.type] = [.type("task")]
        draft.rule[.status] = [.status("open")]
        let query = try draft.change(in: owner.state)
        XCTAssertEqual(query["match"], .string("all"))
        XCTAssertEqual(query["conditions"]?.array?.first, .object(["any": .array([line.wire, inbox.wire])]))
        XCTAssertEqual(PersonalFilterRule(query), draft.rule)
        draft.rule[.tags] = []
        XCTAssertEqual(try draft.change(in: owner.state)["conditions"]?.array?.count, 6)
        XCTAssertEqual(draft.rule[.lists], [line, inbox])
        options.toggle(folder, in: &selected)
        XCTAssertEqual(selected, [inbox, folder])
        options.toggle(folder, in: &selected)
        XCTAssertEqual(selected, [inbox])
        selected = [.type("note")]
        options.toggle(.type("task"), in: &selected)
        XCTAssertTrue(selected.isEmpty)
        for value in [5, 3, 1, 0] { options.toggle(.priority(Int64(value)), in: &selected) }
        XCTAssertTrue(selected.isEmpty)
        for bad in [Choice.folder("missing"), .project("missing"), .project("shared/" + UUID().uuidString.lowercased())] {
            draft.rule[.lists] = [folder, bad]
            XCTAssertThrowsError(try draft.change(in: owner.state)) {
                XCTAssertEqual($0 as? PersonalFilterDraft.Issue, .reference)
            }
        }
        draft.rule = .init()
        draft.rule[.tags] = (0...30).map { .tag("tag-\($0)") }
        XCTAssertNil(draft.issue)
        draft.rule[.tags].append(.tagged(false))
        XCTAssertTrue(draft.rule.exceedsLimit)
        XCTAssertEqual(draft.issue, .invalid)
        let contract = try Contract.load(3)
        func valid(_ clauses: [WireValue], legacy: Bool = false) -> Bool {
            var payload = query.object!
            if legacy { payload["editorMode"] = nil }
            payload["conditions"] = .array(clauses)
            return contract.acceptsPayload("savedFilter", .object(payload))
        }
        XCTAssertFalse(valid(draft.rule.clauses))
        XCTAssertFalse(valid([.object(["keyword": .string(" \n")])]))
        XCTAssertFalse(valid([Choice.relative(7, 1).wire]))
        XCTAssertFalse(valid([Choice.relative(-31, nil).wire]))
        XCTAssertTrue(valid([Choice.relative(nil, nil).wire]))
        XCTAssertFalse(valid([Choice.span("2026-03-04", "2026-03-01").wire]))
        XCTAssertFalse(valid([folder.wire], legacy: true))
        var nested = line.wire
        for _ in 1..<6 { nested = .object(["not": nested]) }
        XCTAssertTrue(valid([nested]))
        XCTAssertFalse(valid([.object(["not": nested])]))
        let utc = AccountClock(zone: .gmt)
        let day = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-02T12:00:00Z"))
        func results(_ dates: [Choice], _ tags: [Choice] = [], now: Date = day) -> Set<String> {
            var rule = PersonalFilterRule()
            rule[.lists] = [folder]
            rule[.tags] = tags
            rule[.dates] = dates
            return Set(index.results(for: rule, completed: true, clock: utc, now: now).map(\.id.id))
        }
        let rolling = results([.relative(0, 7)])
        XCTAssertTrue(rolling.contains("A-range"))
        XCTAssertEqual(rolling, results([.relative(nil, nil)]))
        XCTAssertEqual(rolling, results([.period("today")]))
        XCTAssertEqual(results([.period("later")]), ["A-range"])
        XCTAssertEqual(results([.relative(2, nil)]), ["A-range"])
        XCTAssertEqual(results([.period("tomorrow"), .period("yesterday")]), ["A-range"])
        XCTAssertEqual(results([.period("overdue")], now: day.addingTimeInterval(86400 * 4)), rolling)
        XCTAssertEqual(results([.period("nextMonth")], now: day.addingTimeInterval(-86400 * 3)), rolling)
        XCTAssertEqual(results([], [.tagged(true)]).union(results([], [.tagged(false)])), results([]))
        XCTAssertTrue(results([], [.tagged(true)]).isDisjoint(with: results([], [.tagged(false)])))
        XCTAssertTrue(results([.period("undated")]).contains("A-note"))
        let slot = try XCTUnwrap(index.hits.first { $0.id.id == "A-slot0" })
        var image = try XCTUnwrap(slot.record.payload.object)
        image["schedule"] = .object(["mode": .string("floating"), "timeZone": .null,
                                     "start": .string("2026-03-02T23:30:00"), "due": .string("2026-03-03T00:00:00")])
        let record = try AccountRecord(image: .object(["entityId": .string("A-slot0"), "kind": .string("task"),
            "version": .string("1"), "schemaVersion": .integer(3), "deleted": .bool(false), "payload": .object(image)]),
                                       profile: owner.profile, contract: contract)
        let hit = AccountSearch.Hit(record: record, project: slot.project, projectName: slot.projectName)
        func midnight(_ choice: Choice) -> Bool {
            var rule = PersonalFilterRule()
            rule[.dates] = [choice]
            return rule.matches(hit, text: "", folder: nil, recurring: false, clock: utc, today: utc.local(day).day, firstWeekday: 1)
        }
        XCTAssertFalse(midnight(.relative(1, 1)))
        XCTAssertFalse(midnight(.period("tomorrow")))
        XCTAssertTrue(midnight(.due("2026-03-03")))
        XCTAssertTrue(midnight(.period("today")))
    }

    func testMatrixEditValidatesCombinedUTF16AndKeepsOlderChangesLocal() async throws {
        for version in [1, 2] {
            let id = UUID()
            let replica = try open(account: id)
            try await replica.stage(fixture("v\(version)"), schema: Int64(version))
            var owner = try await defaultsWorkspace(replica)
            owner.supportsMatrixFilters = true
            let rules = try XCTUnwrap(PersonalMatrixRules(owner))
            let initial = PersonalMatrixEdit(rules: rules, level: 2, defaultName: "Default")
            if version == 1 { XCTAssertNil(initial); continue }
            var edit = try XCTUnwrap(initial)
            XCTAssertFalse(edit.canRestore)
            XCTAssertFalse(edit.rules.filtersEnabled)
            XCTAssertEqual(edit.availableDates, [.undated, .overdue, .today, .tomorrow, .later])
            edit.name = " \n "
            XCTAssertEqual(edit.nameIssue, .empty)
            edit.emoji = "🛶"
            XCTAssertNil(edit.nameIssue)
            edit.name = String(repeating: "a", count: 62)
            XCTAssertNil(edit.nameIssue)
            edit.name += "b"
            XCTAssertEqual(edit.nameIssue, .invalid)
            for char in "\\/\":*?<>|" {
                edit.name = "a\(char)b"
                XCTAssertEqual(edit.nameIssue, .invalid)
                XCTAssertThrowsError(try rules.applying(.edit(edit)))
            }
            edit.restore()
            edit.toggleType("note")
            XCTAssertEqual(edit.types, [])
            edit.dates = [.recurring]
            XCTAssertThrowsError(try rules.applying(.edit(edit)))
            edit.restore()
            edit.togglePriority(5)
            edit.togglePriority(1)
            XCTAssertEqual(edit.priorities, [3, 5, 1])
            edit.togglePriority(0)
            XCTAssertTrue(edit.priorities.isEmpty)
            edit.name = "  Dock  "
            edit.emoji = "⚓"
            edit.dates = [.overdue, .undated]
            try await replica.applyMatrix(.edit(edit), to: rules)
            let after = try await open(account: id).snapshot()
            let card = try XCTUnwrap(after.localMatrix?["quadrants"]?.array?[1])
            XCTAssertEqual(card["name"], .string("Dock"))
            XCTAssertEqual(card["emoji"], .string("⚓"))
            XCTAssertEqual(card["dates"], .array([.string("overdue"), .string("undated")]))
            XCTAssertNil(card["scope"])
            XCTAssertTrue(after.pending.isEmpty)
            XCTAssertEqual(after.sequence, owner.state.sequence)
        }
    }

    func testMatrixEditScopeMembershipUnavailableLinksAndStaleDraft() async throws {
        let replica = try open()
        let input = try page { page in
            var rows = try XCTUnwrap(page["entities"]?.array)
            let index = try XCTUnwrap(rows.firstIndex { $0["entityId"] == .string("matrix") })
            var image = try XCTUnwrap(rows[index].object)
            var fields = try XCTUnwrap(image["payload"]?.object)
            var cards = try XCTUnwrap(fields["quadrants"]?.array)
            var card = try XCTUnwrap(cards[3].object)
            card["scope"] = .object(["projectIds": .array([.string("gone")]), "folderIds": .array([]),
                "tagIds": .array([]), "types": .array([]), "tagged": .bool(false), "untagged": .bool(false)])
            cards[3] = .object(card)
            cards.swapAt(0, 3)
            fields["quadrants"] = .array(cards)
            image["payload"] = .object(fields)
            rows[index] = .object(image)
            page["entities"] = .array(rows)
        }
        try await replica.stage(input, schema: 3)
        var owner = try await defaultsWorkspace(replica)
        let unsupported = try XCTUnwrap(PersonalMatrixRules(owner))
        XCTAssertFalse(unsupported.canEdit(in: owner))
        owner.supportsMatrixFilters = true
        let rules = try XCTUnwrap(PersonalMatrixRules(owner))
        var edit = try XCTUnwrap(PersonalMatrixEdit(rules: rules, level: 4, defaultName: "Fourth"))
        let options = PersonalMatrixChoices(owner, draft: edit)
        var lists = PersonalMatrixChoices.Selection(.lists, draft: edit, options: options)
        XCTAssertEqual(lists.selected, ["project-gone"])
        XCTAssertEqual(lists.choices.last?.key, "gone")
        XCTAssertNil(lists.choices.last?.record)
        let nested = try XCTUnwrap(lists.choices.first { $0.id == "project-A-board" })
        let folder = try XCTUnwrap(lists.choices.first { $0.id == "folder-A-folder" })
        XCTAssertEqual(nested.folder, folder.key)
        lists.set(folder, true)
        XCTAssertFalse(lists.selected.contains(nested.id))
        lists.set(nested, true)
        lists.set(folder, false)
        lists.apply(to: &edit)
        XCTAssertEqual(edit.projects, ["A-board", "gone"])
        XCTAssertTrue(edit.folders.isEmpty)
        lists.clear()
        XCTAssertTrue(lists.all)
        XCTAssertEqual(edit.projects, ["A-board", "gone"])
        edit.toggleType("note")
        edit.toggleType("task")
        XCTAssertEqual(edit.types, [])
        edit.toggleType("task")
        XCTAssertEqual(edit.types, ["task"])
        var dates = PersonalMatrixChoices.Selection(.dates, draft: edit, options: options)
        dates.offsets.start(10)
        XCTAssertEqual(dates.offsets, .init(from: 10, to: 10))
        dates.offsets.to = nil
        dates.offsets.start(nil)
        dates.duration = true
        XCTAssertFalse(dates.all)
        dates.apply(to: &edit)
        XCTAssertEqual(edit.span, .init(from: nil, to: nil))
        dates.clear()
        dates.apply(to: &edit)
        XCTAssertNil(edit.span)
        edit.span = .init(from: 4, to: 3)
        XCTAssertThrowsError(try rules.applying(.edit(edit)))
        edit.span = .init(from: -31, to: nil)
        XCTAssertThrowsError(try rules.applying(.edit(edit)))
        edit.span = .init(from: nil, to: 30)
        edit.tags = (0...64).map { "tag-\($0)" }
        XCTAssertThrowsError(try rules.applying(.edit(edit)))
        edit.tags = ["lost"]
        do {
            try await replica.applyMatrix(.edit(edit), to: rules)
            XCTFail("A newly missing tag was accepted")
        } catch PersonalMatrixEdit.Issue.reference {}
        let rejected = try await replica.snapshot()
        XCTAssertEqual(rejected.records[rules.key]?.payload, rules.original)
        XCTAssertTrue(rejected.pending.isEmpty)
        edit.tags = ["A-tag"]
        edit.name = "North"
        try await replica.applyMatrix(.edit(edit), to: rules)
        let saved = try await replica.snapshot()
        let cards = try XCTUnwrap(saved.records[rules.key]?.payload["quadrants"]?.array)
        XCTAssertEqual(cards.first?["level"], .integer(4))
        XCTAssertEqual(cards.first?["name"], .string("North"))
        XCTAssertEqual(cards.first?["scope"]?["projectIds"], .array([.string("A-board"), .string("gone")]))
        XCTAssertEqual(cards.dropFirst(), rules.quadrants.dropFirst())
        edit.restore()
        do {
            try await replica.applyMatrix(.edit(edit), to: rules)
            XCTFail("An obsolete restore overwrote the current scope")
        } catch ReplicaError.staleRecord {}
        let unchanged = try await replica.snapshot()
        XCTAssertEqual(unchanged.records[rules.key]?.payload, saved.records[rules.key]?.payload)
        XCTAssertEqual(unchanged.pending, [rules.key])
    }

    func testMatrixTransferV2ChangesTheTaskAndKeepsManualRanksLocal() async throws {
        let replica = try open()
        try await replica.stage(fixture("v2"), schema: 2)
        let owner = try await defaultsWorkspace(replica)
        let rules = try XCTUnwrap(PersonalMatrixRules(owner))
        let task = try await replica.createMatrixTask("Alpha", level: 4, rules: rules, clock: .init(zone: .gmt), now: Date())
        try await replica.applyMatrix(.arrange(1, .sort(.manual)), to: rules)
        let latest = try await defaultsWorkspace(replica)
        let grid = try XCTUnwrap(PersonalMatrix(latest))
        let placement = try grid.transfer(from: 4, to: 1, moving: [task], before: nil)
        XCTAssertTrue(placement.showsInsertion)
        try await replica.applyMatrix(.move(placement), to: grid.rules)
        let result = try await replica.snapshot()
        XCTAssertEqual(result.records[task]?.payload["priority"], .integer(5))
        XCTAssertEqual(result.localMatrix?["quadrants"]?.array?.first?["manualOrder"]?.array?.last, .string(task.id))
        XCTAssertEqual(result.pending, [task])
        XCTAssertNil(result.records[rules.key])
    }

    func testMatrixTransferTreeBoundaryMismatchedSelectionAndStaleChild() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let base = try await defaultsWorkspace(replica)
        let settings = try XCTUnwrap(PersonalMatrixRules(base))
        var source = try XCTUnwrap(PersonalMatrixEdit(rules: settings, level: 4, defaultName: "Default"))
        source.togglePriority(nil)
        try await replica.applyMatrix(.edit(source), to: settings)
        let owner = try await defaultsWorkspace(replica)
        let grid = try XCTUnwrap(PersonalMatrix(owner, folded: ["A-root", "A-level1"]))
        func row(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(owner.state.records.values.first { $0.key.id == id })
        }
        let root = try row("A-root")
        let first = try row("A-level1")
        let plan = try grid.transfer(from: 4, to: 1, moving: [root.key], before: nil)
        XCTAssertEqual(plan.selection.map(\.key), [root.key, first.key])
        XCTAssertFalse(plan.showsInsertion)
        XCTAssertFalse(plan.acceptsDrop(now: grid.now, clock: grid.clock, folded: []))
        XCTAssertFalse(plan.acceptsDrop(now: grid.now.addingTimeInterval(172800), clock: grid.clock, folded: grid.folded))
        XCTAssertThrowsError(try grid.transfer(from: 4, to: 1, moving: [first.key], before: nil))
        XCTAssertThrowsError(try grid.transfer(from: 4, to: 1, moving: [root.key, row("A-note").key], before: nil)) {
            XCTAssertEqual($0 as? PersonalMatrix.TransferIssue, .notePriority)
        }
        let recurring = try XCTUnwrap(grid.quadrants[3].rows.first { $0.record.occurrence != nil })
        XCTAssertThrowsError(try grid.transfer(from: 4, to: 1, moving: [recurring.id], before: nil)) {
            XCTAssertEqual($0 as? PersonalMatrix.TransferIssue, .occurrence)
        }
        try await replica.retitle(first, generation: owner.state.generation, title: "Changed during drag")
        let changed = try await replica.snapshot()
        do {
            try await replica.applyMatrix(.move(plan), to: grid.rules)
            XCTFail("Stale drag overwrote a child")
        } catch ReplicaError.staleRecord {}
        let result = try await replica.snapshot()
        XCTAssertEqual(result.pending, changed.pending)
        XCTAssertEqual(result.records[root.key]?.payload, root.payload)
        XCTAssertEqual(result.records[first.key]?.title, "Changed during drag")
        XCTAssertEqual(result.records[settings.key]?.payload, changed.records[settings.key]?.payload)
    }

    func testMatrixTransferTimedDueOnlyAndNoteConversionWithoutRankWrites() async throws {
        let replica = try open()
        let input = try page { page in
            var rows = try XCTUnwrap(page["entities"]?.array)
            for i in rows.indices {
                var image = try XCTUnwrap(rows[i].object)
                guard let id = image["entityId"]?.string, var fields = image["payload"]?.object else { continue }
                switch id {
                case "matrix":
                    var cards = try XCTUnwrap(fields["quadrants"]?.array)
                    for n in [0, 1, 2] {
                        var rule = try XCTUnwrap(cards[n].object)
                        if n == 0 { rule["dates"] = .array([.string("tomorrow")]) }
                        else {
                            rule["priority"] = .array([])
                            rule["scope"] = .object(["projectIds": .array([]), "folderIds": .array([]),
                                "tagIds": .array([]), "types": .array([.string(n == 1 ? "note" : "task")]),
                                "tagged": .bool(false), "untagged": .bool(false)])
                        }
                        cards[n] = .object(rule)
                    }
                    fields["quadrants"] = .array(cards)
                case "A-level1": fields["parentId"] = .null
                default: continue
                }
                image["payload"] = .object(fields)
                rows[i] = .object(image)
            }
            page["entities"] = .array(rows)
        }
        try await replica.stage(input, schema: 3)
        var owner = try await defaultsWorkspace(replica)
        owner.supportsMatrixFilters = true
        let clock = AccountClock(zone: try XCTUnwrap(TimeZone(identifier: "America/New_York")))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-02T14:00:00Z"))
        let grid = try XCTUnwrap(PersonalMatrix(owner, clock: clock, now: now))
        func row(_ id: String) throws -> AccountRecord {
            try XCTUnwrap(owner.state.records.values.first { $0.key.id == id })
        }
        let timed = try row("A-slot0"), due = try row("A-due")
        let placement = try grid.transfer(from: 4, to: 1, moving: [timed.key, due.key], before: nil)
        XCTAssertFalse(placement.showsInsertion)
        try await replica.applyMatrix(.move(placement), to: grid.rules)
        let result = try await replica.snapshot()
        let date = try XCTUnwrap(result.records[timed.key]?.payload["schedule"])
        XCTAssertEqual(date["start"], .string("2026-03-03T14:00:00Z"))
        XCTAssertEqual(date["due"], .string("2026-03-03T15:00:00Z"))
        XCTAssertEqual(date["timeZone"], timed.payload["schedule"]?["timeZone"])
        XCTAssertEqual(result.records[due.key]?.payload["schedule"]?["start"], .null)
        XCTAssertEqual(result.records[due.key]?.payload["schedule"]?["due"], .string("2026-03-03"))
        XCTAssertEqual(result.pending, [timed.key, due.key])
        let root = try row("A-root")
        let note = try grid.transfer(from: 3, to: 2, moving: [root.key], before: nil)
        try await replica.applyMatrix(.move(note), to: grid.rules)
        let converted = try await replica.snapshot()
        let item = try XCTUnwrap(converted.records[root.key])
        XCTAssertTrue(item.isNote)
        XCTAssertEqual(item.payload["checklist"], .array([]))
        XCTAssertEqual(item.payload["priority"], .integer(0))
        XCTAssertEqual(item.payload["content"], .string(try XCTUnwrap(root.content) + "\r\n  \r\nPack\r\nCheck lens"))
        XCTAssertEqual(item.payload["focusEstimate"], root.payload["focusEstimate"])
        XCTAssertEqual(converted.records[grid.rules.key]?.payload, grid.rules.original)
    }

    func testMatrixSwapUsesLevelsPreservesAllOptionsAndRejectsStaleRules() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let owner = try await defaultsWorkspace(replica)
        let rules = try XCTUnwrap(PersonalMatrixRules(owner))
        XCTAssertThrowsError(try rules.applying(.swap(1, 1)))
        XCTAssertThrowsError(try rules.applying(.swap(0, 2)))
        XCTAssertThrowsError(try rules.applying(.swap(4, 5)))
        var entries = rules.quadrants
        entries.swapAt(0, 3)
        try await replica.applyMatrix(.swap(1, 4), to: rules)
        let saved = try await defaultsWorkspace(open())
        let reordered = try XCTUnwrap(PersonalMatrixRules(saved))
        XCTAssertEqual(reordered.quadrants, entries)
        XCTAssertFalse(reordered.canEdit(in: owner))
        XCTAssertEqual(reordered.showCompleted, rules.showCompleted)
        XCTAssertEqual(saved.state.pending, [rules.key])
        do {
            try await replica.applyMatrix(.swap(1, 3), to: rules)
            XCTFail("A stale swap overwrote newer positions")
        } catch ReplicaError.staleRecord {}
        try await replica.applyMatrix(.swap(1, 2), to: reordered)
        entries.swapAt(3, 1)
        let final = try await defaultsWorkspace(open())
        XCTAssertEqual(PersonalMatrixRules(final)?.quadrants, entries)
        XCTAssertEqual(final.state.pending, [rules.key])
        for (key, record) in owner.state.records where key != rules.key {
            XCTAssertEqual(try final.state.records[key]?.payload.encoded(), try record.payload.encoded())
        }
    }

    func testMatrixSwapOlderAccountsOnlyWriteDeviceSettingsOnV2() async throws {
        for schema: Int64 in [1, 2] {
            let account = UUID()
            let replica = try open(account: account)
            try await replica.stage(fixture("v\(schema)"), schema: schema)
            let owner = try await defaultsWorkspace(replica)
            let rules = try XCTUnwrap(PersonalMatrixRules(owner))
            if schema == 1 {
                XCTAssertFalse(rules.canEdit(in: owner))
                do {
                    try await replica.applyMatrix(.swap(2, 3), to: rules)
                    XCTFail("Changed v1 settings")
                } catch ReplicaError.staleRequest {}
            } else {
                try await replica.applyMatrix(.swap(2, 3), to: rules)
            }
            let current = try await defaultsWorkspace(open(account: account))
            let matrix = try XCTUnwrap(PersonalMatrix(current))
            XCTAssertEqual(matrix.quadrants.map(\.id), schema == 1 ? [1, 2, 3, 4] : [1, 3, 2, 4])
            XCTAssertEqual(current.state.localMatrix == nil, schema == 1)
            XCTAssertTrue(current.state.pending.isEmpty)
        }
    }

    func testMatrixOrderLegacyManualRequiresManualAndStaysOnDevice() async throws {
        let replica = try open()
        try await replica.stage(fixture("v2"), schema: 2)
        let owner = try await defaultsWorkspace(replica)
        let rules = try XCTUnwrap(PersonalMatrixRules(owner))
        XCTAssertThrowsError(try rules.applying(.arrange(4, .group(.tag))))
        XCTAssertThrowsError(try rules.applying(.arrange(4, .sort(.tag))))
        let clock = AccountClock(zone: .gmt)
        let a = try await replica.createMatrixTask("Alpha", level: 4, rules: rules, clock: clock, now: Date())
        let b = try await replica.createMatrixTask("Beta", level: 4, rules: rules, clock: clock, now: Date())
        var current = try await defaultsWorkspace(replica)
        var grid = try XCTUnwrap(PersonalMatrix(current))
        XCTAssertNil(grid.placement(level: 4, moving: [a], before: b))
        try await replica.applyMatrix(.arrange(4, .sort(.manual)), to: grid.rules)
        current = try await defaultsWorkspace(replica)
        grid = try XCTUnwrap(PersonalMatrix(current))
        let move = try XCTUnwrap(grid.placement(level: 4, moving: [b], before: a))
        try await replica.applyMatrix(.move(move), to: grid.rules)
        let saved = try await defaultsWorkspace(open())
        let restored = try XCTUnwrap(PersonalMatrix(saved))
        XCTAssertEqual(restored.quadrants[3].rows.map(\.id), [b, a])
        XCTAssertEqual(restored.rules.quadrants[3]["manualOrder"], .array([.string(b.id), .string(a.id)]))
        XCTAssertNil(restored.rules.quadrants[3]["presentation"])
        XCTAssertEqual(saved.state.pending, [a, b])
        try await replica.applyMatrix(.arrange(4, .reset), to: restored.rules)
        let reset = try await defaultsWorkspace(open())
        XCTAssertEqual(PersonalMatrixRules(reset)?.quadrants[3]["manualOrder"], .array([]))
        XCTAssertEqual(reset.state.pending, [a, b])
    }

    func testMatrixOrderMigrationFoldedRanksAndExactSelectionGuard() async throws {
        let replica = try open()
        let manual: WireValue = .array([.string("A-root"), .string("A-level1"), .string("A-note")])
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let index = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string("matrix") })
            var image = try XCTUnwrap(images[index].object)
            var fields = try XCTUnwrap(image["payload"]?.object)
            var cards = try XCTUnwrap(fields["quadrants"]?.array)
            var card = try XCTUnwrap(cards[3].object)
            card["manualOrder"] = manual
            card["sort"] = .string("manual")
            card["priority"] = .array([])
            card["scope"] = .object(["projectIds": .array([.string("A-board")]), "folderIds": .array([]),
                                     "tagIds": .array([]), "types": .array([]), "tagged": .bool(false), "untagged": .bool(false)])
            cards[3] = .object(card)
            fields["quadrants"] = .array(cards)
            image["payload"] = .object(fields)
            images[index] = .object(image)
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        func matrix() async throws -> PersonalMatrix {
            var owner = try await defaultsWorkspace(replica)
            owner.supportsMatrixPresentation = true
            owner.supportsMatrixFilters = true
            return try XCTUnwrap(PersonalMatrix(owner, folded: ["A-root"]))
        }
        let grid = try await matrix()
        let visible = grid.quadrants[3].rows
        XCTAssertEqual(visible.map(\.id.id), ["A-root", "A-note"])
        let root = visible[0].record, note = visible[1].record
        let move = try XCTUnwrap(grid.placement(level: 4, moving: [note.key], before: root.key))
        XCTAssertEqual(move.ids, ["A-note", "A-root", "A-level1"])
        XCTAssertFalse(grid.rules.supports(.move(move), presentation: false))
        XCTAssertFalse(grid.rules.supports(.arrange(4, .sort(.manual)), presentation: false))
        XCTAssertTrue(grid.rules.supports(.move(move), presentation: true))
        XCTAssertNil(grid.placement(level: 1, moving: [note.key], before: nil))
        XCTAssertNil(grid.placement(level: 4, moving: [], before: nil))
        let together = try XCTUnwrap(grid.placement(level: 4, moving: [note.key, root.key], before: nil))
        XCTAssertEqual(together.ids, ["A-root", "A-note", "A-level1"])
        try await replica.retitle(root, generation: grid.rules.generation, title: "Changed before drop")
        do {
            try await replica.applyMatrix(.move(together), to: grid.rules)
            XCTFail("Published a stale drag")
        } catch ReplicaError.staleRecord {}
        let after = try await replica.snapshot()
        XCTAssertEqual(after.pending, [root.key])
        XCTAssertEqual(after.records[grid.rules.key]?.payload, grid.rules.original)
        try await replica.applyMatrix(.arrange(4, .group(.project)), to: grid.rules)
        let grouped = try await matrix()
        let rule = grouped.rules.quadrants[3]
        XCTAssertEqual(rule["manualOrder"], manual)
        XCTAssertEqual(rule["presentation"]?["orders"], .array([
            .object(["groupBy": .string("none"), "orderBy": .string("manual"), "taskIds": manual])
        ]))
        XCTAssertEqual(grouped.quadrants[3].arrangement.orders(presentation: true), [.date, .title, .tag, .priority, .manual])
        do {
            try await replica.applyMatrix(.move(move), to: grid.rules)
            XCTFail("Published against changed settings")
        } catch ReplicaError.staleRecord {}
        try await replica.applyMatrix(.arrange(4, .sort(.tag)), to: grouped.rules)
        let sorted = try await matrix()
        XCTAssertEqual(sorted.rules.quadrants[3]["sort"], .string("date"))
        XCTAssertThrowsError(try sorted.rules.applying(.arrange(4, .sort(.manual))))
        XCTAssertThrowsError(try sorted.rules.applying(.arrange(5, .group(.tag))))
        XCTAssertEqual(try sorted.rules.applying(.arrange(4, .reset)), sorted.rules.original)
        XCTAssertNil(sorted.placement(level: 4, moving: [root.key], before: nil))
        XCTAssertNotNil(sorted.placement(level: 4, moving: [note.key], before: root.key))
    }

    func testMatrixCaptureOlderSchemasCreateAndReopenWithoutChangingRules() async throws {
        let clock = AccountClock(zone: .gmt)
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-31T23:59:59Z"))
        for schema: Int64 in [1, 2] {
            let account = UUID()
            let replica = try open(account: account)
            try await replica.stage(fixture("v\(schema)"), schema: schema)
            var owner = try await defaultsWorkspace(replica)
            if schema == 2 {
                try await replica.applyMatrix(.complex, to: XCTUnwrap(PersonalMatrixRules(owner)))
                owner = try await defaultsWorkspace(replica)
            }
            let rules = try XCTUnwrap(PersonalMatrixRules(owner))
            let key = try await replica.createMatrixTask(" Test capture ", level: 3, rules: rules, clock: clock, now: now)
            let queued = try await defaultsWorkspace(open(account: account))
            XCTAssertEqual(queued.state.pending, [key])
            let task = try XCTUnwrap(queued.state.records[key])
            XCTAssertEqual(task.title, "Test capture")
            XCTAssertNil(task.payload["itemType"])
            XCTAssertEqual(task.payload["priority"], .integer(1))
            XCTAssertEqual(task.payload["tagIds"], schema == 1 ? nil : .array([]))
            XCTAssertEqual(task.payload["schedule"]?["start"]?.string, schema == 1 ? nil : "2026-12-31")
            XCTAssertThrowsError(try PersonalTaskCompletion(task, generation: rules.generation, now: now, action: .abandon))
            _ = try await replica.toggleCompletion(task, generation: rules.generation, now: now)
            let after = try await defaultsWorkspace(open(account: account))
            let closed = try XCTUnwrap(after.state.records[key])
            XCTAssertTrue(closed.isCompleted)
            XCTAssertEqual(closed.payload["completedAt"], .string("2026-12-31T23:59:59Z"))
            _ = try await replica.toggleCompletion(closed, generation: rules.generation)
            let reboot = try await defaultsWorkspace(open(account: account))
            XCTAssertEqual(reboot.state.records[key]?.payload, task.payload)
            XCTAssertEqual(reboot.state.localMatrix, owner.state.localMatrix)
            XCTAssertEqual(reboot.state.pending, [key])
        }
    }

    func testMatrixCaptureDestinationDatesTagsAndUnmetConditions() async throws {
        let clock = AccountClock(zone: .gmt)
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-31T23:59:59Z"))
        let empty: [String: WireValue] = [
            "projectIds": .array([]), "folderIds": .array([]), "tagIds": .array([]), "types": .array([]),
            "tagged": .bool(false), "untagged": .bool(false)
        ]
        for invalid in [false, true] {
            let account = UUID()
            let replica = try open(account: account)
            let input = try page { page in
                var images = try XCTUnwrap(page["entities"]?.array)
                let slot = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string("matrix") })
                var image = try XCTUnwrap(images[slot].object)
                var fields = try XCTUnwrap(image["payload"]?.object)
                var quadrants = try XCTUnwrap(fields["quadrants"]?.array)
                func set(_ index: Int, _ scope: [String: WireValue], dates: [String] = [], priorities: [Int64] = []) throws {
                    var rule = try XCTUnwrap(quadrants[index].object)
                    rule["dates"] = .array(dates.map(WireValue.string))
                    rule["priority"] = .array(priorities.map(WireValue.integer))
                    rule["scope"] = .object(empty.merging(scope) { _, new in new })
                    quadrants[index] = .object(rule)
                }
                if invalid {
                    try set(0, ["datePresets": .array([.string("recurring")])])
                    try set(1, ["projectIds": .array([.string("A-archive")])])
                    try set(2, ["types": .array([.string("note")])], priorities: [0])
                    try set(3, ["tagIds": .array([.string("missing")])])
                } else {
                    try set(0, ["folderIds": .array([.string("A-folder")]), "tagged": .bool(true)],
                            dates: ["later", "tomorrow", "overdue"], priorities: [3, 5])
                    try set(1, ["tagIds": .array([.string("A-tag"), .string("A-childTag")])])
                    try set(2, ["types": .array([.string("note")]), "projectIds": .array([.string("A-hidden")]),
                                "dateSpan": .object(["from": .integer(-8), "to": .integer(-3)])])
                    try set(3, [:], dates: ["undated", "later"], priorities: [1, 0])
                }
                fields["quadrants"] = .array(quadrants)
                image["payload"] = .object(fields)
                images[slot] = .object(image)
                for (key, payload) in [
                    ("captureDefaults", PersonalListChange.captureDefaults(nil, target: "A-line")),
                    ("defaultPriority", .object(["key": .string("defaultPriority"), "value": .integer(3)]))
                ] {
                    images.append(.object(["entityId": .string(key), "kind": .string("preference"),
                        "schemaVersion": .integer(3), "version": .string("1"), "deleted": .bool(false), "payload": payload]))
                }
                page["entities"] = .array(images)
            }
            try await replica.stage(input, schema: 3)
            let owner = try await defaultsWorkspace(replica)
            let rules = try XCTUnwrap(PersonalMatrixRules(owner))
            if invalid {
                for (i, expected) in [PersonalMatrix.CreationIssue.conditions, .destination, .notePriority, .conditions].enumerated() {
                    do {
                        try await replica.createMatrixTask("Rejected", level: i + 1, rules: rules, clock: clock, now: now)
                        XCTFail("Created an item that cannot match")
                    } catch let error as PersonalMatrix.CreationIssue { XCTAssertEqual(error, expected) }
                }
                let state = try await replica.snapshot()
                XCTAssertTrue(state.pending.isEmpty)
                XCTAssertEqual(state.drafts, 0)
                continue
            }
            for text in [" ", String(repeating: "🎯", count: 1025)] {
                XCTAssertThrowsError(try PersonalMatrix.create(in: owner, rules: rules, level: 1, title: text, clock: clock, now: now))
            }
            var keys: [RecordKey] = []
            for level in 1...4 {
                let key = try await replica.createMatrixTask("Scope \(level)", level: level, rules: rules, clock: clock, now: now)
                keys.append(key)
            }
            let fresh = try await defaultsWorkspace(open(account: account))
            let grid = try XCTUnwrap(PersonalMatrix(fresh, clock: clock, now: now))
            let rows = try keys.enumerated().map { i, key in
                try XCTUnwrap(grid.quadrants[i].rows.first { $0.id == key })
            }
            XCTAssertEqual(rows.map(\.record.projectID), ["A-board", "A-line", "A-hidden", "A-line"])
            XCTAssertEqual(rows.map { $0.record.payload["priority"]?.integer }, [5, 3, 0, 1])
            XCTAssertEqual(rows.map { $0.start?.value }, ["2027-01-01", nil, "2026-12-28", "2027-01-02"])
            XCTAssertEqual(rows.map { $0.record.payload["tagIds"] }, [.array([.string("A-childTag")]), .array([.string("A-tag")]), .array([]), .array([])])
            XCTAssertTrue(rows[2].record.isNote)
            XCTAssertThrowsError(try PersonalTaskCompletion(rows[2].record, generation: rules.generation, now: now))
            for (key, row) in owner.state.records {
                XCTAssertEqual(try row.payload.encoded(), try fresh.state.records[key]?.payload.encoded())
            }
            try await replica.applyMatrix(.simple, to: rules)
            do {
                try await replica.createMatrixTask("Stale", level: 1, rules: rules, clock: clock, now: now)
                XCTFail("Created using stale rules")
            } catch ReplicaError.staleRecord {}
            let after = try await replica.snapshot()
            XCTAssertEqual(after.pending, Set(keys + [rules.key]))
        }
    }

    func testMatrixScopePresentationTreeClockAndPresetPreservation() async throws {
        let replica = try open()
        let contract = try Contract.load(3)
        let empty: [String: WireValue] = [
            "projectIds": .array([]), "folderIds": .array([]), "tagIds": .array([]), "types": .array([]),
            "tagged": .bool(false), "untagged": .bool(false)
        ]
        let order: WireValue = .object(["groupBy": .string("none"), "orderBy": .string("manual"),
                                        "taskIds": .array([.string("A-note"), .string("A-root")])])
        let presentation: WireValue = .object(["groupBy": .string("none"), "orderBy": .string("manual"),
                                               "orders": .array([order])])
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            func change(_ id: String, _ edit: (inout [String: WireValue]) throws -> Void) throws {
                let index = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string(id) })
                var image = try XCTUnwrap(images[index].object)
                var fields = try XCTUnwrap(image["payload"]?.object)
                try edit(&fields)
                image["payload"] = .object(fields)
                images[index] = .object(image)
            }
            try change("A-Inbox") { $0["projectId"] = .string("A-hidden") }
            try change("A-slot1") { $0["projectId"] = .string("A-archive") }
            try change("matrix") { fields in
                var quadrants = try XCTUnwrap(fields["quadrants"]?.array)
                var rule = try XCTUnwrap(quadrants[0].object)
                rule["name"] = .string("Survey")
                rule["emoji"] = .string("⚓")
                rule["priority"] = .array([])
                rule["presentation"] = presentation
                var scope = empty
                scope["projectIds"] = .array([.string("A-board")])
                rule["scope"] = .object(scope)
                quadrants[0] = .object(rule)
                var recurrence = try XCTUnwrap(quadrants[1].object)
                recurrence["priority"] = .array([])
                scope = empty
                scope["datePresets"] = .array([.string("recurring")])
                recurrence["scope"] = .object(scope)
                quadrants[1] = .object(recurrence)
                var span = try XCTUnwrap(quadrants[2].object)
                span["priority"] = .array([])
                scope = empty
                scope["dateSpan"] = .object(["from": .integer(0), "to": .integer(0)])
                scope["untagged"] = .bool(true)
                span["scope"] = .object(scope)
                quadrants[2] = .object(span)
                fields["quadrants"] = .array(quadrants)
                XCTAssertTrue(contract.acceptsPayload("matrixSettings", .object(fields)))
                var bad = fields
                var invalid = quadrants
                invalid[2] = invalid[1]
                bad["quadrants"] = .array(invalid)
                XCTAssertFalse(contract.acceptsPayload("matrixSettings", .object(bad)))
                var duplicate = try XCTUnwrap(presentation.object)
                duplicate["orders"] = .array([order, order])
                rule["presentation"] = .object(duplicate)
                quadrants[0] = .object(rule)
                bad["quadrants"] = .array(quadrants)
                XCTAssertFalse(contract.acceptsPayload("matrixSettings", .object(bad)))
            }
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        var owner = try await defaultsWorkspace(replica)
        let march = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-02T23:59:59Z"))
        func projection(_ time: Date, folded: Set<String> = []) throws -> PersonalMatrix {
            try XCTUnwrap(PersonalMatrix(owner, clock: AccountClock(zone: .gmt), now: time, folded: folded))
        }
        let grid = try projection(march)
        let first = grid.quadrants[0]
        XCTAssertEqual(first.rows.map(\.id.id), ["A-note", "A-root", "A-level1", "A-level2", "A-level3", "A-level4"])
        XCTAssertEqual(first.rows.map(\.depth), [0, 0, 1, 2, 3, 4])
        XCTAssertTrue(first.rows[1].hasChildren)
        let midnight = try projection(march.addingTimeInterval(1), folded: ["A-root"])
        XCTAssertEqual(midnight.quadrants[0].rows.map(\.id.id), ["A-note", "A-root"])
        let repeats = grid.quadrants[1].rows
        XCTAssertTrue(repeats.allSatisfy { $0.record.occurrence != nil })
        XCTAssertTrue(repeats.contains { $0.id.id == "A-journal" })
        let today = grid.quadrants[2].rows.map(\.id.id)
        XCTAssertTrue(today.contains("A-slot0"))
        XCTAssertTrue(today.contains("A-range"))
        XCTAssertFalse(midnight.quadrants[2].rows.contains { $0.id.id == "A-slot0" })
        XCTAssertTrue(midnight.quadrants[2].rows.contains { $0.id.id == "A-range" })
        let all = Set(grid.quadrants.flatMap { $0.rows.map(\.id.id) })
        XCTAssertTrue(all.isDisjoint(with: ["A-Inbox", "A-completed", "A-abandoned", "A-slot1", "A-trash"]))
        XCTAssertFalse(grid.rules.canEdit(in: owner))
        owner.supportsMatrixFilters = true
        XCTAssertFalse(grid.rules.canEdit(in: owner))
        owner.supportsMatrixPresentation = true
        XCTAssertTrue(grid.rules.canEdit(in: owner))
        XCTAssertTrue(grid.rules.supports(.toggleCompleted, presentation: true))
        XCTAssertFalse(grid.rules.supports(.arrange(4, .sort(.date)), presentation: true))
        try await replica.applyMatrix(.toggleCompleted, to: grid.rules)
        do {
            try await replica.applyMatrix(.complex, to: grid.rules)
            XCTFail("Outdated settings replaced a newer toggle")
        } catch ReplicaError.staleRecord {}
        owner = try await defaultsWorkspace(open())
        let toggled = try projection(march)
        XCTAssertEqual(toggled.rules.quadrants, grid.rules.quadrants)
        XCTAssertTrue(toggled.quadrants[3].rows.contains { $0.id.id == "A-completed" && $0.section == .closed })
        XCTAssertFalse(toggled.quadrants[3].rows.contains { $0.id.id == "A-abandoned" })
        try await replica.applyMatrix(.complex, to: toggled.rules)
        owner = try await defaultsWorkspace(open())
        let changed = try projection(march)
        XCTAssertEqual(changed.quadrants[0].name, "Survey")
        XCTAssertEqual(changed.quadrants[0].emoji, "⚓")
        XCTAssertEqual(changed.rules.quadrants[0]["presentation"], presentation)
        XCTAssertEqual(changed.rules.quadrants[0]["scope"], .object(empty))
        XCTAssertNil(changed.rules.quadrants[3]["scope"])
        XCTAssertTrue(changed.rules.showCompleted)
        XCTAssertFalse(changed.quadrants.flatMap(\.rows).contains { $0.id.id == "A-note" })
    }

    func testMatrixDatabaseUpgradeKeepsFrozenEditAndLocalSettingsSeparate() async throws {
        var replica = try open()
        try await replica.stage(fixture("v2"), schema: 2)
        let task = try await replica.createInboxTask(title: "Drain pending before upgrade")
        let old = try await replica.prepare()
        try await replica.convertToEleventhFormat()
        replica = try open()
        let owner = try await defaultsWorkspace(replica)
        let rules = try XCTUnwrap(PersonalMatrixRules(owner))
        XCTAssertTrue(rules.canEdit(in: owner))
        try await replica.applyMatrix(.complex, to: rules)
        do {
            try await replica.applyMatrix(.simple, to: rules)
            XCTFail("Stale v2 editor overwrote the local preset")
        } catch ReplicaError.staleRecord {}
        let current = try await open().snapshot()
        XCTAssertEqual(current.pending, [task])
        XCTAssertEqual(current.localMatrix, try rules.applying(.complex))
        let again = try await replica.prepare()
        XCTAssertEqual(again.body, old.body)
        do {
            try await replica.prepareForUpgrade()
            XCTFail("Upgrade skipped an unsent task")
        } catch ReplicaError.staleRecord {}
    }

    func testMatrixOnlyExplicitV2UpgradeMigratesAndExistingSettingsWin() async throws {
        for mode in ["passive", "rejected", "interrupted", "existing"] {
            let profile = UUID()
            let replica = try open(account: profile)
            try await replica.stage(fixture("v2"), schema: 2)
            let owner = try await defaultsWorkspace(replica)
            let rules = try XCTUnwrap(PersonalMatrixRules(owner))
            try await replica.applyMatrix(.complex, to: rules)
            if mode != "passive" { try await replica.setMatrixUpgrade(true) }
            if mode == "rejected" { try await replica.setMatrixUpgrade(false) }
            let data = try page { page in
                if mode != "existing" {
                    page["entities"] = .array(try XCTUnwrap(page["entities"]?.array).filter { $0["kind"] != .string("matrixSettings") })
                }
            }
            let reboot = try open(account: profile)
            try await reboot.stage(data, schema: 3)
            let next = try await defaultsWorkspace(open(account: profile))
            let fresh = try XCTUnwrap(PersonalMatrixRules(next))
            XCTAssertNil(next.state.localMatrix)
            XCTAssertFalse(rules.canEdit(in: next))
            do {
                try await reboot.applyMatrix(.toggleCompleted, to: rules)
                XCTFail("Stale schema wrote after upgrade")
            } catch ReplicaError.staleRequest {}
            if mode == "interrupted" {
                XCTAssertEqual(next.state.pending, [fresh.key])
                XCTAssertEqual(fresh.original, try rules.applying(.complex))
                let request = try await reboot.prepare()
                let edits = try XCTUnwrap(WireValue.parse(request.body)["mutations"]?.array)
                XCTAssertEqual(edits.count, 1)
                XCTAssertEqual(edits[0]["kind"], .string("matrixSettings"))
                XCTAssertEqual(edits[0]["baseVersion"], .null)
            } else {
                XCTAssertTrue(next.state.pending.isEmpty)
                if mode == "existing" {
                    XCTAssertFalse(fresh.showCompleted)
                    XCTAssertEqual(fresh.quadrants.first?["priority"], .array([.integer(5)]))
                } else { XCTAssertNil(fresh.original) }
            }
        }
    }

    func testMatrixRailPreferenceExcludesWorkspaceWithoutMatrix() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            images.append(.object(["entityId": .string("desktopFeatures"), "kind": .string("preference"),
                "schemaVersion": .integer(3), "version": .string("1"), "deleted": .bool(false),
                "payload": .object(["key": .string("desktopFeatures"), "value": .object(["rail": .array([.string("focus")])])])]))
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let owner = try await defaultsWorkspace(replica)
        XCTAssertFalse(owner.matrixVisible)
        XCTAssertNil(PersonalMatrix(owner))
        XCTAssertNil(PersonalMatrixRules(owner))
    }

    func testNormalSavedFilterValidationReferencesAndAtomicCreate() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        var owner = try await defaultsWorkspace(replica)
        XCTAssertNil(PersonalFilterDraft(owner))
        owner.supportsFilterEditor = true
        let index = AccountSearch(owner)
        XCTAssertTrue(index.results("").isEmpty)
        let all = index.results(for: .init(), completed: true)
        XCTAssertTrue(all.contains { $0.id.id == "A-note" })
        XCTAssertTrue(all.contains { $0.id.id == "A-abandoned" })
        XCTAssertTrue(all.contains { $0.id.id == "A-completed" })
        XCTAssertFalse(all.contains { $0.id.id == "A-trash" || $0.project == "A-archive" })
        let ongoing = index.results(for: .init(), completed: false)
        XCTAssertFalse(ongoing.contains { $0.id.id == "A-completed" })
        XCTAssertTrue(ongoing.contains { $0.id.id == "A-abandoned" })
        let contract = try Contract.load(3)
        var draft = try XCTUnwrap(PersonalFilterDraft(owner))
        XCTAssertEqual(draft.issue, .empty)
        draft.name = "  \n  "
        XCTAssertEqual(draft.issue, .empty)
        draft.name = " #Test"
        XCTAssertEqual(draft.issue, .prefix)
        for forbidden in "\\/\":*?><|" {
            draft.name = "a" + String(forbidden)
            XCTAssertEqual(draft.issue, .invalid)
        }
        draft.name = String(repeating: "a", count: 64)
        XCTAssertNil(draft.issue)
        draft.icon = "💼"
        XCTAssertEqual(draft.issue, .invalid)
        draft.name = String(repeating: "a", count: 62)
        XCTAssertNil(draft.issue)
        draft.icon = ""
        let existing = try XCTUnwrap(PersonalSavedFilter.all(in: owner).first)
        draft.name = " " + existing.name + " "
        XCTAssertEqual(draft.issue, .duplicate)
        draft.name = existing.name.uppercased() == existing.name ? existing.name.lowercased() : existing.name.uppercased()
        XCTAssertNil(draft.issue)
        draft.name = "  Coast  "
        draft.rule[.assignee] = [.assignee("me")]
        XCTAssertNil(PersonalFilterDraft(owner, seed: draft.rule))
        draft.rule[.assignee] = []
        draft.rule[.tags] = [.tag("missing")]
        do { try await replica.saveFilter(draft); XCTFail("Unknown tag") }
        catch PersonalFilterDraft.Issue.reference {}
        draft.rule[.tags] = [.tag("A-tag")]
        draft.rule[.lists] = [.project("Inbox_A")]
        draft.rule[.dates] = [.span("2026-03-08", "2026-03-06")]
        XCTAssertEqual(draft.issue, .invalid)
        draft.rule[.dates] = [.span("2026-03-08", "2026-03-12")]
        draft.rule.words = "  Desk  "
        draft.rule[.status] = [.status("open")]
        let query = try draft.change(in: owner.state)
        XCTAssertEqual(query["conditions"]?.array?.map { $0.object?.keys.first ?? "" }, ["projectId", "tagId", "span", "keyword", "status"])
        XCTAssertEqual(PersonalFilterRule(query)?.words, "Desk")
        XCTAssertEqual(PersonalFilterRule(query)?.clauses, draft.rule.clauses)
        draft.rule = .init()
        let payload = try draft.change(in: owner.state)
        XCTAssertEqual(payload, .object(["name": .string("Coast"), "sortOrder": .string("0"), "match": .string("all"),
                                         "conditions": .array([]), "editorMode": .string("normal")]))
        var invalid = try XCTUnwrap(payload.object)
        invalid["editorMode"] = nil
        XCTAssertFalse(contract.acceptsPayload("savedFilter", .object(invalid)))
        invalid["editorMode"] = .string("advanced")
        XCTAssertFalse(contract.acceptsPayload("savedFilter", .object(invalid)))
        invalid["editorMode"] = .string("normal")
        invalid["match"] = .string("any")
        XCTAssertFalse(contract.acceptsPayload("savedFilter", .object(invalid)))
        invalid["match"] = .string("all")
        invalid["conditions"] = .array([.object(["folderId": .string("A-group")])])
        XCTAssertEqual(PersonalFilterRule(.object(invalid))?[.lists], [.folder("A-group")])
        invalid["conditions"] = .array([.object(["unknown": .string("A-group")])])
        XCTAssertNil(PersonalFilterRule(.object(invalid)))
        let original = owner.state
        let stale = ReplicaSnapshot(generation: "different", sequence: original.sequence, schema: 3, paused: false,
                                    records: original.records, pending: [], drafts: 0)
        let paused = ReplicaSnapshot(generation: original.generation, sequence: original.sequence, schema: 3, paused: true,
                                     records: original.records, pending: [], drafts: 0)
        XCTAssertThrowsError(try draft.change(in: stale))
        XCTAssertThrowsError(try draft.change(in: paused))
        var racing = try XCTUnwrap(PersonalFilterDraft(owner))
        racing.name = "Coast"
        try await replica.saveFilter(draft)
        do { try await replica.saveFilter(racing); XCTFail("Racing duplicate") }
        catch PersonalFilterDraft.Issue.duplicate {}
        do { try await replica.saveFilter(draft); XCTFail("Same identity") }
        catch ReplicaError.staleRecord {}
        let reopened = try await open().snapshot()
        XCTAssertEqual(reopened.pending, [draft.key])
        XCTAssertEqual(reopened.records[draft.key]?.payload, payload)
        for (key, value) in original.records {
            XCTAssertEqual(try value.payload.encoded(), try reopened.records[key]?.payload.encoded())
        }
    }

    func testPersonalTagNameColorParentAndStaleEditGuards() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await defaultsWorkspace(replica)
        let root = try XCTUnwrap(before.state.records.values.first { $0.key.id == "A-tag" })
        let child = try XCTUnwrap(before.state.records.values.first { $0.key.id == "A-childTag" })
        let other = try XCTUnwrap(root.payload["name"]?.string)
        var newTag = try XCTUnwrap(PersonalTag(before))
        for name in ["", "   "] {
            newTag.name = name
            XCTAssertEqual(newTag.issue, .empty)
        }
        for name in ["a b", "a#b", "a:b", "a\"b", "a*b", "a?b", "a<b", "a>b", "a|b", "a/b", "a\\b", "a\tb",
                     String(repeating: "🏔", count: 33)] {
            newTag.name = name
            XCTAssertEqual(newTag.issue, .invalidName, name)
        }
        newTag.name = other.uppercased()
        XCTAssertEqual(newTag.issue, .duplicate)
        newTag.name = String(repeating: "🏔", count: 32)
        newTag.color = "tomato"
        XCTAssertEqual(newTag.issue, .color)
        newTag.color = "#00AafF"
        newTag.parent = child.key.id
        XCTAssertEqual(newTag.issue, .depth)
        newTag.parent = newTag.key.id
        XCTAssertEqual(newTag.issue, .depth)
        newTag.parent = root.key.id
        XCTAssertNil(newTag.issue)
        try await replica.saveTag(newTag)
        var old = try XCTUnwrap(PersonalTag(before, original: child))
        old.name = "Harbor"
        old.color = "#FF6161"
        try await replica.saveTag(old)
        old.name = "Another"
        do { try await replica.saveTag(old); XCTFail() } catch ReplicaError.staleRecord {}
        var conflict = try XCTUnwrap(PersonalTag(before, name: "haRboR"))
        XCTAssertNil(conflict.issue)
        do { try await replica.saveTag(conflict); XCTFail() } catch PersonalTag.Issue.duplicate {}
        let after = try await defaultsWorkspace(open())
        XCTAssertEqual(after.state.pending, [newTag.key, child.key])
        XCTAssertEqual(after.state.records[child.key]?.payload["sortOrder"], child.payload["sortOrder"])
        XCTAssertEqual(after.state.records[child.key]?.payload["parentTagId"], .string(root.key.id))
        XCTAssertEqual(after.state.records[child.key]?.payload["color"], .string("#FF6161"))
        let label = try XCTUnwrap(after.state.records[newTag.key])
        XCTAssertEqual(label.payload["parentTagId"], .string(root.key.id))
        XCTAssertEqual(label.payload["color"], .string("#00AafF"))
        let previous = before.state.records.values.filter { $0.key.kind == "tag" }.compactMap(\.rank).max()
        XCTAssertEqual(label.rank, try XCTUnwrap(previous) + 1)
        let parent = try XCTUnwrap(PersonalTag(after, original: root))
        XCTAssertFalse(parent.allowsParent)
        conflict.parent = label.key.id
        conflict.name = "Deep"
        do { try await replica.saveTag(conflict); XCTFail() } catch PersonalTag.Issue.depth {}
        for (key, image) in before.state.records where key != child.key {
            XCTAssertEqual(try after.state.records[key]?.payload.encoded(), try image.payload.encoded())
        }
    }

    func testPersonalTagOrdinalComparisonAvoidsExpansionOrNormalization() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await defaultsWorkspace(replica)
        for name in ["Море", "Été", "SS", "S", "I", "ᾈ"] {
            try await replica.saveTag(XCTUnwrap(PersonalTag(before, name: name)))
        }
        let after = try await defaultsWorkspace(replica)
        for variant in ["мОРЕ", "été", "ss", "s", "i", "ᾀ"] {
            XCTAssertEqual(PersonalTag(after, name: variant)?.issue, .duplicate, variant)
        }
        for distinct in ["E\u{301}té", "ß", "ſ", "ı"] {
            XCTAssertNil(PersonalTag(after, name: distinct)?.issue, distinct)
        }
    }

    func testPersonalTagContextReplacesDefaultsAndParentUnionKeepsOneTask() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            images.append(.object(["entityId": .string("captureDefaults"), "kind": .string("preference"),
                "schemaVersion": .integer(3), "version": .string("1"), "deleted": .bool(false),
                "payload": .object(["key": .string("captureDefaults"), "value": .object([
                    "date": .string("none"), "projectId": .null, "durationMinutes": .null, "timedReminder": .null,
                    "allDayReminder": .null, "recognizeDate": .bool(true), "tagIds": .array([.string("A-tag")])
                ])])]))
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let owner = try await defaultsWorkspace(replica)
        let child = try XCTUnwrap(owner.captureTags.first { $0.key.id == "A-childTag" })
        let root = try XCTUnwrap(owner.captureTags.first { $0.key.id == "A-tag" })
        let draft = CaptureDraft("Gauge")
        XCTAssertEqual(draft.selectedTags(in: owner), [root])
        XCTAssertEqual(draft.selectedTags(in: owner, context: child), [child])
        let clear = draft.togglingTag(child, in: owner, context: child)
        XCTAssertTrue(clear.selectedTags(in: owner, context: child).isEmpty)
        let first = try await replica.createInboxTask(title: "Only child", contextTag: child)
        let both = try await replica.createInboxTask(title: "Both", references: [root], contextTag: child)
        let neither = try await replica.createInboxTask(title: "No defaults", excludedTags: clear.excludedTags, contextTag: child)
        let after = try await defaultsWorkspace(open())
        XCTAssertEqual(after.state.records[first]?.payload["tagIds"], .array([.string(child.key.id)]))
        XCTAssertEqual(after.state.records[both]?.payload["tagIds"], .array([.string(child.key.id), .string(root.key.id)]))
        XCTAssertEqual(after.state.records[neither]?.payload["tagIds"], .array([]))
        let lists = PersonalLists(after)
        for tag in [child, root] {
            let rows = lists.rows(tag: tag.key.id, includingCompleted: true)
            XCTAssertEqual(rows.filter { $0.id == first.id }.count, 1)
            XCTAssertEqual(rows.filter { $0.id == both.id }.count, 1)
            XCTAssertFalse(rows.contains { $0.id == neither.id })
        }
    }

    func testTaskTagPickerSearchStageOrderAndFreshness() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let key = try await replica.createInboxTask(title: "Entry")
        let start = try await defaultsWorkspace(replica)
        let item = try XCTUnwrap(start.state.records[key])
        var draft = try XCTUnwrap(PersonalTaskTags(start, selection: [item]))
        XCTAssertFalse(draft.batch)
        XCTAssertFalse(draft.canCreate("    "))
        XCTAssertFalse(draft.offersCreation(" tRaVeL "))
        XCTAssertFalse(draft.canCreate(" tRaVeL "))
        XCTAssertTrue(draft.offersCreation(" deCk "))
        XCTAssertTrue(draft.canCreate(" deCk "))
        XCTAssertFalse(draft.canCreate("de:ck"))
        XCTAssertEqual(draft.matches(" raV ").map(\.key.id), ["A-tag"])
        XCTAssertEqual(draft.matches("PRi").map(\.key.id), ["A-childTag"])
        draft.toggle("A-childTag")
        draft.toggle("A-tag")
        draft.toggle("unknown")
        XCTAssertEqual(draft.checked, ["A-childTag", "A-tag"])
        XCTAssertEqual(try draft.changes(in: start.state).first?.1["tagIds"], .array([.string("A-tag"), .string("A-childTag")]))
        try await replica.saveTaskTags(draft)
        let after = try await defaultsWorkspace(open())
        var expected = try XCTUnwrap(item.payload.object)
        expected["tagIds"] = .array([.string("A-tag"), .string("A-childTag")])
        XCTAssertEqual(after.state.records[key]?.payload, .object(expected))
        do { try await replica.saveTaskTags(draft); XCTFail() } catch ReplicaError.staleRecord {}
        let fresh = try XCTUnwrap(after.state.records[key])
        let same = try XCTUnwrap(PersonalTaskTags(after, selection: [fresh]))
        XCTAssertTrue(try same.changes(in: after.state).isEmpty)
        let original = try XCTUnwrap(same.tags.first { $0.key.id == "A-tag" })
        var edit = try XCTUnwrap(PersonalTag(after, original: original))
        edit.name = "Renamed"
        try await replica.saveTag(edit)
        do { try await replica.saveTaskTags(same); XCTFail() } catch ReplicaError.staleRecord {}
    }

    func testTaskTagPickerBatchAddsMissingThenRemovesAllWithoutChangingOtherFields() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let first = try await replica.createInboxTask(title: "First")
        let second = try await replica.createInboxTask(title: "Second")
        let before = try await defaultsWorkspace(replica)
        let a = try XCTUnwrap(before.state.records[first])
        let b = try XCTUnwrap(before.state.records[second])
        XCTAssertNil(PersonalTaskTags(before, selection: []))
        XCTAssertNil(PersonalTaskTags(before, selection: [a, a]))
        var single = try XCTUnwrap(PersonalTaskTags(before, selection: [a]))
        single.toggle("A-childTag")
        try await replica.saveTaskTags(single)
        let partial = try await defaultsWorkspace(replica)
        let changed = try XCTUnwrap(partial.state.records[first])
        var batch = try XCTUnwrap(PersonalTaskTags(partial, selection: [changed, b]))
        XCTAssertTrue(batch.batch)
        XCTAssertTrue(batch.canCreate(""))
        XCTAssertFalse(batch.canCreate("Travel"))
        XCTAssertFalse(batch.checked.contains("A-childTag"))
        batch.toggle("A-childTag")
        XCTAssertEqual(try batch.changes(in: partial.state).map { $0.0.key }, [second])
        try await replica.saveTaskTags(batch)
        let both = try await defaultsWorkspace(replica)
        var remove = try XCTUnwrap(PersonalTaskTags(both, selection: [first, second].compactMap { both.state.records[$0] }))
        XCTAssertTrue(remove.checked.contains("A-childTag"))
        XCTAssertEqual(remove.matches("✓").map(\.key.id), ["A-childTag"])
        remove.toggle("A-childTag")
        try await replica.saveTaskTags(remove)
        let restored = try await defaultsWorkspace(open())
        XCTAssertEqual(restored.state.records[first]?.payload, a.payload)
        XCTAssertEqual(restored.state.records[second]?.payload, b.payload)
        var stale = try XCTUnwrap(PersonalTaskTags(restored, selection: [a, b]))
        stale.toggle("A-tag")
        try await replica.saveTaskTitle(b, generation: restored.state.generation, title: "Later")
        do { try await replica.saveTaskTags(stale); XCTFail() } catch ReplicaError.staleRecord {}
        let untouched = try await defaultsWorkspace(open())
        XCTAssertEqual(untouched.state.records[first]?.payload, a.payload)
        XCTAssertEqual(untouched.state.records[second]?.title, "Later")
    }

    func testTaskTagPickerLimitAndRichTextSurviveRejectedBatch() async throws {
        let replica = try open()
        let input = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            var full = try XCTUnwrap(images.first { $0["entityId"] == .string("A-root") }?.object)
            var fields = try XCTUnwrap(full["payload"]?.object)
            let ids = (1...64).map { "TestTag-\($0)" }
            for (index, id) in ids.enumerated() {
                images.append(.object(["entityId": .string(id), "kind": .string("tag"), "schemaVersion": .integer(3),
                    "version": .string("1"), "deleted": .bool(false), "payload": .object([
                        "name": .string(id), "sortOrder": .string(String(index + 50)), "color": .null, "parentTagId": .null
                    ])]))
            }
            fields["tagIds"] = .array(ids.map(WireValue.string))
            full["entityId"] = .string("TestFull")
            full["payload"] = .object(fields)
            images.append(.object(full))
            page["entities"] = .array(images)
        }
        try await replica.stage(input, schema: 3)
        let before = try await defaultsWorkspace(replica)
        let full = try XCTUnwrap(before.state.records.values.first { $0.key.id == "TestFull" })
        let task = try XCTUnwrap(before.state.records.values.first { $0.key.id == "A-root" })
        var group = try XCTUnwrap(PersonalTaskTags(before, selection: [task, full]))
        group.toggle("A-tag")
        do { try await replica.saveTaskTags(group); XCTFail() } catch PersonalTaskTags.Issue.tooMany {}
        let after = try await defaultsWorkspace(open())
        XCTAssertTrue(after.state.pending.isEmpty)
        for record in [full, task] {
            XCTAssertEqual(try after.state.records[record.key]?.payload.encoded(), try record.payload.encoded())
        }
        var replace = try XCTUnwrap(PersonalTaskTags(after, selection: [full]))
        replace.toggle("TestTag-64")
        replace.toggle("A-tag")
        try await replica.saveTaskTags(replace)
        let settled = try await defaultsWorkspace(open())
        var expected = try XCTUnwrap(full.payload.object)
        let remaining = (1...63).map { WireValue.string("TestTag-\($0)") }
        expected["tagIds"] = .array(remaining + [.string("A-tag")])
        XCTAssertEqual(try settled.state.records[full.key]?.payload.encoded(), try WireValue.object(expected).encoded())
    }

    private func tagMergeFixture(members: Int = 0) throws -> Data {
        try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            func tag(_ id: String, _ parent: String? = nil, rank: String = "60") -> WireValue {
                .object(["entityId": .string(id), "kind": .string("tag"), "schemaVersion": .integer(3),
                         "version": .string("1"), "deleted": .bool(false), "payload": .object([
                            "name": .string(id), "sortOrder": .string(rank), "color": .null,
                            "parentTagId": parent.map(WireValue.string) ?? .null
                         ])])
            }
            images.append(tag("MergeSrc", rank: "40"))
            images.append(tag("MergeDest", rank: "50"))
            for index in 0..<members { images.append(tag("Member-\(index)", "MergeSrc")) }
            page["entities"] = .array(images)
        }
    }

    func testTagMergeRequiresEligibleDestinationAndPreservesTargetOrderOnConflict() async throws {
        let replica = try open()
        try await replica.stage(tagMergeFixture(members: 2), schema: 3)
        let before = try await defaultsWorkspace(replica)
        let source = try XCTUnwrap(before.state.records.values.first { $0.key.id == "MergeSrc" })
        let child = try XCTUnwrap(before.state.records.values.first { $0.key.id == "Member-0" })
        var draft = try XCTUnwrap(PersonalTagMerge(source, in: before))
        for id in ["MergeSrc", "Member-0", "A-childTag", "absent"] {
            draft.target = id
            XCTAssertNil(draft.destination)
            do { try await replica.mergeTag(draft); XCTFail() } catch PersonalTagMerge.Issue.target {}
        }
        draft.target = "A-tag"
        try await replica.mergeTag(draft)
        do { try await replica.mergeTag(draft); XCTFail() } catch ReplicaError.staleRecord {}
        let queued = try await defaultsWorkspace(open())
        XCTAssertEqual(queued.state.pending, [source.key])
        XCTAssertTrue(queued.state.records[source.key]?.deleted == true)
        XCTAssertEqual(queued.state.records[child.key]?.tagParent, "A-tag")
        let current = try XCTUnwrap(queued.state.records[child.key])
        var edit = try XCTUnwrap(PersonalTag(queued, original: current))
        edit.name = "Later"
        try await replica.saveTag(edit)
        let batch = try await replica.prepare()
        let operations = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(operations.count, 1)
        XCTAssertEqual(operations.first?["operation"], .string("mergeTag"))
        XCTAssertEqual(operations.first?["payload"], .object(["targetId": .string("A-tag")]))
        XCTAssertEqual(operations.first?["baseVersion"], .string("1"))
        let replay = try await open().prepare()
        XCTAssertEqual(replay.body, batch.body)
        let receipt = WireValue.object(["status": .string("conflict"), "mutationId": .string(batch.ids[0]), "current": .null])
        let data = try response(batch, results: [receipt], groups: [], through: before.state.sequence, more: false)
        _ = try await replica.apply(data, to: batch)
        let restored = try await open().snapshot()
        XCTAssertTrue(restored.pending.isEmpty)
        XCTAssertEqual(restored.drafts, 2)
        for (key, original) in before.state.records { XCTAssertEqual(restored.records[key]?.payload, original.payload) }
        let parked = try await replica.parkedDrafts()
        XCTAssertTrue(parked.contains { $0.savedFields.contains("mergeTag") && $0.savedFields.contains("A-tag") })
    }

    func testTagMergeMaximumGroupPromotesChildrenOnlyWhenDestinationIsEmpty() async throws {
        let replica = try open()
        try await replica.stage(tagMergeFixture(members: 64), schema: 3)
        let before = try await defaultsWorkspace(replica)
        let source = try XCTUnwrap(before.state.records.values.first { $0.key.id == "MergeSrc" })
        var draft = try XCTUnwrap(PersonalTagMerge(source, in: before))
        draft.target = "MergeDest"
        do { try await replica.mergeTag(draft); XCTFail() } catch PersonalTagMerge.Issue.tooManyMembers {}
        let rolled = try await open().snapshot()
        XCTAssertTrue(rolled.pending.isEmpty)
        XCTAssertEqual(rolled.records.values.filter { $0.tagParent == "MergeSrc" }.count, 64)
        let edge = try open(account: UUID())
        try await edge.stage(tagMergeFixture(members: 63), schema: 3)
        let owner = try await defaultsWorkspace(edge)
        let root = try XCTUnwrap(owner.state.records.values.first { $0.key.id == "MergeSrc" })
        var allowed = try XCTUnwrap(PersonalTagMerge(root, in: owner))
        allowed.target = "MergeDest"
        try await edge.mergeTag(allowed)
        let after = try await edge.snapshot()
        XCTAssertEqual(after.pending, [root.key])
        XCTAssertEqual(after.records.values.filter { $0.key.id.hasPrefix("Member-") && $0.tagParent == nil }.count, 63)
    }

    func testTagMergeMigrationReopensNinthFormatWithoutChangingFrozenRequest() async throws {
        let replica = try open()
        try await replica.stage(tagMergeFixture(), schema: 3)
        let before = try await defaultsWorkspace(replica)
        let source = try XCTUnwrap(before.state.records.values.first { $0.key.id == "MergeSrc" })
        var edit = try XCTUnwrap(PersonalTag(before, original: source))
        edit.name = "Signal"
        try await replica.saveTag(edit)
        let batch = try await replica.prepare()
        try await replica.convertToNinthFormat()
        let restored = try open()
        let retry = try await restored.prepare()
        XCTAssertEqual(batch.body, retry.body)
        var stale = try XCTUnwrap(PersonalTagMerge(source, in: before))
        stale.target = "MergeDest"
        do { try await restored.mergeTag(stale); XCTFail() } catch ReplicaError.staleRecord {}
        let current = try await restored.snapshot()
        XCTAssertEqual(current.records[source.key]?.tagName, "Signal")
        XCTAssertEqual(current.pending, [source.key])
    }

    func testTagRemovalAndMoveRejectMixedScopesAndStaleRows() async throws {
        let replica = try open()
        try await replica.stage(tagMergeFixture(members: 3), schema: 3)
        let before = try await defaultsWorkspace(replica)
        let root = try XCTUnwrap(before.state.records.values.first { $0.key.id == "MergeSrc" })
        let first = try XCTUnwrap(before.state.records.values.first { $0.key.id == "Member-0" })
        let other = try XCTUnwrap(before.state.records.values.first { $0.key.id == "A-childTag" })
        let middle = try XCTUnwrap(before.state.records.values.first { $0.key.id == "Member-1" })
        let last = try XCTUnwrap(before.state.records.values.first { $0.key.id == "Member-2" })
        let list = try XCTUnwrap(before.state.records.values.first { $0.key.id == "A-board" })
        let folder = try XCTUnwrap(before.state.records.values.first { $0.key.kind == "listGroup" })
        for item in [root, first, other, list, folder] {
            XCTAssertNil(PersonalListMove(moving: first, relativeTo: item, after: false))
            XCTAssertNil(PersonalListMove(moving: item, relativeTo: first, after: true))
        }
        let edge = try XCTUnwrap(PersonalListMove(moving: first, down: false))
        try await replica.move(edge, generation: before.state.generation)
        let unchanged = try await replica.snapshot()
        XCTAssertTrue(unchanged.pending.isEmpty)
        let move = try XCTUnwrap(PersonalListMove(moving: last, relativeTo: first, after: true))
        do { try await replica.move(move, generation: "stale"); XCTFail() } catch ReplicaError.staleRequest {}
        try await replica.move(move, generation: before.state.generation)
        let after = try await defaultsWorkspace(open())
        let siblings = PersonalLists(after).tags.filter { $0.tagParent == root.key.id }
        XCTAssertEqual(siblings.map(\.key), [first.key, last.key, middle.key])
        XCTAssertEqual(siblings.map(\.rank), [0, 134_217_728, 268_435_456])
        for item in [root, other, list, folder] { XCTAssertEqual(after.state.records[item.key]?.payload, item.payload) }
        do { try await replica.move(move, generation: before.state.generation); XCTFail() } catch ReplicaError.staleRecord {}
        do { try await replica.deleteTag(last, generation: before.state.generation); XCTFail() } catch ReplicaError.staleRecord {}
        do { try await replica.deleteTag(list, generation: before.state.generation); XCTFail() } catch ReplicaError.staleRequest {}
        try await replica.deleteTag(root, generation: before.state.generation)
        let promoted = try await replica.snapshot()
        for row in siblings {
            let item = try XCTUnwrap(promoted.records[row.key])
            XCTAssertNil(item.tagParent)
            XCTAssertEqual(item.rank, row.rank)
            XCTAssertEqual(item.tagName, row.tagName)
        }
    }

    func testTagRemovalMaximumAndConflictRestoreAllChildren() async throws {
        let replica = try open()
        try await replica.stage(tagMergeFixture(members: 64), schema: 3)
        let initial = try await replica.snapshot()
        let root = try XCTUnwrap(initial.records.values.first { $0.key.id == "MergeSrc" })
        do { try await replica.deleteTag(root, generation: initial.generation); XCTFail() }
        catch PersonalTagMerge.Issue.tooManyMembers {}
        let rolled = try await replica.snapshot()
        XCTAssertTrue(rolled.pending.isEmpty)
        XCTAssertEqual(rolled.records.values.filter { $0.tagParent == "MergeSrc" }.count, 64)
        let edge = try open(account: UUID())
        try await edge.stage(tagMergeFixture(members: 63), schema: 3)
        let owner = try await edge.snapshot()
        let source = try XCTUnwrap(owner.records.values.first { $0.key.id == "MergeSrc" })
        try await edge.deleteTag(source, generation: owner.generation)
        let batch = try await edge.prepare()
        let mutations = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        XCTAssertEqual(mutations.count, 1)
        XCTAssertEqual(mutations[0]["operation"], .string("delete"))
        XCTAssertEqual(mutations[0]["payload"], .null)
        let receipt = WireValue.object(["status": .string("conflict"), "mutationId": .string(batch.ids[0]), "current": .null])
        let data = try response(batch, results: [receipt], groups: [], through: owner.sequence, more: false)
        _ = try await edge.apply(data, to: batch)
        let restored = try await edge.snapshot()
        XCTAssertTrue(restored.pending.isEmpty)
        XCTAssertEqual(restored.drafts, 1)
        for (key, original) in owner.records { XCTAssertEqual(restored.records[key]?.payload, original.payload) }
    }

    func testListSectionCreateRenameAndReplayDoesNotRewriteTaskPayloads() async throws {
        let replica = try open()
        try await replica.stage(sortedSections(), schema: 3)
        let before = try await replica.snapshot()
        func order(_ state: ReplicaSnapshot) throws -> PersonalListOrder {
            try XCTUnwrap(sectionLists(state, replica).orders["A-board"])
        }
        let start = try order(before)
        var draft = try XCTUnwrap(PersonalListSection(start))
        let inputs: [(String, PersonalListSection.Issue)] = [
            (" \u{2003}", .empty), (" South ", .duplicate), (String(repeating: "🏁", count: 33), .invalidName)
        ] + "#\\/:\"*?<>|".map { ("a" + String($0) + "b", .invalidName) }
        for (text, issue) in inputs {
            draft.name = text
            XCTAssertEqual(draft.issue, issue)
            do { try await replica.saveSection(draft); XCTFail() }
            catch let failure as PersonalListSection.Issue { XCTAssertEqual(failure, issue) }
        }
        draft.name = String(repeating: "🏁", count: 32)
        XCTAssertNil(draft.issue)
        draft.name = " south "
        try await replica.saveSection(draft)
        let added = try await replica.snapshot()
        XCTAssertEqual(added.pending, [draft.key])
        XCTAssertEqual(added.records[draft.key]?.payload["sortOrder"], .string("268435458"))
        XCTAssertEqual(added.records[draft.key]?.payload["name"], .string("south"))
        var rename = try XCTUnwrap(PersonalListSection(order(added), editing: draft.key.id))
        XCTAssertTrue(rename.unchanged)
        try await replica.saveSection(rename)
        rename.name = "Deck e\u{301}"
        try await replica.saveSection(rename)
        do { try await replica.saveSection(rename); XCTFail() } catch ReplicaError.staleRecord {}
        let after = try await open().snapshot()
        let newRow = try XCTUnwrap(after.records[draft.key])
        XCTAssertEqual(newRow.payload["sortOrder"], .string("268435458"))
        XCTAssertEqual(newRow.payload["name"]?.string?.utf8.map { $0 }, Array(rename.name.utf8))
        for (key, row) in before.records {
            XCTAssertEqual(try after.records[key]?.payload.encoded(), try row.payload.encoded())
        }
        let frozen = try await replica.prepare()
        let mutations = try XCTUnwrap(WireValue.parse(frozen.body)["mutations"]?.array)
        XCTAssertEqual(mutations.count, 1)
        XCTAssertEqual(mutations.first?["baseVersion"], .null)
        XCTAssertEqual(mutations.first?["entityId"], .string(draft.key.id))
        let again = try await open().prepare()
        XCTAssertEqual(frozen.body, again.body)
    }

    func testListSectionNeighborSaturationAndStaleGrouping() async throws {
        let replica = try open()
        try await replica.stage(sortedSections(), schema: 3)
        let state = try await replica.snapshot()
        let order = try XCTUnwrap(sectionLists(state, replica).orders["A-board"])
        XCTAssertNil(PersonalListSection(order, editing: "S-empty", beside: "S-empty"))
        XCTAssertNil(PersonalListSection(order, editing: "A-board"))
        XCTAssertNil(PersonalListSection(order, beside: "S-missing"))
        let oldList = try XCTUnwrap(sectionLists(state, replica, capable: false).orders["A-board"])
        XCTAssertNil(PersonalListSection(oldList))
        var add = try XCTUnwrap(PersonalListSection(order, beside: "S-south", after: false))
        add.name = "Center"
        try await replica.saveSection(add)
        let changed = try await replica.snapshot()
        let current = try XCTUnwrap(sectionLists(changed, replica).orders["A-board"])
        XCTAssertEqual(current.columns.map(\.key.id), ["A-column", add.key.id, "S-south", "S-empty"])
        XCTAssertEqual(current.columns.map { $0.payload["sortOrder"]?.string }, ["0", "134217728", "268435456", "536870912"])
        let move = try XCTUnwrap(PersonalListSection(current, editing: "S-empty", beside: add.key.id))
        try await replica.saveSection(move)
        let moved = try await replica.snapshot()
        let next = try XCTUnwrap(sectionLists(moved, replica).orders["A-board"])
        XCTAssertEqual(next.columns.map(\.key.id), ["A-column", add.key.id, "S-empty", "S-south"])
        var late = try XCTUnwrap(PersonalListSection(next, editing: "A-column"))
        late.name = "Late rename"
        try await replica.changeOrder(next, to: .group(.priority))
        do { try await replica.saveSection(late); XCTFail() } catch ReplicaError.staleRecord {}
        let final = try await replica.snapshot()
        let grouped = try XCTUnwrap(sectionLists(final, replica).orders["A-board"])
        XCTAssertNil(PersonalListSection(grouped))
        XCTAssertEqual(grouped.columns.first?.payload, order.columns.first?.payload)
    }

    func testListSectionQuickAddUsesCurrentColumnOrExplicitListAndRejectsMissingHeading() async throws {
        let replica = try open()
        try await replica.stage(sortedSections(), schema: 3)
        var owner = try await defaultsWorkspace(replica)
        owner.supportsListPresentation = true
        let lists = PersonalLists(owner)
        let order = try XCTUnwrap(lists.orders["A-board"])
        let target = try XCTUnwrap(PersonalListSection.Capture(order, section: .column("S-south")))
        XCTAssertNil(PersonalListSection.Capture(order, section: .pinned))
        XCTAssertNil(PersonalListSection.Capture(order, section: .column("unknown")))
        let inbox = try XCTUnwrap(lists.orders[replica.inbox])
        let unavailable = PersonalListOrder(inbox.project, columns: order.columns, owner: owner)
        let stale = try XCTUnwrap(PersonalListSection.Capture(unavailable, section: .column("S-south")))
        do {
            _ = try await replica.createInboxTask(title: "Missing", placement: .top, section: stale)
            XCTFail("Accepted a column outside the current list")
        } catch CaptureIssue.missingSection {}
        let task = try await replica.createInboxTask(title: "Survey", placement: .top, section: target)
        let other = try XCTUnwrap(owner.captureLists(russian: false).first { $0.key.id == "A-line" })
        let redirected = try await replica.createInboxTask(title: "Elsewhere", references: [other], placement: .top,
                                                           section: target)
        let state = try await replica.snapshot()
        XCTAssertEqual(state.pending, [task, redirected])
        XCTAssertEqual(state.records[task]?.projectID, "A-board")
        XCTAssertEqual(state.records[task]?.payload["columnId"], .string("S-south"))
        XCTAssertEqual(state.records[redirected]?.projectID, "A-line")
        XCTAssertEqual(state.records[redirected]?.payload["columnId"], .null)
    }

    private func sectionTransferFixture(board: Bool) throws -> Data {
        try page { page in
            var rows = try XCTUnwrap(page["entities"]?.array)
            let column = try XCTUnwrap(rows.first { $0["entityId"] == .string("A-column") }?.object)
            var peer = column
            peer["entityId"] = .string("J-full")
            peer["payload"] = .object(["projectId": .string("A-empty"), "name": .string("Full"),
                                       "sortOrder": .string(String(Int64.max))])
            rows.append(.object(peer))
            for i in rows.indices {
                guard var row = rows[i].object, var fields = row["payload"]?.object else { continue }
                switch row["entityId"]?.string {
                case "A-board": fields["layout"] = .string(board ? "board" : "list")
                case "A-hidden": fields["listType"] = .string("note")
                case "A-level1":
                    fields["pinned"] = .bool(true)
                    fields["columnId"] = .null
                case "A-level2": fields["columnId"] = .null
                case "A-completed":
                    fields["projectId"] = .string("A-board")
                    fields["columnId"] = .string("A-column")
                case "A-daily":
                    fields["projectId"] = .string("A-board")
                    var task = try XCTUnwrap(fields["template"]?.object)
                    task["projectId"] = .string("A-board")
                    task["columnId"] = .string("A-column")
                    fields["template"] = .object(task)
                default: continue
                }
                row["payload"] = .object(fields)
                rows[i] = .object(row)
            }
            page["entities"] = .array(rows)
        }
    }

    func testSectionTransferListAndBoardMoveDifferentMembersAndPreserveTaskFields() async throws {
        for board in [false, true] {
            let replica = try open(account: UUID())
            try await replica.stage(sectionTransferFixture(board: board), schema: 3)
            var owner = try await defaultsWorkspace(replica)
            let records = owner.state.records
            func key(_ id: String) throws -> RecordKey { try XCTUnwrap(records.keys.first { $0.id == id }) }
            let column = try key("A-column")
            XCTAssertNil(PersonalSectionTransfer(column, fromList: !board, in: owner))
            owner.supportsSectionTransfers = true
            XCTAssertNil(PersonalSectionTransfer(column, fromList: board, in: owner))
            let pick = try XCTUnwrap(PersonalSectionTransfer(column, fromList: !board, in: owner))
            XCTAssertEqual(pick.matches(" sOmEdAy ").map(\.key.id), ["A-empty"])
            XCTAssertTrue(pick.matches("Observations").isEmpty)
            for id in ["A-board", "A-archive", "A-hidden"] {
                do { try await replica.moveSection(pick, to: key(id)); XCTFail("Accepted \(id)") }
                catch let error as PersonalSectionTransfer.Issue {
                    XCTAssertEqual(error, id == "A-hidden" ? .requiresTasks : .invalidDestination)
                }
            }
            try await replica.moveSection(pick, to: key("A-empty"))
            let result = try await replica.snapshot()
            XCTAssertEqual(result.pending, [column])
            XCTAssertEqual(result.records[column]?.rank, 268435456)
            XCTAssertEqual(try result.records[key("J-full")]?.rank, 0)
            for id in ["A-root", "A-level1", "A-level2", "A-level3", "A-level4", "A-note", "A-completed", "A-daily"] {
                let row = try XCTUnwrap(result.records[key(id)])
                let task = SectionMembers.task(row)
                let old = try XCTUnwrap(records[row.key])
                let moving = board || !["A-level1", "A-completed"].contains(id)
                let project = moving ? "A-empty" : "A-board"
                XCTAssertEqual(row.projectID, project, id)
                XCTAssertEqual(task["projectId"], .string(project), id)
                XCTAssertEqual(task["columnId"], moving ? .string(column.id) : .null, id)
                var expected = try XCTUnwrap(SectionMembers.task(old).object)
                expected["projectId"] = .string(project)
                expected["columnId"] = moving ? .string(column.id) : .null
                if !board && ["A-level1", "A-level2"].contains(id) { expected["parentId"] = .null }
                XCTAssertEqual(try task.encoded(), try WireValue.object(expected).encoded(), id)
            }
            let batch = try await replica.prepare()
            let edits = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
            XCTAssertEqual(edits.count, 1)
            XCTAssertEqual(edits[0]["operation"], .string("moveSection"))
            XCTAssertEqual(edits[0]["payload"]?["view"], .string(board ? "board" : "list"))
        }
    }

    func testSectionTransferRejectsChangedMembersAndRestoresEffectsOnRejection() async throws {
        let replica = try open()
        try await replica.stage(sortedSections(), schema: 3)
        var owner = try await defaultsWorkspace(replica)
        owner.supportsSectionTransfers = true
        let records = owner.state.records
        func row(_ id: String) throws -> AccountRecord { try XCTUnwrap(records.values.first { $0.key.id == id }) }
        let source = try row("A-column")
        let pick = try XCTUnwrap(PersonalSectionTransfer(source.key, fromList: true, in: owner))
        let target = try row("A-empty").key
        try await replica.moveSection(pick, to: target)
        do { try await replica.moveSection(pick, to: target); XCTFail() } catch ReplicaError.staleRecord {}
        let batch = try await replica.prepare()
        let replay = try await open().prepare()
        XCTAssertEqual(replay.body, batch.body)
        let receipt = WireValue.object(["status": .string("rejected"), "mutationId": .string(batch.ids[0]),
                                        "error": .object(["code": .string("section_changed"),
                                                          "message": .string("section changed.")])])
        let data = try response(batch, results: [receipt], groups: [], through: owner.state.sequence, more: false)
        let page = try WireValue.parse(data)
        let contract = try Contract.load(3)
        XCTAssertThrowsError(try contract.validate("SyncResponse", page))
        XCTAssertThrowsError(try contract.validateResponse(page) { _ in false })
        let unexpected = try WireValue.parse(Data(String(decoding: data, as: UTF8.self)
            .replacingOccurrences(of: "section_changed", with: "unknown_section").utf8))
        XCTAssertThrowsError(try contract.validateResponse(unexpected) { _ in true })
        let badField = try WireValue.parse(Data(String(decoding: data, as: UTF8.self)
            .replacingOccurrences(of: "\"message\":", with: "\"extra\":true,\"message\":").utf8))
        XCTAssertThrowsError(try contract.validateResponse(badField) { _ in true })
        _ = try await replica.apply(data, to: batch)
        let restored = try await replica.snapshot()
        XCTAssertTrue(restored.pending.isEmpty)
        XCTAssertEqual(restored.drafts, 1)
        let drafts = try await replica.parkedDrafts()
        XCTAssertTrue(try XCTUnwrap(drafts.first).savedFields.contains("memberStamp"))
        for (key, old) in records {
            XCTAssertEqual(try restored.records[key]?.payload.encoded(), try old.payload.encoded())
        }
        let order = try XCTUnwrap(sectionLists(restored, replica).orders["A-board"])
        let place = try XCTUnwrap(PersonalListSection.Capture(order, section: .column(source.key.id)))
        let late = try await replica.createInboxTask(title: "Late arrival", section: place)
        do { try await replica.moveSection(pick, to: target); XCTFail() } catch PersonalSectionTransfer.Issue.changed {}
        let after = try await replica.snapshot()
        XCTAssertEqual(after.pending, [late])
        XCTAssertEqual(after.records[source.key]?.projectID, "A-board")
    }

    func testSectionTransferMigrationPreservesFrozenMergeAndItsLocalEffects() async throws {
        let replica = try open()
        try await replica.stage(tagMergeFixture(members: 2), schema: 3)
        let before = try await defaultsWorkspace(replica)
        let source = try XCTUnwrap(before.state.records.values.first { $0.key.id == "MergeSrc" })
        var merge = try XCTUnwrap(PersonalTagMerge(source, in: before))
        merge.target = "MergeDest"
        try await replica.mergeTag(merge)
        let batch = try await replica.prepare()
        let saved = try await replica.snapshot()
        try await replica.convertToTenthFormat()
        let restored = try open()
        let retry = try await restored.prepare()
        let after = try await restored.snapshot()
        XCTAssertEqual(retry.body, batch.body)
        XCTAssertEqual(after.pending, [source.key])
        XCTAssertEqual(try after.records.mapValues { try $0.payload.encoded() },
                       try saved.records.mapValues { try $0.payload.encoded() })
    }

    func testProjectTimelineSectionRejectsStaleLayoutAndWrongDeletionPolicy() async throws {
        let replica = try open()
        try await replica.stage(sectionTransferFixture(board: true), schema: 3)
        let before = try await defaultsWorkspace(replica)
        let project = try XCTUnwrap(before.state.records.values.first { $0.key.id == "A-board" })
        let key = try XCTUnwrap(before.state.records.keys.first { $0.id == "A-column" })
        XCTAssertNil(PersonalSectionRemoval(key, layout: .timeline, in: before))
        try await replica.changeList(project, generation: before.state.generation, change: .layout(.timeline))
        var owner = try await defaultsWorkspace(replica)
        owner.supportsSectionActions = true
        let order = try XCTUnwrap(PersonalLists(owner).timelines["A-board"]?.sectionOrder)
        let original = try XCTUnwrap(PersonalListSection(order, editing: key.id))
        XCTAssertTrue(original.isTimeline)
        XCTAssertNil(PersonalListSection(order, editing: key.id, beside: key.id))
        XCTAssertNil(PersonalSectionRemoval(key, fromList: false, in: owner))
        var remove = try XCTUnwrap(PersonalSectionRemoval(key, layout: .timeline, in: owner))
        XCTAssertEqual(remove.choices, [.trashBoard, .move])
        remove.choice = .trashOpen
        do { try await replica.removeSection(remove); XCTFail() } catch PersonalSectionRemoval.Issue.choice {}
        remove.choice = .move
        remove.target = "J-full"
        do { try await replica.removeSection(remove); XCTFail() } catch PersonalSectionRemoval.Issue.target {}
        remove.target = nil
        var rename = original
        rename.name = "Night shift"
        try await replica.saveSection(rename)
        var stale = original
        stale.name = "Stale"
        do { try await replica.saveSection(stale); XCTFail() } catch ReplicaError.staleRecord {}
        do { try await replica.removeSection(remove); XCTFail() } catch ReplicaError.staleRecord {}
        let edited = try await defaultsWorkspace(replica)
        let updated = try XCTUnwrap(PersonalLists(edited).timelines["A-board"]?.sectionOrder)
        var add = try XCTUnwrap(PersonalListSection(updated, beside: key.id))
        add.name = "New section"
        try await replica.changeList(updated.project, generation: edited.state.generation, change: .layout(.board))
        let switched = try await replica.snapshot()
        do { try await replica.saveSection(add); XCTFail() } catch ReplicaError.staleRecord {}
        let end = try await replica.snapshot()
        XCTAssertEqual(switched.pending, end.pending)
        XCTAssertEqual(end.records[key]?.payload["name"], .string("Night shift"))
        XCTAssertNil(end.records[add.key])
    }

    func testSectionRemovalUsesPhysicalMembersChecksTargetAndKeepsUnrelatedFields() async throws {
        for action in PersonalSectionRemoval.Choice.allCases {
            let board = action == .trashBoard
            let replica = try open(account: UUID())
            try await replica.stage(sectionTransferFixture(board: board), schema: 3)
            var owner = try await defaultsWorkspace(replica)
            let records = owner.state.records
            func key(_ id: String) throws -> RecordKey { try XCTUnwrap(records.keys.first { $0.id == id }) }
            let column = try key("A-column")
            XCTAssertNil(PersonalSectionRemoval(column, fromList: !board, in: owner))
            owner.supportsSectionActions = true
            XCTAssertNil(PersonalSectionRemoval(column, fromList: board, in: owner))
            var draft = try XCTUnwrap(PersonalSectionRemoval(column, fromList: !board, in: owner))
            XCTAssertEqual(draft.choices, board ? [.trashBoard, .move] : [.trashOpen, .trashAll, .move])
            XCTAssertEqual(draft.content, .mixed)
            XCTAssertEqual(draft.choice, board ? .trashBoard : .trashOpen)
            draft.choice = board ? .trashAll : .trashBoard
            do { try await replica.removeSection(draft); XCTFail() } catch PersonalSectionRemoval.Issue.choice {}
            draft.choice = .move
            for id in ["A-column", "J-full", "A-root", "missing"] {
                draft.target = id
                do { try await replica.removeSection(draft); XCTFail() } catch PersonalSectionRemoval.Issue.target {}
            }
            draft.target = nil
            draft.choice = action
            try await replica.removeSection(draft)
            do { try await replica.removeSection(draft); XCTFail() } catch ReplicaError.staleRecord {}
            let result = try await replica.snapshot()
            XCTAssertEqual(result.pending, [column])
            XCTAssertEqual(result.records[column]?.deleted, true)
            for (key, old) in records where key != column {
                let row = try XCTUnwrap(result.records[key])
                if !["task", "series"].contains(key.kind) || SectionMembers.task(old)["columnId"] != .string(column.id) {
                    XCTAssertEqual(try row.payload.encoded(), try old.payload.encoded(), key.id)
                    continue
                }
                var expected = try XCTUnwrap(SectionMembers.task(old).object)
                expected["columnId"] = .null
                if action != .move && !(action == .trashOpen && key.id == "A-completed") {
                    expected["lifecycle"] = .string("trash")
                }
                XCTAssertEqual(try SectionMembers.task(row).encoded(), try WireValue.object(expected).encoded(), key.id)
            }
            let batch = try await replica.prepare()
            let edits = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
            XCTAssertEqual(edits.count, 1)
            XCTAssertEqual(edits.first?["operation"], .string("removeSection"))
            XCTAssertEqual(edits.first?["payload"]?["action"], .string(action.rawValue))
        }
    }

    func testSectionRemovalWithOnlyPinnedTasksAndNoEligibleMembersClearsSection() async throws {
        for empty in [true, false] {
            let replica = try open(account: UUID())
            try await replica.stage(try page { page in
                var rows = try XCTUnwrap(page["entities"]?.array)
                for i in rows.indices {
                    guard var row = rows[i].object, var fields = row["payload"]?.object else { continue }
                    if row["entityId"] == .string("A-board") { fields["layout"] = .string("list") }
                    else if fields["columnId"] == .string("A-column") {
                        if !empty && row["entityId"] == .string("A-root") { fields["pinned"] = .bool(true) }
                        else { fields["columnId"] = .null }
                    } else { continue }
                    row["payload"] = .object(fields)
                    rows[i] = .object(row)
                }
                page["entities"] = .array(rows)
            }, schema: 3)
            var owner = try await defaultsWorkspace(replica)
            owner.supportsSectionActions = true
            let column = try XCTUnwrap(owner.state.records.keys.first { $0.id == "A-column" })
            let draft = try XCTUnwrap(PersonalSectionRemoval(column, fromList: true, in: owner))
            XCTAssertFalse(draft.offersChoices)
            XCTAssertEqual(draft.choices, [.move])
            try await replica.removeSection(draft)
            let saved = try await replica.snapshot()
            XCTAssertEqual(saved.records[column]?.deleted, true)
            let task = try XCTUnwrap(saved.records.values.first { $0.key.id == "A-root" })
            XCTAssertEqual(task.payload["lifecycle"], .string("active"))
            XCTAssertEqual(task.payload["pinned"], .bool(!empty))
            XCTAssertEqual(task.payload["columnId"], .null)
        }
    }
    func testSectionRemovalRejectsChangedMembersAndRestoresEffectsOnRejection() async throws {
        let replica = try open()
        try await replica.stage(sortedSections(), schema: 3)
        var owner = try await defaultsWorkspace(replica)
        owner.supportsSectionActions = true
        let records = owner.state.records
        func row(_ id: String) throws -> AccountRecord { try XCTUnwrap(records.values.first { $0.key.id == id }) }
        let source = try row("A-column")
        let pick = try XCTUnwrap(PersonalSectionRemoval(source.key, fromList: true, in: owner))
        try await replica.removeSection(pick)
        do { try await replica.removeSection(pick); XCTFail() } catch ReplicaError.staleRecord {}
        let batch = try await replica.prepare()
        let replay = try await open().prepare()
        XCTAssertEqual(replay.body, batch.body)
        let receipt = WireValue.object(["status": .string("rejected"), "mutationId": .string(batch.ids[0]),
                                        "error": .object(["code": .string("section_changed"),
                                                          "message": .string("section changed.")])])
        let data = try response(batch, results: [receipt], groups: [], through: owner.state.sequence, more: false)
        _ = try await replica.apply(data, to: batch)
        let restored = try await replica.snapshot()
        XCTAssertTrue(restored.pending.isEmpty)
        XCTAssertEqual(restored.drafts, 1)
        let drafts = try await replica.parkedDrafts()
        XCTAssertTrue(try XCTUnwrap(drafts.first).savedFields.contains("removeSection"))
        for (key, old) in records {
            XCTAssertEqual(try restored.records[key]?.payload.encoded(), try old.payload.encoded())
        }
        let order = try XCTUnwrap(sectionLists(restored, replica).orders["A-board"])
        let place = try XCTUnwrap(PersonalListSection.Capture(order, section: .column(source.key.id)))
        let late = try await replica.createInboxTask(title: "Late arrival", section: place)
        do { try await replica.removeSection(pick); XCTFail() } catch PersonalSectionRemoval.Issue.changed {}
        let after = try await replica.snapshot()
        XCTAssertEqual(after.pending, [late])
        XCTAssertEqual(after.records[source.key]?.projectID, "A-board")
    }
    private func trashedSeries(linked: Bool) async throws -> (ProfileReplica, AccountWorkspace, AccountRecord) {
        let replica = try open(account: UUID())
        try await replica.stage(try page { page in
            var rows = try XCTUnwrap(page["entities"]?.array)
            let i = try XCTUnwrap(rows.firstIndex { $0["entityId"] == .string("A-daily") })
            var row = try XCTUnwrap(rows[i].object)
            var fields = try XCTUnwrap(row["payload"]?.object)
            fields["projectId"] = .string("A-board")
            fields["nextIndex"] = .integer(2)
            var template = try XCTUnwrap(fields["template"]?.object)
            template["lifecycle"] = .string("trash")
            template["projectId"] = .string("A-board")
            template["columnId"] = .string("A-column")
            template["parentId"] = .string("A-root")
            template["content"] = .string("**Watch** 🌲 e\u{301}\r\n> [next](log) ~~record~~")
            fields["template"] = .object(template)
            if linked {
                fields["linkedTaskId"] = .string("L-head")
                var item = row
                item["kind"] = .string("task")
                item["entityId"] = fields["linkedTaskId"]
                template["schedule"] = try XCTUnwrap(PersonalTaskRepeat.schedule(.object(fields), index: 2))
                item["payload"] = .object(template)
                rows.append(.object(item))
            }
            row["payload"] = .object(fields)
            rows[i] = .object(row)
            let j = try XCTUnwrap(rows.firstIndex { $0["entityId"] == .string("A-hidden") })
            var hidden = try XCTUnwrap(rows[j].object)
            var note = try XCTUnwrap(hidden["payload"]?.object)
            note["listType"] = .string("note")
            hidden["payload"] = .object(note)
            rows[j] = .object(hidden)
            page["entities"] = .array(rows)
        }, schema: 3)
        var owner = try await defaultsWorkspace(replica)
        let head = try XCTUnwrap(PersonalLists(owner).history?.trash.first {
            $0.record.occurrence?.series.id == "A-daily"
        }?.record)
        XCTAssertFalse(owner.canRestoreTrash(head))
        XCTAssertThrowsError(try PersonalTaskLifecycle(head, action: .restore("A-board"), in: owner))
        owner.supportsSectionActions = true
        XCTAssertTrue(owner.canRestoreTrash(head))
        XCTAssertFalse(owner.canManageTrash(head))
        XCTAssertThrowsError(try PersonalTaskLifecycle(head, action: .purge, in: owner))
        return (replica, owner, head)
    }

    func testRestoreSeriesSameOrDifferentListPreservesIdentityRuleIndexAndText() async throws {
        for linked in [false, true] {
            for project in ["A-board", "A-empty"] {
                let (replica, owner, head) = try await trashedSeries(linked: linked)
                let occurrence = try XCTUnwrap(head.occurrence)
                let old = try XCTUnwrap(owner.state.records[occurrence.series])
                for destination in ["A-archive", "A-hidden", "missing"] {
                    let denied = try PersonalTaskLifecycle(head, action: .restore(destination), in: owner)
                    do { try await replica.changeLifecycle(denied); XCTFail() } catch PersonalTaskMove.Issue.missingList {}
                }
                let command = try PersonalTaskLifecycle(head, action: .restore(project), in: owner)
                try await replica.changeLifecycle(command)
                do { try await replica.changeLifecycle(command); XCTFail() } catch ReplicaError.staleRecord {}
                let saved = try await replica.snapshot()
                XCTAssertEqual(saved.pending, [old.key])
                let current = try XCTUnwrap(saved.planningRecords.first { $0.key == head.key })
                XCTAssertEqual(current.occurrence?.index, 2)
                XCTAssertEqual(current.occurrence?.series, old.key)
                XCTAssertEqual(current.occurrence?.rule, occurrence.rule)
                XCTAssertEqual(saved.records[head.key] != nil, linked)
                var expected = try XCTUnwrap(head.payload.object)
                expected["lifecycle"] = .string("active")
                if project != "A-board" {
                    expected["projectId"] = .string(project)
                    expected["parentId"] = .null
                    expected["columnId"] = .null
                }
                XCTAssertEqual(try current.payload.encoded(), try WireValue.object(expected).encoded())
                let batch = try await replica.prepare()
                let edits = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
                XCTAssertEqual(edits.count, 1)
                XCTAssertEqual(edits.first?["operation"], .string("restoreRepeatingTask"))
                XCTAssertEqual(edits.first?["entityId"], .string("A-daily"))
                XCTAssertEqual(edits.first?["payload"], .object(["projectId": .string(project)]))
            }
        }
    }

    func testRestoreSeriesRejectionRevertsTemplateAndLinkedTaskAndKeepsRequest() async throws {
        let (replica, owner, head) = try await trashedSeries(linked: true)
        let command = try PersonalTaskLifecycle(head, action: .restore("A-empty"), in: owner)
        try await replica.changeLifecycle(command)
        let batch = try await replica.prepare()
        let reopened = try open(account: owner.profile.account)
        let retry = try await reopened.prepare()
        XCTAssertEqual(retry.body, batch.body)
        let receipt = WireValue.object(["status": .string("rejected"), "mutationId": .string(batch.ids[0]),
                                        "error": .object(["code": .string("invalid_transition"),
                                                          "message": .string("Choose a task list.")])])
        let data = try response(batch, results: [receipt], groups: [], through: owner.state.sequence, more: false)
        _ = try await reopened.apply(data, to: retry)
        let restored = try await reopened.snapshot()
        XCTAssertTrue(restored.pending.isEmpty)
        let drafts = try await reopened.parkedDrafts()
        XCTAssertEqual(drafts.count, 1)
        XCTAssertTrue(try XCTUnwrap(drafts.first).savedFields.contains("repeatCommand"))
        XCTAssertEqual(try restored.records.mapValues { try $0.payload.encoded() },
                       try owner.state.records.mapValues { try $0.payload.encoded() })
    }
    func testSharedLinkCannotFallBackToPersonalOnRevocation() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let before = try await defaultsWorkspace(replica)
        let personal = try XCTUnwrap(before.inboxTasks.first { $0.key.id == "A-Inbox" })
        let id = UUID().uuidString.lowercased()
        try await replica.receiveReview(sharedDetail(personal, list: id), id: id)
        var owner = try await defaultsWorkspace(replica)
        owner.supportsTeamFilters = true
        let shared = try XCTUnwrap(AccountSearch(owner).taskLinkSuggestions("Survey route").first { $0.id.scope != .personal })
        let url = try XCTUnwrap(owner.taskAddress(shared.record))
        XCTAssertEqual(url, owner.profile.origin.value + "/webapp/#p/" + id + "/tasks/shared%2F" + id + "%2FA-Inbox")
        XCTAssertEqual(owner.taskLinkTarget(url)?.key, shared.id)
        XCTAssertEqual(owner.pastedCaptureLink(url, russian: false), "[Survey route](" + url + ")")
        try await replica.retainReviews([:])
        var revoked = try await defaultsWorkspace(replica)
        revoked.supportsTeamFilters = true
        XCTAssertNil(revoked.taskLinkTarget(url))
        XCTAssertNil(revoked.taskLink(for: shared.id))
        XCTAssertEqual(revoked.taskLinkTarget(try XCTUnwrap(before.taskAddress(personal)))?.key, personal.key)
        XCTAssertTrue(revoked.state.pending.isEmpty)
    }

    func testSharedReviewIsScopedAcrossSearchRestartAndRemoval() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let personal = try XCTUnwrap(state.records.values.first { $0.key.id == "A-Inbox" })
        let ids = (0...1).map { _ in UUID().uuidString.lowercased() }.sorted()
        for id in ids.reversed() {
            let detail = try sharedDetail(personal, list: id)
            let fields = try SharedReview.projection(detail)
            XCTAssertFalse(String(decoding: try fields.encoded(), as: UTF8.self).contains("private-"))
            try await replica.receiveReview(detail, id: id)
        }
        let reopened = try open()
        let cached = try await reopened.snapshot()
        XCTAssertEqual(cached.records.count, state.records.count)
        XCTAssertEqual(cached.sharedReviews.count, 2)
        XCTAssertEqual(cached.sharedReviews.first?.tasks.first?.text, ["late", "early", "track.log"])
        var workspace = AccountWorkspace(session: UUID(), profile: replica.profile, email: "me@example.invalid",
                                         inbox: replica.inbox, state: cached, profileDirectory: replica.directory)
        XCTAssertTrue(AccountSearch(workspace).results("track.log").isEmpty)
        workspace.supportsTeamFilters = true
        let search = AccountSearch(workspace)
        XCTAssertTrue(search.results("series.log").isEmpty)
        XCTAssertTrue(AccountSearch(workspace, personalOnly: true).results("track.log").isEmpty)
        XCTAssertEqual(search.members.map(\.name), ["a@example.invalid", "me@example.invalid"])
        let expected = ids.map { "shared/" + $0 + "/A-Inbox" }
        XCTAssertEqual(search.results("late early track.log").map(\.id.searchID), expected)
        XCTAssertEqual(search.results("late", preview: true).map(\.id.searchID), expected)
        let title = try XCTUnwrap(personal.title)
        let hits = search.results(title).filter { $0.id.id == "A-Inbox" }
        XCTAssertEqual(Set(hits.map(\.id.searchID)), Set(expected + ["A-Inbox"]))
        let shared = try XCTUnwrap(hits.first { $0.id.scope != .personal }?.record)
        XCTAssertEqual(shared.content, "**Shared**\n[keep](attachment:abc)")
        XCTAssertFalse(workspace.canEditTitle(shared))
        XCTAssertFalse(workspace.canToggleCompletion(shared))
        XCTAssertThrowsError(try shared.retitled("Must fail"))
        var filters = AccountSearch.Filters()
        filters.project = "shared/" + ids[1]
        filters.assignee = "me"
        filters.priority = CapturePriority.none
        filters.status = .open
        filters.tag = "A-tag"
        XCTAssertTrue(search.results("", filters: filters).isEmpty)
        filters.tag = "A-childTag"
        XCTAssertEqual(search.results("", filters: filters).map(\.id.searchID), [expected[1]])
        filters.assignee = "others"
        XCTAssertTrue(search.results("", filters: filters).isEmpty)
        filters.assignee = account.uuidString.lowercased()
        XCTAssertEqual(search.results("", filters: filters).map(\.id.searchID), [expected[1]])
        try await reopened.retainReviews([ids[1]: .read])
        let removed = try await open().snapshot()
        XCTAssertEqual(removed.sharedReviews.map(\.project), ["shared/" + ids[1]])
        try await reopened.retainReviews([ids[1]: .comment])
        let changed = try await open().snapshot()
        XCTAssertTrue(changed.sharedReviews.isEmpty)
        XCTAssertTrue(changed.pending.isEmpty)
        XCTAssertEqual(changed.records[personal.key]?.payload, personal.payload)
    }

    func testSharedReviewValidatesIdentityAndKeepsOldDataOutOfNewSnapshots() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let task = try XCTUnwrap(state.records.values.first { $0.key.id == "A-Inbox" })
        let id = UUID().uuidString.lowercased()
        let detail = try sharedDetail(task, list: id)
        let row: WireValue = .object(["id": .string(id), "joined": .bool(true), "permission": .string("read")])
        func joined(_ lists: [WireValue]) throws -> [String: SharedReview.Permission] {
            try SharedReview.joined(.object(["lists": .array(lists), "assigned": .array([]),
                                             "notifications": .array([]), "unread": .integer(0)]))
        }
        XCTAssertEqual(try joined([row]), [id: .read])
        XCTAssertThrowsError(try joined([row, row]))
        XCTAssertThrowsError(try joined([.object(["id": .string("../"), "joined": .bool(true), "permission": .string("read")])]))
        let view = try SharedReview.projection(detail)
        XCTAssertThrowsError(try SharedReview(view, id: UUID().uuidString.lowercased(), profile: replica.profile))
        XCTAssertThrowsError(try SharedReview(view, id: id, profile: ProfileID(origin: replica.profile.origin, account: UUID())))
        var fields = try XCTUnwrap(view.object)
        for (key, value) in [("permission", WireValue.string("owner")), ("members", .array([])), ("tasks", .null)] {
            fields[key] = value
            XCTAssertThrowsError(try SharedReview(.object(fields), id: id, profile: replica.profile))
            fields[key] = view[key]
        }
        try await replica.receiveReview(detail, id: id)
        try await replica.stage(fixture("populated"), schema: 3)
        let fresh = try await replica.snapshot()
        XCTAssertTrue(fresh.sharedReviews.isEmpty)
    }

    private func alertFixture(_ replica: ProfileReplica) async throws -> (ReplicaSnapshot, AccountRecord) {
        let data = try page { page in
            var images = try XCTUnwrap(page["entities"]?.array)
            let i = try XCTUnwrap(images.firstIndex { $0["entityId"] == .string("A-Inbox") })
            var image = try XCTUnwrap(images[i].object)
            var fields = try XCTUnwrap(image["payload"]?.object)
            fields["schedule"] = .object(["mode": .string("floating"), "start": .string("2027-03-08T08:30:00"),
                                          "due": .string("2027-03-08T08:45:00"), "timeZone": .null])
            fields["reminders"] = .array([
                .object(["id": .string("older"), "anchor": .string("start"), "offsetMinutes": .integer(-60)]),
                .object(["id": .string("a"), "anchor": .string("start"), "offsetMinutes": .integer(0)]),
                .object(["id": .string("b"), "anchor": .string("due"), "offsetMinutes": .integer(-15)]),
                .object(["id": .string("next"), "anchor": .string("due"), "offsetMinutes": .integer(0)])
            ])
            image["payload"] = .object(fields)
            images[i] = .object(image)
            page["entities"] = .array(images)
        }
        try await replica.stage(data, schema: 3)
        let state = try await replica.snapshot()
        return (state, try XCTUnwrap(state.records.values.first { $0.key.id == "A-Inbox" }))
    }

    func testTaskAlertPlanExcludesClosedTrashedArchivedPausedAndDeletedTasks() async throws {
        let replica = try open()
        let (state, task) = try await alertFixture(replica)
        func active(_ snapshot: ReplicaSnapshot) -> Bool {
            PersonalTaskAlert.plan(snapshot, zone: .gmt).contains { $0.key == task.key }
        }
        XCTAssertTrue(active(state))
        var absent = state.records
        absent.removeValue(forKey: task.key)
        func copy(_ records: [RecordKey: AccountRecord], paused: Bool = false) -> ReplicaSnapshot {
            ReplicaSnapshot(generation: state.generation, sequence: state.sequence, schema: 3, paused: paused,
                            records: records, pending: [], drafts: 0)
        }
        XCTAssertFalse(active(copy(absent)))
        XCTAssertFalse(active(copy(state.records, paused: true)))
        var archived = state.records
        let list = try XCTUnwrap(archived.values.first { $0.key.kind == "project" && $0.payload["archived"] == .bool(true) })
        var fields = try XCTUnwrap(task.payload.object)
        fields["projectId"] = .string(list.key.id)
        let image = WireValue.object(["kind": .string("task"), "entityId": .string(task.key.id),
                                      "version": .string("1"), "payload": .object(fields),
                                      "schemaVersion": .integer(3), "deleted": .bool(false)])
        archived[task.key] = try AccountRecord(image: image, profile: task.key.profile, contract: Contract.load(3))
        XCTAssertFalse(active(copy(archived)))
        let completed = try await replica.toggleCompletion(task, generation: state.generation)
        let closed = try await replica.snapshot()
        XCTAssertFalse(active(closed))
        try await replica.undoCompletion(completed)
        let restored = try await replica.snapshot()
        XCTAssertTrue(active(restored))
        let workspace = AccountWorkspace(session: UUID(), profile: replica.profile, email: "alerts@example.invalid",
                                          inbox: replica.inbox, state: restored, profileDirectory: replica.directory)
        let trash = try PersonalTaskLifecycle(XCTUnwrap(restored.records[task.key]), action: .trash, in: workspace)
        try await replica.changeLifecycle(trash)
        let trashed = try await replica.snapshot()
        XCTAssertFalse(active(trashed))
    }

    func testTaskAlertMigrationAtomicReceiptAndReopen() async throws {
        let original = try open()
        let (before, task) = try await alertFixture(original)
        try await original.changeTask(task, generation: before.generation, change: .priority(.high))
        let frozen = try await original.prepare()
        try await original.convertToSeventhFormat()
        let replica = try open()
        let replay = try await replica.prepare()
        XCTAssertEqual(frozen.body, replay.body)
        let files = try FileManager.default.contentsOfDirectory(atPath: replica.directory.path)
        XCTAssertEqual(files.filter { $0.contains("before-upgrade") }.count, 1)
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-03-08T08:30:00Z"))
        let plan = PersonalTaskAlert.plan(before, zone: .gmt).filter { $0.key == task.key }
        XCTAssertEqual(plan.map(\.rule.id), ["older", "a", "b", "next"])
        XCTAssertTrue(plan.allSatisfy { $0.id.count == 64 })
        try await replica.breakAlertReceipt(true)
        do {
            _ = try await replica.claimTaskAlerts(generation: before.generation, now: now, zone: .gmt)
            XCTFail("Receipt fault must roll back")
        } catch ReplicaError.database {}
        let failed = try await replica.alertReceipts()
        XCTAssertTrue(failed.isEmpty)
        try await replica.breakAlertReceipt(false)
        let first = try await replica.claimTaskAlerts(generation: before.generation, now: now, zone: .gmt)
        let visible = try XCTUnwrap(first.deliveries.first { $0.key == task.key })
        XCTAssertEqual(first.deliveries.filter { $0.key == task.key }.count, 1)
        XCTAssertEqual(visible.rule.id, "b")
        let receipts = try await replica.alertReceipts()
        XCTAssertEqual(receipts[plan[0].id], "missed")
        XCTAssertEqual(receipts[plan[1].id], "missed")
        XCTAssertEqual(receipts[visible.id], "fired")
        XCTAssertNil(receipts[plan[3].id])
        try await replica.dismissTaskAlert(visible, generation: before.generation)
        let reopened = try open()
        let replayed = try await reopened.claimTaskAlerts(generation: before.generation, now: now, zone: .gmt)
        XCTAssertTrue(replayed.deliveries.isEmpty)
        let persisted = try await reopened.alertReceipts()
        XCTAssertEqual(persisted[visible.id], "dismissed")
        let tomorrow = now.addingTimeInterval(86400 + 900)
        let boundary = try await reopened.claimTaskAlerts(generation: before.generation, now: tomorrow, zone: .gmt)
        XCTAssertEqual(boundary.deliveries.first(where: { $0.key == task.key })?.rule.id, "next")
        let stable = try await reopened.prepare()
        XCTAssertEqual(frozen.body, stable.body)
    }

    func testTaskAlertOldMissesConcurrentReadersZoneChangeAndStaleActions() async throws {
        let replica = try open()
        let (state, task) = try await alertFixture(replica)
        let time = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-03-08T08:30:00Z"))
        let peer = try open()
        let generation = state.generation
        async let a = replica.claimTaskAlerts(generation: generation, now: time, zone: .gmt)
        async let b = peer.claimTaskAlerts(generation: generation, now: time, zone: .gmt)
        let results = try await [a, b]
        let all = results.flatMap(\.deliveries).filter { $0.key == task.key }
        XCTAssertEqual(all.count, 1)
        let alert = try XCTUnwrap(all.first)
        let choices = alert.later(at: time, zone: .gmt)
        XCTAssertEqual(choices.slot, time.addingTimeInterval(1800))
        XCTAssertEqual(choices.tomorrow, time.addingTimeInterval(86400))
        let owner = AccountWorkspace(session: UUID(), profile: replica.profile, email: "alerts@example.invalid",
                                     inbox: replica.inbox, state: state, profileDirectory: replica.directory)
        XCTAssertThrowsError(try alert.change(.snoozed(time), in: owner, zone: .gmt, now: time))
        let shifted = try XCTUnwrap(TimeZone(identifier: "Asia/Kathmandu"))
        XCTAssertThrowsError(try alert.change(.skipped, in: owner, zone: shifted, now: time))
        let draft = try alert.change(.skipped, in: owner, zone: .gmt, now: time)
        try await replica.changeTask(task, generation: generation, change: .date(draft))
        let skipped = try await replica.snapshot()
        let changed = AccountWorkspace(session: owner.session, profile: replica.profile, email: owner.email,
                                       inbox: replica.inbox, state: skipped, profileDirectory: replica.directory)
        XCTAssertThrowsError(try alert.change(.skipped, in: changed, zone: .gmt, now: time))
        let expired = try await peer.claimTaskAlerts(generation: generation, now: time.addingTimeInterval(86400 + 901), zone: .gmt)
        XCTAssertFalse(expired.deliveries.contains { $0.key == task.key })
        let rewound = try await peer.claimTaskAlerts(generation: generation, now: time.addingTimeInterval(901), zone: .gmt)
        XCTAssertFalse(rewound.deliveries.contains { $0.key == task.key })
        let current = try XCTUnwrap(skipped.records[task.key])
        try await replica.changeTask(current, generation: generation, change: .clearDate)
        let cleared = try await replica.snapshot()
        XCTAssertFalse(PersonalTaskAlert.plan(cleared, zone: .gmt).contains { $0.key == task.key })
        do {
            _ = try await replica.claimTaskAlerts(generation: "replaced", now: time, zone: .gmt)
            XCTFail("Stale generation")
        } catch ReplicaError.staleRecord {}
    }

    func testSharedReviewMigrationPreservesFrozenPersonalEdit() async throws {
        let replica = try open()
        let (state, task) = try await checklistFixture(replica)
        try await replica.changeTask(task, generation: state.generation, change: .priority(.high))
        let frozen = try await replica.prepare()
        try await replica.convertToSixthFormat()
        let migrated = try open()
        let replay = try await migrated.prepare()
        XCTAssertEqual(frozen.body, replay.body)
        let after = try await migrated.snapshot()
        XCTAssertEqual(after.records[task.key]?.priority, .high)
        XCTAssertTrue(after.sharedReviews.isEmpty)
        let files = try FileManager.default.contentsOfDirectory(atPath: migrated.directory.path)
        XCTAssertEqual(files.filter { $0.contains("before-upgrade") }.count, 1)
    }

    func testChecklistTransferMigrationPreservesFrozenAndUnreleasedChanges() async throws {
        let replica = try open()
        let (state, task) = try await checklistFixture(replica)
        try await replica.changeTask(task, generation: state.generation, change: .priority(.high))
        let request = try await replica.prepare()
        let next = try await replica.snapshot()
        let changed = try XCTUnwrap(next.records[task.key])
        try await replica.changeTask(changed, generation: state.generation, change: .pin(true))
        try await replica.convertToFifthFormat()
        let migrated = try open()
        let retry = try await migrated.prepare()
        XCTAssertEqual(retry.body, request.body)
        let final = try await migrated.snapshot()
        XCTAssertEqual(final.records[task.key]?.priority, .high)
        XCTAssertTrue(final.records[task.key]?.taskPinned == true)
        let files = try FileManager.default.contentsOfDirectory(atPath: migrated.directory.path)
        XCTAssertEqual(files.filter { $0.contains("before-upgrade") }.count, 1)
    }

    func testChecklistConversionRestoresExactSourceAndReusesIDsUntilAnEntryChanges() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let task = try XCTUnwrap(state.records.values.first { $0.key.id == "A-Inbox" })
        var draft = PersonalTaskText(task)
        draft.title = "Both at once"
        draft.content = "Read the gauge\n- [x] Check the radio\nLog the weather"
        let first = try PersonalChecklistConversion(task, generation: state.generation, draft: draft)
        try await replica.convertChecklist(first)
        let frozen = try await replica.prepare()
        func latest() async throws -> AccountRecord {
            let local = try await replica.snapshot()
            return try XCTUnwrap(local.records[task.key])
        }
        let list = try await latest()
        XCTAssertEqual(list.title, draft.title)
        XCTAssertEqual(list.content, "")
        XCTAssertEqual(list.payload["checklistMode"], .bool(true))
        let rows = try XCTUnwrap(PersonalChecklist(list))
        XCTAssertEqual(rows.entries.map(\.title), ["Read the gauge", "Check the radio", "Log the weather"])
        XCTAssertEqual(rows.entries.map(\.completed), [false, true, false])
        let reverse = try PersonalChecklistConversion(list, generation: state.generation, previous: first)
        try await replica.convertChecklist(reverse)
        let source = try await latest()
        XCTAssertEqual(source.content, draft.content)
        XCTAssertNil(source.payload["checklistMode"])
        let again = try PersonalChecklistConversion(source, generation: state.generation, previous: reverse)
        try await replica.convertChecklist(again)
        let restored = try await latest()
        XCTAssertEqual(try restored.payload.encoded(), try list.payload.encoded())
        var edit = PersonalTaskText(restored)
        try edit.checklist?.rename(rows.entries[1].id, to: "Signal 🌿")
        let updated = try PersonalChecklistConversion(restored, generation: state.generation, draft: edit, previous: again)
        try await replica.convertChecklist(updated)
        let restart = try await open().snapshot()
        XCTAssertEqual(restart.records[task.key]?.content, "Read the gauge\r\n- [x] Signal 🌿\r\nLog the weather")
        XCTAssertEqual(restart.records[task.key]?.payload["checklist"], .array([]))
        let retry = try await open().prepare()
        XCTAssertEqual(retry.body, frozen.body)
        XCTAssertEqual(restart.pending, [task.key])
    }

    func testChecklistConversionRequiresConsentAndRejectsChangedSource() async throws {
        let replica = try open()
        let (state, task) = try await checklistFixture(replica, body: "Keep **Markdown** intact.")
        let first = try PersonalChecklistConversion(task, generation: state.generation)
        XCTAssertTrue(first.clearsDates)
        do {
            try await replica.convertChecklist(first)
            XCTFail("Missing date confirmation")
        } catch PersonalChecklistConversion.Issue.dateConfirmation {}
        let before = try await replica.snapshot()
        XCTAssertTrue(before.pending.isEmpty)
        try await replica.convertChecklist(first, clearDates: true)
        let cleared = try await replica.snapshot()
        let text = try XCTUnwrap(cleared.records[task.key])
        XCTAssertEqual(text.content, "Keep **Markdown** intact.\r\n  \r\n🌿Log e\u{301}\r\n- [x] Signal")
        let reverse = try PersonalChecklistConversion(text, generation: state.generation, previous: first)
        try await replica.convertChecklist(reverse)
        let restored = try await replica.snapshot()
        XCTAssertEqual(try restored.records[task.key]?.payload.encoded(), try task.payload.encoded())
        try await replica.changeTask(task, generation: state.generation, change: .priority(.high))
        do {
            try await replica.convertChecklist(first, clearDates: true)
            XCTFail("Confirmed an obsolete preview")
        } catch ReplicaError.staleRecord {}
        let final = try await replica.snapshot()
        XCTAssertEqual(final.records[task.key]?.priority, .high)
        XCTAssertEqual(final.records[task.key]?.payload["checklist"], task.payload["checklist"])
        XCTAssertEqual(final.drafts, 0)
    }

    func testChecklistConversionPreservesEmptyModeAndRejectsUnsupportedAndOversizedInput() async throws {
        let replica = try open()
        let (state, root) = try await checklistFixture(replica)
        let task = try XCTUnwrap(state.records.values.first { $0.key.id == "A-Inbox" })
        let note = try XCTUnwrap(state.records.values.first { $0.key.id == "A-note" })
        XCTAssertThrowsError(try PersonalChecklistConversion(note, generation: state.generation))
        XCTAssertThrowsError(try PersonalChecklistConversion(root, generation: state.generation))
        func convert(_ content: String) throws -> PersonalChecklistConversion {
            var draft = PersonalTaskText(task)
            draft.content = content
            return try PersonalChecklistConversion(task, generation: state.generation, draft: draft)
        }
        let parsed = try convert("Preface\rTitle\n  \n- [ ] Seed\r\n  - [X] Done\n   \n - [x]  \n  Literal  ")
        XCTAssertEqual(parsed.after["content"], .string("Preface\r\nTitle"))
        let entries = try XCTUnwrap(parsed.after["checklist"]?.array)
        XCTAssertEqual(entries.compactMap { $0["title"]?.string }, ["Seed", "Done", "  Literal  "])
        XCTAssertEqual(entries.map { $0["completed"] }, [.bool(false), .bool(true), .bool(false)])
        for body in ["[Keep](attachment:abc)", "Text\n- [x] [link](https://test.invalid)", "~~~\n  \ncode", "<span>"] {
            XCTAssertThrowsError(try convert(body)) {
                XCTAssertEqual($0 as? PersonalChecklistConversion.Issue, .protectedSource)
            }
        }
        XCTAssertNoThrow(try convert(String(repeating: "🌿", count: 512)))
        XCTAssertNoThrow(try convert(String(repeating: "Item\n", count: 200)))
        for text in [String(repeating: "🌿", count: 513), String(repeating: "Item\n", count: 201)] {
            XCTAssertThrowsError(try convert(text)) {
                XCTAssertEqual($0 as? PersonalChecklistConversion.Issue, .entryLimit)
            }
        }
        try await replica.convertChecklist(convert(""))
        let restart = try await open().snapshot()
        let blank = try XCTUnwrap(restart.records[task.key])
        XCTAssertTrue(try XCTUnwrap(PersonalChecklist(blank)).isVisible)
        XCTAssertEqual(blank.payload["checklist"], .array([]))
        var draft = PersonalTaskText(blank)
        draft.content = String(repeating: "a", count: 32_763)
        XCTAssertThrowsError(try PersonalChecklistConversion(blank, generation: state.generation, draft: draft)) {
            XCTAssertEqual($0 as? PersonalChecklistConversion.Issue, .textLimit)
        }
        let switched = try PersonalChecklistConversion(blank, generation: state.generation)
        try await replica.convertChecklist(switched)
        let unlisted = try await replica.snapshot()
        XCTAssertNil(unlisted.records[task.key]?.payload["checklistMode"])
    }

    func testChecklistDateStagingClearAndDurableEligibleAlarms() async throws {
        let replica = try open()
        let (initial, task) = try await checklistFixture(replica)
        let day = try XCTUnwrap(AccountDay("2027-03-14"))
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let iso = ISO8601DateFormatter()
        func alarms(_ state: ReplicaSnapshot) -> [ChecklistAlarm] {
            ChecklistAlarm.plan(state, zone: zone).filter { $0.id.task == task.key.id }
        }
        let prior = try XCTUnwrap(alarms(initial).first)
        XCTAssertEqual(iso.string(from: prior.id.instant), "2027-03-17T19:00:00Z")
        XCTAssertFalse(prior.due(at: prior.id.instant.addingTimeInterval(-1)))
        XCTAssertTrue(prior.due(at: prior.id.instant))
        XCTAssertTrue(prior.due(at: prior.id.instant.addingTimeInterval(86400)))
        XCTAssertFalse(prior.due(at: prior.id.instant.addingTimeInterval(86401)))
        var edit = PersonalTaskText(task)
        let checked = try XCTUnwrap(edit.checklist?.entries.last)
        let empty = ChecklistDate(checked)
        XCTAssertThrowsError(try empty.at(minute: 0))
        let allDay = empty.replacingDay(day)
        XCTAssertThrowsError(try allDay.at(minute: -1))
        XCTAssertThrowsError(try allDay.at(minute: 1440))
        try edit.checklist?.schedule(allDay)
        XCTAssertThrowsError(try edit.checklist?.schedule(empty.cleared()))
        try await replica.saveTaskText(task, generation: initial.generation, text: edit)
        let staged = try await open().snapshot()
        let dated = try XCTUnwrap(staged.records[task.key])
        XCTAssertEqual(alarms(staged), [prior])
        let rows = try XCTUnwrap(dated.payload["checklist"]?.array)
        XCTAssertEqual(rows[1]["schedule"], .object(["mode": .string("allDay"), "start": .string(day.value),
                                                     "due": .null, "timeZone": .null]))
        XCTAssertEqual(rows[0], task.payload["checklist"]?.array?.first)
        edit = PersonalTaskText(dated)
        let timed = try ChecklistDate(XCTUnwrap(edit.checklist?.entries.last)).at(minute: 150)
        try edit.checklist?.schedule(timed)
        try await replica.saveTaskText(dated, generation: initial.generation, text: edit)
        let silent = try await open().snapshot()
        XCTAssertEqual(alarms(silent), [prior])
        let timedTask = try XCTUnwrap(silent.records[task.key])
        edit = PersonalTaskText(timedTask)
        try edit.checklist?.toggle("checked")
        try await replica.saveTaskText(timedTask, generation: initial.generation, text: edit)
        let reopened = try await open().snapshot()
        XCTAssertEqual(alarms(reopened).map(\.id.entry), ["checked", "dated"])
        let gap = try XCTUnwrap(alarms(reopened).first)
        XCTAssertEqual(iso.string(from: gap.id.instant), "2027-03-14T07:30:00Z")
        let unshifted = try XCTUnwrap(ChecklistAlarm.plan(reopened, zone: .gmt).first { $0.id.entry == "checked" })
        XCTAssertEqual(iso.string(from: unshifted.id.instant), "2027-03-14T02:30:00Z")
        let active = try XCTUnwrap(reopened.records[task.key])
        edit = PersonalTaskText(active)
        let clear = ChecklistDate(try XCTUnwrap(edit.checklist?.entries.last)).cleared()
        try edit.checklist?.schedule(clear)
        try edit.checklist?.toggle("checked")
        try await replica.saveTaskText(active, generation: initial.generation, text: edit)
        let cleared = try await open().snapshot()
        XCTAssertEqual(alarms(cleared), [prior])
        XCTAssertEqual(try cleared.records[task.key]?.payload.encoded(), try task.payload.encoded())
        do {
            try await replica.saveTaskText(active, generation: initial.generation, text: edit, parkChanged: false)
            XCTFail("Accepted stale entry")
        } catch { XCTAssertEqual(error as? ReplicaError, .staleRecord) }
        let after = try await open().snapshot()
        XCTAssertEqual(after.drafts, 0)
        XCTAssertEqual(alarms(after), [prior])
    }

    func testChecklistDateKeepsZoneSecondsAndSecondFoldUntilTheUserChangesIt() async throws {
        let replica = try open()
        let (_, task) = try await checklistFixture(replica)
        let contract = try Contract.load(3)
        var fields = try XCTUnwrap(task.payload.object)
        var row = try XCTUnwrap(fields["checklist"]?.array?.first?.object)
        var schedule: [String: WireValue] = ["mode": .string("instant"), "start": .string("2027-11-07T06:30:17Z"),
                                              "timeZone": .string("America/New_York"), "due": .null]
        row["schedule"] = .object(schedule)
        fields["checklist"] = .array([.object(row)])
        let image: WireValue = .object(["kind": .string("task"), "entityId": .string(task.key.id),
            "version": .string("2"), "schemaVersion": .integer(3), "deleted": .bool(false), "payload": .object(fields)])
        let record = try AccountRecord(image: image, profile: task.key.profile, contract: contract)
        let appointment = ChecklistDate(try XCTUnwrap(PersonalChecklist(record)?.entries.first))
        XCTAssertEqual(appointment.second, 5417)
        XCTAssertEqual(try appointment.schedule(), .object(schedule))
        let moved = appointment.replacingDay(try XCTUnwrap(AccountDay("2027-03-14")))
        XCTAssertEqual(try moved.schedule()?["start"], .string("2027-03-14T06:30:17Z"))
        XCTAssertEqual(try moved.at(minute: 150).schedule()?["start"], .string("2027-03-14T07:30:00Z"))
        XCTAssertEqual(try appointment.at(minute: 91).schedule()?["start"], .string("2027-11-07T05:31:00Z"))
        XCTAssertEqual(try appointment.allDay().schedule()?["timeZone"], .null)
        XCTAssertEqual(try appointment.allDay().at(minute: 0).schedule()?["mode"], .string("floating"))
        schedule["due"] = schedule["start"]
        row["schedule"] = .object(schedule)
        XCTAssertFalse(contract.accepts("DatedChecklistItem", .object(row)))
        schedule["start"] = .null
        row["schedule"] = .object(schedule)
        XCTAssertFalse(contract.accepts("DatedChecklistItem", .object(row)))
    }

    func testChecklistEditsPreserveDatesRanksAndProtectedFieldsAcrossReplay() async throws {
        let replica = try open()
        let (state, task) = try await checklistFixture(replica)
        var edit = PersonalTaskText(task)
        var list = try XCTUnwrap(edit.checklist)
        XCTAssertEqual(list.checkedCount, 1)
        XCTAssertFalse(task.supportsDescriptionEdit)
        for zone in ["America/New_York", "Europe/Moscow"] {
            let schedule = try XCTUnwrap(list.entries[0].schedule(clock: AccountClock(zone: XCTUnwrap(TimeZone(identifier: zone)))))
            XCTAssertEqual(schedule.start.day.value, "2027-03-17")
            XCTAssertEqual(schedule.start.second, 15 * 3600)
        }
        let first = "🌿Log é"
        let second = "Проверить сигнал"
        try list.rename("dated", to: first)
        XCTAssertNotEqual(list, edit.checklist)
        try list.rename("checked", to: second)
        try list.toggle("dated")
        XCTAssertEqual(list.checkedCount, 2)
        try list.toggle("checked")
        edit.checklist = list
        try await replica.saveTaskText(task, generation: state.generation, text: edit)
        let batch = try await replica.prepare()
        XCTAssertEqual(batch.ids.count, 1)
        let saved = try await open().snapshot()
        let row = try XCTUnwrap(saved.records[task.key])
        var fields = try XCTUnwrap(task.payload.object)
        let entries = try XCTUnwrap(fields["checklist"]?.array)
        var a = try XCTUnwrap(entries[0].object)
        var b = try XCTUnwrap(entries[1].object)
        a["title"] = .string(first)
        a["completed"] = .bool(true)
        b["title"] = .string(second)
        b["completed"] = .bool(false)
        fields["checklist"] = .array([.object(a), .object(b)])
        XCTAssertEqual(try row.payload.encoded(), try WireValue.object(fields).encoded())
        try list.move("checked", to: 0)
        edit.checklist = list
        try await replica.saveTaskText(row, generation: state.generation, text: edit)
        let local = try await open().snapshot()
        a["sortOrder"] = .string("1")
        b["sortOrder"] = .string("0")
        fields["checklist"] = .array([.object(b), .object(a)])
        XCTAssertEqual(try local.records[task.key]?.payload.encoded(), try WireValue.object(fields).encoded())
        XCTAssertEqual(local.records[task.key]?.visibleProgress, 40)
        XCTAssertEqual(local.pending, [task.key])
        let retry = try await open().prepare()
        XCTAssertEqual(retry.body, batch.body)
        try await replica.saveTaskText(task, generation: state.generation, text: PersonalTaskText(task))
        let parked = try await replica.parkedDrafts()
        XCTAssertEqual(parked.map(\.reason), ["editor_base_changed"])
        let unchanged = try await replica.snapshot()
        XCTAssertEqual(try unchanged.records[task.key]?.payload.encoded(), try WireValue.object(fields).encoded())
    }

    func testChecklistSplitMergeAndTransientRowsRetainIdentity() async throws {
        let replica = try open()
        let (_, task) = try await checklistFixture(replica)
        var list = try XCTUnwrap(PersonalChecklist(task))
        let original = list
        let checked = try XCTUnwrap(list.split("checked", at: 2))
        XCTAssertEqual(checked.index, 1)
        XCTAssertEqual(try list.split("dated", at: 0)?.index, 0)
        XCTAssertEqual(try list.split("dated", at: list.entries[0].title.utf16.count)?.index, 1)
        XCTAssertEqual(list, original)
        XCTAssertThrowsError(try list.split("dated", at: 1)) { XCTAssertEqual($0 as? PersonalChecklist.Issue, .invalidCaret) }
        XCTAssertThrowsError(try list.split("dated", at: 7))
        XCTAssertThrowsError(try list.split("dated", at: -1))
        XCTAssertThrowsError(try list.split("dated", at: 9))
        XCTAssertEqual(list, original)
        let line = try XCTUnwrap(list.split("dated", at: 2))
        XCTAssertEqual(list.entries.map(\.title), ["🌿", "Log e\u{301}", "Signal"])
        XCTAssertEqual(list.entries.map(\.id), ["dated", line.entry.id, "checked"])
        XCTAssertNil(list.entries[1].schedule(clock: AccountClock(zone: .gmt)))
        XCTAssertNotNil(list.entries[0].schedule(clock: AccountClock(zone: .gmt)))
        XCTAssertFalse(list.entries[1].completed)
        XCTAssertEqual(try list.mergeIntoPrevious(line.entry.id), original.entries.first)
        XCTAssertEqual(list, original)
        XCTAssertNil(try list.mergeIntoPrevious("dated"))
        try list.insert(checked, title: "Third step")
        XCTAssertThrowsError(try list.insert(checked, title: "Duplicate"))
        try list.remove(checked.entry.id)
        XCTAssertEqual(list, original)
        try list.remove("checked")
        try list.remove("dated")
        XCTAssertTrue(list.isVisible)
        XCTAssertEqual(try list.payload(for: task), .array([]))
    }

    func testChecklistLimitsStaleIDsAndInvalidRowsNeverChangeReplica() async throws {
        let replica = try open()
        let (state, task) = try await checklistFixture(replica)
        var edit = PersonalTaskText(task)
        var list = try XCTUnwrap(edit.checklist)
        XCTAssertThrowsError(try list.toggle("unknown"))
        XCTAssertThrowsError(try list.move("checked", to: -1))
        XCTAssertThrowsError(try list.move("dated", to: 2))
        XCTAssertThrowsError(try list.remove("other"))
        let note = try XCTUnwrap(state.records.values.first { $0.key.id == "A-note" })
        XCTAssertNil(PersonalChecklist(note))
        XCTAssertThrowsError(try list.payload(for: note))
        for value in [" \r\n\t", String(repeating: "🌿", count: 1025)] {
            try list.rename("dated", to: value)
            edit.checklist = list
            do { try await replica.saveTaskText(task, generation: state.generation, text: edit); XCTFail() }
            catch let issue as PersonalChecklist.Issue {
                XCTAssertEqual(issue, value.hasPrefix(" ") ? .emptyTitle("dated") : .tooLong("dated"))
            }
        }
        try list.rename("dated", to: String(repeating: "🌿", count: 1024))
        edit.checklist = list
        XCTAssertNoThrow(try edit.mutation(for: task))
        XCTAssertThrowsError(try list.mergeIntoPrevious("checked"))
        XCTAssertEqual(list, edit.checklist)
        while list.entries.count < 200 {
            let line = try list.blank(at: list.entries.count)
            try list.insert(line, title: "New entry")
        }
        XCTAssertThrowsError(try list.blank(at: 0))
        XCTAssertThrowsError(try list.split("checked", at: 1))
        for row in list.entries { try list.rename(row.id, to: String(repeating: "a", count: 512)) }
        edit.checklist = list
        XCTAssertThrowsError(try edit.mutation(for: task)) {
            XCTAssertEqual($0 as? PersonalTaskText.Issue, .recordTooLarge)
        }
        let final = try await open().snapshot()
        XCTAssertTrue(final.pending.isEmpty)
        XCTAssertEqual(final.drafts, 0)
        XCTAssertEqual(try final.records[task.key]?.payload.encoded(), try task.payload.encoded())
    }

    func testCombinedTextEditPreservesFieldsAndParksTheCompleteStaleDescription() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let record = try XCTUnwrap(state.records.values.first { $0.key.id == "A-note" })
        var change = PersonalTaskText(record)
        let body = "**Markdown** e\u{301} 🌿\r\n~log~\n  "
        change.title = "Both fields"
        change.content = body
        try await replica.saveTaskText(record, generation: state.generation, text: change)
        let snapshot = try await open().snapshot()
        let saved = try XCTUnwrap(snapshot.records[record.key])
        var expected = try XCTUnwrap(record.payload.object)
        expected["title"] = .string(change.title)
        expected["content"] = .string(body)
        XCTAssertEqual(try saved.payload.encoded(), try WireValue.object(expected).encoded())
        XCTAssertEqual(snapshot.pending, [record.key])
        let first = try await replica.prepare()
        XCTAssertEqual(first.ids.count, 1)
        change.content = body.precomposedStringWithCanonicalMapping
        XCTAssertNotEqual(change, PersonalTaskText(saved))
        try await replica.saveTaskText(saved, generation: state.generation, text: change)
        try await replica.saveTaskText(saved, generation: state.generation, text: PersonalTaskText(saved))
        let retry = try await open().prepare()
        XCTAssertEqual(first.body, retry.body)
        let updated = try await open().snapshot()
        XCTAssertEqual(updated.records[record.key].map(PersonalTaskText.init), change)
        let drafts = try await open().parkedDrafts()
        XCTAssertEqual(drafts.map(\.reason), ["editor_base_changed"])
        XCTAssertEqual(drafts.first?.title, "Both fields")
        XCTAssertEqual(drafts.first.map { Data($0.content.utf8) }, Data(body.utf8))
    }

    func testDescriptionLimitAndProtectedSourceCannotPartiallySaveTheTitle() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let root = try XCTUnwrap(state.records.values.first { $0.key.id == "A-root" })
        XCTAssertFalse(root.supportsDescriptionEdit)
        var attempt = PersonalTaskText(root)
        attempt.title = "Do not save"
        attempt.content = "A flattened link"
        do { try await replica.saveTaskText(root, generation: state.generation, text: attempt); XCTFail() }
        catch PersonalTaskText.Issue.protectedSource {}
        let plain = try XCTUnwrap(state.records.values.first { $0.key.id == "A-Inbox" })
        // The draft also owns the root checklist. A text-only save into a
        // different task must not be able to transfer those entries.
        do { try await replica.saveTaskText(plain, generation: state.generation, text: attempt); XCTFail() }
        catch ReplicaError.staleRecord {}
        attempt = PersonalTaskText(plain)
        attempt.title = "Do not save"
        let maximum = String(repeating: "t", count: 32_768)
        attempt.content = maximum + "x"
        do { try await replica.saveTaskText(plain, generation: state.generation, text: attempt); XCTFail() }
        catch PersonalTaskText.Issue.tooLong {}
        attempt.content = String(repeating: "🌿", count: 32_768)
        do { try await replica.saveTaskText(plain, generation: state.generation, text: attempt); XCTFail() }
        catch PersonalTaskText.Issue.recordTooLarge {}
        let rejected = try await open().snapshot()
        XCTAssertTrue(rejected.pending.isEmpty)
        for old in [plain, root] {
            XCTAssertEqual(try rejected.records[old.key]?.payload.encoded(), try old.payload.encoded())
        }
        attempt.content = maximum
        try await replica.saveTaskText(plain, generation: state.generation, text: attempt)
        let kept = try await open().snapshot()
        XCTAssertEqual(kept.records[plain.key]?.content, maximum)
        for body in ["- [ ] step", "[linked](attachment:ABC)", "1. item", "<em>test</em>",
                     "~~~\ncode", "   # Heading", "a\r\n    indented", "Keep " + String(UnicodeScalar(96)) + "code"] {
            attempt.content = body
            let change = try attempt.mutation(for: plain)
            let image: [String: WireValue] = ["kind": .string("task"), "entityId": .string(plain.key.id), "schemaVersion": .integer(3),
                     "payload": change.payload, "deleted": .bool(false), "version": .string("1")]
            let protected = try AccountRecord(image: .object(image), profile: plain.key.profile, contract: Contract.load(3))
            XCTAssertFalse(protected.supportsDescriptionEdit, body)
            XCTAssertEqual(try protected.retitled("Renamed").payload["content"], .string(body))
        }
    }

    func testEditorPreservesStaleProposalWithoutReplacingTheCurrentTask() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let workspace = AccountWorkspace(session: UUID(), profile: replica.profile, email: "qa@example.invalid",
                                         inbox: replica.inbox, state: state, profileDirectory: replica.directory)
        let linked = try XCTUnwrap(state.records.values.first { $0.key.id == "A-journal" })
        XCTAssertFalse(workspace.canEditTitle(linked))
        do { try await replica.saveTaskTitle(linked, generation: state.generation, title: "No scope"); XCTFail() }
        catch ReplicaError.staleRecord {}
        let original = try XCTUnwrap(state.records.values.first { $0.key.id == "A-root" })
        XCTAssertTrue(workspace.canEditTitle(original))
        for bad in [" \t\r\n", String(repeating: "🌲", count: 1025)] {
            do { try await replica.saveTaskTitle(original, generation: state.generation, title: bad); XCTFail() }
            catch WireError.unsupported("task") {}
        }
        let current = String(repeating: "🌲", count: 1024)
        try await replica.saveTaskTitle(original, generation: state.generation, title: current)
        let batch = try await replica.prepare()
        try await replica.saveTaskTitle(original, generation: state.generation, title: "An older editor")
        let replay = try await open().prepare()
        XCTAssertEqual(replay.body, batch.body)
        let persisted = try await open().snapshot()
        XCTAssertEqual(persisted.records[original.key]?.title, current)
        XCTAssertEqual(persisted.pending, [original.key])
        let drafts = try await open().parkedDrafts()
        XCTAssertEqual(drafts.map(\.reason), ["editor_base_changed"])
        let draft = try XCTUnwrap(drafts.first)
        XCTAssertEqual(draft.title, "An older editor")
        XCTAssertEqual(draft.content, original.content)
        let fields = try WireValue.parse(Data(draft.savedFields.utf8))
        XCTAssertEqual(fields["evidence"]?["expected"], original.payload)
        XCTAssertEqual(fields["evidence"]?["current"]?["title"], .string(current))
        XCTAssertEqual(fields["frozen"], .null)
    }

    func testSingleEditDatabaseMigratesFrozenBytesAndParksTheWholeChain() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let key = try await replica.createInboxTask(title: "Initial", content: "**A**\r\ne\u{301}")
        let batch = try await replica.prepare()
        try await replica.convertToSingleEditFormat()
        let migrated = try open()
        let state = try await migrated.snapshot()
        try await migrated.retitle(XCTUnwrap(state.records[key]), generation: state.generation, title: "Updated")
        let replay = try await open().prepare()
        XCTAssertEqual(replay.body, batch.body)
        let receipt = WireValue.object(["status": .string("conflict"), "mutationId": .string(batch.ids[0]), "current": .null])
        let conflict = try response(replay, results: [receipt], groups: [], through: state.sequence, more: false)
        _ = try await migrated.apply(conflict, to: replay)
        let drafts = try await open().parkedDrafts()
        XCTAssertEqual(drafts.map(\.title), ["Initial", "Updated"])
        XCTAssertEqual(drafts.map(\.reason), ["conflict", "conflict"])
        let saved = try drafts.map { try WireValue.parse(Data($0.savedFields.utf8)) }
        XCTAssertEqual(saved.first?["frozen"], try WireValue.parse(batch.body)["mutations"]?.array?.first)
        XCTAssertEqual(saved.last?["frozen"], .null)
        XCTAssertEqual(saved.last?["predecessor"], .string(batch.ids[0]))
        XCTAssertEqual(saved.last?["evidence"], receipt)
        let empty = try await open().prepare()
        XCTAssertTrue(empty.ids.isEmpty)
    }

    func testParkedDraftMigrationPreservesUnknownTextOrderAndFrozenBytes() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let text = "**A**\r\ne\u{301} 🌊\n[map](https://example.invalid)"
        let one = try await replica.createInboxTask(title: "Same", content: text)
        let two = try await replica.createInboxTask(title: "Same", content: "second")
        let batch = try await replica.prepare()
        let reset = try page { $0["generation"] = .string(UUID().uuidString.lowercased()) }
        try await replica.stage(reset, schema: 3)
        let prior = try await replica.parkedDrafts()
        XCTAssertEqual(prior.map(\.id), batch.ids)
        XCTAssertNotNil(prior.first?.createdAt)
        let before = try await replica.convertToFirstDraftFormat()
        let upgraded = try open()
        let drafts = try await upgraded.parkedDrafts()
        XCTAssertEqual(drafts.map(\.id), batch.ids)
        XCTAssertEqual(drafts.map(\.title), ["Same", "Same"])
        XCTAssertNil(drafts.first?.createdAt)
        XCTAssertEqual(Array(drafts[0].content.utf8), Array(text.utf8))
        XCTAssertEqual(drafts[1].content, "second")
        XCTAssertEqual(drafts[0].reason, "sync_generation_changed")
        let mutations = try XCTUnwrap(WireValue.parse(batch.body)["mutations"]?.array)
        for (i, key) in [one, two].enumerated() {
            let fields = try WireValue.parse(Data(drafts[i].savedFields.utf8))
            XCTAssertEqual(fields["id"], .string(key.id))
            XCTAssertEqual(fields["frozen"], mutations[i])
            XCTAssertEqual(fields["desired"]?["payload"], mutations[i]["payload"])
            XCTAssertNil(fields["createdAt"])
        }
        let after = try await upgraded.rawDrafts()
        XCTAssertEqual(after, before)
        let untouched = try await upgraded.prepare()
        XCTAssertTrue(untouched.ids.isEmpty)
        let again = try await open().parkedDrafts()
        XCTAssertEqual(again.map(\.id), batch.ids)
        let files = try XCTUnwrap(FileManager.default.enumerator(atPath: root.path)?.allObjects as? [String])
        XCTAssertEqual(files.filter { $0.contains("before-upgrade") }.count, 1)
    }

    func testInvalidEditAndStaleGenerationNeverWriteAndConflictParksText() async throws {
        let replica = try open()
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        let record = try XCTUnwrap(state.records.values.first { $0.key.id == "A-root" })
        do { try await replica.retitle(record, generation: "stale", title: "x"); XCTFail() }
        catch ReplicaError.staleRecord {}
        do { _ = try await replica.createInboxTask(title: "  "); XCTFail() }
        catch WireError.unsupported {}
        let before = try await replica.prepare()
        XCTAssertTrue(before.ids.isEmpty)
        try await replica.retitle(record, generation: state.generation, title: "Preserve me")
        let request = try await replica.prepare()
        let receipt = WireValue.object(["status": .string("conflict"), "mutationId": .string(try XCTUnwrap(request.ids.first)), "current": .null])
        let data = try response(request, results: [receipt], groups: [], through: state.sequence, more: false)
        _ = try await replica.apply(data, to: request)
        let after = try await open().snapshot()
        XCTAssertTrue(after.pending.isEmpty)
        XCTAssertEqual(after.drafts, 1)
        XCTAssertEqual(after.records[record.key]?.title, record.title)
        let drafts = try await replica.parkedDrafts()
        let draft = try XCTUnwrap(drafts.first)
        XCTAssertEqual(draft.title, "Preserve me")
        XCTAssertEqual(draft.content, record.content)
        let fields = try WireValue.parse(Data(draft.savedFields.utf8))
        XCTAssertEqual(fields["evidence"], receipt)
        XCTAssertEqual(fields["baseVersion"], .string(String(record.version)))
    }
}

private extension ProfileReplica {
    func breakAlertReceipt(_ enabled: Bool) throws {
        if enabled {
            try db.run("""
                CREATE TEMP TRIGGER fail_alarm BEFORE INSERT ON task_alerts
                WHEN (SELECT count(*) FROM task_alerts) >= 1
                BEGIN SELECT RAISE(ABORT,'simulated receipt failure'); END
                """)
        } else { try db.run("DROP TRIGGER fail_alarm") }
    }

    func alertReceipts() throws -> [String: String] {
        var result: [String: String] = [:]
        for pair in try db.rows("SELECT identity,state FROM task_alerts") {
            result[try XCTUnwrap(pair[0].text)] = pair[1].text
        }
        return result
    }

    func convertToEleventhFormat() throws {
        try db.transaction {
            try db.run("DROP TABLE local_matrix")
            try db.run("PRAGMA user_version=11")
        }
    }

    func convertToTenthFormat() throws {
        try convertToEleventhFormat()
        try db.transaction {
            for table in ["outbox", "drafts"] {
                try db.run("ALTER TABLE \(table) DROP COLUMN section_action")
            }
            try db.run("PRAGMA user_version=10")
        }
    }

    func convertToNinthFormat() throws {
        try convertToTenthFormat()
        try db.transaction {
            for table in ["outbox", "drafts"] {
                try db.run("ALTER TABLE \(table) DROP COLUMN tag_merge")
            }
            try db.run("PRAGMA user_version=9")
        }
    }

    func convertToEighthFormat() throws {
        try convertToNinthFormat()
        try db.transaction {
            for table in ["outbox", "drafts"] {
                try db.run("ALTER TABLE \(table) DROP COLUMN repeat_command")
            }
            try db.run("PRAGMA user_version=8")
        }
    }

    func convertToSeventhFormat() throws {
        try convertToEighthFormat()
        try db.transaction {
            try db.run("DROP TABLE task_alerts")
            try db.run("PRAGMA user_version=7")
        }
    }

    func convertToSixthFormat() throws {
        try convertToSeventhFormat()
        try db.transaction {
            try db.run("DROP TABLE shared_reviews")
            try db.run("PRAGMA user_version=6")
        }
    }

    func convertToFifthFormat() throws {
        try convertToSixthFormat()
        try db.transaction {
            for table in ["outbox", "drafts"] {
                try db.run("ALTER TABLE \(table) DROP COLUMN checklist_move")
            }
            try db.run("PRAGMA user_version=5")
        }
    }

    func convertToFourthFormat() throws {
        try convertToFifthFormat()
        try db.transaction {
            try db.run("DROP INDEX outbox_dependency")
            for table in ["outbox", "drafts"] {
                try db.run("ALTER TABLE \(table) DROP COLUMN dependency")
                try db.run("ALTER TABLE \(table) DROP COLUMN series_source")
            }
            try db.run("PRAGMA user_version=4")
        }
    }

    func convertToThirdFormat() throws {
        try convertToFourthFormat()
        try db.transaction {
            try db.run("DROP VIEW overlays")
            try db.run("DROP TABLE local_effects")
            try db.run("DROP INDEX outbox_heads")
            try db.run("DROP INDEX outbox_history")
            try db.run("ALTER TABLE outbox RENAME TO current_edits")
            try db.run("""
                CREATE TABLE outbox (
                    ordinal INTEGER PRIMARY KEY AUTOINCREMENT, uid TEXT UNIQUE NOT NULL, generation TEXT NOT NULL,
                    kind TEXT NOT NULL, id TEXT NOT NULL, base INTEGER, desired BLOB NOT NULL, frozen BLOB,
                    accepted_sequence INTEGER, accepted_version INTEGER,
                    predecessor TEXT UNIQUE REFERENCES outbox(uid) DEFERRABLE INITIALLY DEFERRED,
                    CHECK(predecessor IS NULL OR (frozen IS NULL AND accepted_sequence IS NULL))
                )
                """)
            try db.run("CREATE UNIQUE INDEX outbox_heads ON outbox(kind,id) WHERE predecessor IS NULL")
            try db.run("CREATE INDEX outbox_history ON outbox(kind,id,ordinal)")
            try db.run("INSERT INTO outbox SELECT * FROM current_edits ORDER BY ordinal")
            try db.run("DROP TABLE current_edits")
            try db.run("PRAGMA user_version=3")
        }
    }

    func convertToSingleEditFormat() throws {
        try convertToThirdFormat()
        try db.transaction {
            try db.run("ALTER TABLE outbox RENAME TO chained")
            try db.run("""
                CREATE TABLE outbox (
                    ordinal INTEGER PRIMARY KEY AUTOINCREMENT, uid TEXT UNIQUE NOT NULL, generation TEXT NOT NULL,
                    kind TEXT NOT NULL, id TEXT NOT NULL, base INTEGER, desired BLOB NOT NULL, frozen BLOB,
                    accepted_sequence INTEGER, accepted_version INTEGER, UNIQUE(kind,id)
                )
                """)
            try db.run("""
                INSERT INTO outbox SELECT ordinal,uid,generation,kind,id,base,desired,frozen,accepted_sequence,accepted_version
                FROM chained
                """)
            try db.run("DROP TABLE chained")
            try db.run("ALTER TABLE drafts DROP COLUMN predecessor")
            try db.run("PRAGMA user_version=2")
        }
    }

    func convertToFirstDraftFormat() throws -> [[ProfileDatabase.Value]] {
        try convertToSingleEditFormat()
        try db.transaction {
            try db.run("ALTER TABLE drafts DROP COLUMN created_at")
            try db.run("ALTER TABLE drafts DROP COLUMN accepted_sequence")
            try db.run("ALTER TABLE drafts DROP COLUMN accepted_version")
            try db.run("PRAGMA user_version=1")
        }
        return try rawDrafts()
    }

    func rawDrafts() throws -> [[ProfileDatabase.Value]] {
        try db.rows("SELECT uid,generation,kind,id,base,desired,frozen,reason,receipt FROM drafts ORDER BY rowid")
    }
}
