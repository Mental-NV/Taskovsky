import AppKit
import SwiftUI
import TaskovskySync

private struct EntryFrames: PreferenceKey {
    static let defaultValue: [RecordKey: CGRect] = [:]
    static func reduce(value: inout [RecordKey: CGRect], nextValue: () -> [RecordKey: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, last in last })
    }
}

struct AccountSidebar: View {
    @ObservedObject var model: MacAccount
    var compact = false
    var requestRemoval: (AccountRecord) -> Void
    var close: () -> Void
    private struct ListDrag {
        let source: AccountRecord
        var location: CGPoint
    }
    private struct Drop {
        let target: RecordKey
        let move: PersonalListMove
        let intoFolder: Bool
        let after: Bool
    }
    private enum Target: Hashable {
        case record(RecordKey)
        case smart(PersonalSmartRoute)
        case newFilter
    }
    @Environment(\.locale) private var locale
    @FocusState private var focused: Target?
    @State private var frames = EntryFrames.defaultValue
    @State private var viewport = CGSize.zero
    @State private var drag: ListDrag?
    @GestureState private var dragging = false
    @State private var cancelled = false

    private func drop(for drag: ListDrag) -> Drop? {
        guard !cancelled, model.canChangeLists, CGRect(origin: .zero, size: viewport).contains(drag.location),
              let (key, rect) = frames.first(where: { $0.value.contains(drag.location) }),
              let target = model.workspace?.state.records[key] else { return nil }
        let after = drag.location.y >= rect.midY
        guard let move = PersonalListMove(moving: drag.source, relativeTo: target, after: after) else { return nil }
        return Drop(target: key, move: move, intoFolder: key.kind == "listGroup" && drag.source.key.kind == "project",
                    after: after)
    }

    private func step(_ source: AccountRecord, down: Bool) {
        if let move = PersonalListMove(moving: source, down: down) { model.moveListEntry(move) }
    }

