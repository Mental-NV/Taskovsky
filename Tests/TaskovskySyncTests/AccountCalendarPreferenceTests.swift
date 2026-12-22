import Foundation
import XCTest
@testable import TaskovskySync

final class AccountCalendarPreferenceTests: XCTestCase {
    func testCalendarPreferenceWeekRulesAcrossBoundary() throws {
        let start = try XCTUnwrap(AccountDay("2021-01-01"))
        let end = try XCTUnwrap(AccountDay("2020-12-31"))
        let monday = try XCTUnwrap(start.adding(days: 3))
        XCTAssertEqual(start.weekNumber(firstWeekday: 1, minimumDays: 1), 1)
        XCTAssertEqual(start.weekNumber(firstWeekday: 2, minimumDays: 4), 53)
        XCTAssertEqual(start.weekNumber(firstWeekday: 2, minimumDays: 7), 52)
        XCTAssertEqual(monday.weekNumber(firstWeekday: 2, minimumDays: 4), 1)
        XCTAssertEqual(end.weekNumber(firstWeekday: 1, minimumDays: 1), 53)
        XCTAssertEqual(AccountDay("0001-01-01")?.weekNumber(firstWeekday: 5, minimumDays: 4), 53)
        for day in 1...7 {
            let days = AccountTimeline(.week).dates(at: start, firstWeekday: day)
            XCTAssertTrue(days.contains(start))
            XCTAssertEqual(days.first?.weekday, day - 1)
        }
    }

    func testCalendarPreferenceSecondaryCaptionsAndBounds() throws {
        let march = try XCTUnwrap(AccountDay("2026-03-21"))
        let next = try XCTUnwrap(march.adding(days: 1))
        let expected = ["", "初三", "3", "2", "3", "2", "30", "3일", "Far", "3"]
        XCTAssertEqual(AccountAlternateCalendar.allCases.map { $0.caption(march, russian: false) }, expected)
        XCTAssertEqual(AccountAlternateCalendar.persian.caption(next, russian: false), "2")
        XCTAssertEqual(AccountAlternateCalendar.persian.caption(next, russian: true), "۲ ")
        XCTAssertEqual(AccountAlternateCalendar.shaka.caption(next, russian: true), "Chai")
        func caption(_ kind: AccountAlternateCalendar, _ date: String, _ picker: Bool = false) throws -> String {
            kind.caption(try XCTUnwrap(AccountDay(date)), russian: false, picker: picker)
        }
        XCTAssertEqual(try caption(.lunar, "2024-02-10", true), "春节")
        XCTAssertEqual(try caption(.lunar, "2024-02-10"), "正月")
        XCTAssertEqual(try caption(.lunar, "2024-02-09", true), "除夕")
        XCTAssertEqual(try caption(.lunar, "2024-02-14", true), "情人节")
        XCTAssertEqual(try caption(.lunar, "1900-01-30"), "")
        XCTAssertEqual(try caption(.lunar, "1900-01-31"), "正月")
        XCTAssertEqual(try caption(.lunar, "2101-01-01"), "")
        XCTAssertEqual(try caption(.vietnam, "1800-01-24"), "")
        XCTAssertEqual(try caption(.vietnam, "1800-01-25"), "1/1")
        XCTAssertEqual(try caption(.vietnam, "2200-01-01"), "")
        XCTAssertEqual(try caption(.hijri, "0622-07-18"), "")
        XCTAssertEqual(try caption(.hijri, "0622-07-19"), "Mhrm.")
        XCTAssertEqual(try caption(.kuwaiti, "0622-07-16"), "2")
        XCTAssertEqual(try caption(.hebcal, "1582-12-31"), "")
        XCTAssertEqual(try caption(.hebcal, "1583-01-01"), "7")
        XCTAssertEqual(try caption(.hebcal, "2024-02-10"), "Ada Ⅰ")
        XCTAssertEqual(try caption(.hebcal, "2024-03-11"), "Ada Ⅱ")
        XCTAssertEqual(try caption(.saudi, "2077-11-17"), "")
        XCTAssertEqual(try caption(.korean, "0952-12-26"), "2일")
        XCTAssertEqual(try caption(.korean, "2051-02-11"), "")
        XCTAssertEqual(try caption(.persian, "9999-12-31"), "13")
        XCTAssertEqual(try caption(.persian, "0622-03-21"), "")
    }
}

extension ReplicaTests {
    func testCalendarPreferenceCapabilitiesAndStaleChoices() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let profile = ProfileID(origin: try ServerOrigin("https://week.example.invalid"), account: UUID())
        let replica = try ProfileReplica(root: dir, profile: profile, device: UUID(), inbox: "Inbox_A")
        try await replica.stage(fixture("populated"), schema: 3)
        let state = try await replica.snapshot()
        var owner = AccountWorkspace(session: UUID(), profile: profile, email: "qa@example.invalid", inbox: "Inbox_A",
                                     state: state, profileDirectory: dir)
        XCTAssertEqual(owner.firstWeekday, 2)
        XCTAssertEqual(owner.additionalCalendar, .none)
        func reject(_ choice: AccountCalendarPreference, in workspace: AccountWorkspace) async throws {
            do {
                try await replica.setCalendarPreference(choice, in: workspace)
                XCTFail("Accepted invalid, unavailable or stale option")
            } catch ReplicaError.staleRecord {}
        }
        try await reject(.startWeek(7), in: owner)
        try await reject(.additional(.persian), in: owner)
        try await replica.setCalendarPreference(.startWeek(2), in: owner)
        let unchanged = try await replica.snapshot()
        XCTAssertTrue(unchanged.pending.isEmpty)
        owner.supportsAllWeekStarts = true
        owner.supportsAlternateCalendar = true
        try await reject(.startWeek(0), in: owner)
        try await reject(.startWeek(8), in: owner)
        try await replica.setCalendarPreference(.startWeek(7), in: owner)
        try await reject(.startWeek(1), in: owner)
        try await replica.setCalendarPreference(.additional(.persian), in: owner)
        try await reject(.additional(.none), in: owner)
        let latest = try await replica.snapshot()
        XCTAssertEqual(latest.pending.map(\.id).sorted(), ["alternateCalendar", "weekStart"])
        for task in state.records.values where task.key.kind != "preference" {
            XCTAssertEqual(try task.payload.encoded(), try latest.records[task.key]?.payload.encoded())
        }
    }
}
