import Foundation
import XCTest
@testable import TaskovskySync

final class CaptureReferenceTests: XCTestCase {
    private func workspace() throws -> AccountWorkspace {
        let owner = try ProfileID(origin: ServerOrigin("https://capture.example.invalid"), account: UUID())
        let contract = try Contract.load(3)
        let images = try XCTUnwrap(WireValue.parse(fixture("populated"))["entities"]?.array)
        let records = try images.map { try AccountRecord(image: $0, profile: owner, contract: contract) }
        let state = ReplicaSnapshot(generation: "qa", sequence: 48, schema: 3, paused: false,
                                    records: Dictionary(uniqueKeysWithValues: records.map { ($0.key, $0) }),
                                    pending: [], drafts: 0)
        return AccountWorkspace(session: UUID(), profile: owner, email: "qa@example.invalid", inbox: "Inbox_A",
                                state: state, profileDirectory: FileManager.default.temporaryDirectory)
    }

    func testListAndNestedTagChoicesKeepIDsAndReplaceOnlyTheList() throws {
        let w = try workspace()
        func menu(_ draft: CaptureDraft, ru: Bool = false) -> CaptureDraft.Menu? {
            draft.menu(selection: NSRange(location: draft.text.utf16.count, length: 0), schema: 3, russian: ru, workspace: w)
        }
        func choose(_ draft: CaptureDraft, ru: Bool = false) throws -> CaptureDraft {
            let options = try XCTUnwrap(menu(draft, ru: ru))
            return try XCTUnwrap(draft.accept(try XCTUnwrap(options.choices.first), from: options)).draft
        }
        let slash = try choose(CaptureDraft("🌲 /Li"))
        XCTAssertEqual(slash.text, "🌲 ~")
        let list = try choose(slash.changingText(to: slash.text + "Obser"))
        XCTAssertEqual(list.text, "🌲 ~Observations ")
        XCTAssertNil(menu(CaptureDraft("Entry ^Previous")))
        XCTAssertNil(menu(CaptureDraft("http://x/#p/Inbox_A/tasks/id")))
        let spring = try choose(list.changingText(to: list.text + "＃Spr"))
        XCTAssertEqual(spring.text, "🌲 ~Observations ＃Spring ")
        XCTAssertNil(menu(spring.changingText(to: spring.text + "#SPRING")))
        let two = try choose(spring.changingText(to: spring.text + "#Travel"))
        let changed = try choose(two.changingText(to: two.text + "report ^Som"))
        XCTAssertEqual(changed.text, "🌲 ＃Spring #Travel report ^Someday ")
        XCTAssertEqual(changed.title, "🌲 report")
        XCTAssertEqual(changed.references.map { $0.key.id }, ["A-childTag", "A-tag", "A-empty"])
        let edit = changed.changingText(to: changed.text.replacingOccurrences(of: "Spring", with: "Sprout"))
        XCTAssertEqual(edit.title, "🌲 ＃Sprout report")
        XCTAssertEqual(edit.references.map { $0.key.id }, ["A-tag", "A-empty"])
        let ru = try choose(CaptureDraft("План /Спи"), ru: true)
        XCTAssertEqual(ru.text, "План ~")
        XCTAssertEqual(try choose(ru.changingText(to: "План ~Вхо"), ru: true).text, "План ~Входящие ")
        XCTAssertEqual(try choose(CaptureDraft("План 、Мет"), ru: true).text, "План #")
        let unresolved = CaptureDraft("Keep [[Watch and #unmatched")
        let options = try XCTUnwrap(menu(unresolved))
        XCTAssertEqual(options.choices, [.createTag("unmatched")])
        XCTAssertNil(unresolved.accept(.createTag("unmatched"), from: options))
        XCTAssertEqual(unresolved.title, unresolved.text)
        XCTAssertTrue(unresolved.references.isEmpty)
    }

