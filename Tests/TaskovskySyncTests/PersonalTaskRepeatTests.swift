import Foundation
@testable import TaskovskySync
import XCTest

final class PersonalTaskRepeatTests: XCTestCase {
    // RecurringSeries.Create, Schedule, Advance and OccurrenceId on the pinned Core library.
    private func series(_ mode: String, _ zone: String?, _ start: String, _ due: String?, weekly: Bool = false,
                        interval: Int = 1, count: Int? = nil) throws -> WireValue {
        let schedule: WireValue = .object(["mode": .string(mode), "timeZone": zone.map(WireValue.string) ?? .null,
                                           "start": .string(start), "due": due.map(WireValue.string) ?? .null])
        let task: WireValue = .object([
            "title": .string("Daily journal"), "content": .string("Unchanged **text**"), "projectId": .string("inbox"),
            "itemType": .string("task"), "status": .string("open"), "completedAt": .null, "lifecycle": .string("active"),
            "priority": .integer(0), "pinned": .bool(false), "progress": .integer(0),
            "columnId": .null, "parentId": .null, "cardOrder": .string("6"), "sortOrder": .string("6"),
            "siblingOrder": .string("6"), "reminders": .array([]), "tagIds": .array([]), "checklist": .array([]),
            "schedule": schedule
        ])
        return try PersonalTaskRepeat(weekly ? .weekly : .daily, interval: interval, count: count).create(task)
    }

    private func check(_ input: WireValue, _ index: Int, _ start: String? = nil, _ due: String? = nil,
                       file: StaticString = #filePath, line: UInt = #line) throws -> WireValue {
        let next = try PersonalTaskRepeat.advance(input)
        XCTAssertEqual(next["template"], input["template"], file: file, line: line)
        XCTAssertEqual(next["nextIndex"], .integer(Int64(index)), file: file, line: line)
        XCTAssertEqual(next["finished"], .bool(start == nil), file: file, line: line)
        let current = PersonalTaskRepeat.schedule(next, index: index)
        if let start {
            XCTAssertEqual(current?["start"], .string(start), file: file, line: line)
            XCTAssertEqual(current?["due"], due.map(WireValue.string) ?? .null, file: file, line: line)
        } else { XCTAssertNil(current, file: file, line: line) }
        return next
    }

    func testMonthlyWorkdaysStayOnTheInitialCadenceAcrossBoundaries() throws {
        func rule(_ which: PersonalTaskRepeat.Workday = .last, every: Int = 1,
                  count: Int? = nil, until: String? = nil) throws -> PersonalTaskRepeat {
            try PersonalTaskRepeat(.monthly, interval: every, count: count, until: until.flatMap(AccountDay.init),
                                   anchorZone: "Europe/Moscow", firstWeekday: 1, workday: which)
        }
        func start(_ date: String, _ pattern: PersonalTaskRepeat) throws -> WireValue {
            try pattern.create(XCTUnwrap(series("allDay", nil, date, nil)["template"]))
        }
        XCTAssertThrowsError(try PersonalTaskRepeat(.monthly, interval: 1, count: nil))
        XCTAssertThrowsError(try PersonalTaskRepeat(.weekly, interval: 1, count: nil, workday: .first))
        XCTAssertThrowsError(try rule(every: 0))
        XCTAssertThrowsError(try rule(count: 3, until: "2027-02-28"))
        let first = try start("2027-01-28", rule(count: 3))
        XCTAssertEqual(first["pattern"]?["weekStart"], .integer(7))
        XCTAssertEqual(first["pattern"]?["ordinal"], .null)
        XCTAssertEqual(first["pattern"]?["workday"], .string("last"))
        XCTAssertEqual(PersonalTaskRepeat(first), try rule(count: 3))
        let second = try check(first, 1, "2027-01-29")
        let third = try check(second, 2, "2027-02-26")
        let end = try check(third, 3)
        XCTAssertEqual(end["cursorStart"], .null)
        XCTAssertNil(end["excludedIndexes"])
        _ = try check(start("2027-01-29", rule(every: 2)), 1, "2027-03-31")
        _ = try check(start("2027-01-30", rule()), 1, "2027-02-26")
        _ = try check(start("2027-05-01", rule(.first)), 1, "2027-05-03")
        _ = try check(start("2027-08-01", rule(.first)), 1, "2027-08-02")
        _ = try check(start("2028-02-01", rule()), 1, "2028-02-29")
        _ = try check(start("9999-12-31", rule()), 1)
        let revised = try rule(count: 3).changingEnding(count: nil, until: AccountDay("2027-02-26"), firstWeekday: 3)
        XCTAssertEqual(revised, try rule(until: "2027-02-26"))
        let day = try XCTUnwrap(AccountDay("2027-01-01"))
        let last = try XCTUnwrap(AccountDay("2027-03-31"))
        XCTAssertEqual(revised.previewDates(start: day, first: day, last: last).sorted().map(\.value),
                       ["2027-01-29", "2027-02-26"])
        XCTAssertEqual(revised.previewDates(start: day, first: try XCTUnwrap(day.adding(days: 30)), last: last)
            .map(\.value), ["2027-02-26"])
        var linked = try XCTUnwrap(first.object)
        linked["excludedIndexes"] = .array([.integer(1)])
        let advanced = try check(.object(linked), 2, "2027-02-26")
        XCTAssertNil(advanced["excludedIndexes"])
        XCTAssertEqual(advanced["cursorStart"], .string("2027-02-26"))
        linked["cursorStart"] = .string("2027-01-29")
        XCTAssertNil(PersonalTaskRepeat(.object(linked)))
        let timed = try XCTUnwrap(series("instant", "America/New_York", "2027-02-26T14:00:00Z",
                                          "2027-02-26T15:00:00Z")["template"])
        let march = try rule().create(timed)
        XCTAssertEqual(march["pattern"]?["anchorZone"], .string("America/New_York"))
        _ = try check(march, 1, "2027-03-31T13:00:00Z", "2027-03-31T14:00:00Z")
    }

