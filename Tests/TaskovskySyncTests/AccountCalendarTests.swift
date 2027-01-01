import Foundation
import XCTest
@testable import TaskovskySync

private func schedule(_ mode: String, _ start: String?, _ due: String? = nil,
                      device: String = "America/New_York") throws -> AccountSchedule {
    let value: WireValue = .object([
        "mode": .string(mode), "start": start.map(WireValue.string) ?? .null,
        "due": due.map(WireValue.string) ?? .null,
        "timeZone": mode == "instant" ? .string("Asia/Tokyo") : .null
    ])
    try Contract.load(3).validate("Schedule", value)
    return try XCTUnwrap(AccountSchedule(value, clock: AccountClock(zone: XCTUnwrap(TimeZone(identifier: device)))))
}

final class AccountCalendarTests: XCTestCase {
    private func day(_ date: String) throws -> AccountDay { try XCTUnwrap(AccountDay(date)) }

    func testOverviewRangeEdgesSpilloverAndPageSteps() throws {
        let year = AccountTimeline(.year), agenda = AccountTimeline(.agenda)
        let month = AccountTimeline(.month), multi = AccountTimeline(.multiWeek)
        let today = try XCTUnwrap(AccountDay("2026-11-29"))
        let days = month.dates(at: today, firstWeekday: 1)
        XCTAssertEqual(days.count, 35)
        XCTAssertEqual(days.first?.value, "2026-11-01")
        XCTAssertEqual(days.last?.value, "2026-12-05")
        XCTAssertEqual(month.dates(at: today, firstWeekday: 2).first?.value, "2026-10-26")
        XCTAssertEqual(month.dates(at: today, firstWeekday: 2).count, 42)
        XCTAssertEqual(multi.dates(at: today, firstWeekday: 1).first, today)
        XCTAssertEqual(multi.next(today)?.value, "2026-12-13")
        XCTAssertEqual(multi.previous(today)?.value, "2026-11-15")
        XCTAssertEqual(AccountTimeline(.multiWeek, weeks: 8).weeks, 6)
        XCTAssertEqual(AccountTimeline(.multiWeek, weeks: 1).weeks, 2)
        XCTAssertEqual(agenda.next(today)?.value, "2026-11-30")
        XCTAssertEqual(agenda.dates(at: today, firstWeekday: 2).last?.value, "2026-12-31")
        let leap = try XCTUnwrap(AccountDay("2028-02-29"))
        XCTAssertEqual(year.next(leap)?.value, "2029-02-28")
        XCTAssertEqual(year.dates(at: leap, firstWeekday: 1).count, 366)
        XCTAssertEqual(month.next(try XCTUnwrap(AccountDay("2028-01-31"))), leap)
        for mode in [year, month, agenda, multi] {
            let first = try XCTUnwrap(AccountDay("0001-01-01")), last = try XCTUnwrap(AccountDay("9999-12-31"))
            XCTAssertNil(mode.previous(first))
            XCTAssertNil(mode.next(last))
            XCTAssertEqual(mode.dates(at: first, firstWeekday: 1).first, first)
            XCTAssertEqual(mode.dates(at: last, firstWeekday: 2).last, last)
        }
    }

