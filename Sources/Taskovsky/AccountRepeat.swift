import SwiftUI
import TaskovskySync

extension PersonalTaskOccurrence {
    func summary(ru: Bool) -> String {
        rule.label(ru: ru) + (ru ? " · Повтор \(number)" : " · Occurrence \(number)")
    }
}

extension PersonalTaskRepeat {
    func cadence(ru: Bool) -> String {
        if frequency == .custom { return ru ? "Выбранные даты" : "Custom dates" }
        if frequency == .yearly {
            if interval == 1 { return ru ? "Ежегодно" : "Yearly" }
            return ru ? "Каждые \(interval) г." : "Every \(interval) years"
        }
        if frequency == .monthly {
            if interval == 1 { return ru ? "Ежемесячно" : "Monthly" }
            return ru ? "Каждые \(interval) мес." : "Every \(interval) months"
        }
        let weekly = frequency == .weekly
        let name: String
        if interval == 1 {
            name = weekly ? (ru ? "Еженедельно" : "Weekly") : (ru ? "Ежедневно" : "Daily")
        } else if ru {
            name = "Каждые \(interval) " + (weekly ? "нед." : "дн.")
        } else {
            name = "Every \(interval) " + (weekly ? "weeks" : "days")
        }
        return name
    }

    func pickerLabel(ru: Bool) -> String {
        cadence(ru: ru) + (anchor == .completion ? (ru ? " после завершения" : " after completion") : "")
    }

    func label(ru: Bool, remaining: Int? = nil) -> String {
        let name = cadence(ru: ru)
        if let until { return name + (ru ? " · До " : " · Until ") + until.value }
        if let remaining { return name + (ru ? " · Осталось: \(remaining)" : " · \(remaining) left") }
        if let count { return name + (ru ? " · Повторов: \(count)" : count == 1 ? " · 1 occurrence" : " · \(count) occurrences") }
        return name
    }
}

@MainActor @Observable final class AccountRepeatEditor: Identifiable {
    enum Field { case interval, count, monthDays, weekdays, dates, ending }
    enum Mode { case dates, weekday, workday }
    enum Unit: Hashable {
        case frequency(PersonalTaskRepeat.Frequency?)
        case weekdays, weekends
    }
    private var shortcut: Unit?
    var unit: Unit {
        get { shortcut ?? .frequency(frequency) }
        set {
            switch newValue {
            case .frequency(let choice):
                frequency = choice
                shortcut = nil
            case .weekdays, .weekends:
                frequency = .weekly
                shortcut = newValue
                anchor = .scheduled
            }
            invalid = nil
        }
    }
    var anchor: PersonalTaskRepeat.Anchor { didSet { invalid = nil } }
    var skipWeekends: Bool
    var date: String { didSet { invalid = nil } }
    var allowsAnchor: Bool { frequency != .custom && shortcut == nil }
    var scheduled: Bool { anchor == .scheduled || !allowsAnchor }
    var showsSkip: Bool { allowsAnchor && !(scheduled && frequency == .monthly && mode == .workday) }
    var showsChoices: Bool {
        frequency == .custom || scheduled && shortcut == nil && (frequency == .monthly || frequency == .yearly || frequency == .weekly)
    }
    var frequency: PersonalTaskRepeat.Frequency? {
        didSet {
            if frequency != oldValue { invalid = nil }
            if frequency == .yearly, mode == .workday { mode = .dates }
            if frequency == .custom { interval = "1" }
        }
    }
    var interval: String { didSet { if interval != oldValue { invalid = nil } } }
    private let original: PersonalTaskRepeat?
    let firstWeekday: Int
    let start: AccountDay
    var mode: Mode { didSet { invalid = nil } }
    var workday: PersonalTaskRepeat.Workday
    var month: Int
    var ordinal: Int
    var weekdays: Set<Int> { didSet { invalid = nil } }
    var monthDays: Set<Int> { didSet { invalid = nil } }
    let extraDays: [Int]
    var dates: Set<AccountDay> { didSet { invalid = nil } }
    var pivot: AccountDay
    var priorUntil: AccountDay? { original?.until }
    var end: AccountRepeatEnding.Choice { didSet { if end != oldValue { invalid = nil } } }
    var counted: Bool {
        get { end == .count }
        set { end = newValue ? .count : .never }
    }
    var count: String { didSet { if count != oldValue { invalid = nil } } }
    private(set) var invalid: Field?

