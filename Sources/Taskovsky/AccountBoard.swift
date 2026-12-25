import AppKit
import SwiftUI
import TaskovskySync

/// Owned by one open board. A second plus moves the editor without losing
/// the first column's unsent text. Escape discards only the visible draft.
@MainActor final class AccountBoardCapture: ObservableObject {
    @Published private(set) var current: PersonalBoard.Target?
    @Published private var drafts = [PersonalBoard.Target: CaptureDraft]()
    @Published var error: String?
    @Published var saving = false
    @Published var dateFocusRequest = 0
    @Published private(set) var returnTo: String?
    let editor = AccountCaptureEditor()

    var hasOpenDrafts: Bool { current != nil || !drafts.isEmpty }

    var draft: CaptureDraft {
        get { current.flatMap { drafts[$0] } ?? CaptureDraft() }
        set {
            guard let current else { return }
            drafts[current] = newValue
            error = nil
        }
    }

    func open(_ target: PersonalBoard.Target) {
        guard !saving else { return }
        if current == target { editor.focusTitle(); return }
        editor.reset()
        error = nil
        returnTo = nil
        current = target
    }

    func cancel() {
        guard let current, !saving else { return }
        editor.reset()
        drafts[current] = nil
        error = nil
        returnTo = current.column?.id ?? ""
        self.current = nil
    }

    func reconcile(_ targets: [PersonalBoard.Target]) {
        if let current, !targets.contains(current) { cancel() }
        drafts = drafts.filter { targets.contains($0.key) }
    }
}

struct BoardEditing: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct AccountBoard: View {
    @ObservedObject var model: MacAccount
    let workspace: AccountWorkspace
    let board: PersonalBoard
    let showDetail: () -> Void
    @StateObject private var capture = AccountBoardCapture()
    @FocusState private var addFocus: String?
    @FocusState private var menuFocus: String?
    @FocusState private var cardFocus: RecordKey?
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var zone
    private var drop: AccountBoardDrop { model.boardDrop }
    private var russian: Bool { locale.language.languageCode?.identifier == "ru" }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView([.horizontal, .vertical]) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(board.lanes) { lane in
                        VStack(alignment: .leading, spacing: 8) {
                            header(lane).id(lane.target)
                            if capture.current == lane.target {
                                BoardInput(model: model, capture: capture, editor: capture.editor,
                                           workspace: workspace, id: lane.id)
                            }
                            ForEach(lane.cards) { card($0).id($0.record.key) }
                        }
                        .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 8)
                        .frame(width: 282, alignment: .leading)
                        .frame(minHeight: 280, alignment: .topLeading)
                        .boardFrame(.lane(lane.target))
                        .overlay {
                            if let move = drop.preview, move.target == lane.target, move.anchor == nil {
                                RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor)
                                    .background(Color.accentColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
                                    .allowsHitTesting(false)
                            }
                        }
                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("board-column-" + lane.id)
                    }
                }
                .padding(.bottom, 8)
                .background(AccountBoardScroll(drop: drop))
            }
            .modifier(AccountBoardGesture(model: model, board: board, capturing: capture.hasOpenDrafts))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in
                if capture.current == nil, let selected = model.selection { reader.scrollTo(selected) }
            }
            .onChange(of: model.selection) { _, selected in
                if capture.current == nil, let selected { reader.scrollTo(selected) }
            }
            .onChange(of: model.parentRowFocus) { _, request in
                guard let request else { return }
                reader.scrollTo(request.key)
                cardFocus = request.key
            }
            .onChange(of: capture.current) { _, target in
                if let target { reader.scrollTo(target) }
            }
        }
        .accessibilityIdentifier("BoardViewport")
        .onChange(of: drop.drag?.card.key) { _, key in
            if let key { cardFocus = key }
        }
        .onKeyPress(.escape) {
            guard drop.drag != nil else { return .ignored }
            drop.cancel()
            return .handled
        }
        .preference(key: BoardEditing.self, value: capture.hasOpenDrafts)
        .onChange(of: capture.returnTo) { _, target in addFocus = target }
        .onChange(of: board.lanes.map(\.target)) { _, targets in capture.reconcile(targets) }
    }

    @ViewBuilder private func header(_ lane: PersonalBoard.Lane) -> some View {
        if let editor = model.sectionEditor, editor.draft.isBoardRename, editor.draft.key == lane.target.column {
            AccountSectionNameField(model: model, editor: editor) { menuFocus = lane.id }
                .id(editor.id)
        } else {
            heading(lane)
        }
    }

    private func heading(_ lane: PersonalBoard.Lane) -> some View {
        let name = lane.name ?? (russian ? "Без раздела" : "Unassigned")
        let add = russian ? "Добавить задачу" : "Add Task"
        return HStack(spacing: 8) {
            Text(name).font(.headline).lineLimit(1).help(name)
                .accessibilityIdentifier("lane-heading-" + lane.id)
                .overlay {
                    if lane.target.column != nil && !capture.hasOpenDrafts && model.canChangeLists {
                        BoardHeadingInput(title: name) { model.renameColumn(lane) }
                    }
                }
            Text(String(lane.cards.count)).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Button { capture.open(lane.target) } label: {
                Image(systemName: "plus").frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(true, interactions: .edit).focused($addFocus, equals: lane.id)
            .onKeyPress(keys: [.space, .return]) { _ in capture.open(lane.target); return .handled }
            .accessibilityLabel(add + " · " + name).help(add)
            .accessibilityIdentifier("board-add-" + lane.id)
            .disabled(workspace.state.paused || model.adding || model.operation != nil)
            if let key = lane.target.column {
                Menu {
                    Button(russian ? "Переименовать" : "Rename") { model.renameColumn(lane) }
                        .accessibilityIdentifier("SectionRename")
                        .disabled(capture.hasOpenDrafts)
                    SectionTransferCommand(model: model, key: key, fromList: false)
                    SectionRemovalCommand(model: model, key: key, fromList: false)
                } label: {
                    Image(systemName: "ellipsis").frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .focused($menuFocus, equals: lane.id)
                .accessibilityIdentifier("column-more-" + lane.id)
                .accessibilityLabel(russian ? "Ещё" : "More")
                .disabled(!model.canChangeLists)
                .modifier(SectionTransferPresentation(model: model, id: lane.id, fromList: false))
            }
        }
    }

    private func card(_ row: PersonalLists.Row) -> some View {
        let item = row.record
        let selected = model.selection == item.key
        let details = model.navigation?.showsDetails == true
        let clock = AccountClock(zone: zone)
        return HStack(alignment: .top, spacing: 2) {
            if !row.isNote {
                AccountCompletionButton(model: model, item: item, identifier: "board-complete-" + row.id)
                    .padding(.leading, 6).padding(.top, 5)
            }
            Button {
                model.selection = item.key
                showDetail()
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if row.isNote { Image(systemName: "note.text").foregroundStyle(.secondary) }
                        Text(item.title ?? "").lineLimit(4).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if workspace.state.pending.contains(item.occurrence?.series ?? item.key) {
                            Image(systemName: "clock").accessibilityLabel("Waiting to sync")
                        }
                    }
                    if details {
                        if !row.preview.isEmpty {
                            Text(row.preview).font(.callout).lineLimit(2).foregroundStyle(.secondary)
                        }
                        if !row.tagSummary.isEmpty {
                            Text(row.tagSummary).font(.callout).lineLimit(1).foregroundStyle(.secondary)
                        }
                        if let schedule = item.schedule(clock: clock) {
                            let today = clock.local(Date()).day
                            Text(schedule.listCaption(today: today, russian: russian)).font(.callout)
                                .foregroundStyle(schedule.listDate.day < today ? Color.red : Color.accentColor)
                        }
                    }
                }
                .padding(.vertical, 10).padding(.leading, row.isNote ? 10 : 0).padding(.trailing, 10)
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(item.title ?? "")
            .foregroundStyle(item.isClosed ? .secondary : .primary)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("board-card-" + row.id)
            .focusable(true, interactions: .edit).focused($cardFocus, equals: item.key)
            .onKeyPress(keys: [.space, .return]) { _ in
                model.selection = item.key
                showDetail()
                return .handled
            }
        }
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(selected ? Color.accentColor : Color.primary.opacity(0.09)))
        .opacity(drop.drag?.card.key == item.key ? 0 : 1)
        .overlay {
            if drop.drag?.card.key == item.key {
                RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor.opacity(0.3))
            }
        }
        .overlay(alignment: drop.preview?.after == true ? .bottom : .top) {
            if drop.preview?.anchor?.key == item.key {
                Color.accentColor.frame(height: 2).offset(y: drop.preview?.after == true ? 4 : -4)
            }
        }
        .boardFrame(.card(item.key))
        .modifier(AccountTaskContextMenu(model: model, item: item, address: workspace.taskAddress(item)))
    }
}

