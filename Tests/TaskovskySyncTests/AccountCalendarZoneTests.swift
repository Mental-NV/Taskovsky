import Foundation
import XCTest
@testable import TaskovskySync

final class AccountCalendarZoneTests: XCTestCase {
    private let east = "America/New_York"
    private let west = "America/Los_Angeles"
    private let device = TimeZone(identifier: "Europe/Moscow")!

    func testCalendarZoneFilterOrderBoundsAndRelocation() throws {
        var value = AccountCalendarZones(ids: ["", east, device.identifier, "Unknown", east], device: device)
        XCTAssertTrue(value.visible)
        XCTAssertEqual(value.ids, [east])
        XCTAssertEqual(value.choices(matching: "   LOS anGELES ", device: device), [west])
        XCTAssertTrue(value.choices(matching: "a time zone", device: device).isEmpty)
        let all = value.choices(matching: "", device: device)
        XCTAssertEqual(all, all.sorted())
        XCTAssertEqual(AccountCalendarZones.pinnedIDs.count, 597)
        XCTAssertEqual(all.count, 595)
        XCTAssertTrue(all.contains("Asia/Kolkata"))
        XCTAssertTrue(all.contains("US/Eastern"))
        XCTAssertTrue(all.contains("Etc/GMT+7"))
        XCTAssertFalse(all.contains(east))
        XCTAssertFalse(all.contains(device.identifier))
        for id in [east, device.identifier, "Invalid/Clock", "america/new_york"] {
            XCTAssertFalse(value.append(id, device: device))
        }
        for id in [west, "Asia/Tokyo", "Europe/London"] { XCTAssertTrue(value.append(id, device: device)) }
        XCTAssertFalse(value.append("Europe/Rome", device: device))
        value.move(east, up: true)
        value.move("Europe/London", up: false)
        value.move("missing", up: true)
        value.move(west, up: true)
        XCTAssertEqual(value.ids, [west, east, "Asia/Tokyo", "Europe/London"])
        value.move(west, up: false)
        XCTAssertEqual(value.remove(west), "Asia/Tokyo")
        XCTAssertEqual(value.remove("Europe/London"), "Asia/Tokyo")
        XCTAssertNil(value.remove("missing"))
        value.visible = false
        let copy = try JSONDecoder().decode(AccountCalendarZones.self, from: JSONEncoder().encode(value))
        XCTAssertEqual(copy, value)
        XCTAssertEqual(copy.normalized(for: try XCTUnwrap(TimeZone(identifier: east))).ids, ["Asia/Tokyo"])
        XCTAssertEqual(value.remove("Asia/Tokyo"), east)
        XCTAssertNil(value.remove(east))
        XCTAssertTrue(value.ids.isEmpty)
    }

    func testCalendarZoneNoonGapAndFoldAreAlignedToSelectedDate() throws {
        var value = AccountCalendarZones(ids: [west, east], device: device)
        let day = try XCTUnwrap(AccountDay("2026-03-07"))
        let clock = AccountClock(zone: device)
        let before = value.columns(on: day, clock: clock)
        let after = value.columns(on: try XCTUnwrap(day.adding(days: 2)), clock: clock)
        XCTAssertEqual(before.map(\.id), [west, east, device.identifier])
        XCTAssertEqual(before.compactMap { $0.seconds[12] }, [1, 4, 12].map { $0 * 3600 })
        XCTAssertEqual(after.compactMap { $0.seconds[12] }, [2, 5, 12].map { $0 * 3600 })
        XCTAssertEqual(after.last?.localNoonOffset, 3 * 3600)
        value.visible = false
        XCTAssertEqual(value.columns(on: day, clock: clock).map(\.id), [device.identifier])
        let ny = AccountClock(zone: try XCTUnwrap(TimeZone(identifier: east)))
        let utc = AccountCalendarZones(ids: ["Etc/UTC"], device: ny.zone)
        let gap = utc.columns(on: try XCTUnwrap(AccountDay("2026-03-08")), clock: ny)
        XCTAssertEqual(gap.first?.seconds[2], 7 * 3600)
        XCTAssertEqual(gap.first?.seconds[3], 7 * 3600)
        XCTAssertEqual(gap.last?.localNoonOffset, -4 * 3600)
        let fold = utc.columns(on: try XCTUnwrap(AccountDay("2026-11-01")), clock: ny)
        XCTAssertEqual(fold.first?.seconds[1], 5 * 3600)
        XCTAssertEqual(fold.first?.seconds[2], 7 * 3600)
        XCTAssertEqual(fold.last?.localNoonOffset, -5 * 3600)
        let edge = AccountCalendarZones(ids: ["Etc/GMT+7", "Etc/GMT-7"], device: .gmt)
        let first = edge.columns(on: AccountDay(ordinal: 0), clock: .init(zone: .gmt))
        let last = edge.columns(on: AccountDay(ordinal: AccountDay.last), clock: .init(zone: .gmt))
        XCTAssertNil(first[0].seconds[0])
        XCTAssertNil(last[1].seconds[23])
    }

    func testCalendarZoneEditingCaptionUsesSavedInstantAndBothOffsets() throws {
        func record(_ from: String?, _ to: String?, zone: String = "America/New_York") throws -> AccountRecord {
            let schedule = WireValue.object(["mode": .string("instant"), "timeZone": .string(zone),
                "start": from.map(WireValue.string) ?? .null, "due": to.map(WireValue.string) ?? .null])
            return try AccountRecord(image: .object(["kind": .string("event"), "entityId": .string("E-time"),
                "version": .string("1"), "deleted": .bool(false), "schemaVersion": .integer(3), "payload":
                .object(["title": .string("Handover"), "sortOrder": .string("0"),
                         "reminders": .array([]), "schedule": schedule])]), profile: profile(), contract: Contract.load(3))
        }
        let early = "2026-11-01T05:30:00Z", late = "2026-11-01T06:30:00Z"
        let fold = try XCTUnwrap(record(early, late).calendarEditingZone)
        XCTAssertEqual(fold.id, east)
        XCTAssertEqual(fold.first.position, fold.last?.position)
        XCTAssertEqual(fold.first.offset, -4 * 3600)
        XCTAssertEqual(fold.last?.offset, -5 * 3600)
        XCTAssertTrue(fold.showOffsets)
        let single = try XCTUnwrap(record(late, nil).calendarEditingZone)
        XCTAssertTrue(single.showOffsets)
        XCTAssertNil(single.last)
        let gap = try XCTUnwrap(record("2026-03-08T06:30:00Z", "2026-03-08T07:30:00Z").calendarEditingZone)
        XCTAssertTrue(gap.showOffsets)
        XCTAssertEqual(gap.first.position.second, 5400)
        XCTAssertEqual(gap.last?.position.second, 12600)
        let overnight = try XCTUnwrap(record("2026-03-07T04:30:00Z", "2026-03-07T05:30:00Z").calendarEditingZone)
        XCTAssertFalse(overnight.showOffsets)
        XCTAssertEqual(overnight.first.position.day.value, "2026-03-06")
        XCTAssertEqual(overnight.last?.position.day.value, "2026-03-07")
    }
}