    @ViewBuilder private func movable<Content: View>(_ record: AccountRecord, @ViewBuilder content: () -> Content) -> some View {
        if PersonalListMove.allows(record) {
            content()
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: EntryFrames.self,
                                               value: [record.key: proxy.frame(in: .named("AccountSidebar"))])
                    }
                }
                .overlay {
                    if let drag, let drop = drop(for: drag), drop.target == record.key {
                        if drop.intoFolder {
                            RoundedRectangle(cornerRadius: 5).fill(Color.accentColor.opacity(0.10))
                                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.accentColor))
                                .allowsHitTesting(false)
                        } else {
                            Rectangle().fill(Color.accentColor).frame(height: 2)
                                .frame(maxHeight: .infinity, alignment: drop.after ? .bottom : .top)
                                .allowsHitTesting(false)
                        }
                    }
                }
                .highPriorityGesture(DragGesture(minimumDistance: 6, coordinateSpace: .named("AccountSidebar"))
                    .updating($dragging) { _, state, _ in state = true }
                    .onChanged { value in
                        guard model.canChangeLists, !cancelled else { return }
                        drag = ListDrag(source: drag?.source ?? record, location: value.location)
                    }
                    .onEnded { value in
                        defer { drag = nil }
                        guard var final = drag else { return }
                        final.location = value.location
                        if let drop = drop(for: final) { model.moveListEntry(drop.move) }
                    })
                .onKeyPress(keys: [.upArrow, .downArrow], phases: .down) { press in
                    guard press.modifiers.intersection([.command, .option, .control, .shift]) == [.command, .option]
                        else { return .ignored }
                    let down = press.key == .downArrow
                    let route = model.navigation
                    guard let owner = model.workspace else { return .ignored }
                    // Let the key event finish before publishing the pending move.
                    Task { @MainActor in
                        guard model.navigation == route, model.workspace?.session == owner.session,
                              model.workspace?.state.generation == owner.state.generation else { return }
                        step(record, down: down)
                    }
                    return .handled
                }
                .accessibilityAction(named: Text("Move Up")) { step(record, down: false) }
                .accessibilityAction(named: Text("Move Down")) { step(record, down: true) }
        } else { content() }
    }

    private func assign(_ source: AccountRecord, to folder: AccountRecord?) {
        if let move = PersonalListMove(assigning: source, folder: folder) { model.moveListEntry(move) }
    }


    var body: some View {
        let lists = model.lists
        let ru = locale.language.languageCode?.identifier == "ru"
        let projects = lists?.entries.filter { model.visibleInSidebar($0.id) }.compactMap { lists?.projectsByID[$0.id]?.key } ?? []
        let sections = model.smartSections
        let expanded = model.navigation?.tagsExpanded == true
        let tags = expanded ? lists?.tags ?? [] : []
        let filters = model.navigation?.filtersFolded == true ? [] : model.savedFilters
        let actions: [Target] = model.canAddFilter ? [.newFilter] : []
        let filterKeys = filters.filter { $0.rule != nil }.map { Target.record($0.key) }
        let keys = sections.top.map(Target.smart) + projects.map(Target.record) + actions + filterKeys
            + tags.map { Target.record($0.key) } + sections.bottom.map(Target.smart)
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(ru ? "Списки" : "Lists").font(.headline)
                        Spacer()
                        if model.workspace?.state.schema == 3 {
                            Button { model.newList() } label: { Image(systemName: "plus").frame(width: 26, height: 28) }
                                .buttonStyle(.plain).focusable(true, interactions: .edit)
                                .onKeyPress(keys: [.space, .return]) { _ in model.newList(); return .handled }
                                .disabled(!model.canCreateList)
                                .accessibilityLabel(ru ? "Новый список" : "New list").help(ru ? "Новый список" : "New list").accessibilityIdentifier("NewListAction")
                        }
                    }.frame(height: 30).padding(.leading, 12)
                    ForEach(sections.top, id: \.self) { routeButton($0) }
                    ForEach((lists?.ungrouped ?? []).filter { model.visibleInSidebar($0.id) }) { listButton($0) }
                    ForEach(lists?.sections ?? []) { section in
                        if let record = lists?.foldersByID[section.id] {
                            folderHeader(section, record: record)
                        }
                        ForEach(section.children) { listButton($0) }
                    }
                    ForEach(lists?.archived ?? []) { listButton($0) }
                    if model.workspace?.state.schema == 3 {
                        filterSection(filters, ru: ru)
                        tagHeader(expanded)
                        if expanded, tags.isEmpty { emptyTags }
                        ForEach(tags, id: \.key) { tag in
                            movable(tag) { tagButton(tag) }
                        }
                    }
                    ForEach(sections.bottom, id: \.self) { routeButton($0) }
                }.padding(6)
            }
            .coordinateSpace(name: "AccountSidebar")
            .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
            .onPreferenceChange(EntryFrames.self) { frames = $0 }
            .onChange(of: dragging) { _, active in
                if !active { drag = nil; cancelled = false }
            }
            .onKeyPress(.escape) {
                guard drag != nil else { return .ignored }
                drag = nil
                cancelled = true
                return .handled
            }
            .onAppear {
                let active = model.navigation?.route.map(Target.smart).flatMap { keys.contains($0) ? $0 : nil }
                let fallback = model.navigation.flatMap { lists?.projectsByID[$0.project]?.key }.map(Target.record)
                let tag = tags.first { $0.key.id == model.navigation?.tag }.map { Target.record($0.key) }
                let saved = filters.first { $0.id == model.navigation?.filterID }.map { Target.record($0.key) }
                if let id = active ?? saved ?? tag ?? fallback, keys.contains(id) {
                    reader.scrollTo(id)
                    if compact { focused = id }
                }
            }
            .onChange(of: model.filterRemoval?.draft.item.key) { previous, current in
                if current != nil { focused = nil }
                else if let previous, keys.contains(.record(previous)) {
                    focused = .record(previous)
                }
            }
            .onChange(of: focused) { _, id in if let id { reader.scrollTo(id) } }
            .background {
                if compact {
                    CompactSidebarEscapeInput(cycle: { reverse in
                        guard !keys.isEmpty else { return }
                        let i = keys.firstIndex { $0 == focused } ?? 0
                        let step = reverse ? -1 : 1
                        focused = keys[(i + step + keys.count) % keys.count]
                    }, dismiss: close)
                    .frame(width: 0, height: 0).accessibilityHidden(true)
                }
            }
        }
    }

    private func folderHeader(_ section: PersonalLists.FolderSection, record: AccountRecord) -> some View {
        movable(record) {
            Label(section.folder.name, systemImage: "folder").lineLimit(1)
                .foregroundStyle(.secondary).frame(height: 30).padding(.leading, 12)
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                .help(section.folder.name)
                .focusable(true, interactions: .edit).focused($focused, equals: .record(record.key))
                .onTapGesture { focused = .record(record.key) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(section.folder.name)
                .accessibilityIdentifier("folder-\(section.id)")
                .accessibilityAddTraits(.isHeader)
                .accessibilityAction(named: Text("Add List…")) { model.newList(folder: section.id) }
                .accessibilityAction(named: Text("Delete folder…")) { requestRemoval(record) }
                .contextMenu {
                    if model.workspace?.state.schema == 3 {
                        Button("Add List…") { model.newList(folder: section.id) }
                            .disabled(!model.canCreateList)
                        Button("Delete folder…", role: .destructive) { requestRemoval(record) }
                            .disabled(!model.canChangeLists)
                    }
                }
        }.id(Target.record(record.key))
    }

    @ViewBuilder private func listButton(_ entry: PersonalLists.ListEntry) -> some View {
        if let record = model.lists?.projectsByID[entry.id] {
            movable(record) {
                projectButton(entry, record: record)
                    .contextMenu { listMenu(entry, record: record) }
            }.id(Target.record(record.key))
        }
    }

    @ViewBuilder private func listMenu(_ entry: PersonalLists.ListEntry, record: AccountRecord) -> some View {
        if let lists = model.lists, model.workspace?.state.schema == 3 {
            Group {
                Button(record.isInbox ? "Edit Inbox…" : "Edit List…") { model.editList(record) }
                    .accessibilityIdentifier("EditSidebarProject")
                if entry.archived {
                    Button("Unarchive") { model.changeList(record, .archive(false)) }
                        .accessibilityIdentifier("UnarchiveProject")
                } else {
                    if !record.isInbox {
                        Button(entry.pinned ? "Unpin" : "Pin") { model.changeList(record, .pin(!entry.pinned)) }
                            .accessibilityIdentifier("PinProject")
                        Button("Duplicate…") { model.duplicateList(record) }
                            .accessibilityIdentifier("DuplicateProject")
                        Menu("Move to folder") {
                            Button("Ungrouped") { assign(record, to: nil) }
                            ForEach(lists.catalog.folders) { folder in
                                Button(folder.name) {
                                    if let target = lists.foldersByID[folder.id] { assign(record, to: target) }
                                }
                            }
                        }
                    }
                    if entry.kind != .note && lists.defaultProjectID != entry.id {
                        Button("Set as default list") {
                            model.changeList(record, .makeDefault(replacing: lists.defaultProjectID))
                        }.accessibilityIdentifier("DefaultProject")
                    }
                    if !record.isInbox {
                        Button("Archive…") { model.requestArchive(record) }
                            .accessibilityIdentifier("ArchiveProject")
                    }
                }
            }.disabled(!model.canChangeLists)
        }
    }

    private func activate(_ open: @escaping () -> Void, press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.intersection([.command, .shift, .control, .option]).isEmpty,
              let owner = model.workspace else { return .ignored }
        // SwiftUI can deliver a focused key while updating the sidebar.
        // Leave that update before publishing a new selection.
        DispatchQueue.main.async {
            guard owner.session == model.workspace?.session,
                  owner.state.generation == model.workspace?.state.generation else { return }
            open()
        }
        return .handled
    }

    @ViewBuilder private func filterSection(_ items: [PersonalSavedFilter], ru: Bool) -> some View {
        let expanded = model.navigation?.filtersFolded != true
        let create = { model.newFilter() }
        HStack {
            Button { model.toggleFilters() } label: {
                Label(ru ? "Фильтры" : "Filters", systemImage: expanded ? "chevron.down" : "chevron.right")
                    .lineLimit(1).font(.headline).foregroundStyle(.secondary)
            }.buttonStyle(.plain).accessibilityIdentifier("FiltersDisclosure")
            Spacer(minLength: 0)
            Button(action: create) { Image(systemName: "plus").frame(width: 26, height: 28) }
                .buttonStyle(.plain).focusable(true, interactions: .edit).focused($focused, equals: .newFilter)
                .onKeyPress(keys: [.return, .space], phases: .down) { activate(create, press: $0) }
                .accessibilityLabel(ru ? "Новый фильтр" : "New filter").accessibilityIdentifier("AddSidebar-filters")
                .disabled(!model.canAddFilter).id(Target.newFilter)
        }.frame(height: 32).padding(.leading, 12)
        if expanded && items.isEmpty {
            Button(action: create) {
                Text(ru ? "Отбирайте задачи по списку, дате, приоритету и тегу." : "Filter tasks by list, date, priority or tag.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12).padding(.vertical, 8)
            }.buttonStyle(.plain).accessibilityIdentifier("EmptyFilters").disabled(!model.canAddFilter)
        }
        ForEach(items) { item in
            let selected = model.navigation?.filterID == item.id
            let target = Target.record(item.key)
            let open = { model.showFilter(item.id); close() }
            let remove = { model.requestFilterRemoval(item) }
            Button(action: open) {
                HStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal.decrease").frame(width: 18)
                    Text(verbatim: item.name).lineLimit(1)
                    Spacer(minLength: 0)
                }.padding(.horizontal, 12).font(.system(size: 14)).frame(height: 37)
                    .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).focusable(true, interactions: .edit).focused($focused, equals: target)
                .onKeyPress(keys: [.return, .space], phases: .down) { activate(open, press: $0) }
                .onKeyPress(keys: [.delete, .deleteForward, KeyEquivalent("\u{7f}")], phases: .down) { press in
                    guard model.canAddFilter else { return .ignored }
                    return activate(remove, press: press)
                }
                .contextMenu {
                    Button(ru ? "Изменить фильтр" : "Edit filter") { model.editFilter(item) }
                        .disabled(!model.canAddFilter || item.rule == nil)
                    if model.workspace?.supportsFilterEditor == true {
                        Button(ru ? "Удалить…" : "Delete…", role: .destructive, action: remove)
                            .accessibilityIdentifier("SidebarDeleteFilter").disabled(!model.canAddFilter)
                    }
                }
                .disabled(item.rule == nil).accessibilityIdentifier(item.id).id(target)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(item.rule == nil ? (ru ? "Правило пока не поддерживается." : "Rule unavailable on Mac.") : item.name)
        }
    }

    private var emptyTags: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        return Button { model.editTag() } label: {
            Text(ru ? "Категоризуйте свои задачи с помощью меток. Быстро выберите метку, введя \"#\" при добавлении задачи."
                 : "Categorize your tasks with tags. Quickly select a tag by typing \"#\" when adding a task")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12).padding(.vertical, 6)
        }.buttonStyle(.plain).accessibilityIdentifier("EmptyTags").disabled(!model.canChangeLists)
    }

    private func tagHeader(_ expanded: Bool) -> some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        return HStack {
            Button { model.toggleTags() } label: {
                Label(ru ? "Метки" : "Tags", systemImage: expanded ? "chevron.down" : "chevron.right")
                    .font(.headline)
            }.buttonStyle(.plain).accessibilityIdentifier("TagNavigation")
            Spacer()
            Button { model.editTag() } label: { Image(systemName: "plus").frame(width: 26, height: 28) }
                .buttonStyle(.plain).accessibilityLabel(ru ? "Добавить тег" : "Add Tag")
                .accessibilityIdentifier("AddTag")
        }.padding(.leading, 12).frame(height: 32).disabled(!model.canChangeLists)
    }

    private func canStepTag(_ item: AccountRecord, down: Bool) -> Bool {
        guard model.canChangeLists, let tags = model.lists?.tags else { return false }
        let siblings = tags.filter { $0.tagParent == item.tagParent }
        guard let index = siblings.firstIndex(where: { $0.key == item.key }) else { return false }
        return siblings.indices.contains(index + (down ? 1 : -1))
    }

    private func tagButton(_ item: AccountRecord) -> some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let target = Target.record(item.key)
        let selected = model.navigation?.tag == item.key.id
        let title = item.tagName ?? ""
        let child = item.tagParent != nil
        let open = { model.showTag(item.key); close() }
        return Button(action: open) {
            HStack(spacing: 8) {
                Image(systemName: "tag").frame(width: 18)
                Text(verbatim: title).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 0)
                if let color = item.tagColor {
                    Circle().fill(Color(hex: color)).frame(width: 10, height: 10)
                }
            }
            .padding(.leading, child ? 24 : 12).padding(.trailing, 10)
            .font(.system(size: 14)).frame(height: 37)
            .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(title)
        .focusable(true, interactions: .edit).focused($focused, equals: target)
        .onKeyPress(keys: [.return, .space], phases: .down) { activate(open, press: $0) }
        .modifier(AccountRowMenu(keyboard: true, commands: Group {
            Button(ru ? "Изменить тег…" : "Edit Tag…") { model.editTag(item) }
                .accessibilityIdentifier("SidebarEditTag").disabled(!model.canChangeLists)
            if !child {
                Button(ru ? "Добавить вложенный тег…" : "Add subtag…") { model.editTag(parent: item) }
                    .accessibilityIdentifier("SidebarAddSubtag").disabled(!model.canChangeLists)
            }
            Button(ru ? "Объединить теги…" : "Merge tags…") { model.chooseTagMerge(item) }
                .accessibilityIdentifier("SidebarMergeTags").disabled(!model.canMergeTag(item))
            Divider()
            Button(ru ? "Переместить вверх" : "Move up") { step(item, down: false) }
                .accessibilityIdentifier("SidebarTagMoveUp").disabled(!canStepTag(item, down: false))
            Button(ru ? "Переместить вниз" : "Move down") { step(item, down: true) }
                .accessibilityIdentifier("SidebarTagMoveDown").disabled(!canStepTag(item, down: true))
            Divider()
            Button(ru ? "Удалить метку…" : "Delete tag…", role: .destructive) { model.requestTagRemoval(item) }
                .accessibilityIdentifier("SidebarDeleteTag").disabled(!model.canChangeLists)
        }))
        .accessibilityIdentifier(item.key.id).accessibilityLabel(title).id(target)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityRemoveTraits(selected ? [] : .isSelected)
    }

    private func routeButton(_ route: PersonalSmartRoute) -> some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let target = Target.smart(route)
        let selected = model.navigation?.route == route
        let count = model.listDisplay.count(route, in: model.lists)
        let title = route.title(ru: ru)
        let pinned = model.smartPreferences.pins.contains(route)
        let open = {
            switch route {
            case .closed(let view): model.showHistory(view)
            case .tasks(let view): model.showSmart(view)
            }
            close()
        }
        let pin = pinned ? (ru ? "Открепить" : "Unpin") : (ru ? "Закрепить" : "Pin")
        return Button(action: open) {
            HStack(spacing: 8) {
                Image(systemName: route.symbol).frame(width: 18)
                Text(title).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 0)
                if pinned { Image(systemName: "pin.fill").font(.caption).foregroundStyle(.secondary) }
                if count > 0 { Text(String(count)).foregroundStyle(.secondary).font(.callout) }
            }
            .padding(.leading, 12).padding(.trailing, 10)
            .font(.system(size: 14)).frame(height: 36)
            .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(title)
        .focusable(true, interactions: .edit).focused($focused, equals: target)
        .onKeyPress(keys: [.return, .space], phases: .down) { activate(open, press: $0) }
        .modifier(AccountRowMenu(keyboard: true, commands: Group {
            Button(pin) { model.pinSmart(route, pinned: !pinned) }.disabled(!model.canChangeLists)
            Button(ru ? "Умные списки…" : "Smart lists…") { model.manageSmart(.sidebar) }.disabled(!model.canChangeLists)
        }))
        .accessibilityAction(named: Text(pin)) { model.pinSmart(route, pinned: !pinned) }
        .accessibilityLabel(title).accessibilityValue(count > 0 ? String(count) : "").accessibilityIdentifier(route.identifier).id(target)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityRemoveTraits(selected ? [] : .isSelected)
    }

    private func projectButton(_ entry: PersonalLists.ListEntry, record: AccountRecord) -> some View {
        let selected = model.navigation?.isProject == true && model.navigation?.project == entry.id
        let ru = locale.language.languageCode?.identifier == "ru"
        let name = record.isInbox && ru ? "Входящие" : entry.name
        let title = name + (entry.archived ? " (archived)" : "")
        let open = { model.navigate(to: entry.id); close() }
        return Button(action: open) {
            projectLabel(entry, title: title, selected: selected)
        }
        .buttonStyle(.plain).help(title + " · " + entry.kind.label + " · " + entry.layout.label)
        .focusable(true, interactions: .edit).focused($focused, equals: .record(record.key))
        .onKeyPress(keys: [.return, .space], phases: .down) { activate(open, press: $0) }
        .accessibilityLabel(title).accessibilityIdentifier("project-" + entry.id)
        .accessibilityActions {
            if PersonalListMove.allows(record), model.canChangeLists {
                Button("Duplicate…") { model.duplicateList(record) }
            }
        }
        .accessibilityValue(entry.kind.label + " · " + entry.layout.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityRemoveTraits(selected ? [] : .isSelected)
    }

    private func projectLabel(_ entry: PersonalLists.ListEntry, title: String, selected: Bool) -> some View {
        let symbol = entry.id == model.workspace?.inbox ? "tray" : (entry.archived ? "archivebox" : "list.bullet")
        return HStack(spacing: 8) {
            if entry.emoji.isEmpty {
                Image(systemName: symbol)
                    .foregroundStyle(entry.color.map { Color(hex: $0) } ?? Color.primary)
                    .frame(width: 18)
            } else { Text(entry.emoji).font(.system(size: 16)).frame(width: 18) }
            Text(title).lineLimit(1).layoutPriority(1)
            Spacer(minLength: 0)
            if entry.pinned { Image(systemName: "pin.fill").font(.caption) }
            let count = model.listDisplay.count(entry)
            if count > 0 { Text(String(count)).foregroundStyle(.secondary).font(.callout) }
        }
        .padding(.leading, entry.folderName != nil ? 30 : 12).padding(.trailing, 10)
        .font(.system(size: 14)).frame(height: 36)
        .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
    }
}

