import Foundation
import XCTest
@testable import TaskovskySync

final class AccountCalendarDisplayTests: XCTestCase {
    private let id = try! profile()
    private let utc = AccountClock(zone: .gmt)

    private func record(_ kind: String, _ key: String, _ payload: WireValue) throws -> AccountRecord {
        try AccountRecord(image: .object(["kind": .string(kind), "entityId": .string(key), "version": .string("1"),
            "deleted": .bool(false), "schemaVersion": .integer(3), "payload": payload]), profile: id, contract: Contract.load(3))
    }

    private func workspace(_ rows: [AccountRecord]) -> AccountWorkspace {
        let state = ReplicaSnapshot(generation: "display", sequence: 1, schema: 3, paused: false,
            records: Dictionary(uniqueKeysWithValues: rows.map { ($0.key, $0) }), pending: [], drafts: 0)
        return AccountWorkspace(session: UUID(), profile: id, email: "qa@example.invalid", inbox: "Inbox_A",
                                state: state, profileDirectory: FileManager.default.temporaryDirectory)
    }

    func testWednesdayWeekHidesInteriorWeekendWithoutMovingBarsOrLosingDaysInOtherViews() throws {
        let start = try record("preference", "weekStart", .object(["key": .string("weekStart"), "value": .string("wednesday")]))
        func event(_ id: String, _ from: String, _ to: String? = nil) throws -> AccountRecord {
            try record("event", id, .object(["title": .string(id), "sortOrder": .string("0"), "reminders": .array([]),
                "schedule": .object(["start": .string(from), "due": to.map(WireValue.string) ?? .null,
                    "mode": .string(from.count == 10 ? "allDay" : "floating"), "timeZone": .null])]))
        }
        // The hidden days are in the middle of a Wednesday–Tuesday row.
        let owner = try workspace([start, event("span", "2026-03-06", "2026-03-09"),
                                   event("weekend", "2026-03-07", "2026-03-08"),
                                   event("next", "2026-03-09T12:00:00"), event("last", "2026-03-10")])
        let saturday = try XCTUnwrap(AccountDay("2026-03-07"))
        let monday = try XCTUnwrap(saturday.adding(days: 2))
        var display = AccountCalendarDisplay()
        display.weekends = false
        func page(_ mode: AccountTimeline.Mode) -> AccountCalendarPage {
            .init(owner, containing: saturday, clock: utc, timeline: .init(mode), display: display)
        }
        let week = page(.week)
        XCTAssertEqual(week.days.map(\.weekday), [3, 4, 5, 1, 2])
        XCTAssertEqual(week.spans.map(\.columns), [2...3, 4...4])
        XCTAssertEqual(week.timed[monday]?.map(\.id.id), ["next"])
        XCTAssertNil(week.timed[saturday])
        for mode in [AccountTimeline.Mode.week, .month, .multiWeek] {
            XCTAssertFalse(page(mode).entries.contains { $0.id.id == "weekend" })
        }
        for mode in [AccountTimeline.Mode.month, .multiWeek] {
            let row = try XCTUnwrap(page(mode).monthRows(capacity: 4).first { $0.days.contains(monday) })
            XCTAssertEqual(row.days, week.days)
            XCTAssertEqual(row.visible.first { $0.id.id == "span" }?.columns, 2...3)
            XCTAssertEqual(row.visible.first { $0.id.id == "next" }?.columns, 3...3)
            let overflow = try XCTUnwrap(page(mode).monthRows(capacity: 0).first { $0.days.contains(monday) })
            XCTAssertEqual(overflow.items[3]?.map(\.id.id), ["span", "next"])
        }
        for mode in [AccountTimeline.Mode.day, .multiDay, .agenda, .year] {
            XCTAssertTrue(page(mode).entries.contains { $0.id.id == "weekend" })
        }
        let mini = AccountMiniCalendar(owner, at: saturday, clock: utc, showFuture: false, hidden: [], display: display)
        XCTAssertEqual(mini.days.count, 42)
        XCTAssertTrue(mini.scheduled.contains(saturday))
    }

    func testWeekdayColumnsAtBothCalendarLimitsAndEveryFirstWeekday() throws {
        var display = AccountCalendarDisplay()
        display.weekends = false
        for start in AccountCalendarPreference.weekdays {
            let owner = try workspace([record("preference", "weekStart", .object(["key": .string("weekStart"), "value": .string(start)]))])
            for value in ["0001-01-01", "9999-12-31"] {
                let day = try XCTUnwrap(AccountDay(value))
                let week = AccountWeek(owner, containing: day, clock: utc, display: display)
                XCTAssertTrue(week.days.contains(day))
                let month = AccountWeek(owner, containing: day, clock: utc, timeline: .init(.month), display: display)
                let rows = month.monthRows(capacity: 3)
                XCTAssertEqual(rows.count, (month.days.count + 6) / 7)
                XCTAssertEqual(rows.flatMap(\.days), month.days.filter { (1...5).contains($0.weekday) })
            }
        }
    }

    func testCountdownDefaultsAndCustomGlyphsRespectTheOriginalRecord() throws {
        func icon(_ type: String, _ value: String = "") throws -> String? {
            let row = try record("countdown", "date", .object([
                "name": .string("Log"), "sortOrder": .string("0"), "mode": .string("date"),
                "timeZone": .string("Etc/UTC"), "target": .string("2026-04-22"),
                "details": .object(["type": .string(type), "icon": .string(value), "archived": .bool(false),
                    "direction": .string("down"), "dayOne": .bool(false), "ignoreYear": .bool(false),
                    "showAge": .bool(false), "frequency": .string("none"), "interval": .integer(1),
                    "showInSmartLists": .bool(false), "smartWindow": .string("day"), "reminders": .array([]), "remark": .string("")])]))
            let entry = row.onCalendarDay(try XCTUnwrap(AccountDay("2026-04-22")))
            XCTAssertEqual(entry.payload, row.payload)
            return entry.countdownIcon
        }
        XCTAssertEqual(try icon("countdown"), "countdown_countdown")
        XCTAssertEqual(try icon("anniversary"), "countdown_wedding_anniversary")
        XCTAssertEqual(try icon("birthday"), "countdown_birthday")
        XCTAssertEqual(try icon("holiday"), "countdown_new_year_day")
        XCTAssertEqual(try icon("birthday", "🎂"), "🎂")
        XCTAssertEqual(try icon("countdown", "countdown_cat"), "countdown_cat")
    }
}
