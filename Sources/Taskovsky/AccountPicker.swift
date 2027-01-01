import SwiftUI
import TaskovskySync

/// One sheet belongs to one workspace session. Choices use stable identities
/// even when a refresh moves the corresponding rows.
@MainActor @Observable final class AccountPicker: Identifiable {
    enum Mode { case commands, search }
    enum Choice: Hashable {
        case tasks, calendar, search, quickAdd, inbox, results, history(String)
        case project(String), task(RecordKey), filter(String), moreTasks, moreLists, moreFilters
    }
    struct Row: Identifiable {
        let id: Choice
        let title: String
        let symbol: String
        var context = ""
        var project: String?
    }
    let id = UUID()
    let session: UUID
    let generation: String
    private(set) var mode: Mode
    private(set) var text = ""
    var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private(set) var rows = [Row]()
    private(set) var selected: Choice?
    private var expanded = Set<Choice>()
    private var index: AccountSearch?
    private var saved = [PersonalSavedFilter]()
    private var lists: [PersonalLists.ListEntry] = []
    private var recent = [String]()

    init(_ mode: Mode, workspace: AccountWorkspace, projects: PersonalLists, history: [String]) {
        self.mode = mode
        session = workspace.session
        generation = workspace.state.generation
        refresh(workspace, projects: projects, history: history)
    }

    func belongs(to workspace: AccountWorkspace) -> Bool {
        session == workspace.session && generation == workspace.state.generation && workspace.state.schema == 3
    }

    func refresh(_ workspace: AccountWorkspace, projects: PersonalLists, history: [String]) {
        guard belongs(to: workspace) else { return }
        index = mode == .search ? AccountSearch(workspace) : nil
        let ranks = Dictionary(uniqueKeysWithValues: workspace.state.records.values.compactMap { row -> (String, Int64)? in
            guard row.key.profile == workspace.profile, row.key.scope == .personal, row.key.kind == "project" else { return nil }
            return (row.key.id, row.rank ?? 0)
        })
        lists = projects.entries.filter { !$0.archived }.sorted { a, b in
            let left = ranks[a.id] ?? 0, right = ranks[b.id] ?? 0
            return left == right ? a.id.utf16.lexicographicallyPrecedes(b.id.utf16) : left < right
        }
        saved = PersonalSavedFilter.all(in: workspace).filter { $0.rule != nil }
        recent = history
        rebuild()
    }

    func change(_ value: String) {
        text = value
        selected = nil
        expanded.removeAll()
        rebuild()
    }

    func expand(_ choice: Choice) {
        expanded.insert(choice)
        selected = nil
        rebuild()
    }

    func move(_ step: Int) {
        guard !rows.isEmpty else { return }
        let current = rows.firstIndex { $0.id == selected } ?? -1
        if mode == .commands {
            let position = step > 0 ? (current + 1) % rows.count : current <= 0 ? rows.count - 1 : current - 1
            selected = rows[position].id
        } else {
            let next = current + step
            selected = next < -1 ? rows.last?.id : rows.indices.contains(next) ? rows[next].id : nil
        }
    }

    var enter: Choice? { selected ?? (mode == .search || !words.isEmpty ? .results : nil) }

    private func rebuild() {
        let query = words
        rows.removeAll(keepingCapacity: true)
        switch mode {
        case .commands:
            func command(_ id: Choice, _ label: String, _ symbol: String, shortcut: String = "") {
                if query.isEmpty || label.localizedCaseInsensitiveContains(query) || shortcut.localizedCaseInsensitiveContains(query) {
                    rows.append(Row(id: id, title: label, symbol: symbol, context: shortcut))
                }
            }
            command(.tasks, "Task", "checkmark.square")
            command(.calendar, "Calendar", "calendar")
            command(.search, "Go to Search", "magnifyingglass", shortcut: "⌘F")
            command(.quickAdd, "Quick Add", "plus.square")
            command(.inbox, "Go to Inbox", "tray")
            if !query.isEmpty {
                for list in lists where list.name.localizedCaseInsensitiveContains(query) {
                    rows.append(Row(id: .project(list.id), title: list.name, symbol: "list.bullet"))
                }
                for item in saved where item.name.localizedCaseInsensitiveContains(query) {
                    rows.append(Row(id: .filter(item.id), title: item.name, symbol: "line.3.horizontal.decrease"))
                }
                rows.append(Row(id: .results, title: "Search \"\(query.lowercased(with: .current))\"", symbol: "magnifyingglass"))
            }
        case .search:
            if query.isEmpty {
                rows = recent.map { Row(id: .history($0), title: $0, symbol: "clock") }
            } else {
                let hits = index?.results(query) ?? []
                for (i, hit) in hits.enumerated() {
                    if i == 5 && !expanded.contains(.moreTasks) {
                        rows.append(Row(id: .moreTasks, title: "Load more", symbol: "ellipsis"))
                        break
                    }
                    rows.append(Row(id: .task(hit.id), title: hit.record.title ?? "", symbol: hit.isNote ? "note.text" : "checkmark.square",
                                    context: hit.projectName, project: hit.id.scope == .personal ? hit.project : nil))
                }
                let matches = lists.filter { $0.name.range(of: query, options: [.literal, .caseInsensitive]) != nil }
                for (i, list) in matches.enumerated() {
                    if i == 5 && !expanded.contains(.moreLists) {
                        rows.append(Row(id: .moreLists, title: "Load more", symbol: "ellipsis"))
                        break
                    }
                    rows.append(Row(id: .project(list.id), title: list.name, symbol: "list.bullet"))
                }
                let filters = saved.filter { $0.name.range(of: query, options: [.literal, .caseInsensitive]) != nil }
                for (i, filter) in filters.enumerated() {
                    if i == 5 && !expanded.contains(.moreFilters) {
                        rows.append(Row(id: .moreFilters, title: "Load more", symbol: "ellipsis"))
                        break
                    }
                    rows.append(Row(id: .filter(filter.id), title: filter.name, symbol: "line.3.horizontal.decrease"))
                }
            }
        }
        if !rows.contains(where: { $0.id == selected }) {
            selected = mode == .commands && query.isEmpty ? rows.first?.id : nil
        }
    }
}