    func testFutureWeekSeeksPastExcludedDatesAndSpansAndStopsAtSplit() throws {
        func dates(_ value: WireValue, _ from: String, _ to: String, zone: TimeZone = .gmt) throws -> [Int] {
            PersonalTaskRepeat.futureSchedules(value, first: try XCTUnwrap(AccountDay(from)),
                last: try XCTUnwrap(AccountDay(to)), clock: AccountClock(zone: zone)).map(\.index)
        }
        let value = try series("allDay", nil, "2026-03-01", "2026-03-04", count: 10)
        XCTAssertEqual(try dates(value, "2026-03-01", "2026-03-03"), [1, 2])
        var fields = try XCTUnwrap(value.object)
        fields["excludedIndexes"] = .array([.integer(3)])
        fields["endBeforeIndex"] = .integer(6)
        XCTAssertEqual(try dates(.object(fields), "2026-03-06", "2026-03-10"), [2, 4, 5])
        XCTAssertTrue(try dates(.object(fields), "2026-03-09", "2026-03-03").isEmpty)
        fields["finished"] = .bool(true)
        XCTAssertTrue(try dates(.object(fields), "2026-03-06", "2026-03-10").isEmpty)
        let old = try series("allDay", nil, "0001-01-01", nil)
        XCTAssertEqual(try dates(old, "9999-12-30", "9999-12-31"), [AccountDay.last - 1, AccountDay.last])
        let timed = try series("instant", "America/New_York", "2026-03-08T04:30:00Z", nil)
        let viewer = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        XCTAssertEqual(try dates(timed, "2026-03-09", "2026-03-09", zone: viewer), [1])
        XCTAssertEqual(try dates(timed, "2026-03-09", "2026-03-09", zone: XCTUnwrap(TimeZone(identifier: "America/New_York"))), [2])
    }

    func testDraftMarksExcludeSelectedDayAndRespectCountUntilAndCalendarEdges() throws {
        func day(_ value: String) throws -> AccountDay { try XCTUnwrap(AccountDay(value)) }
        let start = try day("2026-11-29"), first = try day("2026-11-01"), last = try day("2026-12-12")
        func marks(_ rule: PersonalTaskRepeat) -> [String] {
            rule.previewDates(start: start, first: first, last: last).sorted().map(\.value)
        }
        let daily = try PersonalTaskRepeat(.daily, interval: 1, count: nil)
        XCTAssertEqual(marks(daily).count, 13)
        XCTAssertEqual(marks(try PersonalTaskRepeat(.daily, interval: 1, count: 2)), ["2026-11-30"])
        XCTAssertTrue(marks(try PersonalTaskRepeat(.weekly, interval: 1, count: 1)).isEmpty)
        let weekly = try PersonalTaskRepeat(.weekly, interval: 1, count: nil, until: day("2026-12-06"))
        XCTAssertEqual(marks(weekly), ["2026-12-06"])
        XCTAssertTrue(weekly.previewDates(start: last, first: first, last: last).isEmpty)
        XCTAssertEqual(daily.previewDates(start: try day("0001-01-01"), first: first, last: last).count, 42)
        XCTAssertEqual(daily.previewDates(start: try day("9999-12-30"), first: first.moving(months: 120000),
                                          last: try day("9999-12-31")).count, 1)
        XCTAssertThrowsError(try PersonalTaskRepeat(.daily, interval: 1, count: 2, until: last))
        XCTAssertThrowsError(try PersonalTaskRepeat(.weekly, interval: 1, count: nil, until: last, firstWeekday: 0))
    }

