import Foundation
import XCTest
@testable import TaskovskySync

final class AccountCalendarActivityTests: XCTestCase {
    private let utc = AccountClock(zone: TimeZone(secondsFromGMT: 0)!)
    private let profile = try! ProfileID(origin: ServerOrigin("https://agenda.example.invalid"), account: UUID())
    private let day = AccountDay("2026-03-09")!
    private func instant(_ value: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: value))
    }

    private func record(_ kind: String, _ id: String, _ payload: WireValue) throws -> AccountRecord {
        try AccountRecord(image: .object(["kind": .string(kind), "entityId": .string(id), "version": .string("1"),
            "deleted": .bool(false), "schemaVersion": .integer(3), "payload": payload]), profile: profile, contract: Contract.load(3))
    }

    private func habit(zone: String = "Etc/UTC", goal: WireValue = .integer(1), weekdays: [Int64] = [1,2,3,4,5,6,7],
                       _ fields: [String: WireValue] = [:]) throws -> AccountRecord {
        var details: [String: WireValue] = [
            "icon": .string("habit_daily_check_in"), "sectionId": .null, "archived": .bool(false),
            "frequency": .string("daily"), "timesPerWeek": .integer(1), "startDate": .string("2026-01-01"),
            "endDate": .null, "targetDays": .null, "measure": .string("boolean"), "unit": .string("count"),
            "entry": .string("full"), "step": .integer(1), "logEnabled": .bool(false), "encouragement": .string(""),
            "reminders": .array([])
        ]
        details.merge(fields) { _, new in new }
        return try record("habit", "lamp", .object(["name": .string("Light"), "sortOrder": .string("0"),
            "goal": goal, "timeZone": .string(zone), "weekdays": .array(weekdays.map(WireValue.integer)), "details": .object(details)]))
    }

    private func entry(_ date: String, _ value: WireValue = .integer(1), skipped: Bool = false) throws -> AccountRecord {
        try record("checkIn", digest("lamp/" + date), .object(["habitId": .string("lamp"), "date": .string(date),
            "value": value, "goal": .integer(1), "details": .object(["state": .string(skipped ? "skipped" : "recorded"),
                "unit": .string("count"), "log": .string(skipped ? "" : "First log")])]))
    }

    private func owner(_ rows: [AccountRecord], paused: Bool = false) -> AccountWorkspace {
        let state = ReplicaSnapshot(generation: "qa", sequence: 5, schema: 3, paused: paused,
                                    records: Dictionary(uniqueKeysWithValues: rows.map { ($0.key, $0) }), pending: [], drafts: 0)
        return AccountWorkspace(session: UUID(), profile: profile, email: "qa@example.invalid", inbox: "Inbox_A",
                                state: state, profileDirectory: FileManager.default.temporaryDirectory)
    }

    func testCivilIdentityAndReminderAcrossZonesGapsAndFolds() throws {
        func placed(_ zone: String, _ times: [String], _ now: String, _ visible: String, _ second: Int,
                    _ ownerDay: String) throws {
            let source = try habit(zone: zone, ["reminders": .array(times.map(WireValue.string))])
            let date = try XCTUnwrap(AccountDay(visible))
            let rows = try AccountCalendarActivity().entries([source], first: date, last: date, now: instant(now),
                                                              firstWeekday: 2, viewer: utc)
            XCTAssertEqual(rows.count, 1)
            let entry = try XCTUnwrap(rows.first)
            XCTAssertEqual(entry.record.calendarID, "habit:lamp:" + ownerDay)
            XCTAssertFalse(entry.schedule.allDay)
            XCTAssertEqual(entry.schedule.start.second, second)
            let selection = try XCTUnwrap(PersonalHabitDay(entry.record, in: owner([source]), now: instant(now)))
            XCTAssertEqual(selection.key.id, digest("lamp/" + ownerDay))
        }
        try placed("Asia/Tokyo", ["10:00", "00:30"], "2026-03-08T15:30:59Z", "2026-03-08", 55800, "2026-03-09")
        try placed("Etc/UTC", ["15:30", "10:00"], "2026-03-09T16:00:00Z", "2026-03-09", 55800, "2026-03-09")
        try placed("America/New_York", ["02:30"], "2026-03-08T05:00:00Z", "2026-03-08", 27000, "2026-03-08")
        try placed("America/New_York", ["01:30"], "2026-11-01T04:00:00Z", "2026-11-01", 19800, "2026-11-01")
    }

    func testHistoryExcludesPartialAndFutureWithIndependentDueRules() throws {
        let source = try habit(weekdays: [1], ["frequency": .string("weekdays")])
        let history = try [entry("2026-03-06", .string("0.5")), entry("2026-03-07", .integer(0), skipped: true),
                           entry("2026-03-08"), entry("2026-03-10")]
        let now = try instant("2026-03-09T11:30:00Z")
        let tracker = try XCTUnwrap(AccountHabit(source, history: history, firstWeekday: 2))
        let first = try XCTUnwrap(day.adding(days: -3)), last = try XCTUnwrap(day.adding(days: 1))
        XCTAssertTrue(tracker.due(day))
        XCTAssertFalse(tracker.due(try XCTUnwrap(day.adding(days: 1))))
        let entries = tracker.calendarEntries(from: first, through: last, now: now, viewer: utc, completed: true)
        XCTAssertEqual(entries.count, 3)
        XCTAssertTrue(entries.allSatisfy(\.schedule.allDay))
        XCTAssertEqual(entries.filter(\.record.activityDone).map(\.schedule.start.day.value).sorted(), ["2026-03-07", "2026-03-08"])
        XCTAssertEqual(tracker.calendarEntries(from: first, through: last, now: now, viewer: utc, completed: false).count, 1)
        XCTAssertNil(try AccountHabit(habit(["archived": .bool(true)]), history: history, firstWeekday: 2))
        let throughToday = Array(history.dropLast())
        let weekly = try habit(["frequency": .string("weeklyCount")])
        XCTAssertFalse(try XCTUnwrap(AccountHabit(weekly, history: throughToday, firstWeekday: 1)).due(day))
        XCTAssertTrue(try XCTUnwrap(AccountHabit(weekly, history: throughToday, firstWeekday: 2)).due(day))
        let interval = try habit(["intervalDays": .integer(3)])
        let spaced = try XCTUnwrap(AccountHabit(interval, history: [entry("2026-03-07")], firstWeekday: 2))
        XCTAssertFalse(spaced.due(day))
        let late = try XCTUnwrap(day.adding(days: 2))
        XCTAssertTrue(spaced.due(late))
        XCTAssertTrue(spaced.scheduled(late, today: late))
        XCTAssertFalse(spaced.scheduled(late, today: day))
    }

    func testCheckInRetainsPreviousGoalUnitAndLogAndRejectsStaleState() throws {
        let now = try instant("2026-03-09T10:00:00Z")
        let source = try habit(goal: .integer(2), ["measure": .string("quantity"), "unit": .string("cups"),
                                                   "entry": .string("step"), "step": .string("0.75"), "logEnabled": .bool(true)])
        let partial = try entry(day.value, .string("0.5"))
        let workspace = owner([source, partial])
        let row = source.onCalendarDay(day, checkIn: partial.payload)
        let selected = try XCTUnwrap(PersonalHabitDay(row, in: workspace, now: now))
        XCTAssertTrue(selected.promptsForRecord)
        XCTAssertEqual(selected.initialAmount(quick: true), "1")
        XCTAssertThrowsError(try selected.payload(.quick, records: workspace.state.records, now: now))
        let save = PersonalHabitDay.Action.record(amount: "1,2500", log: "Later", decimalSeparator: ",")
        let updated = try selected.payload(save, records: workspace.state.records, now: now)
        XCTAssertEqual(updated["value"], .string("1.25"))
        XCTAssertEqual(updated["goal"], .integer(1))
        XCTAssertEqual(updated["details"]?["unit"], .string("count"))
        let confirmed = try record("checkIn", selected.key.id, updated)
        let changed = owner([source, confirmed])
        XCTAssertThrowsError(try selected.payload(save, records: changed.state.records, now: now))
        XCTAssertNil(selected.refreshed(in: changed, now: now))
        let current = try XCTUnwrap(PersonalHabitDay(source.onCalendarDay(day, checkIn: updated), in: changed, now: now))
        let undo = try current.payload(.quick, records: changed.state.records, now: now)
        XCTAssertEqual(undo["value"], .integer(0))
        XCTAssertEqual(undo["details"]?["log"], .string("Later"))
        let skip = try current.payload(.skip, records: changed.state.records, now: now)
        XCTAssertEqual(skip["details"]?["log"], .string(""))
        XCTAssertEqual(skip["details"]?["state"], .string("skipped"))
        let skipped = owner([source, try record("checkIn", selected.key.id, skip)])
        let unskip = try XCTUnwrap(PersonalHabitDay(source.onCalendarDay(day, checkIn: skip), in: skipped, now: now))
        let reset = try unskip.payload(.skip, records: skipped.state.records, now: now)
        XCTAssertEqual(reset["details"]?["state"], .string("recorded"))
        XCTAssertEqual(reset["value"], .integer(0))
        let paused = try XCTUnwrap(PersonalHabitDay(row, in: owner([source, partial], paused: true), now: now))
        XCTAssertFalse(paused.canRecord)
        XCTAssertThrowsError(try paused.payload(save, records: workspace.state.records, now: now))
    }

    func testManualEntryBoundsAndFutureDay() throws {
        let source = try habit(goal: .integer(2), ["measure": .string("quantity"), "entry": .string("manual")])
        let workspace = owner([source])
        let now = try instant("2026-03-09T10:00:00Z")
        let selection = try XCTUnwrap(PersonalHabitDay(source.onCalendarDay(day), in: workspace, now: now))
        XCTAssertTrue(selection.promptsForRecord)
        for bad in ["", "1e3", "-1", "1 000", "0.0000001", "1,2.3", "1000000.1"] {
            XCTAssertThrowsError(try PersonalHabitDay.parse(bad, separator: ","), bad)
        }
        XCTAssertEqual(try PersonalHabitDay.parse("1000000.0000000", separator: ","), 1000000)
        XCTAssertEqual(try PersonalHabitDay.parse(" ,125 ", separator: ","), Decimal(125) / 1000)
        let earlier = try instant("2026-03-08T10:00:00Z")
        XCTAssertThrowsError(try selection.payload(.skip, records: workspace.state.records, now: earlier))
        let future = try XCTUnwrap(PersonalHabitDay(source.onCalendarDay(day), in: workspace, now: earlier))
        XCTAssertFalse(future.canRecord)
    }
}
