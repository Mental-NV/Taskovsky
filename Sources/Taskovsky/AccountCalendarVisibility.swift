import SwiftUI
import TaskovskySync

/// Changes apply immediately. Escape closes the sheet and keeps earlier choices.
struct AccountCalendarVisibility: View {
    @Binding var showFuture: Bool
    @Binding var showCountdowns: Bool
    @Binding var activity: AccountCalendarActivity
    @Binding var display: AccountCalendarDisplay
    var saveFailed = false
    let close: () -> Void

    enum Tab: String, CaseIterable {
        case visibility = "Visibility", appearance = "Appearance", icons = "ItemIcons"

        func label(_ ru: Bool) -> String {
            switch self {
            case .visibility: ru ? "Видимость" : "Visibility"
            case .appearance: ru ? "Оформление" : "Appearance"
            case .icons: ru ? "Значки" : "Item icons"
            }
        }
    }
    @State var tab: Tab = .visibility
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private enum Field: Hashable {
        case tab(Tab), weekends, completed, subtasks, checklist, future, countdowns, habits, focus
        case style, year, colors, icon(AccountCalendarDisplay.Kind), close
    }
    @FocusState private var focus: Field?
    private var fields: [Field] {
        switch tab {
        case .visibility: [.weekends, .completed, .subtasks, .checklist, .future, .countdowns, .habits, .focus]
        case .appearance: [.style, .year, .colors]
        case .icons: AccountCalendarDisplay.Kind.allCases.map(Field.icon)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Отображение календаря" : "Calendar display options").font(.headline)
            HStack(spacing: 1) {
                ForEach(Tab.allCases, id: \.self) { value in
                    Button {
                        select(value)
                    } label: {
                        Text(value.label(ru)).lineLimit(1).minimumScaleFactor(0.9)
                            .frame(maxWidth: .infinity, minHeight: 26).contentShape(Rectangle())
                            .background(tab == value ? Color.accentColor.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain).focusable(value == tab, interactions: .edit).focused($focus, equals: .tab(value))
                    .accessibilityIdentifier("CalendarDisplay" + value.rawValue)
                    .accessibilityAddTraits(tab == value ? .isSelected : [])
                    .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
                        let tabs = Tab.allCases
                        let i = tabs.firstIndex(of: value) ?? 0
                        select(tabs[(i + (press.key == .rightArrow ? 1 : tabs.count - 1)) % tabs.count])
                        return .handled
                    }
                    .onKeyPress(keys: [.return, .space]) { _ in select(value); return .handled }
                }
            }
            .padding(2).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        switch tab {
                        case .visibility: visibility
                        case .appearance: appearance
                        case .icons: icons
                        }
                    }.padding(5).frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: focus) { _, value in
                    if let value, fields.contains(value) { reader.scrollTo(value) }
                }
            }
            Divider()
            if saveFailed { CalendarSaveWarning() }
            HStack {
                Spacer()
                Button(ru ? "Закрыть" : "Close", action: close)
                    .focusable(true, interactions: .edit).focused($focus, equals: .close)
                    .onKeyPress(keys: [.space, .return]) { _ in close(); return .handled }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CloseCalendarDisplay")
            }
        }
        .toggleStyle(.checkbox).padding(18).frame(width: 344, height: 392)
        .task(id: tab) { focus = .tab(tab) }
        .onKeyPress(keys: [.tab]) { press in
            let order: [Field] = [.tab(tab)] + fields + [.close]
            let i = order.firstIndex(of: focus ?? .tab(tab)) ?? 0
            focus = order[(i + (press.modifiers.contains(.shift) ? order.count - 1 : 1)) % order.count]
            return .handled
        }
    }

    private func select(_ value: Tab) {
        tab = value
        focus = .tab(value)
    }

    private func toggle(_ field: Field, _ id: String, _ label: String, _ flag: Binding<Bool>) -> some View {
        Toggle(isOn: flag) { Text(label).fixedSize(horizontal: false, vertical: true) }
            .focusable(true, interactions: .edit).focused($focus, equals: field)
            .onKeyPress(.space) { flag.wrappedValue.toggle(); return .handled }
            .accessibilityIdentifier("Calendar" + id).frame(minHeight: 22).id(field)
    }

    @ViewBuilder private var visibility: some View {
        toggle(.weekends, "ShowWeekends", ru ? "Показывать выходные" : "Show weekends", $display.weekends)
        toggle(.completed, "DisplayCompleted", ru ? "Показывать выполненные" : "Show completed", $activity.completed)
        toggle(.subtasks, "ShowSubtasks", ru ? "Показывать подзадачи" : "Show subtasks", $display.subtasks)
        toggle(.checklist, "ShowChecklist", ru ? "Показывать пункты с датой" : "Show dated checklist items", $display.checklist)
        toggle(.future, "DisplayFuture", ru ? "Показывать будущие повторения" : "Show future occurrences", $showFuture)
        toggle(.countdowns, "DisplayCountdowns", ru ? "Показывать обратный отсчёт" : "Show countdowns", $showCountdowns)
        toggle(.habits, "DisplayHabits", ru ? "Показывать привычки" : "Show habits", $activity.habits)
        toggle(.focus, "DisplayFocus", ru ? "Показывать фокус-сессии" : "Show focus records", $activity.focus)
    }

    private func choice(_ field: Field, _ id: String, _ label: String,
                        _ values: [(String, String)], _ selection: Binding<String>) -> some View {
        GridRow {
            Text(label).fixedSize()
            AccountChoiceField(identifier: id, label: label, values: values, selection: selection)
                .focused($focus, equals: field).id(field)
        }
    }

    private var appearance: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 18) {
            choice(.style, "CalendarItemStyle", ru ? "Вид элементов" : "Item style",
                   [("classic", ru ? "Классический" : "Classic"), ("modern", ru ? "Современный" : "Modern")],
                   .init(get: { display.modern ? "modern" : "classic" }, set: { display.modern = $0 == "modern" }))
            choice(.year, "CalendarYearStyle", ru ? "Вид года" : "Year view",
                   [("standard", ru ? "Обычный" : "Standard"), ("heatmap", ru ? "Тепловая карта" : "Heat map")],
                   .init(get: { display.standardYear ? "standard" : "heatmap" }, set: { display.standardYear = $0 == "standard" }))
            choice(.colors, "CalendarTaskColors", ru ? "Цвета задач" : "Task colors",
                   [("list", ru ? "По списку" : "By list"), ("tag", ru ? "По тегу" : "By tag"),
                    ("priority", ru ? "По приоритету" : "By priority")],
                   .init(get: { display.colors.rawValue }, set: { if let c = AccountCalendarDisplay.Colors(rawValue: $0) { display.colors = c } }))
        }.padding(.top, 4)
    }

    private var icons: some View {
        ForEach(AccountCalendarDisplay.Kind.allCases, id: \.self) { kind in
            toggle(.icon(kind), "Icon-" + kind.rawValue, kind.label(ru), Binding(get: {
                display.icons.contains(kind)
            }, set: { enabled in
                if enabled { display.icons.insert(kind) } else { display.icons.remove(kind) }
            }))
        }
    }
}