    func testPatternEndingKeepsNominalCursorThroughGapAndEndsOnLastDay() throws {
        let task = try XCTUnwrap(series("instant", "America/New_York", "2026-03-07T07:30:00Z",
                                       "2026-03-07T08:15:00Z")["template"])
        let until = try XCTUnwrap(AccountDay("2026-03-09"))
        let rule = try PersonalTaskRepeat(.daily, interval: 1, count: nil, until: until,
                                          anchorZone: "Europe/Moscow", firstWeekday: 1)
        let value = try rule.create(task)
        XCTAssertEqual(value["pattern"]?["anchorZone"], .string("America/New_York"))
        XCTAssertEqual(value["pattern"]?["weekStart"], .integer(7))
        XCTAssertEqual(value["cursorStart"], .string("2026-03-07T02:30:00"))
        let gap = try check(value, 1, "2026-03-08T07:30:00Z", "2026-03-08T07:30:00Z")
        XCTAssertEqual(gap["cursorStart"], .string("2026-03-08T02:30:00"))
        let last = try check(gap, 2, "2026-03-09T06:30:00Z", "2026-03-09T07:15:00Z")
        XCTAssertEqual(last["cursorStart"], .string("2026-03-09T02:30:00"))
        let done = try check(last, 3)
        XCTAssertEqual(done["cursorStart"], .null)
        XCTAssertEqual(done["pattern"], value["pattern"])
        XCTAssertThrowsError(try PersonalTaskRepeat.advance(done))
        let moved = try PersonalTaskRepeat(.weekly, interval: 1, count: nil,
                                          until: XCTUnwrap(AccountDay("2026-03-06")))
        XCTAssertThrowsError(try moved.create(task))
    }

    func testRejectUnknownPatternOrCursorAndKeepWeeklyEndingWhenCadenceChanges() throws {
        let task = try XCTUnwrap(series("allDay", nil, "2026-11-29", nil)["template"])
        let until = try XCTUnwrap(AccountDay("2026-12-13"))
        let weekly = try PersonalTaskRepeat(.weekly, interval: 1, count: nil, until: until,
                                             anchorZone: "Europe/Moscow", firstWeekday: 2, weeklyDay: 7)
        let series = try weekly.create(task)
        XCTAssertEqual(PersonalTaskRepeat(series), weekly)
        let next = try check(series, 1, "2026-12-06")
        XCTAssertEqual(next["cursorStart"], .string("2026-12-06"))
        let dates = PersonalTaskRepeat.futureSchedules(series, first: try XCTUnwrap(AccountDay("2026-11-01")),
                                                        last: until, clock: AccountClock(zone: .gmt))
        XCTAssertEqual(dates.map(\.index), [1, 2])
        XCTAssertEqual(try weekly.changingCadence(.weekly, interval: 1), weekly)
        XCTAssertEqual(try weekly.changingCadence(.daily, interval: 2).until, until)
        var broken = try XCTUnwrap(series.object)
        broken["cursorStart"] = .string("2026-11-30")
        XCTAssertNil(PersonalTaskRepeat(.object(broken)))
        XCTAssertThrowsError(try PersonalTaskRepeat.advance(.object(broken)))
        broken["cursorStart"] = series["cursorStart"]
        for (key, value) in [("weekdays", WireValue.array([.integer(1), .integer(7)])), ("anchor", .string("completion")),
                             ("skipWeekends", .bool(true)), ("weekdays", .array([.integer(1)])), ("newField", .null)] {
            var options = try XCTUnwrap(series["pattern"]?.object)
            options[key] = value
            broken["pattern"] = .object(options)
            XCTAssertNil(PersonalTaskRepeat(.object(broken)))
            XCTAssertNil(PersonalTaskRepeat.schedule(.object(broken), index: 0))
        }
    }

