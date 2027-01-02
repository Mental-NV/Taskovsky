import Foundation
import XCTest
@testable import TaskovskySync

final class MarkdownLinkTests: XCTestCase {
    let url = "https://example.invalid/webapp/#p/inbox/tasks/alpha"
    let linkName = "Тихий [🚲] e\u{301}\\"

    func testInlinePreviewAndInertCode() throws {
        let source = "~depth~ and `::literal::` and ***word***"
        let all = NSRange(location: 0, length: source.utf16.count)
        XCTAssertEqual(MarkdownLink.Draft(source, selection: all)?.label, "depth and ::literal:: and word")
        let code = "`[label](\(url))`"
        XCTAssertTrue(MarkdownLink.spans(in: code).isEmpty)
        XCTAssertNil(MarkdownLink.address(in: code, at: 14))
        XCTAssertNil(MarkdownLink.address(in: "`" + url + "`", at: 4))
        XCTAssertEqual(MarkdownLink.address(in: url + " `sample`", at: 4), url)
    }

    func testInlineLabelEscapesAndSpanBoundaries() throws {
        let before = "F🌲\r\n"
        let named = MarkdownLink.formatted(label: linkName, address: url + "(2)")
        XCTAssertEqual(named, "[Тихий \\[🚲\\] e\u{301}\\\\](<" + url + "(2)>)")
        let text = before + named + " next"
        let range = (text as NSString).range(of: named)
        let span = try XCTUnwrap(MarkdownLink.spans(in: text).first)
        XCTAssertEqual(span.range, range)
        XCTAssertEqual(span.address, url + "(2)")
        XCTAssertTrue(span.label.utf8.elementsEqual(linkName.utf8))
        XCTAssertFalse(MarkdownListItem.needsSpanEditor(text))
        for selection in [range, NSRange(location: NSMaxRange(range), length: 0), span.labelRange] {
            let draft = try XCTUnwrap(MarkdownLink.Draft(text, selection: selection))
            XCTAssertEqual(draft.link, span)
            let edit = try XCTUnwrap(draft.edit(in: text, label: "Beacon instructions", address: nil))
            XCTAssertEqual(edit.range, range)
            XCTAssertEqual(edit.replacement, "Beacon instructions")
            XCTAssertEqual(edit.selection, NSRange(location: range.location + edit.replacement.utf16.count, length: 0))
            XCTAssertNil(draft.edit(in: text.precomposedStringWithCanonicalMapping, label: "Lost", address: url))
            XCTAssertEqual(draft.edit(in: text, label: "  ", address: " " + url + "\n")?.replacement, "[" + url + "](" + url + ")")
        }
        let extended = NSRange(location: range.location, length: range.length + 1)
        XCTAssertNil(MarkdownLink.Draft(text, selection: extended)?.link)
        XCTAssertNil(MarkdownLink.Draft(text, selection: NSRange(location: 2, length: 1)))
        XCTAssertNil(MarkdownLink.Draft(text, selection: NSRange(location: Int.max, length: 10)))
        XCTAssertNil(MarkdownLink.Draft("e\u{301}", selection: NSRange(location: 1, length: 1)))
        XCTAssertNil(MarkdownLink.Query("[[🚲", selection: NSRange(location: 3, length: 0)))
        XCTAssertEqual(MarkdownLink.address(in: text, at: range.location), span.address)
        XCTAssertEqual(MarkdownLink.address(in: url, at: url.utf16.count), url)
        XCTAssertNil(MarkdownLink.address(in: text, at: -1))
    }

    func testSlashIsAReplacementRangeAndNeverALabel() throws {
        let text = "🚲\r\n/ tail"
        let draft = try XCTUnwrap(MarkdownLink.Draft(text, selection: NSRange(location: 5, length: 0), replacingSlash: true))
        XCTAssertEqual(draft.selection, NSRange(location: 4, length: 1))
        XCTAssertEqual(draft.label, "")
        XCTAssertNil(draft.link)
        XCTAssertNil(draft.edit(in: text, label: "x", address: nil))
        let result = try XCTUnwrap(draft.edit(in: text, label: "  ", address: " mailto:qa@example.invalid "))
        XCTAssertEqual(result.range, draft.selection)
        XCTAssertEqual(result.replacement, "[mailto:qa@example.invalid](mailto:qa@example.invalid)")
        for invalid in ["", "http:/", "Tide/", "//", "/ ", "🚲"] {
            let caret = NSRange(location: invalid.utf16.count, length: 0)
            XCTAssertNil(MarkdownLink.Draft(invalid, selection: caret, replacingSlash: true), invalid)
        }
        XCTAssertNil(MarkdownLink.Draft(text, selection: draft.selection, replacingSlash: true))
    }

