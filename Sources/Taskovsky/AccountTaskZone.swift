import SwiftUI
import TaskovskySync

extension TaskDateText {
    static func offset(_ seconds: Int) -> String {
        let v = abs(seconds)
        return (seconds < 0 ? "UTC−" : "UTC+") + String(format: "%02d:%02d", v / 3600, v / 60 % 60)
            + (v % 60 == 0 ? "" : String(format: ":%02d", v % 60))
    }

    static func preview(_ draft: PersonalTaskDate, ru: Bool) -> String {
        guard let points = try? draft.preview() else {
            return ru ? "Проверьте начало и срок." : "Check the start and due times."
        }
        return points.map { point in
            let name = point.due ? (ru ? "Срок" : "Due") : (ru ? "Начало" : "Start")
            var line = name + " · " + day(point.position.day, ru: ru, year: true)
            if !draft.allDay { line += " " + time(point.position.second, ru: ru) }
            if let seconds = point.offset { line += " · " + offset(seconds) }
            return line
        }.joined(separator: "\n")
    }
}

@MainActor @Observable final class AccountTaskZoneChoice {
    struct Row: Identifiable, Equatable {
        let id: String
        let label: String
    }
    private let entries: [Row]
    private let current: String
    private let device: TimeZone
    let position: PersonalTaskDate.Position
    var query = "" { didSet { if query != oldValue { filter() } } }
    private(set) var rows: [Row] = []
    var selected: String?

    init(draft: PersonalTaskDate, advanced: Bool, device: TimeZone, recent: [String], ru: Bool) {
        self.device = device
        position = advanced ? draft.start ?? draft.current : draft.current
        current = draft.zone ?? ""
        var result: [Row] = []
        if draft.allDay { result.append(Row(id: "", label: ru ? "Часовой пояс устройства" : "Device time zone")) }
        var seen = Set<String>()
        let ids = [device.identifier, current] + recent + TimeZone.knownTimeZoneIdentifiers
        for id in ids where !id.isEmpty && seen.insert(id).inserted {
            guard TimeZone(identifier: id) != nil else { continue }
            let suffix = id == device.identifier ? (ru ? " (местный)" : " (local)") : ""
            result.append(Row(id: id, label: id + suffix))
        }
        entries = result
        filter()
    }

    private func filter() {
        func normalized(_ text: String) -> String { text.replacingOccurrences(of: " ", with: "_").lowercased() }
        let key = normalized(query.trimmingCharacters(in: .whitespacesAndNewlines))
        rows = key.isEmpty ? entries : entries.filter { normalized($0.label).contains(key) }
        selected = rows.first(where: { $0.id == current })?.id ?? rows.first?.id
    }

    func step(_ delta: Int) {
        guard let index = rows.firstIndex(where: { $0.id == selected }) else { return }
        selected = rows[min(rows.count - 1, max(0, index + delta))].id
    }

    func summary(ru: Bool) -> String? {
        guard let selected, let target = selected.isEmpty ? device : TimeZone(identifier: selected),
              let offset = PersonalTaskDate.offset(at: position, in: target) else { return nil }
        return TaskDateText.offset(offset) + " · " + TaskDateText.day(position.day, ru: ru, year: true)
    }
}

struct AccountTaskZonePanel: View {
    @ObservedObject var model: MacAccount
    let editor: AccountTaskDateEditor
    @Bindable var choice: AccountTaskZoneChoice
    let ru: Bool
    @FocusState private var searching: Bool

    var body: some View {
        VStack(spacing: 12) {
            Text(ru ? "Часовой пояс" : "Time zone").font(.headline)
            TextField(ru ? "Найти часовой пояс" : "Find time zone", text: $choice.query)
                .textFieldStyle(.roundedBorder).focused($searching).accessibilityIdentifier("FindZone")
                .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { key in
                    choice.step(key.key == .downArrow ? 1 : -1)
                    return .handled
                }
                .onSubmit { model.selectTaskZone(choice, for: editor) }
            AccountZoneList(rows: choice.rows, selection: $choice.selected)
                .frame(height: 236).accessibilityIdentifier("Zones")
                .overlay {
                    if choice.rows.isEmpty {
                        Text(ru ? "Нет совпадений" : "No matching time zones").foregroundStyle(.secondary)
                    }
                }
            if let summary = choice.summary(ru: ru) {
                Text(verbatim: summary).monospacedDigit().foregroundStyle(.secondary)
                    .accessibilityIdentifier("ZoneOffsetSummary")
            }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { editor.zoneChoice = nil }.keyboardShortcut(.cancelAction)
                Button(ru ? "Выбрать" : "Select") { model.selectTaskZone(choice, for: editor) }
                    .keyboardShortcut(.defaultAction).disabled(choice.selected == nil).accessibilityIdentifier("SelectZone")
            }
        }
        .onExitCommand { editor.zoneChoice = nil }
        .task { await Task.yield(); searching = true }
    }
}

/// The SwiftUI List reenters the table delegate while sizing the popover.
/// Use fixed native rows and apply a search result before its selection.
private struct AccountZoneList: NSViewRepresentable {
    typealias Row = AccountTaskZoneChoice.Row
    let rows: [Row]
    @Binding var selection: String?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let table = NSTableView()
        table.headerView = nil
        table.style = .inset
        table.rowHeight = 24
        let column = NSTableColumn(identifier: .init("Zone"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.delegate = context.coordinator
        table.dataSource = context.coordinator
        table.setAccessibilityIdentifier("Zones")
        scroll.documentView = table
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let table = scroll.documentView as? NSTableView else { return }
        let coordinator = context.coordinator
        coordinator.selection = nil
        defer { coordinator.selection = $selection }
        let reload = coordinator.rows != rows
        if reload {
            coordinator.rows = rows
            table.reloadData()
        }
        guard let index = rows.firstIndex(where: { $0.id == selection }) else {
            table.deselectAll(nil)
            return
        }
        if reload || table.selectedRow != index {
            table.selectRowIndexes([index], byExtendingSelection: false)
            // The initially selected device or current zone already leads
            // the list. Its scroll view can still have zero height here.
            if index >= 3 || table.visibleRect.height > 0 { table.scrollRowToVisible(index) }
        }
    }

    @MainActor final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var rows: [Row] = []
        var selection: Binding<String?>?

        func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

        func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
            guard rows.indices.contains(row), let id = column?.identifier else { return nil }
            let label = tableView.makeView(withIdentifier: id, owner: self) as? NSTextField
                ?? NSTextField(labelWithString: "")
            label.identifier = id
            label.lineBreakMode = .byTruncatingTail
            label.stringValue = rows[row].label
            label.toolTip = rows[row].label
            return label
        }

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard let table = notification.object as? NSTableView, rows.indices.contains(table.selectedRow) else { return }
            selection?.wrappedValue = rows[table.selectedRow].id
        }
    }
}