/// Read the native click count over the caption. The enclosing viewport
/// recognizes drags, and the adjacent plus and More keep their own events.
struct BoardHeadingInput: NSViewRepresentable {
    let title: String
    let rename: () -> Void

    func makeNSView(context: Context) -> Caption { Caption() }
    func updateNSView(_ view: Caption, context: Context) {
        view.toolTip = title
        view.rename = rename
    }

    final class Caption: NSView {
        var rename: (() -> Void)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 { rename?() }
        }
    }
}

private struct BoardInput: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var capture: AccountBoardCapture
    @ObservedObject var editor: AccountCaptureEditor
    let workspace: AccountWorkspace
    let id: String
    @FocusState private var dateFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                AccountCaptureField(model: model, editor: editor, board: capture)
                CaptureDateButton(editor: editor, day: workspace.captureDay(capture.draft, today: editor.today()),
                                  firstWeekday: workspace.firstWeekday, identifier: "board-date-" + id)
                    .focusable(true, interactions: .edit).focused($dateFocused)
                    .onKeyPress(keys: [.space, .return, .tab]) { key in
                        // The button surrounds a SwiftUI sheet. Its key handlers
                        // must yield Space and Return to the open calendar.
                        guard !editor.showingDate else { return .ignored }
                        if key.key == .tab {
                            guard key.modifiers.contains(.shift) else { return .ignored }
                            editor.restoreFocus()
                        } else { editor.openDate() }
                        return .handled
                    }
                    .onChange(of: capture.dateFocusRequest) { dateFocused = true }
            }
            .padding(6)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor))
            .disabled(workspace.state.paused || capture.saving || model.operation == .upgrading)
            if let error = capture.error { Text(error).font(.callout).foregroundStyle(.red) }
            if let menu = editor.menu {
                AccountCaptureSuggestions(menu: menu, selected: editor.selected,
                    priority: capture.draft.effectivePriority ?? workspace.defaultPriority, choose: editor.accept)
            }
        }
        .task(id: capture.saving) {
            await Task.yield()
            if !Task.isCancelled, !capture.saving { editor.focusTitle() }
        }
        .onExitCommand { _ = editor.cancel() }
    }
}
