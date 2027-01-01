import Foundation
import XCTest
@testable import TaskovskySync

final class MarkdownBlockTests: XCTestCase {
    private func check(_ format: MarkdownFormat, _ text: String, _ position: Int, _ length: Int,
                       _ result: String, _ caret: Int, _ selected: Int = 0, slash: Bool = false,
                       line: UInt = #line) throws {
        let range = NSRange(location: position, length: length)
        let edit = try XCTUnwrap(format.edit(text, selection: range, removingSlash: slash), line: line)
        let changed = (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        XCTAssertEqual(Array(changed.utf8), Array(result.utf8), line: line)
        XCTAssertEqual(edit.selection, NSRange(location: caret, length: selected), line: line)
        XCTAssertFalse(MarkdownListItem.needsSpanEditor(result), line: line)
    }

    func testQuoteTogglesOnlyMatchingLinePrefixes() throws {
        try check(.quote, "Watch the gauge", 0, 0, "> Watch the gauge", 2)
        try check(.quote, "  * 🚲\r\n> b\n# c", 0, 11, "  > 🚲\r\n> b\n# c", 0, 11)
        try check(.quote, "> 🚲\r\n> b", 2, 7, "🚲\r\nb", 0, 5)
        try check(.quote, "one\n/", 5, 0, "one\n> ", 6, slash: true)
    }

    func testCodeChoosesLongerFenceAndSelectsVerbatimBody() throws {
        try check(.codeBlock, "X", 1, 0, "X\r\n\r\n```\r\n\r\n```\r\n\r\n", 10)
        try check(.codeBlock, "/", 1, 0, "```\r\n\r\n```\r\n\r\n", 5, slash: true)
        let body = "🚲 e\u{301}\n```\n```` test"
        try check(.codeBlock, body, 0, body.utf16.count, "`````\n" + body + "\n`````\n\n", 6, body.utf16.count)
        for n in ["\n", "\r", "\r\n"] {
            let prefix = "Before" + n + n, suffix = n + n + "After"
            let result = prefix + "```" + n + "x" + n + "```" + suffix
            try check(.codeBlock, "Before" + n + "x" + n + "After", 6 + n.utf16.count, 1,
                      result, prefix.utf16.count + 3 + n.utf16.count, 1)
        }
    }

    func testRuleAfterSelectionCountsOnlyMissingDelimiters() throws {
        try check(.horizontalLine, "a🚲b", 1, 2, "a🚲\r\n\r\n---\r\n\r\nb", 14)
        try check(.horizontalLine, "x\ny", 2, 1, "x\ny\n\n---\n\n", 10)
        try check(.horizontalLine, "x\r\ny\nz", 3, 0, "x\r\n\n---\n\ny\nz", 9)
        try check(.horizontalLine, "x\n\n\n\ny", 3, 0, "x\n\n---\n\ny", 6)
        try check(.horizontalLine, "/\na", 1, 0, "---\n\na", 4, slash: true)
        try check(.horizontalLine, "", 0, 0, "---\r\n\r\n", 7)
    }

    func testCodeDisablesMarkerInterpretationAndNavigation() throws {
        let code = "```\n- [x] a\n# b\n> c\n---\n**x** `y` [z](https://example.org) [[id\n```"
        let text = code + "\n\n- [ ] outside\n> **quote**\n\n---"
        XCTAssertFalse(MarkdownListItem.needsSpanEditor(text))
        XCTAssertTrue(PersonalTaskText.needsSpanEditor(text))
        XCTAssertEqual(MarkdownBlock.blocks(in: text).map(\.kind), [.code, .quote, .rule])
        XCTAssertEqual(MarkdownInline.spans(in: text).map(\.format), [.bold])
        XCTAssertEqual(MarkdownListItem.items(in: text).map(\.kind), [.check(false)])
        XCTAssertTrue(MarkdownLink.spans(in: text).isEmpty)
        XCTAssertNil(MarkdownLink.address(in: text, at: (text as NSString).range(of: "example").location))
        let query = NSRange(location: NSMaxRange((text as NSString).range(of: "[[id")), length: 0)
        XCTAssertNil(MarkdownLink.Query(text, selection: query))
    }

    func testProtectedRemainderAndInvalidSelection() {
        for value in ["```\na", "```swift\nx\n```", "```\nx\n````", "~~~\na\n~~~", "> <b>x</b>",
                      ">> a", "> [broken", "---x", "x\n---", "```\nattachment:a\n```", "```\nx\n```\n<other>"] {
            XCTAssertTrue(MarkdownListItem.needsSpanEditor(value), value)
        }
        for style in [MarkdownFormat.quote, .codeBlock, .horizontalLine] {
            for offset in [-1, 1, 3, 5, NSNotFound] {
                XCTAssertNil(style.edit("🚲e\u{301}", selection: NSRange(location: offset, length: 0)))
            }
            XCTAssertNil(style.edit("x/", selection: NSRange(location: 2, length: 0), removingSlash: true))
        }
    }
}
