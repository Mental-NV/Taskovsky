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

    func testWallClockTextPreservesSecondsAndValidatesEachComponent() throws {
        for (text, value) in [("0:00", 0), ("23:59:59", 86399), ("09:30", 34200), ("  1:15  ", 4500),
                              ("07:05:06", 25506), ("01:15", 4500)] {
            XCTAssertEqual(AccountWallTime.seconds(text, twelveHour: false), value)
            XCTAssertEqual(AccountWallTime.seconds(text, twelveHour: true), value)
        }
        for (text, value) in [("12:00 AM", 0), ("12:00 PM", 43200), ("12:00:37 am", 37),
                              ("0:15 pm", 44100), ("1:15\u{202f}PM", 47700), ("11:59:59 PM", 86399)] {
            XCTAssertEqual(AccountWallTime.seconds(text, twelveHour: true), value)
            XCTAssertNil(AccountWallTime.seconds(text, twelveHour: false))
        }
        for text in ["", "27:15", "24:00", "12:60", "1:5", "1:05:1", "12:05:60", "13:15 PM",
                     "9:30AM", "9:30  AM", "9:30.2", "7:15:00Z", "１:45", "+1:20", "12::30", "-1:15"] {
            XCTAssertNil(AccountWallTime.seconds(text, twelveHour: true), text)
            XCTAssertNil(AccountWallTime.seconds(text, twelveHour: false), text)
        }
    }

    func testRangeSecondPrecisionRetainsOtherEndpointAndProtectedFields() throws {
        let (owner, item) = try sample("floating", start: "2026-11-29T23:30:17", due: "2026-11-30T00:45:59")
        var draft = try PersonalTaskDate(item, in: owner, today: day("2026-11-29"))
        draft.selectEnd(true)
        XCTAssertThrowsError(try draft.setTime(second: 86400))
        XCTAssertThrowsError(try draft.setTime(second: -1))
        XCTAssertEqual(draft.current.second, 2759)
        try draft.setTime(second: 4537)
        var fields = try XCTUnwrap(item.payload.object)
        try draft.apply(to: item, fields: &fields)
        var expected = try XCTUnwrap(item.payload.object)
        var timing = try XCTUnwrap(expected["schedule"]?.object)
        timing["due"] = .string("2026-11-30T01:15:37")
        expected["schedule"] = .object(timing)
        XCTAssertEqual(fields, expected)
        draft.selectEnd(false)
        try draft.setTime(second: 86399)
        XCTAssertEqual(draft.current.day.value, "2026-11-29")
        XCTAssertEqual(draft.due?.second, 4537)
        draft.clearTime()
        XCTAssertTrue(draft.allDay)
        XCTAssertEqual(draft.due?.day.value, "2026-11-30")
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
        XCTAssertEqual(try edit.preview().first?.offset, -18000)
        edit.setMode(.floating, device: .gmt)
        XCTAssertNil(try edit.preview().first?.offset)
        edit.setMode(.instant, device: .gmt)
        XCTAssertEqual(edit.zone, "America/New_York")
        XCTAssertEqual(try edit.preview().first?.offset, -18000)
        edit.pick(try day("2026-11-01"))
        XCTAssertEqual(try PersonalTaskChange.date(edit).applying(to: item).encoded(), try item.payload.encoded())
        edit.pick(try day("2026-03-08"))
        try edit.setTime(minute: 150)
        let moved = try PersonalTaskChange.date(edit).applying(to: item)
        XCTAssertEqual(moved["schedule"]?["start"], .string("2026-03-08T07:30:00Z"))
        XCTAssertEqual(try edit.preview().first?.position.second, 12600)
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

extension PersonalTaskDateTests {
    private func draft(_ mode: String, _ zone: String?, _ start: String?, _ due: String?, note: Bool = false) throws -> PersonalTaskDate {
        let (owner, item) = try sample(mode, zone: zone, start: start, due: due, note: note)
        return try PersonalTaskDate(item, in: owner, today: day("2026-03-07"))
    }

    func testWallShiftAcrossGapRecomputesBothOffsetsBeforeChangingZone() throws {
        let ny = "America/New_York"
        let (owner, item) = try sample("instant", zone: ny, start: "2026-03-07T06:30:00Z", due: "2026-03-07T07:15:00Z", snoozed: true)
        let editor = try PersonalTaskDate(item, in: owner, today: day("2026-03-07"))
        var shift = PersonalTaskAdjustment(.shift, for: editor)
        XCTAssertEqual(shift.preset, 1440)
        var result = try editor.adjusted(by: shift)
        XCTAssertEqual(result.start?.second, 5400)
        XCTAssertEqual(result.due?.second, 11700)
        let tz = try XCTUnwrap(TimeZone(identifier: ny))
        XCTAssertEqual(PersonalTaskDate.offset(at: try XCTUnwrap(result.start), in: tz), -18000)
        XCTAssertEqual(PersonalTaskDate.offset(at: try XCTUnwrap(result.due), in: tz), -14400)
        let saved = try PersonalTaskChange.date(result).applying(to: item)
        XCTAssertEqual(saved["schedule"]?["start"], .string("2026-03-08T06:30:00Z"))
        XCTAssertEqual(saved["schedule"]?["due"], .string("2026-03-08T07:15:00Z"))
        XCTAssertNil(saved["reminders"]?.array?.first?["snooze"])
        XCTAssertThrowsError(try result.selectZone(nil))
        XCTAssertThrowsError(try result.selectZone("invalid/zone"))
        XCTAssertEqual(result.zone, ny)
        try result.selectZone("Europe/London")
        let london = try PersonalTaskChange.date(result).applying(to: item)
        XCTAssertEqual(london["schedule"]?["start"], .string("2026-03-08T01:30:00Z"))
        XCTAssertEqual(london["schedule"]?["due"], .string("2026-03-08T03:15:00Z"))
        shift.preset = nil
        shift.amount = "2"
        XCTAssertEqual(try editor.adjusted(by: shift).due?.second, 8100)
        XCTAssertEqual(try PersonalTaskChange.date(editor).applying(to: item), item.payload)
    }

    func testGapInversionIsRejectedAndOverlapChoosesEarlierOccurrence() throws {
        let ny = "America/New_York"
        let bad = try draft("instant", ny, "2026-03-07T07:50:00Z", "2026-03-07T08:10:00Z")
        XCTAssertThrowsError(try bad.adjusted(by: .init(.shift, for: bad))) {
            XCTAssertEqual($0 as? PersonalTaskDate.Issue, .invalidRange)
        }
        let (owner, item) = try sample("instant", zone: ny, start: "2026-10-31T05:30:07Z", due: "2026-10-31T06:15:21Z")
        let before = try PersonalTaskDate(item, in: owner, today: day("2026-10-31"))
        let after = try before.adjusted(by: .init(.shift, for: before))
        let saved = try PersonalTaskChange.date(after).applying(to: item)
        XCTAssertEqual(saved["schedule"]?["start"], .string("2026-11-01T05:30:07Z"))
        XCTAssertEqual(saved["schedule"]?["due"], .string("2026-11-01T07:15:21Z"))
    }

    func testShiftLimitsAndDatesOutsideWireCalendar() throws {
        let date = try draft("floating", nil, "2026-03-07T01:30:00", nil)
        var change = PersonalTaskAdjustment(.shift, for: date)
        change.preset = nil
        for (unit, limit) in [(PersonalTaskAdjustment.Unit.minutes, 59), (.hours, 23), (.days, 30), (.weeks, 8)] {
            change.unit = unit
            for invalid in ["", "-1", "+1", " 1", "1.5", "0", "１", String(limit + 1), String(UInt64.max)] {
                change.amount = invalid
                XCTAssertThrowsError(try date.adjusted(by: change))
            }
            change.amount = String(limit)
            XCTAssertNoThrow(try date.adjusted(by: change))
        }
        let first = try draft("allDay", nil, "0001-01-01", nil)
        let last = try draft("allDay", nil, nil, "9999-12-31")
        XCTAssertThrowsError(try last.adjusted(by: change))
        change.advance = true
        XCTAssertThrowsError(try first.adjusted(by: change))
        change.unit = .hours
        XCTAssertThrowsError(try last.adjusted(by: change))
        change.preset = 60
        XCTAssertThrowsError(try last.adjusted(by: change))
    }

    func testCustomDurationKeepsDueAnchorAndAdvancesAcrossMidnight() throws {
        var due = try draft("floating", nil, nil, "2026-12-31T00:30:00")
        XCTAssertThrowsError(try due.selectZone("Europe/London"))
        var span = PersonalTaskAdjustment(.duration, for: due)
        span.preset = nil
        span.minutes = "45"
        let interval = try due.adjusted(by: span)
        var move = PersonalTaskAdjustment(.shift, for: interval)
        move.preset = nil
        move.advance = true
        move.unit = .weeks
        move.amount = "2"
        let saved = try interval.adjusted(by: move)
        XCTAssertEqual(saved.start?.day.value, "2026-12-16")
        XCTAssertEqual(saved.start?.second, 81900)
        XCTAssertEqual(saved.due?.day.value, "2026-12-17")
        XCTAssertEqual(saved.due?.second, 1800)
        XCTAssertEqual(PersonalTaskAdjustment(.duration, for: saved).minutes, "45")
        span.hours = "0"
        span.minutes = "4"
        XCTAssertEqual(try due.adjusted(by: span).start?.second, 1500)
        span.minutes = "60"
        XCTAssertThrowsError(try due.adjusted(by: span))
        span.hours = "24"
        span.minutes = "0"
        XCTAssertThrowsError(try due.adjusted(by: span))
    }

    func testAllDayDurationIsInclusiveAndNotesCanOnlyShift() throws {
        var date = try draft("allDay", "America/New_York", "2026-03-08", nil)
        var span = PersonalTaskAdjustment(.duration, for: date)
        XCTAssertEqual(span.preset, 1440)
        span.preset = nil
        for bad in ["0", "3652059", "3652060", "1e2"] {
            span.days = bad
            XCTAssertThrowsError(try date.adjusted(by: span))
        }
        span.days = "3"
        let saved = try date.adjusted(by: span)
        XCTAssertEqual(saved.due?.day.value, "2026-03-10")
        XCTAssertEqual(saved.zone, date.zone)
        XCTAssertEqual(PersonalTaskAdjustment(.duration, for: saved).days, "3")
        try date.selectZone(nil)
        XCTAssertNil(date.zone)
        date.setMode(.instant, device: .gmt)
        XCTAssertNotNil(date.zone)
        date.setMode(.floating, device: .gmt)
        XCTAssertNil(date.zone)
        let note = try draft("allDay", nil, "2026-03-08", nil, note: true)
        XCTAssertThrowsError(try note.adjusted(by: span))
        XCTAssertEqual(try note.adjusted(by: .init(.shift, for: note)).start?.day.value, "2026-03-09")
    }
}

extension PersonalTaskDateTests {
    private var newYork: TimeZone { TimeZone(identifier: "America/New_York")! }
    private func utc(_ text: String) throws -> Date { try XCTUnwrap(ISO8601DateFormatter().date(from: text)) }

    func testAllDayReminderUsesCivilClockAndSameOccurrenceAsCore() throws {
        let (owner, item) = try sample("allDay", zone: newYork.identifier, start: "2027-03-15")
        var task = try PersonalTaskDate(item, in: owner, today: day("2027-03-15"))
        var form = try PersonalReminderForm(task, custom: true, device: .gmt)
        form.weeks = true
        form.advance = "13"
        form.time = "09:30"
        XCTAssertThrowsError(try form.preview())
        XCTAssertThrowsError(try task.saveReminder(form))
        XCTAssertEqual(task.reminderCount, 0)
        form.advance = "1"
        XCTAssertEqual(try form.preview(), try utc("2027-03-08T14:30:00Z"))
        XCTAssertEqual(try form.offset(), -9450)
        let id = try task.saveReminder(form)
        let rule = try XCTUnwrap(task.rules.first)
        let restored = try PersonalReminderForm(task, existing: rule, device: .gmt)
        XCTAssertTrue(restored.weeks)
        XCTAssertEqual(restored.time, "09:30")
        XCTAssertEqual(restored.advance, "1")
        XCTAssertEqual(try restored.preview(), try form.preview())
        try task.setAlarm(.skipped, on: rule)
        let wire = try PersonalTaskChange.date(task).applying(to: item)
        let alarm = try XCTUnwrap(wire["reminders"]?.array?.first)
        XCTAssertEqual(alarm["id"], .string(id))
        XCTAssertEqual(alarm["snooze"]?["fireAt"], .null)
        XCTAssertEqual(alarm["snooze"]?["occurrence"], .string("93ff78cef51b1bb817933a2db1bbea043815842e956dda3ec3a3d9eb5503c3b0"))
        XCTAssertThrowsError(try task.saveReminder(restored))
        XCTAssertThrowsError(try task.removeReminder(rule))
        task.pick(try day("2027-03-16"))
        XCTAssertEqual(task.rules.first?.alarm, .original)
        let moved = try PersonalTaskChange.date(task).applying(to: item)
        XCTAssertNil(moved["reminders"]?.array?.first?["snooze"])
        let fire = try utc("2027-03-16T12:23:34Z")
        try task.setAlarm(.snoozed(fire), on: XCTUnwrap(task.rules.first))
        let staged = try PersonalTaskChange.date(task).applying(to: item)
        XCTAssertEqual(staged["reminders"]?.array?.first?["snooze"]?["fireAt"], .string("2027-03-16T12:23:34Z"))
        XCTAssertNotEqual(staged["reminders"]?.array?.first?["snooze"]?["occurrence"], alarm["snooze"]?["occurrence"])
    }

    func testDayReminderBoundariesAndLegacyRelativeReopen() throws {
        var spring = try draft("allDay", newYork.identifier, "2026-03-08", "2026-03-10")
        var form = try PersonalReminderForm(spring, device: .gmt)
        XCTAssertEqual(try form.offset(), 480)
        XCTAssertEqual(try form.preview(), try utc("2026-03-08T13:00:00Z"))
        form.anchor = .due
        XCTAssertEqual(try form.offset(), 540)
        form.preset = nil
        for bad in ["12:60", "24:00", "09:0", "111", "2:03:00", "-1:09", ""] {
            form.time = bad
            XCTAssertThrowsError(try form.preview())
        }
        form.time = "9:05"
        form.advance = "61"
        XCTAssertThrowsError(try spring.saveReminder(form))
        form.advance = "60"
        XCTAssertNoThrow(try spring.saveReminder(form))
        form.weeks = true
        form.advance = "12"
        XCTAssertNoThrow(try form.preview())
        let fall = try draft("allDay", nil, "2026-11-01", nil)
        let early = try PersonalReminderForm(fall, device: newYork)
        XCTAssertEqual(try early.offset(), 600)
        XCTAssertEqual(try early.preview(), try utc("2026-11-01T14:00:00Z"))
        var older = try draft("floating", nil, "2026-11-01T00:00:00", nil)
        var elapsed = try PersonalReminderForm(older, custom: true, device: newYork)
        elapsed.amount = "150"
        elapsed.after = true
        let id = try older.saveReminder(elapsed)
        older.setMode(.allDay, device: newYork)
        let legacy = try PersonalReminderForm(older, existing: XCTUnwrap(older.rules.first), device: newYork)
        XCTAssertTrue(legacy.relative)
        XCTAssertEqual(try legacy.preview(), try utc("2026-11-01T06:30:00Z"))
        XCTAssertEqual(try older.saveReminder(legacy), id)
        XCTAssertEqual(older.rules.first?.minutes, 150)
    }

    func testTimedReminderAnchorBoundsDuplicatesAndSiblingSnoozes() throws {
        let (owner, item) = try sample("floating", start: "2026-11-29T23:30:00", due: "2026-11-30T00:45:00", snoozed: true)
        var task = try PersonalTaskDate(item, in: owner, today: day("2026-11-29"))
        var form = try PersonalReminderForm(task, custom: true, device: newYork)
        form.amount = "30"
        XCTAssertEqual(try form.preview(), try utc("2026-11-30T04:00:00Z"))
        let id = try task.saveReminder(form)
        XCTAssertThrowsError(try task.saveReminder(form))
        let rule = try XCTUnwrap(task.rules.last)
        try task.setAlarm(.skipped, on: rule)
        var revise = try PersonalReminderForm(task, existing: XCTUnwrap(task.rules.last), device: newYork)
        XCTAssertEqual(try task.saveReminder(revise), id)
        XCTAssertEqual(task.rules.last?.alarm, .skipped)
        revise.anchor = .due
        XCTAssertEqual(try task.saveReminder(revise), id)
        XCTAssertEqual(task.rules.last?.alarm, .original)
        let updated = try PersonalTaskChange.date(task).applying(to: item)
        XCTAssertEqual(updated["reminders"]?.array?.first, item.payload["reminders"]?.array?.first)
        form.unit = .weeks
        form.amount = "53"
        XCTAssertThrowsError(try task.saveReminder(form))
        form.unit = .days
        form.amount = "365"
        form.after = true
        XCTAssertEqual(try form.offset(), 525600)
        form.amount = "366"
        XCTAssertThrowsError(try form.preview())
        form.unit = .minutes
        for n in 1...14 {
            form.amount = String(n)
            try task.saveReminder(form)
        }
        form.amount = "15"
        XCTAssertThrowsError(try task.saveReminder(form)) {
            XCTAssertEqual($0 as? PersonalTaskReminder.Issue, .limit)
        }
        task.toggleReminder(-60)
        XCTAssertEqual(task.reminderCount, 16)
        try task.removeReminder(XCTUnwrap(task.rules.last))
        XCTAssertEqual(task.reminderCount, 15)
        task.singleDay()
        XCTAssertFalse(task.rules.contains { $0.anchor == .due })
        XCTAssertThrowsError(try task.saveReminder(form))
    }

    func testTimedOffsetsFollowResolutionAtGapAndFold() throws {
        let gap = try draft("floating", nil, nil, "2026-03-08T02:30:00")
        var form = try PersonalReminderForm(gap, custom: true, device: newYork)
        form.amount = "45"
        XCTAssertEqual(form.anchor, .due)
        XCTAssertEqual(try form.preview(), try utc("2026-03-08T06:45:00Z"))
        form.anchor = .start
        XCTAssertThrowsError(try form.preview())
        let overlap = try draft("floating", nil, "2026-11-01T01:30:00", nil)
        var next = try PersonalReminderForm(overlap, custom: true, device: newYork)
        next.unit = .hours
        next.amount = "1"
        next.after = true
        XCTAssertEqual(try next.preview(), try utc("2026-11-01T06:30:00Z"))
        let local = try draft("floating", nil, "2026-01-02T00:30:00", nil)
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Kathmandu"))
        XCTAssertEqual(try PersonalReminderForm(local, device: zone).preview(), try utc("2026-01-01T18:45:00Z"))
    }
}
