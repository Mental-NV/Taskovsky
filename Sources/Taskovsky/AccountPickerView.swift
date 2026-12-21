import AppKit
import SwiftUI
import TaskovskySync

struct AccountPickerView: View {
    @ObservedObject var model: MacAccount
    let picker: AccountPicker
    var width: Double = 600
    var height: Double = 500

    var contentHeight: Double {
        picker.mode == .commands ? min(height, 415, 105 + Double(picker.rows.count) * 40) : height
    }

    var body: some View {
        let search = picker.mode == .search
        let history = search && picker.words.isEmpty
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if search { Image(systemName: "magnifyingglass").foregroundStyle(.secondary) }
                AccountQueryField(text: picker.text,
                                  hint: search ? "Search tasks and lists" : "Type a command or search",
                                  tabMoves: search, change: picker.change, move: picker.move,
                                  cancel: { model.dismissPicker(picker) },
                                  enter: { model.choose(picker.enter, from: picker) })
                if !search { Text("⌘K").font(.callout).foregroundStyle(.secondary) }
                if search && !picker.text.isEmpty {
                    Button { picker.change("") } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Clear")
                }
                Button { model.dismissPicker(picker) } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).accessibilityLabel("Close")
            }
            .padding(.horizontal, 22).frame(height: 55)
            Divider()
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !search && picker.rows.count == 1 && picker.rows.first?.id == .results {
                            hint("No results. Try something else like \"Inbox\".")
                        } else if search && picker.rows.isEmpty {
                            hint(history ? "Search tasks and lists" : "No tasks found.")
                        } else if !search {
                            hint("Navigation")
                        } else if history {
                            HStack {
                                hint("Recent")
                                Spacer()
                                Button("Clear search history") { model.clearSearchHistory(picker) }
                                    .buttonStyle(.link).padding(.trailing, 22)
                                    .disabled(model.workspace?.state.paused != false)
                            }
                        }
                        ForEach(picker.rows) { row in
                            if search && !history && row.id == picker.rows.first?.id && row.project != nil {
                                hint("Task")
                            }
                            if search && !history, case .project = row.id, row.id == firstList {
                                hint("List")
                            }
                            result(row).id(row.id)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .onChange(of: picker.selected) { _, choice in
                    if let choice { reader.scrollTo(choice) }
                }
                .onChange(of: picker.text) { _, _ in
                    if let first = picker.rows.first { reader.scrollTo(first.id, anchor: .top) }
                }
            }
            if search && !history {
                Divider()
                Button("Search all results") { model.choose(.results, from: picker) }
                    .buttonStyle(.link).frame(maxWidth: .infinity, minHeight: 40)
            }
        }
        .frame(width: width, height: contentHeight)
        .background(Color(nsColor: .textBackgroundColor))
        .accessibilityIdentifier(search ? "AccountQuickSearch" : "AccountCommandMenu")
    }

    private var firstList: AccountPicker.Choice? {
        picker.rows.first { if case .project = $0.id { return true }; return false }?.id
    }

    private func hint(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).font(.callout)
            .padding(.horizontal, 22).padding(.vertical, 9)
    }

    private func result(_ row: AccountPicker.Row) -> some View {
        let selected = picker.selected == row.id
        return HStack(spacing: 0) {
            Button {
                model.choose(row.id, from: picker)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: row.symbol).frame(width: 18).font(.system(size: 16)).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(verbatim: row.title).lineLimit(1).font(.system(size: 14))
                    Spacer(minLength: 0)
                    if row.project == nil && !row.context.isEmpty {
                        Text(verbatim: row.context).lineLimit(1).font(.callout).foregroundStyle(.secondary)
                    }
                }
                .padding(.leading, 22).padding(.trailing, row.project == nil ? 22 : 0)
                .frame(height: 40).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityRemoveTraits(selected ? [] : .isSelected)
            .id(selected)
            if let project = row.project {
                Button {
                    model.choose(.project(project), from: picker)
                } label: {
                    Text(verbatim: row.context).lineLimit(1).font(.callout)
                        .frame(maxWidth: width * 0.32, minHeight: 40, alignment: .trailing)
                        .padding(.trailing, 22).contentShape(Rectangle())
                }
                .buttonStyle(.link)
                .accessibilityLabel("Open list " + row.context)
            }
        }
        .background(selected ? Color.accentColor.opacity(0.16) : .clear)
    }
}

