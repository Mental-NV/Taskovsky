import SwiftUI
import TaskovskySync

struct AccountTimelineDisplay: Equatable, Codable {
    enum ColorBy: String, Codable { case list, priority, tag, neutral }
    var group: PersonalProjectTimeline.Group = .ungrouped
    var color = ColorBy.list
    var weeks = false
    var checklist = false

    func hex(_ block: PersonalProjectTimeline.Block, list: String) -> String {
        switch color {
        case .list: list
        case .neutral: "#6A7482"
        case .tag: block.tagColor ?? "#9CA5B1"
        case .priority:
            switch block.row.record.priority ?? .none {
            case .high: "#E13E39"
            case .medium: "#E99A16"
            case .low: "#4772FA"
            case .none: "#9CA5B1"
            }
        }
    }
}

struct AccountTimelineDisplayControls: View {
    typealias Display = AccountTimelineDisplay
    @ObservedObject var model: MacAccount
    let project: String
    let session: UUID
    let ru: Bool
    let dismiss: () -> Void
    @FocusState private var colorFocus: Bool

    private func option<T>(_ path: WritableKeyPath<Display, T>) -> Binding<T> {
        Binding(get: { (model.navigation?.timelineDisplay ?? Display())[keyPath: path] }, set: { value in
            guard var settings = model.navigation?.timelineDisplay else { return }
            settings[keyPath: path] = value
            model.setTimelineDisplay(settings, project: project, session: session)
        })
    }

    private func toggle(_ title: String, _ id: String, _ value: Binding<Bool>) -> some View {
        Toggle(title, isOn: value)
            .accessibilityIdentifier(id)
            .focusable(true, interactions: .edit)
            .onKeyPress(.space) {
                Task { @MainActor in value.wrappedValue.toggle() }
                return .handled
            }
    }

    var body: some View {
        let color = option(\.color)
        let label = ru ? "Цвет блоков задач" : "Task block color"
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Отображение шкалы времени" : "Timeline display").font(.headline)
            LabeledContent(label) {
                AccountChoiceField(identifier: "TimelineColor", label: label,
                    values: [("list", ru ? "Цвет списка" : "List color"),
                             ("priority", ru ? "Цвет приоритета" : "Priority color"),
                             ("tag", ru ? "Цвет тега" : "Tag color"),
                             ("neutral", ru ? "Без цвета" : "No color")],
                    selection: Binding(get: { color.wrappedValue.rawValue }, set: { value in
                        if let next = Display.ColorBy(rawValue: value) { color.wrappedValue = next }
                    }), allowsBoundaryKeys: true)
                    .frame(width: ru ? 164 : 138).focused($colorFocus)
            }
            toggle(ru ? "Дни недели" : "Weekday labels", "TimelineWeekdayLabels", Binding(
                get: { model.navigation?.timelineShowsWeekdays ?? true },
                set: { model.setTimelineWeekdays($0, project: project, session: session) }
            ))
            toggle(ru ? "Номера недель" : "Week numbers", "TimelineShowWeek", option(\.weeks))
            toggle(ru ? "Даты пунктов списка" : "Checklist dates", "TimelineShowChecklist", option(\.checklist))
            Button(ru ? "Готово" : "Done", action: dismiss).keyboardShortcut(.cancelAction)
        }
        .fixedSize().padding()
        .task { await Task.yield(); colorFocus = true }
        .onKeyPress(.escape) { dismiss(); return .handled }
        .onExitCommand(perform: dismiss)
    }
}
