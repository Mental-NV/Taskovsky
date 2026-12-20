import AppKit
import SwiftUI
import TaskovskySync

struct AccountSidebar: View {
    @ObservedObject var model: MacAccount
    var compact = false
    var close: () -> Void
    @FocusState private var focused: String?

    var body: some View {
        let lists = model.lists
        let entries = lists?.entries ?? []
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Lists").font(.headline)
                        Spacer()
                        if model.workspace?.state.schema == 3 {
                            Button { model.newList() } label: { Image(systemName: "plus").frame(width: 26, height: 28) }
                                .buttonStyle(.plain).focusable(true, interactions: .edit)
                                .onKeyPress(keys: [.space, .return]) { _ in model.newList(); return .handled }
                                .disabled(!model.canCreateList)
                                .accessibilityLabel("New list").help("New list").accessibilityIdentifier("NewListAction")
                        }
                    }.frame(height: 30).padding(.leading, 12)
                    ForEach(lists?.ungrouped ?? []) { listButton($0) }
                    ForEach(lists?.sections ?? []) { section in
                        Label(section.folder.name, systemImage: "folder").lineLimit(1)
                            .foregroundStyle(.secondary).frame(height: 30).padding(.leading, 12).help(section.folder.name)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(section.folder.name)
                            .accessibilityIdentifier("folder-\(section.id)")
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityAction(named: Text("Add List…")) { model.newList(folder: section.id) }
                            .contextMenu {
                                if model.workspace?.state.schema == 3 {
                                    Button("Add List…") { model.newList(folder: section.id) }
                                        .disabled(!model.canCreateList)
                                }
                            }
                        ForEach(section.children) { listButton($0) }
                    }
                    ForEach(lists?.archived ?? []) { listButton($0) }
                }.padding(6)
            }
            .onAppear {
                if let id = model.navigation?.project {
                    reader.scrollTo(id)
                    if compact { focused = id }
                }
            }
            .onChange(of: focused) { _, id in if let id { reader.scrollTo(id) } }
            .background {
                if compact {
                    CompactSidebarEscapeInput(cycle: { reverse in
                        guard !entries.isEmpty else { return }
                        let i = entries.firstIndex { $0.id == focused } ?? 0
                        let step = reverse ? -1 : 1
                        focused = entries[(i + step + entries.count) % entries.count].id
                    }, dismiss: close)
                    .frame(width: 0, height: 0).accessibilityHidden(true)
                }
            }
        }
    }

    private func listButton(_ entry: PersonalLists.ListEntry) -> some View {
        let selected = model.navigation?.project == entry.id
        let title = entry.name + (entry.archived ? " (archived)" : "")
        let open = { model.navigate(to: entry.id); close() }
        return Button(action: open) {
            HStack(spacing: 8) {
                if entry.emoji.isEmpty {
                    Image(systemName: entry.id == model.workspace?.inbox ? "tray" : entry.archived ? "archivebox" : "list.bullet")
                        .foregroundStyle(entry.color.map { Color(hex: $0) } ?? Color.primary)
                        .frame(width: 18)
                } else { Text(entry.emoji).font(.system(size: 16)).frame(width: 18) }
                Text(title).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 0)
                if entry.pinned { Image(systemName: "pin.fill").font(.caption) }
                if entry.count > 0 { Text(String(entry.count)).foregroundStyle(.secondary).font(.callout) }
            }
            .padding(.leading, entry.folderName != nil ? 30 : 12).padding(.trailing, 10)
            .font(.system(size: 14)).frame(height: 36)
            .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(title + " · " + entry.kind.label + " · " + entry.layout.label)
        .focusable(true, interactions: .edit).focused($focused, equals: entry.id)
        .onKeyPress(keys: [.return, .space], phases: .down) { _ in open(); return .handled }
        .accessibilityLabel(title).accessibilityIdentifier("project-" + entry.id)
        .accessibilityValue(entry.kind.label + " · " + entry.layout.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityRemoveTraits(selected ? [] : .isSelected)
        .id(entry.id)
    }
}

struct AccountTaskList: View {
    @ObservedObject var model: MacAccount
    let workspace: AccountWorkspace
    let navigation: AccountNavigation
    let showDetail: () -> Void
    @FocusState private var focused: RecordKey?
    @State private var reveal: String?

    var body: some View {
        let rows = model.visibleRows
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        taskRow(row).id(row.id)
                    }
                }
                .background(ListViewport(rows: rows.map(\.id), anchor: navigation.anchor, offset: navigation.offset,
                    restoreFocus: { range in
                        guard focused == nil, let selected = navigation.selected,
                              let index = rows.firstIndex(where: { $0.id == selected }), range.contains(index),
                              model.selection == rows[index].record.key else { return }
                        focused = rows[index].record.key
                    }, save: { id, y in
                        model.recordScroll(session: workspace.session, project: navigation.project, id: id, offset: y)
                    }))
            }
            .onChange(of: reveal) { _, id in
                if let id {
                    reader.scrollTo(id)
                    reveal = nil
                }
            }
        }
    }

    private func taskRow(_ row: PersonalLists.Row) -> some View {
        let item = row.record
        let selected = navigation.selected == row.id
        return HStack(spacing: 0) {
            if let expanded = row.expanded {
                Button { model.toggleBranch(item.key) } label: {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .frame(width: 20, height: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityIdentifier("branch-" + row.id)
                .accessibilityLabel((expanded ? "Collapse " : "Expand ") + (item.title ?? ""))
            } else { Color.clear.frame(width: 20) }
            Button {
                model.selection = item.key
                focused = item.key
                showDetail()
            } label: {
                HStack(spacing: 0) {
                    Image(systemName: row.isNote ? "doc.text" : "circle")
                        .frame(width: 32).foregroundStyle(.secondary)
                    Text(item.title ?? "").lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 4)
                    if workspace.state.pending.contains(item.key) {
                        Image(systemName: "clock").accessibilityLabel("Waiting to sync")
                    }
                }
                .font(.system(size: 14)).frame(height: 40).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(item.title ?? "").accessibilityIdentifier("task-" + row.id)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .focusable(true, interactions: .edit).focused($focused, equals: item.key)
            .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .space, .return],
                        phases: [.down, .repeat]) { press in
                guard press.modifiers.intersection([.shift, .command, .option, .control]).isEmpty else { return .ignored }
                return navigate(press.key, row: row)
            }
        }
        .padding(.leading, 6 + CGFloat(min(row.depth, 10)) * 20).padding(.trailing, 8)
        .frame(height: 40)
        .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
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
    let rows: [String]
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
            value.restoreFocus(start..<end)
        }

        @objc private func scrolled() {
            guard !restoring, let clip, let value, window != nil else { return }
            let y = max(0, clip.bounds.minY)
            let index = Int(y / 40)
            guard value.rows.indices.contains(index) else { return }
            let id = value.rows[index]
            let offset = y - Double(index * 40)
            DispatchQueue.main.async { [weak self] in
                guard self?.clip === clip, self?.value?.rows == value.rows else { return }
                value.save(id, offset)
            }
        }
    }
}