    func testCountsWeeklyRuleAndGregorianBounds() throws {
        let value = try series("allDay", nil, "2026-12-31", "2027-01-03", interval: 2, count: 2)
        XCTAssertEqual(value["span"], .integer(3))
        _ = try check(check(value, 1, "2027-01-02", "2027-01-05"), 2)
        let weekly = try series("allDay", "Europe/London", "2028-02-29", nil, weekly: true, interval: 3)
        _ = try check(weekly, 1, "2028-03-21")
        _ = try check(series("allDay", nil, "9999-12-31", nil), 1)
        _ = try check(series("floating", nil, "2026-10-31T23:30:00", "2026-11-01T01:15:00", weekly: true),
                      1, "2026-11-07T23:30:00", "2026-11-08T01:15:00")
    }

    func testGapFoldAndReturnToNominalWallTime() throws {
        let ny = "America/New_York"
        let spring = try series("instant", ny, "2026-03-07T07:30:00Z", "2026-03-07T08:15:00Z")
        XCTAssertEqual(spring["originStart"], .string("2026-03-07T02:30:00"))
        XCTAssertEqual(spring["span"], .integer(2700))
        let gap = try check(spring, 1, "2026-03-08T07:30:00Z", "2026-03-08T07:30:00Z")
        _ = try check(gap, 2, "2026-03-09T06:30:00Z", "2026-03-09T07:15:00Z")
        let autumn = try series("instant", ny, "2026-10-31T05:30:00Z", "2026-10-31T06:15:00Z")
        let fold = try check(autumn, 1, "2026-11-01T05:30:00Z", "2026-11-01T07:15:00Z")
        _ = try check(fold, 2, "2026-11-02T06:30:00Z", "2026-11-02T07:15:00Z")
    }

    func testSkipExcludedIndexesWithinSplitAndStableId() throws {
        var fields = try XCTUnwrap(series("allDay", nil, "2026-03-01", nil, count: 5).object)
        fields["excludedIndexes"] = .array([.integer(1), .integer(2)])
        fields["endBeforeIndex"] = .integer(4)
        let next = try check(.object(fields), 3, "2026-03-04")
        XCTAssertNil(next["excludedIndexes"])
        _ = try check(next, 4)
        let account = try XCTUnwrap(UUID(uuidString: "00000000-0000-4000-8000-000000000001"))
        XCTAssertEqual(PersonalTaskRepeat.id(account, "test-daily", 0),
                       "occ_2624440dc81d2d7762dc5858b8cb1830cd8cd158c4bb91f719521983b693b732")
        fields["anchorIndex"] = .integer(8)
        fields["nextIndex"] = .integer(8)
        fields["endBeforeIndex"] = nil
        fields["excludedIndexes"] = nil
        fields["count"] = .integer(2)
        _ = try check(check(.object(fields), 9, "2026-03-02"), 10)
    }

    func testRejectInvalidRangesAndUnsupportedRuleWithoutConvertingIt() throws {
        for interval in [0, -1, 366, Int.max] {
            XCTAssertThrowsError(try PersonalTaskRepeat(.weekly, interval: interval, count: nil))
        }
        for count in [0, -1, 10001, Int.max] {
            XCTAssertThrowsError(try PersonalTaskRepeat(.daily, interval: 1, count: count))
        }
        XCTAssertNoThrow(try PersonalTaskRepeat(.weekly, interval: 365, count: 10000))
        var fields = try XCTUnwrap(series("allDay", nil, "2026-03-01", nil, count: 1).object)
        let finished = try check(.object(fields), 1)
        XCTAssertThrowsError(try PersonalTaskRepeat.advance(finished))
        fields["pattern"] = .object(["anchor": .string("completion")])
        XCTAssertThrowsError(try PersonalTaskRepeat.advance(.object(fields)))
        var task = try XCTUnwrap(fields["template"]?.object)
        let daily = try PersonalTaskRepeat(.daily, interval: 1, count: nil)
        task["schedule"] = .null
        XCTAssertThrowsError(try daily.create(.object(task)))
        task["itemType"] = .string("note")
        task["schedule"] = fields["template"]?["schedule"]
        XCTAssertThrowsError(try daily.create(.object(task)))
    }
}