/// Keep arrows in the results while the field editor owns typing and marked
/// text. The sheet lets AppKit restore the invoking window's first responder.
struct AccountQueryField: NSViewRepresentable {
    let text: String
    let hint: String
    let tabMoves: Bool
    let change: (String) -> Void
    let move: (Int) -> Void
    let cancel: () -> Void
    let enter: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.font = .systemFont(ofSize: 14)
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.focusRingType = .none
        field.delegate = context.coordinator
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        DispatchQueue.main.async { [weak field] in
            guard let field else { return }
            field.window?.makeFirstResponder(field)
        }
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.owner = self
        field.placeholderString = hint
        field.setAccessibilityLabel(hint)
        if !field.stringValue.utf8.elementsEqual(text.utf8) {
            field.stringValue = text
            field.currentEditor()?.selectedRange = NSRange(location: text.utf16.count, length: 0)
        }
    }

    @MainActor final class Coordinator: NSObject, NSTextFieldDelegate {
        var owner: AccountQueryField
        init(_ value: AccountQueryField) { owner = value }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            owner.change(field.stringValue)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            switch selector {
            case #selector(NSResponder.moveDown(_:)): owner.move(1)
            case #selector(NSResponder.moveUp(_:)): owner.move(-1)
            case #selector(NSResponder.insertTab(_:)):
                if owner.tabMoves { owner.move(1) }
            case #selector(NSResponder.insertBacktab(_:)):
                if owner.tabMoves { owner.move(-1) }
            case #selector(NSResponder.cancelOperation(_:)): owner.cancel()
            case #selector(NSResponder.insertNewline(_:)): owner.enter()
            default: return false
            }
            return true
        }
    }
}

struct AccountResultsView: View {
    @ObservedObject var model: MacAccount
    let workspace: AccountWorkspace
    let navigation: AccountNavigation
    @FocusState private var focused: Bool

    var body: some View {
        let query = navigation.searchQuery ?? ""
        let results = AccountSearch(workspace).results(query)
        let active = results.first { $0.id.id == navigation.searchSelection }
        VStack(spacing: 0) {
            HStack {
                Button { model.navigate(to: workspace.inbox) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Back to Inbox")
                TextField("Search", text: Binding(get: { query }, set: { text in
                    // Field activation can echo the original value. The
                    // selected result belongs to that query until it changes.
                    if !query.utf8.elementsEqual(text.utf8) { model.showResults(text) }
                }))
                    .focused($focused).accessibilityLabel("Search")
                if !query.isEmpty {
                    Button { model.showResults(""); focused = true } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Clear")
                }
            }
            .padding(.horizontal, 16).padding(.top, 27).padding(.bottom, 14)
            Divider()
            GeometryReader { proxy in
                let docked = proxy.size.width >= 896
                HStack(spacing: 0) {
                    if docked || active == nil {
                        if results.isEmpty {
                            Text(query.isEmpty ? "Search" : "No tasks found.")
                                .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            resultList(results)
                        }
                    }
                    if docked || active != nil {
                        Divider()
                        detail(active, words: query)
                            .frame(width: docked ? max(312, proxy.size.width * 0.4) : max(0, proxy.size.width - 1))
                    }
                }
            }
        }
        .onAppear { focused = true }
        .accessibilityIdentifier("AccountFullSearch")
    }

    private func resultList(_ hits: [AccountSearch.Hit]) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(hits) { hit in
                        Button {
                            model.showResults(navigation.searchQuery ?? "", selected: hit.id.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Label(hit.record.title ?? "", systemImage: hit.isNote ? "note.text" : "checkmark.square")
                                    .lineLimit(2)
                                Text(verbatim: hit.projectName).font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .background(navigation.searchSelection == hit.id.id ? Color.accentColor.opacity(0.14) : .clear)
                        .id(hit.id.id)
                    }
                }
            }
            .onAppear { if let selected = navigation.searchSelection { reader.scrollTo(selected) } }
        }
    }

    private func detail(_ hit: AccountSearch.Hit?, words: String) -> some View {
        VStack {
            if let hit {
                HStack {
                    Button(hit.projectName) { model.navigate(to: hit.project) }.buttonStyle(.link)
                    Spacer()
                    Button { model.showResults(words) } label: { Image(systemName: "xmark") }
                        .buttonStyle(.plain).accessibilityLabel("Close detail")
                }.padding(16)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(verbatim: hit.record.title ?? "").font(.title2.bold())
                        Text(verbatim: hit.record.content ?? "")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16).textSelection(.enabled)
                }
            } else {
                Spacer()
            }
        }
    }
}
