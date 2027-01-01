import SwiftUI
import TaskovskySync

private typealias Choice = PersonalFilterRule.Choice
private typealias Field = PersonalFilterRule.Field

/// Keep the transient picker separate from the sheet. Escape, an outside
/// click or a cancelled picker cannot change a clause in the draft.
@MainActor @Observable final class FilterSelectionDraft {
    var chosen: [PersonalFilterRule.Choice]
    var from: Int? = 0
    var to: Int? = 7
    var start = ""
    var through = ""

    init(_ choices: [PersonalFilterRule.Choice]) {
        chosen = choices
        for choice in choices {
            switch choice {
            case .relative(let a, let b): from = a; to = b
            case .span(let a, let b): start = a; through = b
            default: break
            }
        }
    }

    var rolling: Bool { chosen.contains { if case .relative = $0 { true } else { false } } }
    var fixed: Bool { chosen.contains { if case .span = $0 { true } else { false } } }

    func duration(_ on: Bool) {
        chosen.removeAll { if case .relative = $0 { true } else { false } }
        if let from, let to, to < from { self.to = from }
        if on { chosen.append(.relative(from, to)) }
    }

    func span(_ on: Bool) {
        chosen.removeAll { if case .span = $0 { true } else { false } }
        if on { chosen.append(.span(start, through)) }
    }

    var invalid: Bool {
        guard fixed else { return false }
        guard let first = AccountDay(start), let last = AccountDay(through) else { return true }
        return first > last
    }
}

struct FilterLabels {
    typealias Field = PersonalFilterRule.Field
    typealias Choice = PersonalFilterRule.Choice
    let options: FilterChoices
    let ru: Bool

    func title(_ field: Field) -> String {
        switch field {
        case .lists: ru ? "Списки" : "Lists"
        case .tags: ru ? "Теги" : "Tags"
        case .dates: ru ? "Дата" : "Date"
        case .priority: ru ? "Приоритет" : "Priority"
        case .assignee: ru ? "Исполнитель" : "Assignee"
        case .type: ru ? "Тип" : "Type"
        case .status: ru ? "Статус" : "Status"
        case .keyword: ru ? "Ключевое слово" : "Keyword"
        }
    }

    func offset(_ day: Int?) -> String {
        guard let day else { return "—" }
        switch day {
        case -1: return ru ? "Вчера" : "Yesterday"
        case 0: return ru ? "Сегодня" : "Today"
        case 1: return ru ? "Завтра" : "Tomorrow"
        default: return (ru ? "Сегодня " : "Today ") + (day > 0 ? "+" : "") + String(day)
        }
    }

    func label(_ choice: Choice) -> String {
        let unavailable = ru ? "Недоступно" : "Unavailable"
        switch choice {
        case .folder, .project:
            guard let row = options.lists.first(where: { $0.choice == choice }) else { return unavailable }
            return row.name ?? (ru ? "Входящие" : "Inbox")
        case .tag: return options.tags.first(where: { $0.choice == choice })?.name ?? unavailable
        case .tagged(true): return ru ? "С тегами" : "With tags"
        case .tagged(false): return ru ? "Без тегов" : "Without tags"
        case .priority(0): return ru ? "Без приоритета" : "No priority"
        case .priority(let n): return CapturePriority(rawValue: n)?.detailLabel(ru) ?? unavailable
        case .assignee("me"): return ru ? "Назначено мне" : "Assigned to me"
        case .assignee("others"): return ru ? "Назначено другим" : "Assigned to others"
        case .assignee("assigned"): return ru ? "Назначено" : "Assigned"
        case .assignee("unassigned"): return ru ? "Без исполнителя" : "Unassigned"
        case .assignee: return options.people.first(where: { $0.choice == choice })?.name ?? unavailable
        case .type(let type): return type == "note" ? (ru ? "Заметка" : "Note") : (ru ? "Задача" : "Task")
        case .status("open"): return ru ? "Открытые" : "Open"
        case .status("completed"): return ru ? "Выполненные" : "Completed"
        case .status: return ru ? "Отменённые" : "Abandoned"
        case .period("nextMonth"): return ru ? "В следующем месяце" : "Next month"
        case .period("overdue"): return ru ? "Просрочено" : "Overdue"
        case .period("recurring"): return ru ? "Повторяющиеся" : "Recurring"
        case .period("later"): return ru ? "Послезавтра или позже" : "In two days or later"
        case .period(let id):
            guard let period = AccountSearch.Filters.Period(rawValue: id) else { return unavailable }
            return AccountSearchFacets.periodLabel(period, ru: ru)
        case .due(let day): return day ?? (ru ? "Без срока" : "No due date")
        case .relative(let a, let b):
            func days(_ value: Int?) -> String {
                guard let value else { return "…" }
                if value == 0 { return offset(value) }
                return (value > 0 ? "+" : "") + String(value) + (ru ? " дн." : " d")
            }
            return days(a) + " → " + days(b)
        case .span(let a, let b): return a + " – " + b
        }
    }