// Keep the footer in the keyboard loop even with Full Keyboard Access off.
// A keyboard activation returns focus to a newly loaded task in the list.
private struct CompletedFooter: NSViewRepresentable {
    let title: String
    let enabled: Bool
    let load: (Bool) -> Void

    final class Control: NSButton {
        var load: ((Bool) -> Void)?
        override var acceptsFirstResponder: Bool { isEnabled }
        override var canBecomeKeyView: Bool { isEnabled }
        @objc func activate() { load?(false) }
        override func keyDown(with event: NSEvent) {
            guard isEnabled, [36, 49, 76].contains(event.keyCode),
                  event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else {
                super.keyDown(with: event)
                return
            }
            if !event.isARepeat { load?(true) }
        }
    }

    func makeNSView(context: Context) -> Control {
        let button = Control()
        button.bezelStyle = .push
        button.controlSize = .small
        button.target = button
        button.action = #selector(Control.activate)
        button.setAccessibilityIdentifier("LoadMoreCompleted")
        return button
    }

    func updateNSView(_ button: Control, context: Context) {
        button.title = title
        button.isEnabled = enabled
        button.load = load
    }
}

struct AccountTaskList: View {
    @ObservedObject var model: MacAccount
    let workspace: AccountWorkspace
    let navigation: AccountNavigation
    var overlayEdge: CGFloat?
    let showDetail: () -> Void
    @FocusState private var focused: RecordKey?
    @State private var reveal: String?
    @State private var viewportHeight: CGFloat = 300
    @State private var hovered: RecordKey?
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var zone

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    private var selectionColor: Color {
        if contrast == .increased { return .accentColor.opacity(0.28) }
        return .primary.opacity(scheme == .dark ? 0.12 : 0.05)
    }