    func testTimelineModeAnchorsLengthAndCalendarBoundaries() throws {
        let sunday = try XCTUnwrap(AccountDay("2026-11-29"))
        let week = AccountTimeline()
        XCTAssertEqual(week.mode, .week)
        XCTAssertEqual(week.days, 3)
        XCTAssertEqual(week.dates(at: sunday, firstWeekday: 1).first, sunday)
        XCTAssertEqual(week.dates(at: sunday, firstWeekday: 2).first?.value, "2026-11-23")
        XCTAssertEqual(week.next(sunday)?.value, "2026-12-06")
        XCTAssertEqual(week.previous(sunday)?.value, "2026-11-22")
        let day = AccountTimeline(.day)
        XCTAssertEqual(day.dates(at: sunday, firstWeekday: 2), [sunday])
        XCTAssertEqual(day.next(sunday)?.value, "2026-11-30")
        let multi = AccountTimeline(.multiDay)
        XCTAssertEqual(multi.dates(at: sunday, firstWeekday: 2).map(\.value), ["2026-11-29", "2026-11-30", "2026-12-01"])
        XCTAssertEqual(multi.next(sunday)?.value, "2026-12-02")
        XCTAssertEqual(multi.previous(sunday)?.value, "2026-11-26")
        XCTAssertEqual(AccountTimeline(.multiDay, days: 7).dates(at: sunday, firstWeekday: 2).first, sunday)
        XCTAssertEqual(AccountTimeline(.multiDay, days: 0).days, 1)
        XCTAssertEqual(AccountTimeline(.multiDay, days: 15).days, 14)
        let first = try XCTUnwrap(AccountDay("0001-01-01")), last = try XCTUnwrap(AccountDay("9999-12-31"))
        for range in [day, week, multi] {
            XCTAssertNil(range.previous(first))
            XCTAssertNil(range.next(last))
            XCTAssertEqual(range.dates(at: first, firstWeekday: 1).first, first)
            XCTAssertEqual(range.dates(at: last, firstWeekday: 2).last, last)
        }
    }

    func testGregorianRangeAndLeapDays() throws {
        XCTAssertNil(AccountDay("2026-02-29"))
        XCTAssertNil(AccountDay("1900-02-29"))
        XCTAssertNil(AccountDay("2026-01-01Z"))
        XCTAssertNil(AccountDay("2026/01/01"))
        XCTAssertNil(AccountDay("0000-01-01"))
        XCTAssertNil(AccountDay("0001-01-01")?.adding(days: -1))
        XCTAssertNil(AccountDay("9999-12-31")?.adding(days: 1))
        XCTAssertNil(AccountDay("1970-01-01")?.adding(days: .min))
        XCTAssertNil(AccountDay("1970-01-01")?.adding(days: .max))
        XCTAssertEqual(try day("0001-01-01").weekday, 1)
        XCTAssertEqual(try day("1582-10-04").adding(days: 1)?.value, "1582-10-05")
        XCTAssertEqual(try day("2000-03-01").adding(days: -1)?.value, "2000-02-29")
        XCTAssertEqual(try day("2026-03-01").weekday, 0)
        XCTAssertEqual(try day("9999-12-31").value, "9999-12-31")
    }

    func testCivilDatesAndFloatingGapsAreIndependentOfTheDevice() throws {
        let skipped = try schedule("allDay", nil, "2011-12-30", device: "Pacific/Apia")
        XCTAssertEqual(skipped.start.day.value, "2011-12-30")
        XCTAssertTrue(skipped.allDay && skipped.dueOnly)
        XCTAssertEqual(skipped.due, skipped.start)
        let local = try schedule("floating", "2026-03-08T02:30:19")
        XCTAssertEqual(local.start.second, 9019)
        XCTAssertEqual(local.start.day.value, "2026-03-08")
        XCTAssertNil(local.due)
        XCTAssertFalse(local.dueOnly)
    }

    func testDeviceOffsetsAtBothEndpointsAndDayBoundaries() throws {
        let spring = try schedule("instant", "2026-03-08T06:30:00Z", "2026-03-08T07:30:00Z")
        XCTAssertEqual(spring.start.second, 5400)
        XCTAssertEqual(spring.due?.second, 12600)
        let repeated = try schedule("instant", "2026-11-01T05:30:00Z", "2026-11-01T06:30:00Z")
        XCTAssertEqual(repeated.start, repeated.due)
        let past = try schedule("instant", nil, "1969-01-01T00:15:00Z")
        XCTAssertEqual(past.start.day.value, "1968-12-31")
        XCTAssertEqual(past.start.second, 69300)
        let early = try schedule("instant", "0001-01-01T00:00:00Z")
        XCTAssertEqual(early.start.day.value, "0001-01-01")
        XCTAssertEqual(early.start.second, 0)
        let late = try schedule("instant", "9999-12-31T23:59:59Z", device: "Pacific/Kiritimati")
        XCTAssertEqual(late.start.day.value, "9999-12-31")
        XCTAssertEqual(late.start.second, 86399)
    }

