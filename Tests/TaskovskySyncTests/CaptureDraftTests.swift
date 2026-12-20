import Foundation
import XCTest
@testable import TaskovskySync

final class CaptureDraftTests: XCTestCase {
    private func accept(_ input: CaptureDraft, _ choice: CaptureDraft.Choice,
                        russian: Bool = false, at caret: Int? = nil) throws -> CaptureDraft {
        let selection = NSRange(location: caret ?? input.text.utf16.count, length: 0)
        let menu = try XCTUnwrap(input.menu(selection: selection, schema: 3, russian: russian))
        XCTAssertTrue(menu.choices.contains(choice))
        return try XCTUnwrap(input.accept(choice, from: menu)).draft
    }

    func testSlashExpandsToMarkerBeforeAcceptingHighInBothLanguages() throws {
        for (command, prefix, caption, russian) in [("/pRi", "hI", "High", false), ("、При", "вы", "Высокая", true)] {
            let start = CaptureDraft("🌲 Lamp " + command)
            let marker = try accept(start, .priorityCommand, russian: russian)
            XCTAssertEqual(marker.text, "🌲 Lamp !")
            XCTAssertNil(marker.priority)
            let partial = marker.changingText(to: marker.text + prefix)
            let accepted = try accept(partial, .priority(.high), russian: russian)
            XCTAssertEqual(accepted.text, "🌲 Lamp !" + caption + " ")
            XCTAssertEqual(accepted.priority?.rawValue, 5)
            XCTAssertEqual(accepted.title, "🌲 Lamp")
            let appended = accepted.changingText(to: accepted.text + "dispatch")
            XCTAssertEqual(appended.title, "🌲 Lamp dispatch")
            XCTAssertEqual(CaptureDraft(appended.text).title, appended.text)
            XCTAssertNil(CaptureDraft(accepted.text).priority)
            XCTAssertEqual(partial.title, partial.text)
            XCTAssertNil(partial.priority)
        }
    }

    func testSuggestionBoundariesSchemaFullWidthAndExactSpace() throws {
        func suggestions(_ text: String, _ schema: Int64 = 3, length: Int = 0) -> CaptureDraft.Menu? {
            CaptureDraft(text).menu(selection: NSRange(location: text.utf16.count - length, length: length),
                                    schema: schema, russian: false)
        }
        for text in ["https://host/path", "hello!", "!unknown", "abc/Pri", "/nonexistent", "!Hi "] {
            XCTAssertNil(suggestions(text), text)
        }
        XCTAssertNil(suggestions("/Pri", 2))
        XCTAssertNil(suggestions("/Pri", length: 1))
        XCTAssertNil(suggestions("!hi")?.exact)
        XCTAssertEqual(suggestions("!hiGH")?.exact, .priority(.high))
        XCTAssertEqual(suggestions("/Priority")?.exact, .priorityCommand)
        XCTAssertEqual(suggestions("!")?.choices, [.priority(.high), .priority(.medium), .priority(.low), .priority(.none)])
        let full = try accept(CaptureDraft("Ship ！me"), .priority(.medium))
        XCTAssertEqual(full.text, "Ship ！Medium ")
        XCTAssertEqual(full.priority?.rawValue, 3)
        XCTAssertNil(full.menu(selection: NSRange(location: 9, length: 0), schema: 3, russian: false))
        XCTAssertTrue(try accept(CaptureDraft("!H"), .priority(.high)).title.isEmpty)
    }

    func testNewExclusiveTokenReplacesOnlyThePreviouslyAcceptedSpan() throws {
        let first = try accept(CaptureDraft("!High is literal !Hi"), .priority(.high))
        let end = first.changingText(to: first.text + "today !lo")
        let low = try accept(end, .priority(.low))
        XCTAssertEqual(low.text, "!High is literal today !Low ")
        XCTAssertEqual(low.title, "!High is literal today")
        XCTAssertEqual(low.priority, .low)
        let earlier = low.changingText(to: "!n " + low.text)
        let none = try accept(earlier, .priority(.none), at: 2)
        XCTAssertEqual(none.priority, CapturePriority.none)
        XCTAssertEqual(none.text, "!None  !High is literal today ")
        XCTAssertEqual(none.title, "!High is literal today")
    }

    func testEditingAcceptedTextInvalidatesOnlyIntersectingTokens() throws {
        let accepted = try accept(CaptureDraft("e\u{301} 🪴 !h"), .priority(.high))
        let before = accepted.changingText(to: "🌊 " + accepted.text)
        XCTAssertEqual(before.priority, .high)
        XCTAssertEqual(Array(before.title.utf8), Array("🌊 e\u{301} 🪴".utf8))
        for text in ["!Hig", "x!High ", "!HighX ", "e\u{301} 🪴 !high "] {
            let changed = accepted.changingText(to: text)
            XCTAssertNil(changed.priority)
            XCTAssertEqual(changed.title, text.trimmingCharacters(in: .whitespaces))
        }
        let replaced = accepted.changingText(to: accepted.text, replacing: NSRange(location: 0, length: accepted.text.utf16.count))
        XCTAssertNil(replaced.priority)
        let menu = try XCTUnwrap(CaptureDraft("/Pri").menu(selection: .init(location: 4, length: 0), schema: 3, russian: false))
        XCTAssertNil(accepted.accept(.priorityCommand, from: menu))
        XCTAssertNil(CaptureDraft("/Pri").accept(.priority(.low), from: menu))
    }

