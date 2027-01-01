import AppKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    private func checkNoteComposer(_ model: MacAccount, mixed: CaptureReference) throws {
        let parent = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 740, height: 580),
                              styleMask: [.titled], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        model.primaryWindow = parent
        parent.makeKeyAndOrderFront(nil)
        defer { model.closeCaptures(); parent.close() }
        model.showCapture(.list)
        let composer = try XCTUnwrap(model.listCapture)
        let window = try XCTUnwrap(composer.window)
        XCTAssertTrue(window.parent === parent)
        XCTAssertEqual(composer.selectedList.key.id, "N-source")
        XCTAssertEqual(window.title, AccountComposer.russian ? "Добавить заметку" : "Add note")
        XCTAssertFalse(composer.editor.allowsRepeat)
        composer.chooseList(mixed)
        XCTAssertEqual(window.title, AccountComposer.russian ? "Добавить задачу" : "Add task")
        XCTAssertTrue(composer.editor.allowsRepeat)
        composer.draft = CaptureDraft("Discard this")
        composer.cancel()
        XCTAssertNil(model.listCapture)
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
    }

    private func enterDockNote(_ model: MacAccount, mixed: CaptureReference) async throws {
        let editor = AccountCaptureEditor()
        let panel = AccountCaptureField(model: model, editor: editor)
            .environment(\.locale, Locale(identifier: "en_US"))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        try await render(panel, name: "note-input", widths: [400]) { view, _ in
            let field = try XCTUnwrap(self.editableFields(in: view).first)
            XCTAssertEqual(field.placeholderString, "Add note")
            XCTAssertTrue(try XCTUnwrap(view.window).makeFirstResponder(field))
            let input = try XCTUnwrap(field.currentEditor() as? NSTextView)
            @MainActor func send(_ selector: Selector) {
                XCTAssertTrue(editor.control(field, textView: input, doCommandBy: selector))
            }
            input.insertText("Dock bearings /", replacementRange: input.selectedRange())
            XCTAssertEqual(editor.menu?.choices, [.dateCommand, .listCommand, .tagsCommand])
            XCTAssertFalse(editor.allowsRepeat)
            send(#selector(NSResponder.cancelOperation(_:)))
            XCTAssertNil(editor.menu)
            XCTAssertEqual(model.title, "Dock bearings /")
            XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)

            editor.applyToolbar(CaptureDraft("Dock bearings ").selectingList(mixed))
            input.insertText("/", replacementRange: input.selectedRange())
            XCTAssertTrue(editor.menu?.choices.contains(.priorityCommand) == true)
            XCTAssertTrue(editor.allowsRepeat)
            try await Task.sleep(for: .milliseconds(60))
            XCTAssertEqual(field.placeholderString, "Add task")
            editor.applyToolbar(CaptureDraft("Dock bearings "))
            input.insertText("!Hi", replacementRange: input.selectedRange())
            XCTAssertEqual(editor.menu?.choices, [.priority(.high)])
            send(#selector(NSResponder.insertTab(_:)))
            XCTAssertEqual(model.capture.priority, .high)
            XCTAssertEqual(model.capture.title, "Dock bearings")
            XCTAssertEqual(model.inlineCaptureDestination?.key.id, "N-source")
            send(#selector(NSResponder.insertNewline(_:)))
            try await self.waitForIdle(model)
            XCTAssertTrue(model.title.isEmpty, model.status)
        }
    }

    private func checkNoteMoves(_ model: MacAccount, item: AccountRecord) async throws {
        model.selection = item.key
        let before = try XCTUnwrap(model.workspace).state
        let owner = try XCTUnwrap(model.workspace)
        let frozen = ReplicaSnapshot(generation: before.generation, sequence: before.sequence, schema: 3, paused: true,
                                     records: before.records, pending: before.pending, drafts: before.drafts)
        let paused = AccountWorkspace(session: owner.session, profile: owner.profile, email: owner.email,
                                      inbox: owner.inbox, state: frozen, profileDirectory: owner.profileDirectory)
        XCTAssertFalse(paused.canEditTitle(item))
        XCTAssertFalse(model.canComplete(item))
        XCTAssertFalse(model.canInsert(item, child: true))
        XCTAssertNil(PersonalChecklist(item))
        model.toggleCompletion(item)
        model.moveTask(item, directlyTo: "N-source")
        model.chooseTaskDestination(item, preferred: "N-mixed")
        let cancel = try XCTUnwrap(model.taskMoveEditor)
        XCTAssertFalse(cancel.choices.contains { $0.id == "N-archive" })
        XCTAssertEqual(cancel.sections.map(\.id), ["N-berth"])
        model.cancelTaskMove(cancel)
        model.confirmTaskMove(cancel)
        XCTAssertNil(model.taskMoveEditor)
        XCTAssertEqual(model.workspace?.state.pending, before.pending)
        let missing = PersonalTaskMove(item, project: "missing", section: nil)
        XCTAssertThrowsError(try missing.plan(in: before)) { XCTAssertEqual($0 as? PersonalTaskMove.Issue, .missingList) }
        model.moveTask(item, directlyTo: "N-archive")
        try await waitForIdle(model)
        XCTAssertEqual(model.workspace?.state.records[item.key]?.payload, item.payload)
        model.chooseTaskDestination(item, preferred: "N-mixed")
        let editor = try XCTUnwrap(model.taskMoveEditor)
        editor.section = "N-foreign"
        model.confirmTaskMove(editor)
        try await waitForIdle(model)
        XCTAssertNotNil(editor.error)
        XCTAssertEqual(model.workspace?.state.pending, before.pending)
        XCTAssertEqual(model.workspace?.state.records[item.key]?.payload, item.payload)
        editor.section = "N-berth"
        XCTAssertNil(editor.error)
        model.confirmTaskMove(editor)
        try await waitForIdle(model)
        XCTAssertNil(model.taskMoveEditor)
        var expected = try XCTUnwrap(item.payload.object)
        expected["projectId"] = .string("N-mixed")
        expected["columnId"] = .string("N-berth")
        XCTAssertEqual(model.workspace?.state.records[item.key]?.payload, .object(expected))
        let stale = PersonalTaskMove(item, project: "N-other", section: nil)
        let moved = try XCTUnwrap(model.workspace).state
        XCTAssertThrowsError(try stale.plan(in: moved)) { XCTAssertEqual($0 as? ReplicaError, .staleRecord) }
        let notice = try XCTUnwrap(model.moveNotice)
        model.openMoveDestination(notice)
        XCTAssertEqual(model.navigation?.project, "N-mixed")
        XCTAssertNil(model.moveNotice)
    }

    func testNoteListCaptureMoveBoardAndReplay() async throws {
        let (root, first, owner) = try await populatedAccount(layout: .notes)
        let origin = owner.profile.origin
        let vault = DeviceKeychain(root: root)
        let device = try Installation(root: root).device(for: origin, create: false)
        let credential = origin.directory + "/" + owner.profile.account.uuidString + "/" + device.uuidString
        addTeardownBlock { try vault.remove(credential) }
        func launch(_ http: SearchReplayTransport) async throws -> MacAccount {
            let model = MacAccount(client: AccountClient(root: root, vault: vault) { _ in http })
            model.restore()
            try await waitForIdle(model)
            return model
        }
        XCTAssertTrue(first.workspace?.state.pending.isEmpty == true)
        let model = try await launch(SearchReplayTransport(origin: origin))
        model.navigate(to: "N-source")
        XCTAssertTrue(model.allowsInlineCapture)
        XCTAssertFalse(try XCTUnwrap(model.lists).defaultCandidates.contains { $0.id == "N-source" })
        XCTAssertTrue(model.inlineDefaultList?.isNoteList == true)
        let mixed = try XCTUnwrap(owner.captureLists(russian: false).first { $0.key.id == "N-mixed" })
        let protected = try XCTUnwrap(model.visibleRows.first { $0.id == "N-protected" }?.record)
        XCTAssertFalse(protected.supportsDescriptionEdit)
        try checkNoteComposer(model, mixed: mixed)
        model.title = "    "
        model.add()
        XCTAssertFalse(model.adding)
        XCTAssertEqual(model.status, MacAccount.describe(WireError.unsupported("task")))
        model.cancelListCapture()
        XCTAssertTrue(model.workspace?.state.pending.isEmpty == true)
        try await enterDockNote(model, mixed: mixed)
        let notes = model.visibleRows.filter { $0.record.title == "Dock bearings" }
        XCTAssertEqual(notes.count, 1)
        let note = try XCTUnwrap(notes.first?.record)
        XCTAssertTrue(note.isNote)
        XCTAssertEqual(note.projectID, "N-source")
        XCTAssertEqual(note.payload["priority"], .integer(0))
        XCTAssertEqual(note.payload["progress"], .integer(0))
        XCTAssertEqual(note.payload["checklist"], .array([]))
        XCTAssertEqual(note.payload["status"], .string("open"))
        XCTAssertEqual(note.payload["schedule"], .null)
        XCTAssertEqual(model.workspace?.state.pending, [note.key])

        let offline = try await launch(SearchReplayTransport(origin: origin))
        XCTAssertEqual(offline.workspace?.state.records[note.key]?.payload, note.payload)
        offline.navigate(to: "N-source")
        try await checkNoteMoves(offline, item: note)
        offline.navigate(to: "N-source")
        offline.selection = protected.key
        try await render(AccountPanel(model: offline, openLocal: {}), name: "note-protected", widths: [1140, 400])
        offline.moveTask(protected, directlyTo: "N-mixed")
        try await waitForIdle(offline)
        var fields = try XCTUnwrap(protected.payload.object)
        fields["projectId"] = .string("N-mixed")
        let moved = try XCTUnwrap(offline.workspace?.state.records[protected.key])
        XCTAssertEqual(try moved.payload.encoded(), try WireValue.object(fields).encoded())
        offline.openMoveDestination(try XCTUnwrap(offline.moveNotice))
        offline.selection = note.key
        try await render(AccountPanel(model: offline, openLocal: {}), name: "note-mixed", widths: [1140, 581])
        let list = try XCTUnwrap(offline.lists?.projectsByID["N-mixed"])
        offline.chooseLayout(.board, for: list)
        try await waitForIdle(offline)
        let expected = try XCTUnwrap(offline.workspace).state
        let transport = SearchReplayTransport(origin: origin)
        let restored = try await launch(transport)
        try await settleOfflineRefresh(restored, transport: transport)
        XCTAssertEqual(restored.workspace?.state.pending, expected.pending)
        await transport.connect(dropping: true)
        restored.syncNow()
        try await waitForIdle(restored)
        let lost = await transport.changes
        let replies = await transport.replies
        XCTAssertEqual(replies.count, 1)
        let retry = SearchReplayTransport(origin: origin)
        await retry.connect(dropping: false)
        let synced = try await launch(retry)
        synced.syncNow()
        try await waitForIdle(synced)
        let replayed = await retry.changes
        XCTAssertFalse(lost.isEmpty)
        XCTAssertEqual(lost.last, replayed.first)
        XCTAssertTrue(synced.workspace?.state.pending.isEmpty == true, synced.status)
        synced.signOut()
        try await waitForIdle(synced)

        let (_, clean, fresh) = try await populatedAccount(layout: .notes)
        XCTAssertEqual(fresh.state.records.keys, expected.records.keys)
        for (key, record) in expected.records {
            XCTAssertEqual(try fresh.state.records[key]?.payload.encoded(), try record.payload.encoded(), key.id)
        }
        clean.navigate(to: "N-mixed")
        let board = try XCTUnwrap(clean.lists?.boards["N-mixed"])
        let cards = board.lanes.flatMap(\.cards)
        let addCard = AccountBoardCapture()
        addCard.open(try XCTUnwrap(board.lanes.first).target)
        addCard.editor.board = addCard
        XCTAssertFalse(addCard.editor.isNoteDestination)
        let source = try XCTUnwrap(fresh.captureLists(russian: false).first { $0.key.id == "N-source" })
        addCard.draft = CaptureDraft("Cancel this").selectingList(source)
        XCTAssertTrue(addCard.editor.isNoteDestination)
        addCard.cancel()
        XCTAssertTrue(clean.workspace?.state.pending.isEmpty == true)
        XCTAssertEqual(Set(cards.filter(\.isNote).map(\.id)), [note.key.id, "N-protected", "N-station"])
        let task = try XCTUnwrap(cards.first { $0.id == "N-radio" }?.record)
        XCTAssertTrue(clean.canComplete(task))
        XCTAssertFalse(clean.canComplete(try XCTUnwrap(fresh.state.records[note.key])))
        clean.selection = note.key
        let panel = AccountPanel(model: clean, openLocal: {}).environment(\.locale, Locale(identifier: "ru_RU"))
            .transaction { $0.disablesAnimations = true }
        try await render(panel, name: "note-board", widths: [1140, 581], dark: true)
        clean.signOut()
        try await waitForIdle(clean)
    }
}