    // Keep a single identity for a task when it moves across the heading.
    // Separate lazy collections can retain the old control after regrouping.
    private enum Element: Identifiable {
        enum ID: Hashable { case task(String), completed, day(String), insertion(UUID), section(PersonalListOrder.Section) }
        case section(AccountTaskSection)
        case task(PersonalLists.Row), completed, day(PersonalTaskHistory.Section)
        case insertion(MacAccount.RelativeDraft, Int)

        var taskKey: RecordKey? {
            if case .task(let row) = self { return row.record.key }
            return nil
        }

        var id: ID {
            switch self {
            case .task(let row): .task(row.id)
            case .section(let group): .section(group.heading.id)
            case .completed: .completed
            case .day(let section): .day(section.id)
            case .insertion(let draft, _): .insertion(draft.id)
            }
        }
    }

    // Use the complete display order, including the non-task slots. A lazy
    // row can touch a selected neighbor that's currently outside the viewport.
    static func selectionCorners(in slots: [RecordKey?], selected: Set<RecordKey>) -> [RecordKey: RectangleCornerRadii] {
        guard selected.count > 1 else { return [:] }
        func marked(_ index: Int) -> Bool {
            guard slots.indices.contains(index), let key = slots[index] else { return false }
            return selected.contains(key)
        }
        var result: [RecordKey: RectangleCornerRadii] = [:]
        for (index, key) in slots.enumerated() {
            guard let key, selected.contains(key) else { continue }
            let top: CGFloat = marked(index - 1) ? 0 : 8
            let bottom: CGFloat = marked(index + 1) ? 0 : 8
            result[key] = RectangleCornerRadii(topLeading: top, bottomLeading: bottom,
                                               bottomTrailing: bottom, topTrailing: top)
        }
        return result
    }

