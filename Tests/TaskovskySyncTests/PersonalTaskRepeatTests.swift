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

    func testCompletionUsesAnchorZoneAtMidnightAndNeverInventsFutureDates() throws {
        let origin = try XCTUnwrap(series("floating", nil, "2026-10-25T09:00:00", "2026-10-25T10:00:00")["template"])
        let end = try XCTUnwrap(AccountDay("2026-11-01"))
        let rule = try PersonalTaskRepeat(.daily, interval: 1, count: nil, until: end,
                                          anchorZone: "America/New_York", anchor: .completion)
        let item = try rule.create(origin)
        let first = try XCTUnwrap(AccountDay("2026-10-25"))
        XCTAssertTrue(rule.previewDates(start: first, first: first, last: end).isEmpty)
        XCTAssertTrue(PersonalTaskRepeat.futureSchedules(item, first: first, last: end, clock: .init(zone: .gmt)).isEmpty)
        XCTAssertNil(PersonalTaskRepeat.schedule(item, index: 1))
        XCTAssertThrowsError(try PersonalTaskRepeat.advance(item))
        let before = try Date("2026-11-01T03:59:59Z", strategy: .iso8601)
        let after = before.addingTimeInterval(1)
        let next = try PersonalTaskRepeat.advance(item, resolvedAt: before)
        XCTAssertEqual(next["cursorStart"], .string("2026-11-01T09:00:00"))
        let shown = try XCTUnwrap(PersonalTaskRepeat.schedule(next, index: 1))
        XCTAssertEqual(shown["start"], .string("2026-11-01T09:00:00"))
        XCTAssertEqual(shown["due"], .string("2026-11-01T10:00:00"))
        XCTAssertNil(PersonalTaskRepeat.schedule(next, index: 2))
        let last = try PersonalTaskRepeat.advance(next, resolvedAt: after)
        XCTAssertEqual(last["finished"], .bool(true))
        XCTAssertEqual(last["nextIndex"], .integer(2))
        XCTAssertEqual(last["cursorStart"], .null)
        XCTAssertEqual(try PersonalTaskRepeat.advance(item, resolvedAt: after)["finished"], .bool(true))
        XCTAssertEqual(try rule.changingEnding(count: 3, until: nil, firstWeekday: 1).anchor, .completion)
        let scheduled = try PersonalTaskRepeat(.daily, interval: 1, count: nil, until: end).create(origin)
        XCTAssertEqual(try PersonalTaskRepeat.advance(scheduled, resolvedAt: after)["cursorStart"], .string("2026-10-26T09:00:00"))
    }

    func testCompletionAcrossFoldAndGapKeepsNominalClockAndTerminalCount() throws {
        let task = try XCTUnwrap(series("instant", "America/New_York", "2026-10-28T05:30:00Z", "2026-10-28T06:30:00Z")["template"])
        let rule = try PersonalTaskRepeat(.daily, interval: 1, count: 3, anchorZone: "Asia/Tokyo", anchor: .completion)
        let original = try rule.create(task)
        let fold = try Date("2026-11-01T05:30:00Z", strategy: .iso8601)
        let first = try PersonalTaskRepeat.advance(original, resolvedAt: fold.addingTimeInterval(-86400))
        let current = try XCTUnwrap(PersonalTaskRepeat.schedule(first, index: 1))
        XCTAssertEqual(current["start"], .string("2026-11-01T05:30:00Z"))
        XCTAssertEqual(current["due"], .string("2026-11-01T07:30:00Z"))
        let next = try PersonalTaskRepeat.advance(first, resolvedAt: fold)
        XCTAssertEqual(next, try PersonalTaskRepeat.advance(first, resolvedAt: fold.addingTimeInterval(3600)))
        XCTAssertEqual(next["cursorStart"], .string("2026-11-02T01:30:00"))
        XCTAssertEqual(PersonalTaskRepeat.schedule(next, index: 2)?["start"], .string("2026-11-02T06:30:00Z"))
        let last = try PersonalTaskRepeat.advance(next, resolvedAt: fold)
        XCTAssertEqual(last["nextIndex"], .integer(3))
        XCTAssertEqual(last["finished"], .bool(true))
        let early = try XCTUnwrap(series("instant", "America/New_York", "2026-03-10T06:30:00Z", nil)["template"])
        let march = try Date("2026-03-07T22:00:00Z", strategy: .iso8601)
        let advanced = try PersonalTaskRepeat.advance(rule.create(early), resolvedAt: march)
        XCTAssertEqual(advanced["cursorStart"], .string("2026-03-08T02:30:00"))
        XCTAssertEqual(PersonalTaskRepeat.schedule(advanced, index: 1)?["start"], .string("2026-03-08T07:30:00Z"))
    }

    func testCompletionResetsIntervalsAndSelectorsToTheResolutionDay() throws {
        let task = try XCTUnwrap(series("allDay", nil, "2023-05-05", nil)["template"])
        func next(_ frequency: PersonalTaskRepeat.Frequency, _ date: String, every: Int = 1, skip: Bool = false) throws -> String? {
            let rule = try PersonalTaskRepeat(frequency, interval: every, count: nil, anchorZone: "Etc/UTC",
                                              anchor: .completion, skipWeekends: skip)
            let resolved = try Date(date + "T12:00:00Z", strategy: .iso8601)
            return try PersonalTaskRepeat.advance(rule.create(task), resolvedAt: resolved)["cursorStart"]?.string
        }
        XCTAssertEqual(try next(.monthly, "2024-01-31"), "2024-02-29")
        XCTAssertEqual(try next(.yearly, "2024-02-29"), "2028-02-29")
        XCTAssertEqual(try next(.daily, "2027-01-01", every: 2, skip: true), "2027-01-05")
        XCTAssertEqual(try next(.weekly, "2027-01-04", every: 3), "2027-01-25")
        XCTAssertNil(try next(.weekly, "2027-01-02", skip: true))
        XCTAssertNil(try next(.daily, "9999-12-31"))
    }

    func testScheduledWeekdayMasksRespectAccountWeekStartAndSkipAfterMatching() throws {
        let task = try XCTUnwrap(series("allDay", nil, "2027-01-01", nil)["template"])
        func rule(_ first: Int, skip: Bool = false) throws -> PersonalTaskRepeat {
            try PersonalTaskRepeat(.weekly, interval: 2, count: 4, firstWeekday: first,
                                   skipWeekends: skip, weeklyDays: [1, 5, 7])
        }
        let monday = try rule(2).create(task)
        _ = try check(check(check(monday, 1, "2027-01-03"), 2, "2027-01-11"), 3, "2027-01-15")
        let sunday = try rule(1).create(task)
        _ = try check(check(check(sunday, 1, "2027-01-10"), 2, "2027-01-11"), 3, "2027-01-15")
        let weekdays = try rule(2, skip: true).changingEnding(count: nil, until: AccountDay("2027-01-15"), firstWeekday: 1)
        XCTAssertEqual(weekdays.weeklyDays, [1, 5, 7])
        XCTAssertEqual(weekdays.weekStart, 2)
        _ = try check(check(check(weekdays.create(task), 1, "2027-01-11"), 2, "2027-01-15"), 3)
        let monthly = try PersonalTaskRepeat(.monthly, interval: 1, count: 3, selection: .monthDays([1, 2]), skipWeekends: true)
        _ = try check(check(monthly.create(task), 1, "2027-02-01"), 2, "2027-02-02")
        let empty = try PersonalTaskRepeat(.weekly, interval: 1, count: nil, skipWeekends: true, weeklyDays: [6, 7])
        _ = try check(empty.create(task), 1)
        let rule7 = try PersonalTaskRepeat(.daily, interval: 7, count: nil, skipWeekends: true)
        let weekend = try XCTUnwrap(series("allDay", nil, "2027-01-02", nil)["template"])
        _ = try check(rule7.create(weekend), 1)
        for invalid in [[1, 1], [0], [8]] {
            XCTAssertThrowsError(try PersonalTaskRepeat(.weekly, interval: 1, count: nil, weeklyDays: invalid))
        }
        XCTAssertThrowsError(try PersonalTaskRepeat(.weekly, interval: 1, count: nil, anchor: .completion, weeklyDays: [2]))
        XCTAssertThrowsError(try PersonalTaskRepeat(.monthly, interval: 1, count: nil, workday: .last, skipWeekends: true))
    }

    func testMonthDatesClipOnceThenResumeAndEndOnTheNominalDay() throws {
        let task = try XCTUnwrap(series("allDay", nil, "2027-01-31", nil)["template"])
        let rule = try PersonalTaskRepeat(.monthly, interval: 1, count: nil, selection: .monthDays([-1, 30, 31]))
        let limit = try XCTUnwrap(AccountDay("2027-03-31"))
        let limited = try rule.changingEnding(count: nil, until: limit, firstWeekday: 2)
        XCTAssertEqual(limited.selection, rule.selection)
        let initial = try limited.create(task)
        XCTAssertEqual(PersonalTaskRepeat(initial), limited)
        let february = try check(initial, 1, "2027-02-28")
        let march = try check(february, 2, "2027-03-30")
        let last = try check(march, 3, "2027-03-31")
        XCTAssertEqual(try check(last, 4)["cursorStart"], .null)
        let first = try XCTUnwrap(AccountDay("2027-01-31"))
        XCTAssertEqual(limited.previewDates(start: first, first: first, last: limit).sorted().map(\.value),
                       ["2027-02-28", "2027-03-30", "2027-03-31"])
        let negative = try PersonalTaskRepeat(.monthly, interval: 2, count: 3, selection: .monthDays([-31, -2]))
        _ = try check(check(negative.create(task), 1, "2027-03-01"), 2, "2027-03-30")
        let future = PersonalTaskRepeat.futureSchedules(initial, first: first, last: limit, clock: .init(zone: .gmt))
        XCTAssertEqual(future.map(\.index), [1, 2, 3])
    }

    func testOrdinalWeekdaysKeepIntervalAndOmitMissingPositions() throws {
        let task = try XCTUnwrap(series("allDay", nil, "2027-01-01", nil)["template"])
        let last = try PersonalTaskRepeat(.monthly, interval: 2, count: 4, selection: .ordinal(-1, weekdays: [1, 5]))
        XCTAssertEqual(try last.changingEnding(count: 5, until: nil, firstWeekday: 1).selection, last.selection)
        let monday = try check(last.create(task), 1, "2027-01-25")
        let friday = try check(monday, 2, "2027-01-29")
        _ = try check(check(friday, 3, "2027-03-26"), 4)
        let fifth = try PersonalTaskRepeat(.monthly, interval: 1, count: nil, selection: .ordinal(5, weekdays: [1]))
        _ = try check(check(fifth.create(task), 1, "2027-03-29"), 2, "2027-05-31")
        let reverse = try PersonalTaskRepeat(.yearly, interval: 1, count: 2,
                                             selection: .ordinal(-5, weekdays: [1], month: 3))
        _ = try check(reverse.create(task), 1, "2027-03-01")
        let far = try XCTUnwrap(AccountDay("9999-12-31"))
        let first = try XCTUnwrap(AccountDay("0001-01-01"))
        XCTAssertEqual(fifth.previewDates(start: first, first: far.monthStart, last: far)
            .sorted().map(\.value), [])
        let everyMonday = try PersonalTaskRepeat(.monthly, interval: 1, count: nil,
                                                  selection: .ordinal(1, weekdays: [1]))
        XCTAssertEqual(everyMonday.previewDates(start: first, first: far.monthStart, last: far)
            .map(\.value), ["9999-12-06"])
    }

    func testLeapYearDoesNotClipAndKeepsCivilTimeAndSpan() throws {
        let rule = try PersonalTaskRepeat(.yearly, interval: 1, count: 3, selection: .monthDays([29], month: 2))
        let task = try XCTUnwrap(series("floating", nil, "2096-02-29T08:15:00", "2096-03-01T08:15:00")["template"])
        let first = try rule.create(task)
        XCTAssertEqual(first["pattern"]?["months"], .array([.integer(2)]))
        XCTAssertEqual(PersonalTaskRepeat(first), rule)
        let second = try check(first, 1, "2104-02-29T08:15:00", "2104-03-01T08:15:00")
        _ = try check(second, 2, "2108-02-29T08:15:00", "2108-03-01T08:15:00")
        let never = try PersonalTaskRepeat(.yearly, interval: 1, count: nil, selection: .monthDays([31], month: 2))
        _ = try check(never.create(task), 1)
    }

    func testExplicitDatesAreStrictOrderedAndBoundedAndExcludeTheOrigin() throws {
        typealias Rule = PersonalTaskRepeat
        let first = try XCTUnwrap(AccountDay("2027-01-28"))
        let dates = try ["2027-01-29", "2027-02-26", "2027-03-01"].map { try XCTUnwrap(AccountDay($0)) }
        let task = try XCTUnwrap(series("allDay", nil, first.value, nil)["template"])
        let rule = try Rule(.custom, interval: 1, count: nil, until: dates[1], selection: .dates(dates))
        let initial = try rule.create(task)
        XCTAssertEqual(PersonalTaskRepeat(initial), rule)
        XCTAssertEqual(rule.previewDates(start: first, first: first, last: dates[2]), Set(dates.prefix(2)))
        var fields = try XCTUnwrap(initial.object)
        fields["excludedIndexes"] = .array([.integer(1)])
        let second = try check(.object(fields), 2, dates[1].value)
        XCTAssertNil(second["excludedIndexes"])
        _ = try check(second, 3)
        let moved = try XCTUnwrap(series("allDay", nil, dates[0].value, nil)["template"])
        XCTAssertThrowsError(try rule.create(moved))
        XCTAssertTrue(rule.previewDates(start: dates[0], first: first, last: dates[2]).isEmpty)
        for values in [[], [dates[0], dates[0]], Array(dates.reversed()), (1...1001).compactMap({ first.adding(days: $0) })] {
            XCTAssertThrowsError(try Rule(.custom, interval: 1, count: nil, selection: .dates(values)))
        }
        XCTAssertThrowsError(try Rule(.custom, interval: 2, count: nil, selection: .dates(dates)))
        let thousand = (1...1000).compactMap { first.adding(days: $0) }
        let max = try Rule(.custom, interval: 1, count: nil, selection: .dates(thousand))
        let many = try max.create(task)
        XCTAssertEqual(PersonalTaskRepeat(many), max)
        let projected = Rule.futureSchedules(many, first: first, last: try XCTUnwrap(thousand.last),
                                             clock: .init(zone: .gmt))
        XCTAssertEqual(projected.map(\.index), Array(1...1000))
        XCTAssertEqual(projected.map { $0.schedule["start"]?.string }, thousand.map { $0.value })
        var pattern = try XCTUnwrap(initial["pattern"]?.object)
        pattern["dates"] = .array([.string(first.value)])
        fields["pattern"] = .object(pattern)
        XCTAssertNil(Rule(.object(fields)))
    }

    func testRejectMixedSelectorsAndBadPositionsBeforeSave() throws {
        typealias Rule = PersonalTaskRepeat
        let invalid: [Rule.Selection] = [.monthDays([]), .monthDays([0]), .monthDays([32]), .monthDays([1, 1]),
            .monthDays([1], month: 3), .ordinal(0, weekdays: [1]), .ordinal(6, weekdays: [5]),
            .ordinal(-6, weekdays: [5]), .ordinal(1, weekdays: []), .ordinal(-1, weekdays: [8])]
        for choice in invalid { XCTAssertThrowsError(try Rule(.monthly, interval: 1, count: nil, selection: choice)) }
        XCTAssertThrowsError(try Rule(.yearly, interval: 1, count: nil, selection: .monthDays([31], month: 13)))
        XCTAssertThrowsError(try Rule(.monthly, interval: 1, count: nil, workday: .last, selection: .monthDays([1])))
        XCTAssertThrowsError(try Rule(.weekly, interval: 1, count: nil, selection: .ordinal(1, weekdays: [1])))
        let task = try XCTUnwrap(series("allDay", nil, "2027-01-28", nil)["template"])
        let original = try Rule(.monthly, interval: 1, count: nil, selection: .monthDays([31])).create(task)
        var fields = try XCTUnwrap(original.object)
        var mixed = try XCTUnwrap(original["pattern"]?.object)
        mixed["weekdays"] = .array([.integer(1)])
        fields["pattern"] = .object(mixed)
        XCTAssertNil(Rule(.object(fields)))
        XCTAssertThrowsError(try Rule.advance(.object(fields)))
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
        for (key, value) in [("weekdays", WireValue.array([.integer(7), .integer(7)])), ("anchor", .string("completion")),
                             ("skipWeekends", .string("true")), ("weekdays", .array([.integer(8)])), ("newField", .null)] {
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
