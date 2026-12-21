import Foundation
import XCTest
@testable import TaskovskySync

final class PersonalTaskDateTests: XCTestCase {
    private func sample(_ mode: String? = nil, zone: String? = nil, start: String? = nil, due: String? = nil,
                        note: Bool = false, snoozed: Bool = false) throws -> (AccountWorkspace, AccountRecord) {
        let profile = try ProfileID(origin: ServerOrigin("https://dates.example.invalid"), account: UUID())
        let contract = try Contract.load(3)
        let images = try XCTUnwrap(WireValue.parse(fixture("populated"))["entities"]?.array)
        var records = [RecordKey: AccountRecord]()
        for image in images {
            var fields = try XCTUnwrap(image.object)
            if fields["entityId"] == .string("A-Inbox") {
                var values = try XCTUnwrap(image["payload"]?.object)
                values["itemType"] = .string(note ? "note" : "task")
                values["content"] = .string("**Keep** [attachment](attachment:file)\r\n")
                if let mode {
                    values["schedule"] = .object(["mode": .string(mode), "timeZone": zone.map(WireValue.string) ?? .null,
                                                  "start": start.map(WireValue.string) ?? .null, "due": due.map(WireValue.string) ?? .null])
                    if snoozed {
                        let stamp = digest([mode, zone ?? "", start ?? "", due ?? "", "start", "-5"].joined(separator: "\n"))
                        values["reminders"] = .array([.object(["id": .string("alarm"), "anchor": .string("start"),
                            "offsetMinutes": .integer(-5), "snooze": .object(["occurrence": .string(stamp),
                                                                           "fireAt": .string("2026-03-08T17:00:00Z")])])])
                    }
                }
                fields["payload"] = .object(values)
            }
            let record = try AccountRecord(image: .object(fields), profile: profile, contract: contract)
            records[record.key] = record
        }
        let state = ReplicaSnapshot(generation: "qa", sequence: 50, schema: 3, paused: false, records: records, pending: [], drafts: 0)
        let workspace = AccountWorkspace(session: UUID(), profile: profile, email: "date@example.invalid",
                                         inbox: "Inbox_A", state: state, profileDirectory: FileManager.default.temporaryDirectory)
        return (workspace, try XCTUnwrap(records.values.first { $0.key.id == "A-Inbox" }))
    }

    private func day(_ string: String) throws -> AccountDay { try XCTUnwrap(AccountDay(string)) }

