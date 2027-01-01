import SwiftUI
import TaskovskySync

struct AccountCalendarZoneEditor: View {
    struct Draft: Identifiable {
        let id: UUID
        let device: TimeZone
        let saved: AccountCalendarZones
    }

    let draft: Draft
    var ru: Bool
    let finish: (AccountCalendarZones?) -> Void
    @State private var value: AccountCalendarZones
    @State private var selected: String?
    @State private var query = ""
    @State private var choice = ""
    @FocusState private var searching: Bool

    init(draft: Draft, ru: Bool, finish: @escaping (AccountCalendarZones?) -> Void) {
        self.draft = draft
        self.ru = ru
        self.finish = finish
        _value = State(initialValue: draft.saved.normalized(for: draft.device))
    }

    private func action(_ name: String, _ title: String, enabled: Bool = true,
                        perform: @escaping () -> Void) -> some View {
        Button(title, action: perform)
            .focusable(true, interactions: .edit)
            .onKeyPress(keys: [.space, .return]) { _ in
                guard enabled else { return .ignored }
                perform()
                return .handled
            }
            .disabled(!enabled)
            .accessibilityIdentifier("CalendarZone" + name)
    }

    var body: some View {
        let choices = value.choices(matching: query, device: draft.device)
        let current = choices.count == 1 ? choices[0] : choice
        let index = selected.flatMap { value.ids.firstIndex(of: $0) }
        VStack(alignment: .leading, spacing: 10) {
            Text(ru ? "Часовые пояса календаря" : "Calendar time zones").font(.headline)
            Toggle(ru ? "Показывать дополнительные часовые пояса" : "Show additional time zones", isOn: $value.visible)
                .toggleStyle(.checkbox).focusable(true, interactions: .edit)
                .onKeyPress(.space) { value.visible.toggle(); return .handled }
                .accessibilityIdentifier("CalendarShowTimeZones")
            Text((ru ? "Местный часовой пояс" : "Local time zone") + " · " + draft.device.identifier)
                .foregroundStyle(.secondary)
            AccountZoneList(identifier: "CalendarZoneOrder", rows: value.ids.map { .init(id: $0, label: $0) },
                            selection: $selected)
                .frame(height: 118)
            HStack {
                action("Up", ru ? "Выше" : "Move up", enabled: index != nil && index != 0) {
                    if let selected { value.move(selected, up: true) }
                }
                action("Down", ru ? "Ниже" : "Move down", enabled: index != nil && index != value.ids.count - 1) {
                    if let selected { value.move(selected, up: false) }
                }
                Spacer()
                action("Remove", ru ? "Удалить" : "Remove", enabled: index != nil) {
                    if let id = selected { selected = value.remove(id) }
                }
            }
            Divider()
            TextField(ru ? "Найти часовой пояс" : "Find a time zone", text: $query)
                .textFieldStyle(.roundedBorder).focused($searching)
                .onChange(of: query) { _, _ in choice = "" }
                .accessibilityIdentifier("CalendarZoneSearch")
            HStack {
                let prompt = ru ? "Добавить часовой пояс" : "Add a time zone"
                let empty = choices.isEmpty ? (ru ? "Ничего не найдено" : "No matches") : prompt
                AccountChoiceField(identifier: "CalendarZoneChoice", label: prompt,
                                   values: (choices.count == 1 ? [] : [("", empty)]) + choices.map { ($0, $0) },
                                   selection: Binding(get: { current }, set: { choice = $0 }), allowsBoundaryKeys: true)
                    .disabled(choices.isEmpty)
                action("Add", ru ? "Добавить" : "Add",
                       enabled: choices.contains(current) && value.ids.count < AccountCalendarZones.limit) {
                    guard value.append(current, device: draft.device) else { return }
                    selected = current
                    query = ""
                    choice = ""
                    searching = true
                }
            }
            HStack {
                Spacer()
                action("Cancel", ru ? "Отмена" : "Cancel") { finish(nil) }.keyboardShortcut(.cancelAction)
                action("Save", ru ? "Сохранить" : "Save") { finish(value) }.keyboardShortcut(.defaultAction)
            }.padding(.top, 6)
        }
        .padding(20).frame(width: 410)
        .task { await Task.yield(); searching = true }
    }
}