    func items(_ field: Field) -> [Choice] {
        switch field {
        case .lists: return options.lists.map(\.choice)
        case .tags: return [.tagged(true), .tagged(false)] + options.tags.map(\.choice)
        case .priority: return CapturePriority.allCases.map { .priority($0.rawValue) }
        case .assignee: return ["me", "others", "assigned", "unassigned"].map(Choice.assignee) + options.people.map(\.choice)
        case .type: return [.type("task"), .type("note")]
        case .status: return ["open", "completed", "abandoned"].map(Choice.status)
        case .dates:
            let ids = AccountSearch.Filters.Period.allCases.filter { $0 != .custom }.map(\.rawValue)
            return (ids + ["nextMonth", "overdue", "recurring", "later"]).map(Choice.period)
        case .keyword: return []
        }
    }
}

struct NormalFilterFields: View {
    @Binding var rule: PersonalFilterRule
    @Binding var field: PersonalFilterRule.Field?
    let options: FilterChoices
    let team: Bool
    let firstWeekday: Int
    @FocusState private var focus: Field?
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var labels: FilterLabels { FilterLabels(options: options, ru: ru) }

    var body: some View {
        let visible = Field.allCases.filter { field in
            if !rule[field].isEmpty { return true }
            switch field {
            case .keyword, .status: return false
            case .assignee: return team && !options.people.isEmpty
            case .tags: return !options.tags.isEmpty
            default: return true
            }
        }
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
            ForEach(visible, id: \.self) { category in
                trigger(category)
            }
        }.padding(.vertical, 5)
    }

    private func trigger(_ category: Field) -> some View {
        let selected = rule[category]
        let summary = selected.isEmpty ? (ru ? "Все" : "All") : selected.map(labels.label).joined(separator: ", ")
        let title = labels.title(category)
        func show() { field = category }
        return Button(action: show) {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.caption).foregroundStyle(.secondary)
                    Text(verbatim: summary).font(.callout)
                        .foregroundStyle(selected.isEmpty ? Color.primary : Color.accentColor)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.secondary)
            }.lineLimit(1).padding(.horizontal, 8).frame(height: 38)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(true, interactions: .edit).focused($focus, equals: category)
        .onKeyPress(keys: [.space, .return]) { _ in show(); return .handled }
        .help(summary).accessibilityLabel(title).accessibilityValue(summary)
        .accessibilityIdentifier("Filter-" + category.rawValue)
        .popover(isPresented: Binding(get: { field == category }, set: { if !$0 && field == category { field = nil } })) {
            NormalFilterPicker(category: category, options: options, firstWeekday: firstWeekday,
                               draft: FilterSelectionDraft(selected)) { choices in
                if let choices { rule[category] = choices }
                field = nil
            }
        }
        .onChange(of: field) { old, new in if old == category && new == nil { focus = category } }
    }
}

struct NormalFilterPicker: View {
    let category: PersonalFilterRule.Field
    let options: FilterChoices
    let firstWeekday: Int
    @State var draft: FilterSelectionDraft
    var normal = true
    let close: ([PersonalFilterRule.Choice]?) -> Void
    @FocusState private var allFocused: Bool
    @State private var dateField: AccountSearchFacets.Bound?
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var labels: FilterLabels { FilterLabels(options: options, ru: ru) }
    private var items: [Choice] {
        let base = labels.items(category)
        return base + draft.chosen.filter {
            switch $0 {
            case .relative, .span: false
            default: !base.contains($0)
            }
        }
    }

