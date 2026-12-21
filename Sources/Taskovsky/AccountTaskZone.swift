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
    struct Row: Identifiable {
        let id: String
        let label: String
    }
    private let entries: [Row]
    private let current: String
    private let device: TimeZone
    let position: PersonalTaskDate.Position
    var query = "" { didSet { filter() } }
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
            ScrollViewReader { reader in
                List(choice.rows, selection: $choice.selected) { row in
                    Text(verbatim: row.label).lineLimit(1).minimumScaleFactor(0.85).tag(row.id)
                }
                .listStyle(.bordered).frame(height: 236).accessibilityIdentifier("Zones")
                .overlay {
                    if choice.rows.isEmpty {
                        Text(ru ? "Нет совпадений" : "No matching time zones").foregroundStyle(.secondary)
                    }
                }
                .onChange(of: choice.selected, initial: true) { _, value in
                    if let value { reader.scrollTo(value) }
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
