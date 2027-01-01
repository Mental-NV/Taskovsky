import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    func testWritingListSelectionPlainPasteChecksUndoAndReplay() async throws {
        let (root, _, owner) = try await populatedAccount(layout: .listWriting)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        let task = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "W-log" })
        XCTAssertEqual(task.key.id, "W-log")
        XCTAssertEqual(task.content, "Salinity signal")
        let survey = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "W-survey" })
        let pasted = try XCTUnwrap(owner.inboxTasks.first { $0.key.id == "W-source" }?.content)
        XCTAssertTrue(survey.supportsWriting)
        XCTAssertFalse(survey.supportsDescriptionEdit)

        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        let offline = SearchReplayTransport(origin: origin)
        let model = try await launch(offline)
        model.selection = survey.key
        let presentation = AccountDetailPresentation()
        let writing = AccountWriting()
        let panel = AccountPanel(model: model, presentation: presentation, writing: writing, openLocal: {})
        let final = "- [x] Gauge 🚲\n- [x] Tide э\u{301}"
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
        func checks(_ view: AccountWritingTextView) -> [NSButton] {
            view.layoutSubtreeIfNeeded()
            return view.subviews.compactMap { $0 as? NSButton }.sorted { $0.tag < $1.tag }
        }
        try await render(panel, name: "list-survey", widths: [1140]) { view, _ in
            let editor = try await input(in: view)
            XCTAssertTrue(view.window?.makeFirstResponder(editor) == true)
            editor.selectAll(nil)
            try await settle()
            let buttons = checks(editor)
            XCTAssertEqual(buttons.map(\.state), [.on, .off])
            let exposed = try XCTUnwrap(editor.enclosingScrollView?.accessibilityChildren())
            XCTAssertEqual(exposed.compactMap { $0 as? NSButton }.filter { buttons.contains($0) }, buttons)
            XCTAssertEqual(buttons.map(\.tag), [17, 43])
            XCTAssertNil(model.detailDraft)
            let first = try XCTUnwrap(buttons.first)
            editor.isEditable = false
            first.performClick(nil)
            XCTAssertEqual(editor.string, survey.content)
            editor.isEditable = true
            first.performClick(nil)
            XCTAssertEqual(editor.string, "Check both posts\n- [ ] Inspect the mooring\n- [ ] Check the tide")
            editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            try await settle()
            XCTAssertNil(model.detailDraft)
            XCTAssertEqual(editor.string, survey.content)
            XCTAssertFalse(try XCTUnwrap(editor.undoManager).canUndo)
            editor.selectAll(nil)
            let link = "- [x] [keep](attachment:abc)"
            editor.insertText(link, replacementRange: editor.selectedRange())
            XCTAssertTrue(try XCTUnwrap(model.detailDraft).introducesStructure)
            editor.apply(.toggleCheck)
            XCTAssertEqual(editor.string, link)
            editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
            XCTAssertEqual(editor.string, survey.content)
            editor.selectAll(nil)
        }
        model.selection = task.key
        try await render(panel, name: "list-writing", widths: [1140]) { view, width in
            let editor = try await input(in: view)
            XCTAssertTrue(view.window?.makeFirstResponder(editor) == true)
            XCTAssertEqual(editor.string, task.content)
            let history = try XCTUnwrap(editor.undoManager)
            let pasteboard = NSPasteboard.withUniqueName()
            defer { pasteboard.releaseGlobally() }
            pasteboard.setString("<b>Unrelated</b>", forType: .html)
            editor.selectAll(nil)
            XCTAssertFalse(editor.readSelection(from: pasteboard, type: .html))
            XCTAssertFalse(editor.readSelection(from: pasteboard, type: .string))
            XCTAssertEqual(editor.string, task.content)
            pasteboard.setString(pasted, forType: .string)
            XCTAssertTrue(editor.readSelection(from: pasteboard, type: .string))
            XCTAssertEqual(Array(editor.string.utf8), Array(pasted.utf8))
            try await settle()
            history.undo()
            XCTAssertEqual(editor.string, task.content)
            try await settle()
            history.redo()
            XCTAssertEqual(editor.string, pasted)
            writing.toggle(task.key)
            try await settle()
            editor.selectAll(nil)
            editor.apply(.numbered)
            XCTAssertEqual(editor.string, "1. Gauge 🚲\n2. Tide э\u{301}")
            editor.selectAll(nil)
            editor.apply(.bullet)
            XCTAssertEqual(editor.string, "* Gauge 🚲\n* Tide э\u{301}")
            editor.selectAll(nil)
            editor.apply(.checklist)
            XCTAssertEqual(editor.string, "- [ ] Gauge 🚲\n- [ ] Tide э\u{301}")
            editor.moveToEndOfDocument(nil)
            try await settle()
            let first = try XCTUnwrap(checks(editor).first)
            XCTAssertEqual(first.tag, 0)
            let point = first.convert(NSPoint(x: first.bounds.midX, y: first.bounds.midY), to: view)
            let target = view.hitTest(view.convert(point, to: view.superview))
            XCTAssertTrue(target === first, "Hit \(String(describing: target)) at \(point), button \(first.frame)")
            first.performClick(nil)
            XCTAssertEqual(editor.string, "- [x] Gauge 🚲\n- [ ] Tide э\u{301}")
            try await settle()
            XCTAssertEqual(checks(editor).map(\.state), [.on, .off])
            try capture(view, name: "list-first", width: width)
            editor.moveToEndOfDocument(nil)
            editor.apply(.toggleCheck)
            XCTAssertEqual(editor.string, final)
            try await settle() // A separate key event starts a new native Undo group.
            editor.selectAll(nil)
            editor.doCommand(by: #selector(NSResponder.insertTab(_:)))
            XCTAssertEqual(editor.string, "    - [x] Gauge 🚲\n    - [x] Tide э\u{301}")
            try await settle()
            try capture(view, name: "list-indented", width: width)
            history.undo()
            XCTAssertEqual(editor.string, final)
            XCTAssertEqual(model.detailDraft?.text.content, final)
            XCTAssertFalse(try XCTUnwrap(model.detailDraft).introducesStructure)
            model.saveDetail()
            try await waitForIdle(model)
            XCTAssertNil(model.detailDraft)
            XCTAssertEqual(model.workspace?.state.pending, [task.key])
            XCTAssertEqual(model.workspace?.state.records[task.key]?.content, final)
        }
        let next = SearchReplayTransport(origin: origin)
        let restored = try await launch(next)
        try await settleOfflineRefresh(restored, transport: next)
        XCTAssertEqual(restored.selection, task.key)
        let compact = AccountPanel(model: restored, presentation: presentation, writing: writing, openLocal: {})
        try await render(compact.environment(\.locale, Locale(identifier: "ru_RU")),
                         name: "list-compact", widths: [581, 400], dark: true) { view, _ in
            let editor = try await input(in: view)
            XCTAssertEqual(editor.string, final)
            if writing.visible == nil { writing.toggle(task.key) }
            try await settle()
            XCTAssertEqual(checks(editor).map(\.state), [.on, .on])
            XCTAssertFalse(try XCTUnwrap(editor.undoManager).canUndo)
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
        let (_, fresh, clean) = try await populatedAccount(layout: .listWriting)
        XCTAssertEqual(clean.state.records[task.key]?.content, final)
        fresh.signOut()
        try await waitForIdle(fresh)
    }
}
