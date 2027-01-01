import Foundation
import XCTest
@testable import TaskovskySync

final class MarkdownListTests: XCTestCase {
    private func apply(_ action: MarkdownFormat, _ text: String, range: NSRange? = nil,
                       file: StaticString = #filePath, line: UInt = #line) throws -> String {
        let edit = try XCTUnwrap(action.edit(text, selection: range ?? NSRange(location: 0, length: text.utf16.count)),
                                 file: file, line: line)
        let result = (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        XCTAssertNotNil(Range(edit.selection, in: result), file: file, line: line)
        return result
    }

    func testUnicodeListsAndClearOnlyWhenEveryMarkerMatches() throws {
        let text = "Gauge 🚲\r\nTide э\u{301}"
        let numbered = try apply(.numbered, text)
        XCTAssertEqual(numbered, "1. Gauge 🚲\r\n2. Tide э\u{301}")
        XCTAssertEqual(try apply(.numbered, numbered), text)
        XCTAssertEqual(try apply(.numbered, "1. A\n4. B"), "1. A\n2. B")
        let bullets = try apply(.bullet, numbered)
        XCTAssertEqual(bullets, "* Gauge 🚲\r\n* Tide э\u{301}")
        XCTAssertEqual(try apply(.bullet, bullets), text)
        let checks = try apply(.checklist, bullets)
        XCTAssertEqual(Array(checks.utf8), Array("- [ ] Gauge 🚲\r\n- [ ] Tide э\u{301}".utf8))
        XCTAssertEqual(try apply(.checklist, checks), text)
        XCTAssertEqual(try apply(.indent, checks), "    - [ ] Gauge 🚲\r\n    - [ ] Tide э\u{301}")
        XCTAssertEqual(try apply(.checklist, "* A\n  + B\n12. C"), "- [ ] A\n  - [ ] B\n- [ ] C")
        XCTAssertEqual(try apply(.numbered, "A\n\nB\n"), "1. A\n2. \n3. B\n")
    }

    func testMarkerSelectionAndTabExcludeUnselectedFollowingLine() throws {
        let range = NSRange(location: 0, length: 3)
        let source = "A\r\nB"
        XCTAssertEqual(try apply(.indent, source, range: range), "    A\r\nB")
        XCTAssertEqual(MarkdownFormat.indent.edit(source, selection: range)?.selection, NSRange(location: 4, length: 3))
        XCTAssertEqual(try apply(.numbered, source, range: range), "1. A\r\nB")
        XCTAssertEqual(MarkdownFormat.checklist.edit(source, selection: range)?.selection, NSRange(location: 6, length: 3))
        let slash = try XCTUnwrap(MarkdownFormat.checklist.edit("a\n/", selection: NSRange(location: 3, length: 0),
                                                                 removingSlash: true))
        XCTAssertEqual(slash.selection, NSRange(location: 8, length: 0))
        XCTAssertEqual(("a\n/" as NSString).replacingCharacters(in: slash.range, with: slash.replacement), "a\n- [ ] ")
    }

    func testCheckboxChangesOnlyTheStateCharacterAndRejectsStaleCoordinates() throws {
        let source = "🌊\r\n  + [X] э\u{301}\n* [ ] 🚲"
        let items = MarkdownListItem.items(in: source)
        XCTAssertEqual(items.map(\.kind), [.check(true), .check(false)])
        let first = try XCTUnwrap(items.first)
        XCTAssertEqual(first.marker, NSRange(location: 6, length: 6))
        XCTAssertEqual(first.body, NSRange(location: 12, length: 2))
        let caret = NSRange(location: source.utf16.count, length: 0)
        let edit = try XCTUnwrap(first.toggle(in: source, selection: caret))
        XCTAssertEqual(edit.range, NSRange(location: 9, length: 1))
        XCTAssertEqual(edit.selection, caret)
        let next = (source as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        XCTAssertEqual(Array(next.utf8), Array("🌊\r\n  + [ ] э\u{301}\n* [ ] 🚲".utf8))
        XCTAssertNil(first.toggle(in: next, selection: caret))
        XCTAssertNil(first.toggle(in: "X" + source, selection: caret))
        XCTAssertNil(first.toggle(in: source, selection: NSRange(location: NSNotFound, length: 0)))
        XCTAssertEqual(try apply(.toggleCheck, "- [x] a\n  + [x] b\n- [X] c\n4. d"),
                       "- [ ] a\n  - [x] b\n- [x] c\n- [x] d")
    }

    func testListSupportDoesNotUnlockOtherRichText() {
        for source in ["- [ ] a", "1. a\n2. b", "* c", "    - [x] first\n    - [x] second"] {
            XCTAssertTrue(PersonalTaskText.needsSpanEditor(source))
            XCTAssertFalse(MarkdownListItem.needsSpanEditor(source))
        }
        for source in ["* [task](attachment:abc)", "- [ ] a\n    code", "- [ ] [nested]", "1. <a>", "1. ~~~",
                       "* " + String(UnicodeScalar(96)) + "inline", "1) A", "- [y] invalid", "- [x]no space",
                       "- [ ] a\n[link](task://x)", "# H\n* " + "\\", "    code", "    [ ] x"] {
            XCTAssertTrue(MarkdownListItem.needsSpanEditor(source), source)
        }
    }
}
