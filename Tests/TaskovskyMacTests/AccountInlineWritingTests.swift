import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func testInlineWritingCommandsUndoCancelAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .inlineWriting)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        let task = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "W-log" })
        XCTAssertEqual(task.key.id, "W-log")
        let plain = "Salinity signal"
        XCTAssertEqual(task.content, plain)
        let locked = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "W-locked" })
        XCTAssertFalse(locked.supportsWriting)
        let archived = try XCTUnwrap(owner.state.records.values.first { $0.key.id == "W-hidden" })
        XCTAssertFalse(owner.canEditTitle(archived))

        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let offline = SearchReplayTransport(origin: origin)
        let model = try await launch(offline)
        model.selection = task.key
        let presentation = AccountDetailPresentation()
        let writing = AccountWriting()
        let panel = AccountPanel(model: model, presentation: presentation, writing: writing, openLocal: {})
        let final = "::Salinity signal::"
        func input(in view: NSView) async throws -> AccountWritingTextView {
            presentation.show()
            for _ in 0..<100 {
                view.layoutSubtreeIfNeeded()
                if let text = writing.input, text.window === view.window { return text }
                try await Task.sleep(for: .milliseconds(10))
            }
            return try XCTUnwrap(writing.input)
        }
        func settle() async throws { try await Task.sleep(for: .milliseconds(25)) }
        try await render(panel, name: "inline-saved", widths: [1140]) { view, width in
            let editor = try await input(in: view)
            let window = try XCTUnwrap(view.window)
            XCTAssertTrue(window.makeFirstResponder(editor))
            let history = try XCTUnwrap(editor.undoManager)
            writing.toggle(task.key)
            try await settle()
            editor.selectAll(nil)
            let stale = editor.choices(slash: false, includeBold: false, overflow: [.code])
            editor.setSelectedRange(NSRange(location: 2, length: 1))
            stale.performActionForItem(at: 0)
            editor.isEditable = false
            editor.apply(.highlight)
            XCTAssertEqual(editor.string, plain)
            XCTAssertNil(model.detailDraft)
            editor.isEditable = true
            editor.selectAll(nil)
            try capture(view, name: "inline-selected", width: width)

            @MainActor func key(_ name: String, _ flags: NSEvent.ModifierFlags) throws {
                let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                    timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: name,
                    charactersIgnoringModifiers: name, isARepeat: false, keyCode: 0))
                XCTAssertTrue(editor.performKeyEquivalent(with: event))
            }
            let styles: [(MarkdownFormat, String, String)] = [
                (.bold, "**", "b"), (.italic, "*", "i"), (.underline, "~", "u"), (.strike, "~~", "x"),
                (.code, "`", "`"), (.highlight, "::", "y")
            ]
            for (format, mark, shortcut) in styles {
                editor.selectAll(nil)
                let styled = mark + plain + mark
                let range = NSRange(location: 0, length: styled.utf16.count)
                if format == .code {
                    let menu = editor.choices(slash: false, includeBold: false, overflow: [.underline, .strike, .code])
                    XCTAssertEqual(menu.items.map(\.title), ["Underline", "Strikethrough", "Code"])
                    menu.performActionForItem(at: 2)
                } else {
                    try key(shortcut, [.strike, .highlight].contains(format) ? [.command, .shift] : .command)
                }
                try await settle()
                XCTAssertEqual(editor.string, styled)
                XCTAssertEqual(editor.selectedRange(), range)
                XCTAssertTrue(window.firstResponder === editor)
                XCTAssertEqual(writing.activeStyles, [format])
                XCTAssertFalse(try XCTUnwrap(model.detailDraft).introducesStructure)
                let attributes = try XCTUnwrap(editor.textStorage?.attributes(at: 3, effectiveRange: nil))
                let font = try XCTUnwrap(attributes[.font] as? NSFont)
                switch format {
                case .italic: XCTAssertTrue(NSFontManager.shared.traits(of: font).contains(.italicFontMask))
                case .bold: XCTAssertTrue(NSFontManager.shared.traits(of: font).contains(.boldFontMask))
                case .code: XCTAssertTrue(font.isFixedPitch)
                case .highlight: XCTAssertNotNil(attributes[.backgroundColor])
                case .underline: XCTAssertNotNil(attributes[.underlineStyle])
                case .strike: XCTAssertNotNil(attributes[.strikethroughStyle])
                default: XCTFail()
                }
                if format == .highlight || format == .code {
                    try capture(view, name: format == .code ? "inline-code" : "inline-highlight", width: width)
                }
                history.undo()
                try await settle()
                XCTAssertEqual(editor.string, plain)
                XCTAssertEqual(editor.selectedRange(), NSRange(location: 0, length: plain.utf16.count))
                history.redo()
                try await settle()
                XCTAssertEqual(editor.string, styled)
                XCTAssertEqual(editor.selectedRange(), range)
                if format == .code { try key(shortcut, [.command, .option]) }
                else { editor.apply(format) }
                XCTAssertEqual(editor.string, plain)
                XCTAssertEqual(editor.selectedRange(), NSRange(location: 0, length: plain.utf16.count))
                try await settle()
            }
            editor.insertText("x", replacementRange: editor.selectedRange())
            XCTAssertEqual(editor.string, "x")
            editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            try await settle()
            XCTAssertEqual(editor.string, plain)
            XCTAssertNil(model.detailDraft)
            XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
            editor.selectAll(nil)
            editor.insertText("/", replacementRange: editor.selectedRange())
            let slash = editor.choices(slash: true, includeBold: true)
            slash.performActionForItem(at: slash.indexOfItem(withTitle: "Code"))
            XCTAssertEqual(editor.string, "``")
            XCTAssertEqual(editor.selectedRange(), NSRange(location: 1, length: 0))
            editor.insertText("probe", replacementRange: editor.selectedRange())
            XCTAssertEqual(editor.string, "`probe`")
            editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            try await settle()
            XCTAssertEqual(editor.string, plain)
            editor.selectAll(nil)
            let menu = try XCTUnwrap(editor.writingMenu(at: 1).item(withTitle: "Format")?.submenu)
            menu.performActionForItem(at: menu.indexOfItem(withTitle: "Highlight"))
            XCTAssertEqual(editor.string, final)
            try await Task.sleep(for: .milliseconds(950))
            try await waitForIdle(model)
            XCTAssertNil(model.detailDraft)
            XCTAssertEqual(model.workspace?.state.pending, [task.key])
            XCTAssertEqual(model.workspace?.state.records[task.key]?.content, final)
            history.undo()
            try await settle()
            XCTAssertEqual(editor.string, plain)
            history.redo()
            try await settle()
            XCTAssertEqual(editor.string, final)
            XCTAssertNil(model.detailDraft)
        }
        let next = SearchReplayTransport(origin: origin)
        let restored = try await launch(next)
        try await settleOfflineRefresh(restored, transport: next)
        XCTAssertEqual(restored.selection, task.key)
        let saved = try XCTUnwrap(restored.workspace?.state.records[task.key])
        XCTAssertTrue(saved.supportsDescriptionEdit)
        XCTAssertEqual(saved.content, final)
        let compact = AccountPanel(model: restored, presentation: presentation, writing: writing, openLocal: {})
        try await render(compact.environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "inline-compact", widths: [581, 400], dark: true) { view, _ in
            let editor = try await input(in: view)
            XCTAssertEqual(editor.string, final)
            XCTAssertFalse(try XCTUnwrap(editor.undoManager).canUndo)
            if writing.visible == nil { writing.toggle(task.key) }
            XCTAssertEqual(editor.choices(slash: false, includeBold: false, overflow: [.underline, .strike, .code])
                .items.map(\.title), ["Подчёркнутый", "Зачёркнутый", "Код"])
            try await settle()
            let window = try XCTUnwrap(view.window)
            XCTAssertTrue(window.makeFirstResponder(nil))
            let manager = try XCTUnwrap(editor.layoutManager)
            manager.ensureLayout(for: try XCTUnwrap(editor.textContainer))
            for offset in [0, 1, 17, 18] {
                let glyph = manager.glyphIndexForCharacter(at: offset)
                XCTAssertTrue(manager.propertyForGlyph(at: glyph).contains(.null))
            }
            let start = manager.glyphIndexForCharacter(at: 2)
            XCTAssertEqual(manager.location(forGlyphAt: start).x, 0, accuracy: 0.5)
            XCTAssertEqual(editor.string, final)
            try await settle()
        }
        await next.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let lost = await next.changes
        let replies = await next.replies
        XCTAssertEqual(replies.count, 1)
        let retry = SearchReplayTransport(origin: origin)
        await retry.connect(dropping: false)
        let synced = try await launch(retry)
        synced.syncNow()
        try await waitForIdle(synced)
        let replayed = await retry.changes
        XCTAssertFalse(lost.isEmpty)
        XCTAssertEqual(lost.last, replayed.first)
        XCTAssertTrue(synced.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(synced.workspace?.state.drafts, 0)
        XCTAssertEqual(synced.workspace?.state.records[task.key]?.content, final)
        synced.signOut()
        try await waitForIdle(synced)
        let (_, fresh, clean) = try await populatedAccount(layout: .inlineWriting)
        XCTAssertEqual(clean.state.records[task.key]?.content, final)
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
