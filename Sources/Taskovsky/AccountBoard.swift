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
    @Published var titleFocused = false
    @Published var dateFocusRequest = 0
    @Published private(set) var returnTo: String?
    let editor = AccountCaptureEditor()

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

    private func openCard(_ item: AccountRecord) {
        if workspace.state.schema == 3, item.occurrence == nil, model.primaryWindow != nil {
            model.openTaskWindow(item, fromBoard: true, reveal: showDetail)
        } else {
            model.selection = item.key
            showDetail()
        }
    }
    @State private var openInput: PersonalBoard.Target?
    @State private var focusRequest = 0
    @State private var editing = false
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
                            BoardLaneHeading(model: model, workspace: workspace, lane: lane,
                                             opened: openInput == lane.target, focusRequest: focusRequest,
                                             close: { openInput = nil; addFocus = lane.id },
                                             heading: header(lane))
                                .id(lane.target)
                            ForEach(lane.cards) { card($0).id($0.record.key) }
                        }
                        .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 8)
                        .frame(width: model.boardDisplay.size.width, alignment: .leading)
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
                .background(AccountDragScrollProbe(drop: drop))
            }
            .modifier(AccountBoardGesture(model: model, board: board, capturing: editing))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in
                if openInput == nil, let selected = model.selection { reader.scrollTo(selected) }
            }
            .onChange(of: model.selection) { _, selected in
                if openInput == nil, let selected { reader.scrollTo(selected) }
            }
            .onChange(of: model.parentRowFocus) { _, request in
                guard let request else { return }
                reader.scrollTo(request.key)
                cardFocus = request.key
            }
            .onChange(of: openInput) { _, target in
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
        .onPreferenceChange(BoardEditing.self) { editing = $0 }
        .onChange(of: board.lanes.map(\.target)) { _, targets in
            if let openInput, !targets.contains(openInput) { self.openInput = nil }
        }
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
        let add = lane.target.project.isNoteList ? (russian ? "Добавить заметку" : "Add Note")
            : (russian ? "Добавить задачу" : "Add Task")
        return HStack(spacing: 8) {
            Text(name).font(.headline).lineLimit(1).help(name)
                .accessibilityIdentifier("lane-heading-" + lane.id)
                .overlay {
                    if lane.target.column != nil && !editing && model.canChangeLists {
                        BoardHeadingInput(title: name) { model.renameColumn(lane) }
                    }
                }
            Text(String(lane.cards.count)).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if !model.boardDisplay.showsInput {
                Button { openInput = lane.target; focusRequest += 1 } label: {
                    Image(systemName: "plus").frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(true, interactions: .edit).focused($addFocus, equals: lane.id)
                .onKeyPress(keys: [.space, .return]) { _ in openInput = lane.target; focusRequest += 1; return .handled }
                .accessibilityLabel(add + " · " + name).help(add)
                .accessibilityIdentifier("board-add-" + lane.id)
                .disabled(workspace.state.paused || model.adding || model.operation != nil)
            }
            if let key = lane.target.column {
                Menu {
                    Button(russian ? "Переименовать" : "Rename") { model.renameColumn(lane) }
                        .accessibilityIdentifier("SectionRename")
                        .disabled(editing)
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
                openCard(item)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if row.isNote { Image(systemName: "note.text").foregroundStyle(.secondary) }
                        Text(item.title ?? "").multilineTextAlignment(.leading)
                            .strikethrough(item.isClosed && model.listDisplay.strikeClosed)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if workspace.state.pending.contains(item.occurrence?.series ?? item.key) {
                            Image(systemName: "clock").accessibilityLabel("Waiting to sync")
                        }
                    }
                    if details, !row.preview.isEmpty {
                        Text(row.preview).font(.callout).lineLimit(1).foregroundStyle(.secondary)
                    }
                    if !row.tagSummary.isEmpty {
                        BoardBadges(tags: item.personalTagIDs.compactMap { id in
                            model.lists?.tags.first { $0.key.id == id }
                        }, maxWidth: model.boardDisplay.size.width - 56)
                    }
                    if let schedule = item.schedule(clock: clock) {
                        Text(model.boardDisplay.caption(schedule, today: clock.local(model.localNow()).day, locale: locale))
                            .font(.callout).lineLimit(1).foregroundStyle(.secondary)
                            .accessibilityIdentifier("board-date-caption-" + row.id)
                    }
                }
                .padding(.vertical, 10).padding(.leading, row.isNote ? 10 : 0).padding(.trailing, 10)
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(item.title ?? "")
            .foregroundStyle(item.isClosed ? .secondary : .primary)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityValue(item.itemTypeLabel(ru: russian))
            .accessibilityIdentifier("board-card-" + row.id)
            .focusable(true, interactions: .edit).focused($cardFocus, equals: item.key)
            .onKeyPress(keys: [.space, .return]) { _ in
                Task { @MainActor in
                    guard model.workspace?.session == workspace.session, model.currentBoard == item.projectID,
                          model.visibleRows.contains(where: { $0.record.key == item.key }) else { return }
                    openCard(item)
                }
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

/// Each column owns its field and draft even when the field is hidden.
/// Empty permanent inputs never take focus from the selected card.
private struct BoardLaneHeading<Heading: View>: View {
    @ObservedObject var model: MacAccount
    let workspace: AccountWorkspace
    let lane: PersonalBoard.Lane
    let opened: Bool
    let focusRequest: Int
    let close: () -> Void
    let heading: Heading
    @StateObject private var capture = AccountBoardCapture()

    var body: some View {
        let always = model.boardDisplay.showsInput
        VStack(alignment: .leading, spacing: 8) {
            heading
            if (opened || always) && capture.current == lane.target {
                BoardInput(model: model, capture: capture, editor: capture.editor,
                           workspace: workspace, id: lane.id, focusOnOpen: opened && !always)
                    .onChange(of: focusRequest) { _, _ in
                        if opened { capture.editor.focusTitle() }
                    }
            }
        }
        .preference(key: BoardEditing.self, value: opened || capture.draft != CaptureDraft() || capture.saving)
        .onAppear { if capture.current == nil { capture.open(lane.target) } }
        .onChange(of: capture.current) { _, target in
            if target == nil {
                if opened { close() }
                capture.open(lane.target)
                if always { capture.editor.focusTitle() }
            }
        }
    }
}

private struct BoardInput: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var capture: AccountBoardCapture
    @ObservedObject var editor: AccountCaptureEditor
    let workspace: AccountWorkspace
    let id: String
    let focusOnOpen: Bool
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
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(capture.titleFocused || dateFocused ? Color.accentColor : Color.primary.opacity(0.15))
            }
            .disabled(workspace.state.paused || capture.saving || model.operation == .upgrading)
            if let error = capture.error { Text(error).font(.callout).foregroundStyle(.red) }
            if let menu = editor.menu {
                AccountCaptureSuggestions(menu: menu, selected: editor.selected,
                    priority: capture.draft.effectivePriority ?? workspace.defaultPriority, choose: editor.accept)
            }
        }
        .task(id: capture.saving) {
            await Task.yield()
            if !Task.isCancelled, !capture.saving, focusOnOpen { editor.focusTitle() }
        }
        .onExitCommand { _ = editor.cancel() }
    }
}