    func testLinkLabelFromSelectedBlocks() throws {
        let text = "> Watch the **gauge**\r\n\r\n```\r\n::literal::\r\n```\r\n\r\n---\r\n\r\n1. Tide log"
        let all = NSRange(location: 0, length: text.utf16.count)
        let draft = try XCTUnwrap(MarkdownLink.Draft(text, selection: all))
        XCTAssertEqual(draft.label, "Watch the gauge ::literal:: Tide log")
        let saved = try XCTUnwrap(draft.edit(in: text, label: draft.label, address: "https://example.invalid/data(v1)"))
        XCTAssertEqual(saved.range, all)
        let edit = try XCTUnwrap(MarkdownLink.Draft(saved.replacement, selection: saved.selection))
        XCTAssertEqual(edit.link?.address, "https://example.invalid/data(v1)")
        XCTAssertEqual(edit.edit(in: saved.replacement, label: "New label", address: nil)?.replacement, "New label")
    }

    func testUnfinishedQueryAndProtectedContent() throws {
        let text = "See 🚲\r\n[[moor"
        let end = NSRange(location: text.utf16.count, length: 0)
        let query = try XCTUnwrap(MarkdownLink.Query(text, selection: end))
        XCTAssertEqual(query.words, "moor")
        XCTAssertEqual(query.range.length, 6)
        let edit = try XCTUnwrap(query.accepting("🚲", in: text, selection: end))
        XCTAssertEqual(edit.selection, NSRange(location: end.location - 4, length: 0))
        XCTAssertNil(query.accepting("wrong", in: "See 🚲\r\n[[moon", selection: end))
        XCTAssertNil(query.accepting("wrong", in: text, selection: NSRange(location: end.location - 1, length: 0)))
        for input in ["a[[moon", "[[a day", "【[", "hello"] {
            XCTAssertNil(MarkdownLink.Query(input, selection: NSRange(location: input.utf16.count, length: 0)))
        }
        XCTAssertEqual(MarkdownLink.Query("【【雪", selection: NSRange(location: 3, length: 0))?.words, "雪")
        let ok = "- [x] [alpha](" + url + ")\r\n" + text
        XCTAssertFalse(MarkdownListItem.needsSpanEditor(ok))
        for unsupported in [" [file](attachment:id)", " ![map](" + url + ")", " [rel](../x)", " [a](broken", " <b>",
                            " [[a](../x)", " [x][ref]", " [code`](" + url + ")", "\n    code", " `x", " ```x```"] {
            XCTAssertTrue(MarkdownListItem.needsSpanEditor(ok + unsupported), unsupported)
        }
        XCTAssertFalse(MarkdownListItem.needsSpanEditor(ok + " `x`"))
        let draft = try XCTUnwrap(MarkdownLink.Draft("**Beacon**", selection: NSRange(location: 0, length: 10)))
        XCTAssertEqual(draft.label, "Beacon")
        for invalid in ["", "https:", "mailto:", "file:///tmp", "task://x", "x", url + " a", url + "<", url + "\\"] {
            XCTAssertNil(draft.edit(in: draft.original, label: "Beacon", address: invalid), invalid)
        }
        XCTAssertTrue(MarkdownLink.validAddress("mailto:qa@example.invalid"))
    }
}

extension CaptureReferenceTests {
    func testLinkFollowsIdentityAndKeepsSearchAndAccountScope() throws {
        let owner = try workspace()
        let index = AccountSearch(owner)
        let item = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "A-Inbox" })
        let url = try XCTUnwrap(owner.taskAddress(item))
        let moved = url.replacingOccurrences(of: "inbox", with: "previous")
        XCTAssertEqual(owner.taskLinkTarget(moved)?.key, item.key)
        XCTAssertEqual(owner.taskLinkTarget(url.replacingOccurrences(of: "A-", with: "%41-"))?.key, item.key)
        XCTAssertNil(try workspace().taskLink(for: item.key))
        XCTAssertNil(owner.taskLinkTarget(url.replacingOccurrences(of: "A-Inbox", with: "A-trash")))
        XCTAssertEqual(owner.taskLinkTarget(url.replacingOccurrences(of: "A-Inbox", with: "A-completed"))?.key.id, "A-completed")
        for invalid in [url + "/other", url.replacingOccurrences(of: "/webapp", with: "//webapp"),
                        url.replacingOccurrences(of: "capture.", with: "user@capture."),
                        url.replacingOccurrences(of: "/#", with: "/?q=1#"),
                        url.replacingOccurrences(of: "capture.", with: "wrong.")] {
            XCTAssertNil(owner.taskLinkID(invalid), invalid)
        }
        let choices = index.taskLinkSuggestions("")
        XCTAssertTrue(index.taskLinkSuggestions("uRVeY").contains { $0.id == item.key })
        XCTAssertFalse(choices.contains { $0.id.id == "A-trash" })
        XCTAssertTrue(choices.contains { $0.id.id == "A-completed" })
        XCTAssertEqual(choices.map(\.record.isClosed), choices.map(\.record.isClosed).sorted { !$0 && $1 })
        XCTAssertEqual(owner.taskLink(for: item.key), "[Survey route](" + url + ")")
    }
}