    func testStaleDateAndClearCannotReplaceANewerEdit() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let profile = try ProfileID(origin: ServerOrigin("https://dates.example.invalid"), account: UUID())
        let db = try ProfileReplica(root: root, profile: profile, device: UUID(), inbox: "Inbox_A")
        try await db.stage(fixture("populated"), schema: 3)
        let before = try await db.snapshot()
        let owner = AccountWorkspace(session: UUID(), profile: profile, email: "date@example.invalid",
                                     inbox: "Inbox_A", state: before, profileDirectory: db.directory)
        let row = try XCTUnwrap(before.records.values.first { $0.key.id == "A-Inbox" })
        let date = try PersonalTaskDate(row, in: owner, today: day("2026-03-08"))
        try await db.changeTask(row, generation: before.generation, change: .priority(.high))
        for change in [PersonalTaskChange.date(date), .clearDate] {
            do {
                try await db.changeTask(row, generation: before.generation, change: change)
                XCTFail("Stale schedule accepted")
            } catch ReplicaError.staleRecord {}
        }
        let after = try await db.snapshot()
        XCTAssertEqual(after.records[row.key]?.priority, .high)
        XCTAssertEqual(after.records[row.key]?.payload["schedule"], .null)
        XCTAssertEqual(after.pending, [row.key])
        XCTAssertEqual(after.drafts, 0)
    }

    func testCalendarNavigationClampsMonthAndYearEdges() throws {
        XCTAssertEqual(try day("2028-03-31").moving(months: -1).value, "2028-02-29")
        XCTAssertEqual(try day("2028-02-29").moving(months: 12).value, "2029-02-28")
        XCTAssertEqual(try day("2026-12-31").moving(months: 1).value, "2027-01-31")
        XCTAssertEqual(try day("0001-01-02").moving(months: .min).value, "0001-01-01")
        XCTAssertEqual(try day("9999-12-01").moving(months: .max).value, "9999-12-31")
    }

    func testUndatedNotesAndDueOnlyTasksRetainTheCorrectAnchor() throws {
        let today = try day("2026-12-31")
        let (owner, note) = try sample(note: true)
        var edit = try PersonalTaskDate(note, in: owner, today: today)
        XCTAssertTrue(edit.note && edit.allDay)
        try edit.beginDuration(now: .init(day: today, second: 3600))
        XCTAssertFalse(edit.duration)
        try edit.move(to: day("2027-01-01"))
        try edit.setTime(minute: 505)
        edit.toggleReminder(-15)
        let result = try PersonalTaskChange.date(edit).applying(to: note)
        XCTAssertEqual(result["schedule"]?["start"], .string("2027-01-01T08:25:00"))
        XCTAssertEqual(result["schedule"]?["due"], .null)
        XCTAssertEqual(result["content"], note.payload["content"])
        XCTAssertThrowsError(try edit.setTime(minute: -1))
        XCTAssertThrowsError(try edit.setTime(minute: 1440))
        let (other, item) = try sample("floating", due: "2026-12-30T12:19:27")
        XCTAssertThrowsError(try PersonalTaskChange.date(edit).applying(to: item))
        var due = try PersonalTaskDate(item, in: other, today: today)
        XCTAssertTrue(due.editingEnd)
        due.pick(today)
        try due.move(to: day("2027-01-02"))
        due.toggleReminder(-5)
        let saved = try PersonalTaskChange.date(due).applying(to: item)
        XCTAssertEqual(saved["schedule"]?["due"], .string("2027-01-02T12:19:27"))
        XCTAssertEqual(saved["schedule"]?["start"], .null)
        XCTAssertEqual(saved["reminders"]?.array?.first?["anchor"], .string("due"))
        due.toggleReminder(-5)
        XCTAssertEqual(due.reminderCount, 0)
    }

    func testMovingTheWholeRangePreservesSecondsAndRollsBackOnOverflow() throws {
        let (owner, item) = try sample("floating", start: "2026-12-31T23:15:17", due: "2027-01-01T01:00:37")
        var edit = try PersonalTaskDate(item, in: owner, today: day("2026-12-29"))
        try edit.move(to: day("2028-02-28"))
        XCTAssertThrowsError(try edit.move(to: day("9999-12-31")))
        let saved = try PersonalTaskChange.date(edit).applying(to: item)
        XCTAssertEqual(saved["schedule"]?["start"], .string("2028-02-28T23:15:17"))
        XCTAssertEqual(saved["schedule"]?["due"], .string("2028-02-29T01:00:37"))
        edit.selectEnd(true)
        edit.pick(try day("2028-02-27"))
        XCTAssertEqual(edit.start, edit.due)
        edit.singleDay()
        XCTAssertFalse(edit.duration)
        XCTAssertNil(edit.due)
        XCTAssertFalse(edit.editingEnd)
    }

    func testOldInstantAndSnoozeSurviveNoOpAndMoveUsesTheScheduleZone() throws {
        let (owner, item) = try sample("instant", zone: "America/New_York", start: "2026-11-01T06:30:01Z", snoozed: true)
        var edit = try PersonalTaskDate(item, in: owner, today: day("2026-12-31"))
        XCTAssertEqual(edit.current.second, 5401)
        edit.pick(try day("2026-11-01"))
        XCTAssertEqual(try PersonalTaskChange.date(edit).applying(to: item).encoded(), try item.payload.encoded())
        edit.pick(try day("2026-03-08"))
        try edit.setTime(minute: 150)
        let moved = try PersonalTaskChange.date(edit).applying(to: item)
        XCTAssertEqual(moved["schedule"]?["start"], .string("2026-03-08T07:30:00Z"))
        XCTAssertEqual(moved["schedule"]?["timeZone"], .string("America/New_York"))
        XCTAssertEqual(moved["reminders"]?.array?.first?["id"], .string("alarm"))
        XCTAssertNil(moved["reminders"]?.array?.first?["snooze"])
        edit.clearTime()
        XCTAssertNil(edit.zone)
        XCTAssertTrue(edit.allDay)
        XCTAssertEqual(edit.reminderCount, 0)
        let cleared = try PersonalTaskChange.clearDate.applying(to: item)
        XCTAssertEqual(cleared["schedule"], .null)
        XCTAssertEqual(cleared["reminders"], .array([]))
        XCTAssertEqual(cleared["content"], item.payload["content"])
    }

    func testDurationUsesNextHalfHourAndHonoursLastSupportedDay() throws {
        let (owner, item) = try sample()
        let today = try day("2026-12-31")
        var edit = try PersonalTaskDate(item, in: owner, today: today)
        try edit.beginDuration(now: .init(day: today, second: 23 * 3600 + 31 * 60))
        XCTAssertEqual(edit.start?.day.value, "2027-01-01")
        XCTAssertEqual(edit.start?.second, 0)
        XCTAssertEqual(edit.due?.second, 3600)
        var future = try PersonalTaskDate(item, in: owner, today: today)
        try future.beginDuration(now: .init(day: day("2026-12-30"), second: 86399))
        XCTAssertEqual(future.start?.day, today)
        XCTAssertEqual(future.start?.second, 0)
        let limit = try day("9999-12-31")
        var last = try PersonalTaskDate(item, in: owner, today: limit)
        XCTAssertThrowsError(try last.beginDuration(now: .init(day: limit, second: 86399)))
        XCTAssertTrue(last.allDay && !last.duration)
        XCTAssertEqual(last.start?.day, limit)
    }
}