    private func cancel() {
        if dateField != nil { dateField = nil }
        else { close(nil) }
    }

    var body: some View {
        VStack(spacing: 9) {
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    check(ru ? "Все" : "All", state: draft.chosen.isEmpty ? .checked : .off) { draft.chosen = [] }
                        .focused($allFocused).accessibilityIdentifier("FilterChoice-all")
                    Divider().padding(.vertical, 4)
                    ForEach(items, id: \.self) { choice in
                        let nested = options.lists.first(where: { $0.choice == choice })?.parent != nil
                        check(labels.label(choice), state: options.state(of: choice, in: draft.chosen)) {
                            options.toggle(choice, in: &draft.chosen, normal: normal)
                        }
                        .padding(.leading, nested ? 20 : 0)
                        .accessibilityIdentifier("FilterChoice-\(choice)")
                    }
                    if category == .dates { dateRanges }
                }.padding(.horizontal, 3)
            }.frame(height: category == .dates ? 326 : min(318, CGFloat(items.count + 1) * 30 + 10))
            Divider()
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("FilterChoiceCancel")
                Button("OK") { if !draft.invalid { close(draft.chosen) } }
                    .keyboardShortcut(.defaultAction).disabled(draft.invalid).accessibilityIdentifier("FilterChoiceApply")
            }
        }.padding(14).frame(width: category == .dates ? 354 : 300)
            .onAppear { allFocused = true }
            .onExitCommand(perform: cancel)
    }

    private func check(_ title: String, state: FilterChoices.State, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: state == .checked ? "checkmark.square.fill" : state == .mixed ? "minus.square.fill" : "square")
                    .foregroundStyle(state == .off ? Color.secondary : Color.accentColor)
                Text(verbatim: title).lineLimit(1)
                Spacer(minLength: 0)
            }.padding(.horizontal, 4).frame(height: 29).contentShape(Rectangle())
        }.buttonStyle(.plain).focusable(true, interactions: .edit)
            .onKeyPress(.space) { action(); return .handled }
            .accessibilityLabel(title)
            .accessibilityValue(state == .checked ? (ru ? "Выбрано" : "Checked") :
                                state == .mixed ? (ru ? "Частично" : "Mixed") : (ru ? "Не выбрано" : "Unchecked"))
    }

    @ViewBuilder private var dateRanges: some View {
        check(ru ? "Длительность" : "Duration", state: draft.rolling ? .checked : .off) { draft.duration(!draft.rolling) }
            .accessibilityIdentifier("FilterChoice-duration")
        HStack { offset(true); offset(false) }
        check(ru ? "Диапазон дат" : "Date range", state: draft.fixed ? .checked : .off) { draft.span(!draft.fixed) }
            .accessibilityIdentifier("FilterChoice-span")
        HStack {
            AccountRangeBoundary(bound: .from, text: Binding(get: { draft.start }, set: {
                guard draft.start != $0 else { return }
                draft.start = $0; draft.span(true)
            }), dateField: $dateField, firstWeekday: firstWeekday, ru: ru)
            AccountRangeBoundary(bound: .through, text: Binding(get: { draft.through }, set: {
                guard draft.through != $0 else { return }
                draft.through = $0; draft.span(true)
            }), dateField: $dateField, firstWeekday: firstWeekday, ru: ru)
        }
        if draft.invalid { Text(ru ? "Проверьте диапазон дат." : "Check the date range.").foregroundStyle(.red).font(.caption) }
    }

    private func offset(_ start: Bool) -> some View {
        let label = start ? (ru ? "С" : "From") : (ru ? "По" : "Through")
        let choices = (-30...30).filter { start || $0 >= (draft.from ?? -30) }.map(Optional.some)
        return Picker(label, selection: Binding(get: { start ? draft.from : draft.to }, set: { value in
            if start { draft.from = value } else { draft.to = value }
            draft.duration(true)
        })) {
            ForEach(start ? [nil] + choices : choices + [nil], id: \.self) { day in
                Text(labels.offset(day)).tag(day)
            }
        }.accessibilityIdentifier(start ? "FilterOffsetFrom" : "FilterOffsetTo")
    }
}