    func testStandaloneChoicesLeaveUnrelatedTokensAndTextUntouched() throws {
        let w = try workspace()
        func menu(_ draft: CaptureDraft, note: Bool = false) -> CaptureDraft.Menu? {
            draft.menu(selection: NSRange(location: draft.text.utf16.count, length: 0), schema: 3,
                       russian: false, workspace: w, allowNewTag: false, noteDestination: note)
        }
        func choose(_ draft: CaptureDraft) throws -> CaptureDraft {
            let options = try XCTUnwrap(menu(draft))
            return try XCTUnwrap(draft.accept(try XCTUnwrap(options.choices.first), from: options)).draft
        }
        XCTAssertNil(menu(CaptureDraft("Keep #unmatched")))
        XCTAssertNil(menu(CaptureDraft("Keep /Pri"), note: true))
        XCTAssertEqual(menu(CaptureDraft("Keep !Hi"), note: true)?.choices, [.priority(.high)])
        let list = try choose(CaptureDraft("🌲 !High literal ^Som"))
        let tagged = try choose(list.changingText(to: list.text + "#Spr"))
        let urgent = try choose(tagged.changingText(to: tagged.text + "!Hi"))
        let withoutList = urgent.removingReference(try XCTUnwrap(list.references.first).key)
        XCTAssertEqual(withoutList.references.map { $0.key.id }, ["A-childTag"])
        XCTAssertEqual(withoutList.priority, .high)
        let plain = withoutList.removingPriority()
        XCTAssertNil(plain.priority)
        XCTAssertEqual(plain.text, "🌲 !High literal #Spring ")
        XCTAssertEqual(plain.title, "🌲 !High literal")
        XCTAssertEqual(plain.references, withoutList.references)
    }

    func testTagNameLimitsAndNoTagCreationFromLiteralText() {
        for name in ["", " ", "two words", "a#b", "a:b", "a*b", "a/b", "a\\b", "abc\t", "a?", "a<b", "a>b",
                     "a|b", "a\"b", String(repeating: "🌲", count: 32) + "a"] {
            XCTAssertFalse(CaptureReference.validNewTag(name), name)
        }
        XCTAssertTrue(CaptureReference.validNewTag(String(repeating: "🌲", count: 32)))
        XCTAssertTrue(CaptureReference.validNewTag("осмотр"))
        XCTAssertEqual(CaptureDraft("Check #spring ^Someday").title, "Check #spring ^Someday")
    }

    func testOnlySingleSameServerTaskAddressesAreConvertedAndLabelsAreEscaped() throws {
        let w = try workspace()
        let inbox = try XCTUnwrap(w.inboxTasks.first { $0.key.id == "A-Inbox" })
        let address = try XCTUnwrap(w.taskAddress(inbox))
        XCTAssertEqual(address, "https://capture.example.invalid/webapp/#p/inbox/tasks/A-Inbox")
        XCTAssertEqual(w.pastedCaptureLink("  " + address + "  ", russian: false), "[Survey route](" + address + ")")
        XCTAssertEqual(w.pastedCaptureLink(address + " [label]\\", russian: false), "[\\[label\\]\\\\](" + address + ")")
        let unknown = address + "(2)"
        XCTAssertEqual(w.pastedCaptureLink(unknown, russian: true), "[Моя задача](<" + unknown + ">)")
        let other = try workspace()
        XCTAssertNil(other.taskAddress(inbox))
        let item = try XCTUnwrap(w.state.records.values.first { $0.key.id == "A-range" })
        XCTAssertTrue(try XCTUnwrap(w.taskAddress(item)).hasSuffix("/#p/A-line/tasks/A-range"))
        for value in [address + "\r", address + "\nnext", "[text](" + address + ")", address + "/more",
                      address.replacingOccurrences(of: "#p/", with: "?token=1#p/"),
                      address.replacingOccurrences(of: "webapp", with: "other"),
                      address.replacingOccurrences(of: "inbox", with: ""),
                      address.replacingOccurrences(of: "capture.", with: "user@capture."),
                      address.replacingOccurrences(of: "invalid/", with: "invalid:4433/"),
                      address.replacingOccurrences(of: "capture.", with: "another.")] {
            XCTAssertNil(w.pastedCaptureLink(value, russian: false), value)
        }
    }
}
