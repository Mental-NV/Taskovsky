import Foundation
import XCTest
@testable import TaskovskySync

final class MarkdownFormatTests: XCTestCase {
    private func check(_ command: MarkdownFormat, _ source: String, _ start: Int, _ count: Int,
                       _ expected: String, _ caret: Int, _ length: Int, slash: Bool = false,
                       file: StaticString = #filePath, line: UInt = #line) throws {
        let change = try XCTUnwrap(command.edit(source, selection: NSRange(location: start, length: count),
                                                removingSlash: slash), file: file, line: line)
        let actual = (source as NSString).replacingCharacters(in: change.range, with: change.replacement)
        XCTAssertEqual(Array(actual.utf8), Array(expected.utf8), file: file, line: line)
        XCTAssertEqual(change.selection, NSRange(location: caret, length: length), file: file, line: line)
        XCTAssertNotNil(Range(change.selection, in: actual), file: file, line: line)
    }

    func testBoldSelectionCaretAndWord() throws {
        try check(.bold, "Logbook", 0, 7, "**Logbook**", 0, 11)
        try check(.bold, "**Logbook**", 2, 0, "Logbook", 0, 7)
        try check(.bold, "a_Б2!", 2, 0, "**a_Б2**!", 0, 8)
        try check(.bold, "end.", 3, 0, "end****.", 5, 0)
        try check(.bold, "", 0, 0, "****", 2, 0)
        try check(.bold, "🌱 e\u{301}\r\nx", 3, 2, "🌱 **e\u{301}**\r\nx", 3, 6)
        try check(.bold, "*****", 0, 5, "*", 0, 1)
    }

    func testSlashRequiresWhitespaceAndIsRemovedInSingleReplacement() throws {
        try check(.heading(2), "**Logbook**\n/", 13, 0, "**Logbook**\n## ", 15, 0, slash: true)
        try check(.heading(2), "/", 1, 0, "## ", 3, 0, slash: true)
        try check(.heading(3), "🌱\r\n### text /more", 14, 0, "🌱\r\ntext more", 9, 0, slash: true)
        try check(.bold, "A /word!", 3, 0, "A **word**!", 2, 8, slash: true)
        try check(.bold, "A /", 3, 0, "A ****", 4, 0, slash: true)
        let point = NSRange(location: 2, length: 0)
        for bad in ["a/", "aa", "/", "💡/", "x"] {
            XCTAssertNil(MarkdownFormat.heading(2).edit(bad, selection: point, removingSlash: true))
        }
    }

    func testHeadingReplacesPrefixAndPreservesLineEndingsAndSelection() throws {
        try check(.heading(2), "First\r\nNext", 0, 7, "## First\r\nNext", 3, 7)
        try check(.heading(2), "## First\r\n## Next", 3, 14, "First\r\nNext", 0, 11)
        try check(.heading(1), "  ## A\n* B\n12. C", 1, 14, "  # A\n# B\n# C", 1, 11)
        try check(.heading(6), "## End", 1, 0, "###### End", 7, 0)
        try check(.heading(1), "a\n", 2, 0, "a\n# ", 4, 0)
        try check(.heading(1), "a\n\nc", 2, 0, "a\n# \nc", 4, 0)
    }

    func testMalformedOffsetsAndUnsupportedHeadingsStayProtected() {
        for range in [NSRange(location: NSNotFound, length: 1), NSRange(location: 1, length: .max),
                      NSRange(location: 1, length: 0), NSRange(location: 2, length: 1)] {
            XCTAssertNil(MarkdownFormat.bold.edit("🌱e\u{301}", selection: range))
        }
        for level in [0, 7] { XCTAssertNil(MarkdownFormat.heading(level).edit("", selection: .init())) }
        XCTAssertFalse(PersonalTaskText.needsSpanEditor("**Logbook**\r\n## Readings", allowHeadings: true))
        for body in ["   # Heading", "## [link](./x)", "#No space", "## Header\n- [ ] test",
                     "####### Header", "\t# title", "# \u{60}code\u{60}", "## Heading\n~~~"] {
            XCTAssertTrue(PersonalTaskText.needsSpanEditor(body, allowHeadings: true))
        }
        XCTAssertTrue(PersonalTaskText.needsSpanEditor("## Readings"))
    }
}