    func testMidnightExclusionAndStrictAllDayLaneBoundary() throws {
        let short = try schedule("floating", "2026-03-02T00:00:00", "2026-03-03T00:00:00")
        XCTAssertEqual(short.lastDay.value, "2026-03-02")
        XCTAssertFalse(short.inAllDayLane)
        let long = try schedule("floating", "2026-03-02T00:00:00", "2026-03-03T00:00:01")
        XCTAssertEqual(long.lastDay.value, "2026-03-03")
        XCTAssertTrue(long.inAllDayLane)
        XCTAssertEqual(try schedule("floating", nil, "2026-03-03T00:00:00").lastDay.value, "2026-03-03")
        XCTAssertEqual(try schedule("allDay", "2026-03-02", "2026-03-03").lastDay.value, "2026-03-03")
    }
}

extension ReplicaTests {
    func testWeekUsesScopedImagesAndLeavesTheReplicaUntouched() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let profile = ProfileID(origin: try ServerOrigin("https://week.example.invalid"), account: UUID())
        let replica = try ProfileReplica(root: folder, profile: profile, device: UUID(), inbox: "Inbox_A")
        try await replica.stage(fixture("populated"), schema: 3)
        let snapshot = try await replica.snapshot()
        let clock = AccountClock(zone: try XCTUnwrap(TimeZone(identifier: "America/New_York")))
        func workspace(_ records: [RecordKey: AccountRecord]) -> AccountWorkspace {
            let state = ReplicaSnapshot(generation: snapshot.generation, sequence: snapshot.sequence, schema: 3,
                                         paused: false, records: records, pending: [], drafts: 0)
            return AccountWorkspace(session: UUID(), profile: profile, email: "qa@example.invalid", inbox: "Inbox_A",
                                    state: state, profileDirectory: folder)
        }
        let date = try XCTUnwrap(AccountDay("2026-03-04"))
        let original = workspace(snapshot.records)
        let week = AccountWeek(original, containing: date, clock: clock)
        XCTAssertEqual(week.days.map(\.weekday), [1,2,3,4,5,6,0])
        XCTAssertEqual(week.days[0].value, "2026-03-02")
        let daily = PersonalTaskRepeat.id(profile.account, "A-daily", 0)
        let weekly = PersonalTaskRepeat.id(profile.account, "fd847120-5300-4c16-90fa-ac3d42c98d63", 0)
        XCTAssertEqual(week.spans.map { $0.id.id }, ["A-range", "A-due", "A-journal", daily, "A-count", weekly])
        XCTAssertEqual(week.spans.map(\.columns), [0...2, 0...0, 0...0, 0...0, 3...3, 3...3])
        XCTAssertEqual(week.spans.map(\.row), [0, 1, 2, 3, 0, 1])
        let hidden = AccountWeek(original, containing: date, clock: clock, showCountdowns: false)
        XCTAssertEqual(hidden.spans.map { $0.id.id }, ["A-range", "A-due", "A-journal", daily, weekly])
        XCTAssertEqual(hidden.spans.map(\.columns), [0...2, 0...0, 0...0, 0...0, 3...3])
        XCTAssertEqual(hidden.spans.map(\.row), [0, 1, 2, 3, 0])
        XCTAssertTrue(week.hasRecurringEvents)
        let monday = try XCTUnwrap(week.timed[week.days[0]])
        XCTAssertEqual(monday.map { $0.id.id }, ["A-slot0", "A-slot1"])
        XCTAssertEqual(monday.map { $0.schedule.start.second }, [32400, 34200])
        for mode in [AccountTimeline.Mode.month, .multiWeek, .year, .agenda] {
            let page = AccountCalendarPage(original, containing: date, clock: clock, timeline: .init(mode))
            let previews = AccountCalendarPage(original, containing: date, clock: clock,
                                               showFuture: true, timeline: .init(mode))
            XCTAssertTrue(page.entries.allSatisfy { $0.preview == nil })
            XCTAssertTrue(previews.entries.contains { $0.preview != nil })
            XCTAssertEqual(previews.entries.filter { $0.preview == nil }.map(\.id), page.entries.map(\.id))
            XCTAssertTrue(page.spans.isEmpty && page.timed.isEmpty)
        }
        let overnight = try schedule("floating", "2026-03-02T21:00:00", "2026-03-03T05:00:00")
        let long = try schedule("floating", "2026-03-02T21:00:00", "2026-03-03T05:00:01")
        let early = AccountCalendarPage.Entry(record: monday[0].record, schedule: overnight)
        let late = AccountCalendarPage.Entry(record: monday[1].record, schedule: long)
        let range = week.spans[0].entry
        let bars = AccountMonthRow(days: week.days, entries: [early, range, late], capacity: 3)
        XCTAssertEqual(bars.visible.map(\.id), [late.id, range.id, early.id])
        XCTAssertEqual(bars.visible.map(\.columns), [0...1, 0...2, 0...0])
        let spill = AccountMonthRow(days: Array(week.days.dropFirst()), entries: [early, range, late], capacity: 1)
        XCTAssertTrue(spill.visible.isEmpty)
        XCTAssertEqual(spill.overflow[0], 2)
        XCTAssertEqual(Set(spill.items[0]?.map(\.id) ?? []), Set([range.id, early.id, late.id]))
        let shifted = AccountWeek(original, containing: date,
                                  clock: AccountClock(zone: try XCTUnwrap(TimeZone(identifier: "Pacific/Kiritimati"))))
        XCTAssertEqual(shifted.timed[week.days[1]]?.map { $0.schedule.start.second }, [14400, 16200])
        XCTAssertEqual(shifted.spans.map(\.id), week.spans.map(\.id))
        let next = AccountWeek(original, containing: try XCTUnwrap(date.adding(days: 7)), clock: clock)
        XCTAssertTrue(next.spans.isEmpty && next.timed.isEmpty)
        let filtered = workspace(snapshot.records.filter { !["weekStart", "A-line"].contains($0.key.id) })
        let fallback = AccountWeek(filtered, containing: date, clock: clock)
        XCTAssertEqual(fallback.days[0].value, "2026-03-01")
        XCTAssertTrue(fallback.timed.isEmpty)
        XCTAssertEqual(fallback.spans.map { $0.id.id }, ["A-due", "A-journal", daily, "A-count", weekly])
        let contract = try Contract.load(3)
        let originalEvent = try XCTUnwrap(snapshot.records.values.first { $0.key.id == "A-lesson" })
        var fields = try XCTUnwrap(originalEvent.payload.object)
        fields.removeValue(forKey: "details")
        let image: WireValue = .object([
            "entityId": .string("A-lesson"), "kind": .string("event"), "payload": .object(fields),
            "deleted": .bool(false), "schemaVersion": .integer(3), "version": .string("2")
        ])
        var mixed = snapshot.records
        mixed[originalEvent.key] = try AccountRecord(image: image, profile: profile, contract: contract)
        let other = ProfileID(origin: profile.origin, account: UUID())
        let external = try AccountRecord(image: image, profile: other, contract: contract)
        mixed[external.key] = external
        let events = AccountWeek(workspace(mixed), containing: date, clock: clock)
        XCTAssertFalse(events.hasRecurringEvents)
        XCTAssertEqual(events.spans.filter { $0.id.kind == "event" }.map { $0.id }, [originalEvent.key])
        let reopened = try await replica.snapshot()
        XCTAssertEqual(try snapshot.records.mapValues { try $0.payload.encoded() },
                       try reopened.records.mapValues { try $0.payload.encoded() })
        XCTAssertEqual(reopened.sequence, snapshot.sequence)
        XCTAssertTrue(reopened.pending.isEmpty)
    }
}