struct CalendarSaveWarning: View {
    @Environment(\.locale) private var locale

    var body: some View {
        Text(locale.language.languageCode?.identifier == "ru"
             ? "Не удалось сохранить вид календаря. Изменения могут исчезнуть после перезапуска."
             : "Couldn’t save this Calendar view. Changes may be lost on restart.")
            .font(.callout).foregroundStyle(.red)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("CalendarSaveWarning")
    }
}

private extension AccountCalendarDisplay.Kind {
    func label(_ ru: Bool) -> String {
        switch self {
        case .task: ru ? "Задача" : "Task"
        case .event: ru ? "Событие календаря" : "Calendar event"
        case .note: ru ? "Заметка" : "Note"
        case .habit: ru ? "Привычка" : "Habit"
        case .focusRecord: ru ? "Сеанс фокусировки" : "Focus record"
        case .countdown: ru ? "Обратный отсчёт" : "Countdown"
        case .course: ru ? "Занятие" : "Course"
        }
    }
}

struct CalendarItemIcon: View {
    let kind: AccountCalendarDisplay.Kind
    let record: AccountRecord

    private var symbol: String {
        switch kind {
        case .task: record.calendarStep == nil ? "checkmark" : "square"
        case .note: "note.text"
        case .event, .course: "calendar"
        case .habit: "diamond"
        case .focusRecord: "clock"
        case .countdown: "hourglass"
        }
    }

    var body: some View {
        Group {
            if let icon = record.countdownIcon {
                if icon == "countdown_taskovsky" {
                    Image(nsImage: NSApp.applicationIconImage).resizable().scaledToFit().frame(height: 14)
                } else {
                    Text(verbatim: CalendarCountdownGlyph.symbols[icon] ?? icon)
                        .font(.system(size: 11)).lineLimit(1)
                }
            } else {
                Image(systemName: symbol).font(.system(size: 11))
            }
        }.frame(width: 14).accessibilityHidden(true)
    }
}
