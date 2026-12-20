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
}
