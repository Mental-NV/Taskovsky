import Foundation
import XCTest
@testable import TaskovskySync

final class AccountCountdownTests: XCTestCase {
    private func make(_ target: String, zone: String = "Etc/UTC", frequency: String = "none",
                      interval: Int64 = 1, fields: [String: WireValue] = [:], legacy: Bool = false) throws -> AccountRecord {
        let profile = try ProfileID(origin: ServerOrigin("https://test.example.invalid"), account: UUID())
        var payload: [String: WireValue] = [
            "name": .string("Light"), "target": .string(target), "sortOrder": .string("-2"),
            "timeZone": .string(zone), "mode": .string(target.contains("T") ? "instant" : "date")
        ]
        if !legacy {
            var details: [String: WireValue] = [
                "type": .string("countdown"), "icon": .string(""), "archived": .bool(false), "direction": .string("down"),
                "dayOne": .bool(false), "ignoreYear": .bool(false), "showAge": .bool(false),
                "frequency": .string(frequency), "interval": .integer(interval), "showInSmartLists": .bool(false),
                "smartWindow": .string("day"), "reminders": .array([]), "remark": .string("Dock")
            ]
            details.merge(fields) { _, value in value }
            payload["details"] = .object(details)
        }
        return try AccountRecord(image: .object(["kind": .string("countdown"), "entityId": .string("light"),
            "version": .string("1"), "deleted": .bool(false), "schemaVersion": .integer(3), "payload": .object(payload)]),
            profile: profile, contract: Contract.load(3))
    }

    func testCountdownCalendarFrequenciesAndBoundary() throws {
        let first = try XCTUnwrap(AccountDay("2026-01-31"))
        let last = try XCTUnwrap(AccountDay("2026-06-30"))
        let monthly = try XCTUnwrap(AccountCountdown(make(first.value, frequency: "monthly")))
        XCTAssertEqual(monthly.dates(from: first, through: last).map(\.value), ["2026-01-31", "2026-03-31", "2026-05-31"])
        let short = try XCTUnwrap(AccountCountdown(make(first.value, frequency: "weekly", interval: 2)))
        XCTAssertEqual(short.dates(from: first, through: first.adding(days: 28)!).map(\.value),
                       ["2026-01-31", "2026-02-14", "2026-02-28"])
        let leap = try XCTUnwrap(AccountCountdown(make("2024-02-29", frequency: "yearly",
            fields: ["type": .string("birthday"), "showAge": .bool(true)])))
        let birthday = leap.display(at: first.utcMidnight)
        XCTAssertEqual(birthday.target.value, "2026-02-28")
        XCTAssertEqual(birthday.age, 2)
        XCTAssertEqual(birthday.days, 28)
        let end = try XCTUnwrap(AccountDay("9999-12-31"))
        let daily = try XCTUnwrap(AccountCountdown(make("0001-01-01", frequency: "daily")))
        XCTAssertEqual(daily.dates(from: end.adding(days: -1)!, through: end).map(\.value), ["9999-12-30", "9999-12-31"])
        XCTAssertTrue(daily.dates(from: end, through: first).isEmpty)
        let old = try XCTUnwrap(AccountCountdown(make(first.value, legacy: true)))
        XCTAssertEqual(old.dates(from: first, through: last), [first])
        XCTAssertEqual(old.remark, "")
        XCTAssertNil(try AccountCountdown(make(first.value, fields: ["archived": .bool(true)])))
    }

    func testCountdownZonedInstantGapAndDayOne() throws {
        let zone = "America/New_York"
        let gap = try XCTUnwrap(AccountCountdown(make("2026-03-07T07:30:00Z", zone: zone, frequency: "daily")))
        let display = gap.display(at: PersonalTaskReminder.instant("2026-03-08T06:00:00Z"))
        XCTAssertEqual(display.target.value, "2026-03-08")
        XCTAssertEqual(display.remaining, 5400)
        let fold = try XCTUnwrap(AccountCountdown(make("2026-11-01T06:30:00Z", zone: zone)))
        XCTAssertEqual(fold.display(at: PersonalTaskReminder.instant("2026-11-01T05:30:00Z")).remaining, 3600)
        let prior = try XCTUnwrap(AccountCountdown(make("2026-01-01T03:00:00Z", zone: zone)))
        XCTAssertEqual(prior.display(at: Date(timeIntervalSince1970: 0)).target.value, "2025-12-31")
        let first = try XCTUnwrap(AccountDay("2026-01-01"))
        let dayOne = try XCTUnwrap(AccountCountdown(make(first.value, fields: ["dayOne": .bool(true)])))
        XCTAssertEqual(dayOne.display(at: first.utcMidnight).days, -1)
        let up = try XCTUnwrap(AccountCountdown(make(first.value, frequency: "weekly",
            fields: ["dayOne": .bool(true), "direction": .string("up")])))
        XCTAssertEqual(up.display(at: first.adding(days: 8)!.utcMidnight).days, -9)
        let ignore = try XCTUnwrap(AccountCountdown(make(first.value,
            fields: ["dayOne": .bool(true), "ignoreYear": .bool(true)])))
        XCTAssertEqual(ignore.display(at: first.utcMidnight).days, 0)
    }

    func testCountdownMovingHolidayDatesAgainstPinnedCore() throws {
        // In Core/CountdownHoliday.cs catalog order, emit each moving rule's
        // Next(date) and advance to the following day. Lines are "key yyyy-MM-dd\n".
        let keys = ["lunarEve", "springFestival", "lanternFestival", "qingming", "dragonBoat", "qixi",
                    "ghostFestival", "midAutumn", "doubleNinth", "littleNewYearNorth", "littleNewYearSouth",
                    "mothers", "fathers", "thanksgiving"]
        let from = try XCTUnwrap(AccountDay("1901-01-01")), end = try XCTUnwrap(AccountDay("2101-12-31"))
        var output = ""
        for key in keys {
            let item = try XCTUnwrap(AccountCountdown(make("1900-01-01", frequency: "yearly", fields: [
                "type": .string("holiday"), "holidayRule": .string(key), "ignoreYear": .bool(true)
            ])))
            let days = item.dates(from: from, through: end)
            XCTAssertEqual(days.count, key == "qingming" ? 76 : keys.suffix(3).contains(key) ? 201 : 200, key)
            for day in days { output += key + " " + day.value + "\n" }
        }
        XCTAssertEqual(digest(output), "d55c8a9343d6ca6f6825a7623c0f71fc688a82419b2d100454ebe89acbe7105f")
    }
}