    init(_ rule: PersonalTaskRepeat?, start: AccountDay, firstWeekday: Int) {
        self.start = start
        self.firstWeekday = rule?.weekStart ?? firstWeekday
        anchor = rule?.anchor ?? .scheduled
        skipWeekends = rule?.skipWeekends ?? false
        date = rule?.until?.value ?? ""
        workday = rule?.workday ?? .first
        mode = rule?.workday == nil ? .dates : .workday
        let components = start.components
        month = components.month
        monthDays = [components.day]
        let days = rule?.weeklyDays ?? []
        weekdays = days.isEmpty ? [(start.weekday + 6) % 7 + 1] : Set(days)
        ordinal = 1
        dates = []
        pivot = start.adding(days: 1) ?? start
        var signed: [Int] = []
        switch rule?.selection {
        case let .monthDays(days, chosen):
            monthDays = Set(days)
            signed = days.filter { $0 < -1 }
            month = chosen ?? components.month
        case let .ordinal(position, days, chosen):
            mode = .weekday
            ordinal = position
            weekdays = Set(days)
            month = chosen ?? components.month
        case .dates(let values):
            dates = Set(values.filter { $0 > start })
        case nil: break
        }
        extraDays = signed
        frequency = rule?.frequency
        interval = String(rule?.interval ?? 1)
        original = rule
        end = rule?.count != nil ? .count : rule?.until != nil ? .date : .never
        count = String(rule?.count ?? 2)
    }

    var firstISO: Int { (firstWeekday + 5) % 7 + 1 }

    func toggle(_ date: AccountDay) {
        guard date > start else { return }
        if !dates.insert(date).inserted { dates.remove(date) }
    }

    func apply(_ accept: (PersonalTaskRepeat?) -> Void) {
        guard let frequency else { accept(nil); return }
        func number(_ text: String) -> Int {
            guard text.utf8.allSatisfy({ (48...57).contains($0) }) else { return 0 }
            return Int(text) ?? 0
        }
        let every = number(interval)
        guard (1...365).contains(every) else { invalid = .interval; return }
        let total = counted ? number(count) : nil
        if let total, !(1...10000).contains(total) { invalid = .count; return }
        let until = end == .date ? AccountDay(date) : nil
        if end == .date && (until == nil || (until ?? start) < start) { invalid = .ending; return }

        var selection: PersonalTaskRepeat.Selection?
        var day: PersonalTaskRepeat.Workday?
        var weekly = [Int]()
        let skip = showsSkip && skipWeekends
        if frequency == .custom {
            guard (1...1000).contains(dates.count), dates.allSatisfy({ $0 > start }) else { invalid = .dates; return }
            selection = .dates(dates.sorted())
        } else if scheduled && frequency == .weekly {
            switch unit {
            case .weekdays: weekly = [1, 2, 3, 4, 5]
            case .weekends: weekly = [6, 7]
            case .frequency:
                guard !weekdays.isEmpty else { invalid = .weekdays; return }
                weekly = weekdays.sorted()
            }
        } else if scheduled && (frequency == .monthly || frequency == .yearly) {
            let chosen = frequency == .yearly ? month : nil
            switch mode {
            case .dates:
                guard !monthDays.isEmpty else { invalid = .monthDays; return }
                selection = .monthDays(monthDays.sorted(), month: chosen)
            case .weekday:
                guard !weekdays.isEmpty else { invalid = .weekdays; return }
                selection = .ordinal(ordinal, weekdays: weekdays.sorted(), month: chosen)
            case .workday: day = workday
            }
        }
        do {
            let step = frequency == .custom ? 1 : every
            let rule = try PersonalTaskRepeat.editorRule(frequency, start: start, interval: step, count: total,
                                                          until: until, prior: original, firstWeekday: firstWeekday,
                                                          workday: day, selection: selection,
                                                          anchor: scheduled ? .scheduled : .completion,
                                                          skipWeekends: skip, weeklyDays: weekly)
            invalid = nil
            accept(rule)
        } catch PersonalTaskRepeat.Issue.interval { invalid = .interval }
        catch PersonalTaskRepeat.Issue.count { invalid = .count }
        catch { invalid = .ending }
    }

    func message(_ field: Field, ru: Bool) -> String {
        switch field {
        case .interval: ru ? "Введите интервал от 1 до 365." : "Choose an interval from 1 to 365."
        case .count: ru ? "Введите число от 1 до 10 000." : "Choose a count from 1 to 10,000."
        case .monthDays: ru ? "Выберите хотя бы один день месяца." : "Choose at least one day of the month."
        case .weekdays: ru ? "Выберите хотя бы один день недели." : "Choose at least one weekday."
        case .dates: ru ? "Выберите от 1 до 1 000 дат после начала." : "Choose 1 to 1,000 dates after the start."
        case .ending: ru ? "Дата окончания должна совпадать с датой начала или быть позже." : "Choose an end date on or after the start."
        }
    }
}

struct AccountRepeatPanel: View {
    @Bindable var editor: AccountRepeatEditor
    let ru: Bool
    let cancel: () -> Void
    let accept: (PersonalTaskRepeat?) -> Void
    var event = false
    @FocusState private var focus: AccountRepeatEditor.Field?
    @State private var calendarOpen = false