    private func elements(_ rows: [PersonalLists.Row], heading: Int?) -> [Element] {
        if navigation.closedView == .completed, (model.smartOrder?.sort ?? .standard) == .standard, let history = model.lists?.history {
            var result: [Element] = []
            for section in history.sections {
                result.append(.day(section))
                if !navigation.foldedCompletionDays.contains(section.id) {
                    result.append(contentsOf: section.rows.map(Element.task))
                }
            }
            return result
        }
        let sections = model.lists.map { navigation.taskSections(in: $0) } ?? []
        var items = sections.isEmpty ? rows.map(Element.task) : sections.flatMap { group in
            [Element.section(group)] + group.rows.map(Element.task)
        }
        if let heading { items.insert(.completed, at: heading) }
        if let draft = model.relativeDraft {
            let key = draft.insert.anchor.key
            let depth = rows.first { $0.record.key == key }?.depth ?? 0
            let index = items.firstIndex { $0.id == .task(key.id) }.map { $0 + 1 } ?? 0
            items.insert(.insertion(draft, depth), at: index)
        }
        return items
    }

    var body: some View {
        let rows = model.visibleRows
        let first = rows.firstIndex { $0.record.isCompleted } ?? rows.count
        let count = model.lists?.completedCount(in: navigation.project) ?? 0
        let sections = navigation.isProject && model.lists?.orders[navigation.project]?.showsSections == true
        let page = model.lists.flatMap { navigation.completedPage(in: $0) }
        let shown = page?.completedCount ?? 0
        let grouped = !sections && shown > 0
        let content = elements(rows, heading: grouped ? first : nil)
        let corners = model.selectionGroup.map { Self.selectionCorners(in: content.map(\.taskKey), selected: $0.keys) }
        // In a flat project the drag grip fits in the leading gutter. Reserve a
        // disclosure column for every sibling as soon as a branch is visible.
        let flat = navigation.isProject && workspace.state.schema == 3 && !sections && !rows.isEmpty
            && !rows.contains { $0.expanded != nil || $0.depth != 0 }
        let ru = locale.language.languageCode?.identifier == "ru"
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0) {
                    if content.isEmpty, navigation.isProject, workspace.state.schema == 3,
                       let list = model.lists?.entries.first(where: { $0.id == navigation.project }), list.layout == .list {
                        let done = !navigation.showsCompleted && count > 0
                        let kind: AccountEmptyList.Kind = list.kind == .note ? .notes : done ? .completed
                            : list.id == workspace.inbox ? .inbox : .list
                        AccountEmptyList(kind: kind, ru: ru, availableHeight: viewportHeight).frame(maxWidth: .infinity)
                    }
                    if content.isEmpty, navigation.closedView == .trash {
                        Text(ru ? "Корзина пуста" : "Trash is empty")
                            .foregroundStyle(.secondary).frame(height: 40).accessibilityIdentifier("EmptyResults")
                    }
                    if content.isEmpty, navigation.tag != nil {
                        Text(ru ? "Нет подходящих задач" : "No matching tasks")
                            .foregroundStyle(.secondary).frame(height: 40).accessibilityIdentifier("EmptyResults")
                    }
                    if content.isEmpty, navigation.smartView == .assigned {
                        Text(ru ? "Нет назначенных задач" : "No assigned tasks")
                            .foregroundStyle(.secondary).frame(height: 40).accessibilityIdentifier("EmptyResults")
                    }
                    if content.isEmpty, navigation.closedView == .completed {
                        Text(ru ? "Нет выполненных задач" : "No completed tasks")
                            .foregroundStyle(.secondary).frame(height: 40).accessibilityIdentifier("EmptyResults")
                    }
                    ForEach(content) { element in
                        switch element {
                        case .task(let row):
                            taskRow(row, flat: flat, corners: corners?[row.record.key])
                        case .section(let group):
                            HStack(spacing: 0) {
                                AccountSectionHeading(section: group) { model.toggleSection(group.heading.id) }
                                if navigation.isProject, let order = model.lists?.orders[navigation.project], model.allowsInlineCapture,
                                   let target = PersonalListSection.Capture(order, section: group.heading.id) {
                                    Button { model.addInSection(group.heading.id) } label: {
                                        Image(systemName: "plus").frame(width: 28, height: 28).contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain).disabled(!model.canChangeLists)
                                    .accessibilityLabel(AccountCaptureField.addLabel(
                                        note: model.inlineCaptureDestination?.isNoteList == true,
                                        russian: locale.language.languageCode?.identifier == "ru"))
                                    .accessibilityIdentifier("add-in-section-" + (target.column?.id ?? ""))
                                }
                                if case .column(let id) = group.heading.id, let order = model.lists?.orders[navigation.project],
                                   order.supportsSections, order.group == .section {
                                    AccountSectionMenu(model: model, order: order, id: id)
                                }
                            }
                        case .insertion(let draft, let depth):
                            AccountRelativeField(model: model, draft: draft, depth: depth, flat: flat)
                        case .day(let section):
                            CompletionHeading(section: section, folded: navigation.foldedCompletionDays.contains(section.id)) {
                                model.toggleHistoryDate(section.id)
                            }
                        case .completed:
                            Button { model.changeCompletedView(.fold) } label: {
                                HStack {
                                    Image(systemName: navigation.completedFolded ? "chevron.right" : "chevron.down")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(ru ? "Выполненные" : "Completed").fontWeight(.medium)
                                    Text(String(shown))
                                    Spacer()
                                }
                                .padding(.leading, 10).frame(height: 40).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                            .disabled(!model.canChangeLists)
                            .help(ru ? "Показано выполненных задач: \(shown)" : "Completed tasks shown: \(shown)")
                            .accessibilityIdentifier("fold-section-completed")
                        }
                    }
                    if sections || grouped && !navigation.completedFolded, let id = page?.nextID {
                        CompletedFooter(title: ru ? "Загрузить ещё выполненные задачи" : "Load more completed tasks",
                                        enabled: model.canChangeLists) { keyboard in
                            model.changeCompletedView(.older(id)) { key in
                                reveal = key.id
                                if keyboard { focused = key }
                            }
                        }
                        .fixedSize().frame(height: 40)
                    }
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("AccountChecklistDrop")) } action: {
                    model.branchDrop.frame($0, viewport: false)
                }
                .background(ListViewport(rows: content.map { $0.taskKey?.searchID },
                    anchor: navigation.anchor, offset: navigation.offset,
                    restoreFocus: { range in
                        // A cross-list link opens the detail over the newly
                        // mounted list. Its viewport must not steal focus.
                        guard overlayEdge == nil, focused == nil, model.relativeDraft == nil,
                              !(model.primaryWindow?.firstResponder is AccountWritingTextView),
                              let selected = navigation.selected,
                              let index = rows.firstIndex(where: { $0.id == selected }), range.contains(index),
                              model.selection == rows[index].record.key else { return }
                        focused = rows[index].record.key
                    }, save: { id, y in
                        model.recordScroll(session: workspace.session, project: navigation.project,
                                           closedView: navigation.closedView, smartView: navigation.smartView,
                                           tag: navigation.tag, id: id, offset: y)
                    }))
            }
            .modifier(AccountBranchGesture(model: model, overlayEdge: overlayEdge) { id, direction in
                reader.scrollTo(Element.ID.task(id), anchor: direction < 0 ? .top : .bottom)
            })
            .padding(.leading, flat ? -12 : 0)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                viewportHeight = size.height
                if let id = model.relativeDraft?.id { reader.scrollTo(Element.ID.insertion(id), anchor: .center) }
            }
            .onChange(of: model.relativeDraft?.id, initial: true) { _, id in
                if let id { reader.scrollTo(Element.ID.insertion(id)) }
            }
            .onChange(of: model.parentRowFocus) { _, request in
                guard let request else { return }
                reader.scrollTo(Element.ID.task(request.key.id))
                focused = request.key
            }
            .onChange(of: model.rowFocus) { _, request in
                guard let request, model.selection == request.key else { return }
                reader.scrollTo(Element.ID.task(request.key.id))
                if !request.showDetail { focused = request.key }
            }
            .onChange(of: reveal) { _, id in
                if let id {
                    reader.scrollTo(Element.ID.task(id))
                    reveal = nil
                }
            }
        }
    }

    private func taskRow(_ row: PersonalLists.Row, flat: Bool, corners: RectangleCornerRadii?) -> some View {
        let item = row.record
        let selected = model.selectionGroup?.keys.contains(item.key) ?? (navigation.selected == row.id)
        let moves = navigation.isProject && !item.isClosed && workspace.canToggleCompletion(item)
        let hierarchy = moves && PersonalTaskBranch.supports(navigation.project, in: workspace.state)
        let checklist = moves && workspace.supportsChecklistTransfers && !selected && model.selection != nil &&
            model.checklistDrop.destination == model.selection &&
            model.selection.flatMap { workspace.state.records[$0]?.projectID } == item.projectID
        let preview = model.branchDrop.preview
        let index = preview.flatMap { _ in model.visibleRows.firstIndex { $0.id == row.id } }
        let hidden = preview?.crossing == false && index.map { preview?.moving.contains($0) == true } == true
        return HStack(spacing: 0) {
            if hierarchy || checklist {
                AccountTaskGrip(model: model, task: item, checklist: checklist, hierarchy: hierarchy, hovered: hovered == item.key)
            } else if navigation.isProject && item.schema == 3 {
                Color.clear.frame(width: 20)
            }
            if let expanded = row.expanded {
                Button { model.toggleBranch(item.key) } label: {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .frame(width: 20, height: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityIdentifier("branch-" + row.id)
                .accessibilityLabel((expanded ? "Collapse " : "Expand ") + (item.title ?? ""))
            } else if !flat { Color.clear.frame(width: 20) }
            if row.joinedList != nil {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "person.2")
                    .foregroundStyle(.secondary).frame(width: 32)
            } else if !item.isTrashed && !row.isNote && item.schema == 3 {
                AccountCompletionButton(model: model, item: item, identifier: "complete-" + row.id, square: true)
                    .frame(width: 32)
            }
            Button {
                let modifiers = NSApp.currentEvent?.modifierFlags ?? []
                if model.selection != nil, modifiers.contains(.shift) || modifiers.contains(.command) {
                    model.extendSelection(to: item.key, range: modifiers.contains(.shift))
                } else {
                    model.selection = item.key
                }
                focused = item.key
                showDetail()
            } label: {
                HStack(spacing: 0) {
                    if row.isNote || item.schema != 3 {
                        Image(systemName: row.isNote ? "doc.text" : "circle")
                            .frame(width: 32)
                            .foregroundStyle(row.isNote ? Color.secondary : (item.priority ?? .none).flagColor)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title ?? "").lineLimit(1).truncationMode(.tail)
                            .strikethrough(item.isClosed && navigation.listDisplay.strikeClosed)
                            .foregroundStyle(item.isClosed ? .secondary : .primary)
                        if let joined = row.joinedList {
                            Text(verbatim: joined).lineLimit(1).font(.system(size: 12)).foregroundStyle(.secondary)
                        } else if navigation.showsDetails {
                            let preview = row.preview
                            if !preview.isEmpty || !row.tagSummary.isEmpty {
                                HStack(spacing: 5) {
                                    if !preview.isEmpty { Text(preview).lineLimit(1) }
                                    if !row.tagSummary.isEmpty {
                                        Text(row.tagSummary).lineLimit(1).padding(.horizontal, 5)
                                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                                            .help(row.tagSummary).accessibilityIdentifier("task-tags-" + row.id)
                                    }
                                }
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Spacer(minLength: 4)
                    if let occurrence = item.occurrence {
                        let ru = locale.language.languageCode?.identifier == "ru"
                        let label = occurrence.summary(ru: ru)
                        Image(systemName: "repeat").font(.caption).foregroundStyle(.secondary)
                            .accessibilityLabel(label).help(label).padding(.trailing, 4)
                    }
                    if !item.isTrashed, navigation.showsDetails, let schedule = item.schedule(clock: AccountClock(zone: zone)) {
                        let today = AccountClock(zone: zone).local(model.localNow()).day
                        let ru = locale.language.languageCode?.identifier == "ru"
                        Text(schedule.listCaption(today: today, russian: ru))
                            .font(.system(size: 12)).lineLimit(1).layoutPriority(1)
                            .foregroundStyle(schedule.listDate.day < today ? Color.red : Color.accentColor)
                            .frame(maxWidth: 88, alignment: .trailing).padding(.trailing, 6)
                            .accessibilityIdentifier("task-date-" + row.id)
                    }
                    if workspace.state.pending.contains(item.occurrence?.series ?? item.key) {
                        Image(systemName: "clock").accessibilityLabel("Waiting to sync")
                    }
                }
                .font(.system(size: 14)).frame(height: 40).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(item.title ?? "").accessibilityIdentifier(row.joinedList == nil ? "task-" + row.id : row.id)
            .accessibilityValue(item.itemTypeLabel(ru: locale.language.languageCode?.identifier == "ru"))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .focusable(true, interactions: .edit).focused($focused, equals: item.key)
            .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .space, .return],
                        phases: [.down, .repeat]) { press in
                let modifiers = press.modifiers.intersection([.shift, .command, .option, .control])
                if modifiers == .shift, press.key == .upArrow || press.key == .downArrow,
                   let index = model.visibleRows.firstIndex(where: { $0.record.key == item.key }) {
                    let target = index + (press.key == .upArrow ? -1 : 1)
                    if model.visibleRows.indices.contains(target) {
                        let next = model.visibleRows[target]
                        // SwiftUI delivers these arrow events during a view update.
                        // Publish the selection after it finishes, in the same list.
                        Task { @MainActor in
                            guard model.workspace?.session == workspace.session,
                                  model.navigation?.project == navigation.project, model.navigation?.tag == navigation.tag,
                                  model.navigation?.route == navigation.route, model.navigation?.inCalendar == false,
                                  model.navigation?.searchQuery == nil, model.visibleRows.indices.contains(target),
                                  model.visibleRows[target].record.key == next.record.key else { return }
                            if model.selection == nil { model.selection = item.key }
                            model.extendSelection(to: next.record.key, range: true)
                            reveal = next.id
                            focused = next.record.key
                            showDetail()
                        }
                    }
                    return .handled
                }
                if press.key == .return, modifiers == [] || modifiers == .shift, model.canInsert(item, child: false) {
                    if press.phase == .down {
                        // At level five Shift-Return follows the pinned sibling fallback.
                        model.beginRelative(item, child: modifiers == .shift && model.canInsert(item, child: true))
                    }
                    return .handled
                }
                guard modifiers.isEmpty else { return .ignored }
                return navigate(press.key, row: row)
            }
            .modifier(AccountTaskContextMenu(model: model, item: item, address: workspace.taskAddress(item)))
            AccountProgressRing(task: item)
        }
        .padding(.leading, flat ? 0 : 6 + CGFloat(min(row.depth, 10)) * 20).padding(.trailing, 8)
        .frame(height: 40)
        .background {
            if selected {
                UnevenRoundedRectangle(cornerRadii: corners ?? .init(topLeading: 8, bottomLeading: 8,
                                                                    bottomTrailing: 8, topTrailing: 8))
                    .fill(selectionColor).padding(.leading, flat ? 12 : 0)
            }
        }
        .overlay(alignment: .leading) {
            if let color = navigation.listDisplay.color(item, in: model.lists, isProject: navigation.isProject) {
                Rectangle().fill(Color(hex: color)).frame(width: 3).padding(.vertical, 4)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .onHover { inside in
            if inside { hovered = item.key }
            else if hovered == item.key { hovered = nil }
        }
        .opacity(hidden ? 0 : 1)
        .offset(y: index.flatMap { preview?.shift($0) } ?? 0)
    }

    static func copyLink(_ address: String, to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.setString(address, forType: .string)
    }

    private func navigate(_ key: KeyEquivalent, row: PersonalLists.Row) -> KeyPress.Result {
        let rows = model.visibleRows
        guard let i = rows.firstIndex(where: { $0.id == row.id }) else { return .ignored }
        let target: Int?
        switch key {
        case .upArrow: target = i - 1
        case .downArrow: target = i + 1
        case .leftArrow where row.expanded == true, .rightArrow where row.expanded == false:
            model.toggleBranch(row.record.key)
            return .handled
        case .leftArrow: target = rows.firstIndex { $0.id == row.parent }
        case .rightArrow: target = row.expanded == true ? i + 1 : nil
        default: target = i
        }
        guard let target, rows.indices.contains(target) else { return .ignored }
        let next = rows[target]
        model.selection = next.record.key
        showDetail()
        reveal = next.id
        focused = next.record.key
        return .handled
    }
}

/// Rows have a fixed 40-point pitch. Remember the top identity and the
/// clipped fraction, so inserts above it do not move the reading position.
private struct ListViewport: NSViewRepresentable {
    // Every heading consumes one row in the scroll view but no task index.
    let rows: [String?]
    let anchor: String?
    let offset: Double
    let restoreFocus: (Range<Int>) -> Void
    let save: (String, Double) -> Void

    func makeNSView(context: Context) -> Observer { Observer() }
    func updateNSView(_ view: Observer, context: Context) { view.configure(self) }
    static func dismantleNSView(_ view: Observer, coordinator: ()) { view.disconnect() }

    final class Observer: NSView {
        private var value: ListViewport?
        private weak var clip: NSClipView?
        private var restoring = false
        private var restoredFocus = false

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            disconnect()
            if window != nil, let value { configure(value) }
        }

        func disconnect() {
            NotificationCenter.default.removeObserver(self)
            clip = nil
        }

        func configure(_ next: ListViewport) {
            let changed = next.rows != value?.rows
            value = next
            guard window != nil, changed || clip == nil else { return }
            restoring = true
            DispatchQueue.main.async { [weak self] in self?.restore() }
        }

        private func restore() {
            defer { restoring = false }
            guard window != nil, let scroll = enclosingScrollView, let value else { return }
            let content = scroll.contentView
            if clip !== content {
                disconnect()
                clip = content
                content.postsBoundsChangedNotifications = true
                NotificationCenter.default.addObserver(self, selector: #selector(scrolled),
                    name: NSView.boundsDidChangeNotification, object: content)
            }
            let index = value.anchor.flatMap { value.rows.firstIndex(of: $0) } ?? 0
            let y = Double(index * 40) + min(39.99, max(0, value.offset))
            content.scroll(to: NSPoint(x: 0, y: y))
            scroll.reflectScrolledClipView(content)
            guard !restoredFocus else { return }
            restoredFocus = true
            let start = Int(ceil(content.bounds.minY / 40))
            let end = max(start, Int(floor(content.bounds.maxY / 40)))
            func taskIndex(_ index: Int) -> Int { value.rows.prefix(index).compactMap { $0 }.count }
            value.restoreFocus(taskIndex(start)..<taskIndex(end))
        }

        @objc private func scrolled() {
            guard !restoring, let clip, let value, window != nil else { return }
            let y = max(0, clip.bounds.minY)
            let position = Int(y / 40)
            guard value.rows.indices.contains(position), let id = value.rows[position] else { return }
            let offset = y - Double(position * 40)
            DispatchQueue.main.async { [weak self] in
                guard self?.clip === clip, self?.value?.rows == value.rows else { return }
                value.save(id, offset)
            }
        }
    }
}