    func testTomorrowAtMidnightFreezesTheDayAndRetainsItThroughUndo() throws {
        let clock = AccountClock(zone: try XCTUnwrap(TimeZone(identifier: "America/New_York")))
        let midnight = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-08T05:00:00Z"))
        let before = clock.local(midnight.addingTimeInterval(-1)).day
        let after = clock.local(midnight.addingTimeInterval(1)).day
        XCTAssertEqual(before.value, "2026-03-07")
        XCTAssertEqual(after.value, "2026-03-08")
        for (russian, title, caption) in [(false, "Date the lamp", "Tomorrow"), (true, "Осмотр", "Завтра")] {
            let draft = CaptureDraft(title + " *")
            let selection = NSRange(location: draft.text.utf16.count, length: 0)
            let menu = try XCTUnwrap(draft.menu(selection: selection, schema: 3, russian: russian, today: before))
            XCTAssertEqual(menu.choices.map { $0.caption(russian: russian) }, russian ?
                ["7 марта  Сегодня", "8 марта  Завтра", "14 марта  Следующий Сб", "7 апреля  Следующий месяц"] :
                ["March 7  Today", "March 8  Tomorrow", "March 14  Next Sat", "April 7  Next Month"])
            let tomorrow = try XCTUnwrap(menu.choices.dropFirst().first)
            let accepted = try XCTUnwrap(draft.accept(tomorrow, from: menu)).draft
            XCTAssertEqual(accepted.text, title + " *" + caption + " ")
            XCTAssertEqual(accepted.title, title)
            XCTAssertEqual(accepted.day, after)
            XCTAssertEqual(accepted.settingDay(nil).text, title + " ")
            let undo = draft.restoringAfterUndo(of: accepted)
            XCTAssertEqual(undo.title, title + " *")
            XCTAssertEqual(undo.day, after)
            let more = undo.changingText(to: undo.text + " follow-up")
            XCTAssertEqual(more.day, after)
            XCTAssertEqual(more.title, title + " * follow-up")
            let cleared = more.settingDay(nil)
            XCTAssertNil(cleared.day)
            XCTAssertEqual(cleared.title, more.title)
            XCTAssertNil(cleared.changingText(to: "Tomorrow").day)
            XCTAssertNil(undo.changingText(to: "").day)
            XCTAssertNil(accepted.changingText(to: title + " *changed").day)
            XCTAssertNil(CaptureDraft(accepted.text).day)
            let later = try XCTUnwrap(draft.menu(selection: selection, schema: 3, russian: russian, today: after))
            XCTAssertNotEqual(later.choices, menu.choices)
        }
    }

    func testDateAndPriorityHaveIndependentSpansAndClearPreservesLiteralText() throws {
        let today = try XCTUnwrap(AccountDay("2028-01-31"))
        let start = try accept(CaptureDraft("🌲 !High"), .priority(.high))
        let prefix = start.changingText(to: start.text + "/Da")
        let marker = try accept(prefix, .dateCommand)
        XCTAssertEqual(marker.text, "🌲 !High *")
        let menu = try XCTUnwrap(marker.menu(selection: NSRange(location: marker.text.utf16.count, length: 0),
                                             schema: 3, russian: false, today: today))
        let month = try XCTUnwrap(marker.accept(try XCTUnwrap(menu.choices.last), from: menu)).draft
        XCTAssertEqual(month.day?.value, "2028-02-29")
        XCTAssertEqual(month.priority, .high)
        XCTAssertEqual(month.title, "🌲")
        let edited = month.changingText(to: month.text + "review !lo")
        let low = try accept(edited, .priority(.low))
        XCTAssertEqual(low.text, "🌲 *Next Month review !Low ")
        XCTAssertEqual(low.title, "🌲 review")
        XCTAssertEqual(low.priority, .low)
        XCTAssertEqual(low.day, month.day)
        let updated = low.settingDay(today)
        XCTAssertEqual(updated.text, "🌲 review !Low ")
        XCTAssertEqual(updated.priority, .low)
        XCTAssertEqual(updated.day, today)
        XCTAssertEqual(updated.settingDay(nil).title, "🌲 review")
        XCTAssertNil(updated.settingDay(nil).day)
        let typed = CaptureDraft("literal *Tomorrow")
        XCTAssertEqual(typed.title, typed.text)
        XCTAssertNil(typed.day)
    }

    func testExplicitDayUsesCivilDurationAndLenientReminderOffsets() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let day = try XCTUnwrap(AccountDay("2026-03-08"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-07T06:35:12Z"))
        let moment = CaptureMoment(now: now, zone: zone)
        let plain = try moment.schedule(day, defaults: nil)
        XCTAssertEqual(plain.value, .object(["mode": .string("allDay"), "start": .string("2026-03-08"), "due": .null, "timeZone": .null]))
        XCTAssertEqual(plain.reminders, .array([]))
        let days = try moment.schedule(day, defaults: .object(["durationMinutes": .integer(2880), "allDayReminder": .integer(540)]))
        XCTAssertEqual(days.value["due"], .string("2026-03-09"))
        XCTAssertEqual(days.reminders.array?.first?["offsetMinutes"], .integer(480))
        let gap = try moment.schedule(day, defaults: .object(["durationMinutes": .integer(90), "timedReminder": .integer(-5)]))
        XCTAssertEqual(gap.value["mode"], .string("instant"))
        XCTAssertEqual(gap.value["start"], .string("2026-03-08T07:00:00Z"))
        XCTAssertEqual(gap.value["due"], .string("2026-03-08T08:30:00Z"))
        XCTAssertEqual(gap.reminders.array?.first?["offsetMinutes"], .integer(-5))
        let late = CaptureMoment(now: try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-08T04:59:59Z")), zone: zone)
        let timed = try late.schedule(day, defaults: .object(["durationMinutes": .integer(60)]))
        XCTAssertEqual(timed.value["start"], .string("2026-03-09T03:00:00Z"))
    }
}