    private func apply() {
        editor.apply(accept)
        if let invalid = editor.invalid { focus = invalid }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Повтор" : "Repeat").font(.headline)
            Picker(ru ? "Частота" : "Frequency", selection: $editor.unit) {
                Text(ru ? "Нет" : "None").tag(AccountRepeatEditor.Unit.frequency(nil))
                Text(ru ? "Ежедневно" : "Daily").tag(AccountRepeatEditor.Unit.frequency(.daily))
                Text(ru ? "Еженедельно" : "Weekly").tag(AccountRepeatEditor.Unit.frequency(.weekly))
                Text(ru ? "Будни" : "Weekdays").tag(AccountRepeatEditor.Unit.weekdays)
                Text(ru ? "Выходные" : "Weekends").tag(AccountRepeatEditor.Unit.weekends)
                Text(ru ? "Ежемесячно" : "Monthly").tag(AccountRepeatEditor.Unit.frequency(.monthly))
                Text(ru ? "Ежегодно" : "Yearly").tag(AccountRepeatEditor.Unit.frequency(.yearly))
                Text(ru ? "Выбранные даты" : "Custom dates").tag(AccountRepeatEditor.Unit.frequency(.custom))
            }.pickerStyle(.menu).accessibilityIdentifier("RepeatFrequency")
            if let frequency = editor.frequency {
                if frequency != .custom {
                    HStack {
                        Text(ru ? "Интервал" : "Every")
                        TextField("1", text: $editor.interval)
                            .accessibilityLabel(ru ? "Интервал" : "Interval").accessibilityIdentifier("RepeatInterval")
                            .frame(width: 64).focused($focus, equals: .interval)
                        let unit = frequency == .yearly ? "year" : frequency == .monthly ? "month" : frequency == .weekly ? "week" : "day"
                        let short = frequency == .yearly ? "г." : frequency == .monthly ? "мес." : frequency == .weekly ? "нед." : "дн."
                        Text(ru ? short : unit + (editor.interval == "1" ? "" : "s"))
                    }
                }
                if frequency != .custom && !event {
                    Picker(ru ? "Отсчёт повтора" : "Repeat from", selection: $editor.anchor) {
                        Text(ru ? "По сроку выполнения" : "Scheduled date").tag(PersonalTaskRepeat.Anchor.scheduled)
                        Text(ru ? "По дате завершения" : "Completion date").tag(PersonalTaskRepeat.Anchor.completion)
                    }.labelsHidden().disabled(!editor.allowsAnchor).accessibilityIdentifier("RepeatAnchor")
                }
                if editor.showsChoices {
                    AccountPatternPicker(editor: editor, ru: ru)
                }
                if editor.showsSkip {
                    Toggle(ru ? "Пропускать выходные" : "Skip weekends", isOn: $editor.skipWeekends)
                        .accessibilityIdentifier("SkipWeekends")
                }
                Divider()
                Picker(ru ? "Окончание" : "Ends", selection: $editor.end) {
                    Text(ru ? "Никогда" : "Never").tag(AccountRepeatEnding.Choice.never)
                    Text(ru ? "Число повторов" : "After a fixed count").tag(AccountRepeatEnding.Choice.count)
                    Text(ru ? "По дату" : "On a date").tag(AccountRepeatEnding.Choice.date)
                }.accessibilityIdentifier("RepeatEnd")
                if editor.end == .date {
                    HStack {
                        Text(ru ? "До" : "Until")
                        TextField("YYYY-MM-DD", text: $editor.date)
                            .focused($focus, equals: .ending)
                            .accessibilityLabel(ru ? "Последняя дата повтора" : "Last repeat date")
                            .accessibilityIdentifier("Until")
                        Button { calendarOpen.toggle() } label: { Image(systemName: "calendar") }
                            .buttonStyle(.plain).accessibilityLabel(ru ? "Открыть календарь" : "Show calendar")
                            .popover(isPresented: $calendarOpen) {
                                AccountDatePicker(initial: max(AccountDay(editor.date) ?? editor.start, editor.start),
                                                  firstWeekday: editor.firstWeekday,
                                                  label: ru ? "Последняя дата повтора" : "Last repeat date", earliest: editor.start) {
                                    editor.date = $0.value
                                    calendarOpen = false
                                    focus = .ending
                                }
                            }
                    }
                } else if editor.counted {
                    HStack {
                        TextField("2", text: $editor.count)
                            .accessibilityLabel(ru ? "Число повторов" : "Total count")
                            .accessibilityIdentifier("TotalCount").frame(width: 68).focused($focus, equals: .count)
                        Text(ru ? "Включая первый день" : "Includes the first occurrence")
                            .foregroundStyle(.secondary).font(.callout)
                    }
                }
            }
            if let field = editor.invalid {
                Text(editor.message(field, ru: ru)).fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(.red).font(.callout).accessibilityIdentifier("RepeatError")
            }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button(ru ? "Готово" : "Apply", action: apply)
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("RepeatApply")
            }
        }
        .textFieldStyle(.roundedBorder)
        .onSubmit(apply)
        .onExitCommand(perform: cancel)
        .padding(16).frame(width: 314)
    }
}
