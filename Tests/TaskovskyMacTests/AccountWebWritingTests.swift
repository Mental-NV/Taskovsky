import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func testWebWritingPointerFocusAndPadding() async throws {
        let draft = try XCTUnwrap(MarkdownLink.Draft("Tide log", selection: NSRange(location: 0, length: 8)))
        let form = AccountLinkForm(draft: draft, ru: false) { _ in XCTFail("Unexpected submission") }
        _ = NSApplication.shared
        let parent = NSWindow(contentRect: NSRect(x: 30, y: 30, width: 440, height: 470),
                              styleMask: [.titled], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        parent.orderBack(nil)
        let popup = NSPopover()
        popup.behavior = .transient
        popup.animates = false
        popup.contentViewController = form
        defer { popup.close(); parent.close() }
        popup.show(relativeTo: NSRect(x: 120, y: 175, width: 75, height: 17),
                   of: try XCTUnwrap(parent.contentView), preferredEdge: .maxY)
        let window = try XCTUnwrap(form.view.window)
        for _ in 0..<80 where form.address.currentEditor() == nil { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertNotNil(form.address.currentEditor())

        @MainActor func click(_ field: NSTextField, padding: Bool = false) async throws {
            let point = field.convert(NSPoint(x: padding ? -5 : field.bounds.midX, y: field.bounds.midY), to: nil)
            let container = try XCTUnwrap(window.contentView)
            let target = container.hitTest(try XCTUnwrap(container.superview).convert(point, from: nil))
            XCTAssertTrue(target === (padding ? field.superview : field))
            func event(_ type: NSEvent.EventType) throws -> NSEvent {
                try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            }
            // The cell tracks a press synchronously until mouse-up.
            if !padding { NSApplication.shared.postEvent(try event(.leftMouseUp), atStart: true) }
            window.sendEvent(try event(.leftMouseDown))
            try await Task.sleep(for: .milliseconds(40))
            let detail = "\(field.placeholderString ?? "") padding=\(padding)"
            XCTAssertNotNil(field.currentEditor(), detail)
            XCTAssertTrue(window.firstResponder === field.currentEditor(), detail)
            XCTAssertNotEqual(form.name.superview?.layer?.borderColor, form.address.superview?.layer?.borderColor, detail)
            form.view.effectiveAppearance.performAsCurrentDrawingAppearance {
                XCTAssertEqual(field.superview?.layer?.borderColor, NSColor.controlAccentColor.cgColor, detail)
            }
        }
        try await click(form.name)
        try await click(form.address)
        try await click(form.name, padding: true)
        try await click(form.address, padding: true)
    }

    func testWebWritingFocusValidationRemovalUndoAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .webWriting)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        let task = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "W-log" })
        XCTAssertEqual(task.key.id, "W-log")
        let prefix = "> Watch the gauge\r\n\r\n```\r\npressure = 42\r\n```\r\n\r\n---\r\n\r\n"
        let plain = prefix + "Tide log"
        let tide = prefix + "[Tide log](https://example.invalid/tide)"
        let buoy = prefix + "[Buoy data](<https://example.invalid/data(v1)>)"
        let final = prefix + "Buoy data"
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
        @MainActor func active(_ editor: AccountWritingTextView, name: Bool) async throws -> AccountLinkForm {
            let form = try XCTUnwrap(editor.links.form?.contentViewController as? AccountLinkForm)
            let field = name ? form.name : form.address
            for _ in 0..<80 where field.currentEditor() == nil { try await settle() }
            let selected = try XCTUnwrap(field.currentEditor()).selectedRange
            XCTAssertEqual(selected, NSRange(location: 0, length: field.stringValue.utf16.count))
            XCTAssertEqual(form.view.bounds.size, NSSize(width: 296, height: 212))
            return form
        }

        @MainActor func press(_ form: AccountLinkForm, _ id: String) async throws {
            let buttons = form.view.subviews.compactMap { $0 as? NSButton }
            let button = try XCTUnwrap(buttons.first { $0.accessibilityIdentifier() == id })
            button.performClick(nil)
            try await settle()
        }

        try await render(panel, name: "web-saved", widths: [1140]) { view, width in
            let editor = try await input(in: view)
            let window = try XCTUnwrap(view.window)
            window.orderBack(nil)
            XCTAssertTrue(window.makeFirstResponder(editor))
            let history = try XCTUnwrap(editor.undoManager)
            let selection = NSRange(location: prefix.utf16.count, length: 8)
            let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "k",
                charactersIgnoringModifiers: "k", isARepeat: false, keyCode: 40))
            @MainActor func save(_ expected: String) async throws {
                XCTAssertTrue(editor.string.utf8.elementsEqual(expected.utf8))
                XCTAssertTrue(window.firstResponder === editor)
                XCTAssertEqual(editor.selectedRange(), NSRange(location: expected.utf16.count, length: 0))
                model.saveDetail()
                try await waitForIdle(model)
                for _ in 0..<100 where !editor.canFormat { try await settle() }
                XCTAssertTrue(editor.canFormat)
                XCTAssertNil(model.detailDraft)
                XCTAssertEqual(model.workspace?.state.records[task.key]?.content, expected)
            }
            editor.setSelectedRange(selection)
            let menu = editor.writingMenu(at: selection.location)
            XCTAssertFalse(try XCTUnwrap(menu.item(withTitle: "Edit Link…")).isEnabled)
            let format = try XCTUnwrap(menu.item(withTitle: "Format")?.submenu)
            editor.setSelectedRange(NSRange(location: 0, length: 0))
            format.performActionForItem(at: try XCTUnwrap(format.items.firstIndex { $0.title == "Link" }))
            XCTAssertNil(editor.links.form)
            editor.isEditable = false
            editor.links.edit()
            XCTAssertNil(editor.links.form)
            editor.isEditable = true
            editor.setSelectedRange(selection)
            editor.insertText("/", replacementRange: selection)
            @MainActor func slash() async throws -> AccountLinkForm {
                let menu = editor.choices(slash: true, includeBold: true)
                menu.performActionForItem(at: try XCTUnwrap(menu.items.firstIndex { $0.title == "Link" }))
                let form = try await active(editor, name: true)
                XCTAssertEqual(form.name.stringValue, "")
                XCTAssertEqual(form.address.stringValue, "")
                return form
            }
            let first = try await slash()
            try await press(first, "CancelLink")
            XCTAssertEqual(editor.string, prefix + "/")
            XCTAssertEqual(editor.selectedRange(), NSRange(location: selection.location, length: 1))
            editor.moveToEndOfDocument(nil)
            let second = try await slash()
            second.address.stringValue = "mailto:qa@example.invalid"
            try await press(second, "SaveLink")
            XCTAssertEqual(editor.string, prefix + "[mailto:qa@example.invalid](mailto:qa@example.invalid)")
            history.undo()
            try await settle()
            XCTAssertEqual(editor.string, prefix + "/")
            editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            try await settle()
            XCTAssertEqual(editor.string, plain)
            XCTAssertNil(model.detailDraft)
            XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)

            editor.setSelectedRange(selection)
            let current = try XCTUnwrap(editor.writingMenu(at: selection.location).item(withTitle: "Format")?.submenu)
            current.performActionForItem(at: try XCTUnwrap(current.items.firstIndex { $0.title == "Link" }))
            let cancelled = try await active(editor, name: false)
            XCTAssertEqual(cancelled.name.stringValue, "Tide log")
            cancelled.address.stringValue = "https://example.invalid/tide"
            try await press(cancelled, "CancelLink")
            XCTAssertEqual(editor.selectedRange(), selection)
            XCTAssertTrue(editor.performKeyEquivalent(with: key))
            let insert = try await active(editor, name: false)
            try capture(insert.view, name: "web-add", width: width)
            try await press(cancelled, "SaveLink")
            XCTAssertTrue(editor.links.form?.contentViewController === insert)
            insert.address.stringValue = "invalid"
            try await press(insert, "SaveLink")
            XCTAssertFalse(insert.error.isHidden)
            XCTAssertNotNil(insert.address.currentEditor())
            XCTAssertEqual(editor.string, plain)
            XCTAssertNil(model.detailDraft)
            XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
            XCTAssertLessThanOrEqual(insert.error.frame.maxY, try XCTUnwrap(insert.address.superview).frame.minY)
            try capture(insert.view, name: "web-invalid", width: width)
            insert.address.stringValue = "https://example.invalid/tide"
            try await press(insert, "SaveLink")
            try await save(tide)

            XCTAssertTrue(editor.performKeyEquivalent(with: key))
            let discard = try await active(editor, name: true)
            XCTAssertEqual(discard.name.stringValue, "Tide log")
            XCTAssertEqual(discard.address.stringValue, "https://example.invalid/tide")
            discard.name.stringValue = "Discard this draft"
            try await press(discard, "CancelLink")
            XCTAssertNil(model.detailDraft)
            XCTAssertEqual(editor.string, tide)
            let context = editor.writingMenu(at: tide.utf16.count)
            context.performActionForItem(at: try XCTUnwrap(context.items.firstIndex { $0.title == "Edit Link…" }))
            let edit = try await active(editor, name: true)
            XCTAssertEqual(edit.name.stringValue, "Tide log")
            edit.name.stringValue = "Buoy data"
            edit.address.stringValue = "https://example.invalid/data(v1)"
            try await press(edit, "SaveLink")
            try await save(buoy)
            editor.links.edit()
            let remove = try await active(editor, name: true)
            try await press(remove, "RemoveLink")
            try await save(final)
            history.undo()
            try await settle()
            try await save(buoy)
            XCTAssertEqual(model.workspace?.state.pending, [task.key])
        }
        let next = SearchReplayTransport(origin: origin)
        let restored = try await launch(next)
        try await settleOfflineRefresh(restored, transport: next)
        XCTAssertEqual(restored.selection, task.key)
        let saved = try XCTUnwrap(restored.workspace?.state.records[task.key])
        XCTAssertTrue(saved.supportsWriting)
        XCTAssertFalse(saved.supportsDescriptionEdit)
        XCTAssertEqual(saved.content, buoy)
        let compact = AccountPanel(model: restored, presentation: presentation, writing: writing, openLocal: {})
        try await render(compact.environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "web-compact", widths: [581, 400], dark: true) { view, width in
            let editor = try await input(in: view)
            let window = try XCTUnwrap(view.window)
            window.orderBack(nil)
            XCTAssertFalse(try XCTUnwrap(editor.undoManager).canUndo)
            XCTAssertTrue(window.makeFirstResponder(editor))
            editor.moveToEndOfDocument(nil)
            editor.links.edit()
            let form = try await active(editor, name: true)
            XCTAssertEqual(form.name.stringValue, "Buoy data")
            XCTAssertEqual(form.address.stringValue, "https://example.invalid/data(v1)")
            try capture(form.view, name: "web-edit", width: width)
            if width == 581 {
                form.address.stringValue = "file:///tmp"
                try await press(form, "SaveLink")
                XCTAssertFalse(form.error.isHidden)
                XCTAssertNotNil(form.address.currentEditor())
                XCTAssertLessThanOrEqual(form.error.frame.maxY, try XCTUnwrap(form.address.superview).frame.minY)
                try capture(form.view, name: "web-error", width: width)
                editor.isEditable = false
                editor.links.validate()
                try await press(form, "RemoveLink")
                XCTAssertEqual(editor.string, buoy)
                XCTAssertNil(restored.detailDraft)
                editor.isEditable = true
            } else {
                try await press(form, "RemoveLink")
                XCTAssertEqual(editor.string, final)
                restored.saveDetail()
                try await waitForIdle(restored)
                XCTAssertEqual(restored.workspace?.state.records[task.key]?.content, final)
            }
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
        let (_, fresh, clean) = try await populatedAccount(layout: .webWriting)
        XCTAssertEqual(clean.state.records[task.key]?.content, final)
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
