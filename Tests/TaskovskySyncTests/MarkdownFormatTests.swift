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

    func testInlineStylesUseWholeSelectionsAndSingleMarkerRule() throws {
        let styles: [(MarkdownFormat, String)] = [
            (.bold, "**"), (.italic, "*"), (.underline, "~"), (.strike, "~~"), (.highlight, "::"), (.code, "`")
        ]
        for (format, mark) in styles {
            let original = "э\u{301} 🚲"
            let styled = mark + original + mark
            let count = styled.utf16.count
            try check(format, "x \(original)\r\ny", 2, 5, "x \(styled)\r\ny", 2, count)
            try check(format, styled, 0, count, original, 0, 5)
            try check(format, "/a_Б2!", 1, 0, mark + "a_Б2" + mark + "!", 0, 4 + mark.count * 2, slash: true)
            try check(format, "a.", 1, 0, "a" + mark + mark + ".", 1 + mark.count, 0)
            XCTAssertNil(format.edit(original, selection: .init(location: 0, length: 1)))
            XCTAssertNil(format.edit(original, selection: .init(location: 4, length: 0)))
            XCTAssertNil(format.edit(original, selection: .init(location: 0, length: .max)))
        }
        try check(.italic, "**bold**", 3, 0, "***bold***", 0, 10)
        try check(.italic, "***bold***", 3, 0, "**bold**", 0, 8)
        try check(.underline, "~~s~~", 0, 5, "~~~s~~~", 0, 7)
        try check(.underline, "~~~s~~~", 0, 7, "~~s~~", 0, 5)
        try check(.underline, "~abc~", 2, 0, "~~abc~~", 1, 5)
        try check(.highlight, "a\r\nb", 0, 4, "::a\r\nb::", 0, 8)
        try check(.code, "/", 1, 0, "``", 1, 0, slash: true)
    }

    func testInlineSpansAndUnsupportedRemainders() {
        let source = "🚲 ***signal*** ~depth~ ~~done~~ ::mark:: `::literal::`"
        let spans = MarkdownInline.spans(in: source)
        XCTAssertEqual(spans.map(\.format), [.italic, .bold, .underline, .strike, .highlight, .code])
        XCTAssertEqual(spans.map { (source as NSString).substring(with: $0.range) },
                       ["***signal***", "**signal**", "~depth~", "~~done~~", "::mark::", "`::literal::`"])
        for span in spans {
            XCTAssertEqual((source as NSString).substring(with: span.opening), span.format.delimiter)
            XCTAssertEqual((source as NSString).substring(with: span.closing), span.format.delimiter)
        }
        for invalid in [":: a::", "~x ~", "::x\nz::", "\\~literal\\~", ":::a:::", "```x```", "~~~", "* item"] {
            XCTAssertTrue(MarkdownInline.spans(in: invalid).isEmpty, invalid)
        }
        for valid in [source, "***text***", "~~~text~~~", "``", "- [ ] `x`", "# `x`", "`::literal::`"] {
            XCTAssertFalse(MarkdownListItem.needsSpanEditor(valid), valid)
        }
        for invalid in ["`broken", "```x```", "``a``", "~~~\ntext\n~~~", "***", "`one\ntwo`",
                        "`attachment:file`", "`<b>`", "`[nested]`", "***<i>***", "~~~attachment:file~~~"] {
            XCTAssertTrue(MarkdownListItem.needsSpanEditor(invalid), invalid)
        }
        XCTAssertTrue(PersonalTaskText.needsSpanEditor("`x`", allowHeadings: true))
    }
}
