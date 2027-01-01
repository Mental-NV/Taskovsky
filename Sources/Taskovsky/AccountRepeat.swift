import SwiftUI
import TaskovskySync

extension PersonalTaskOccurrence {
    func summary(ru: Bool) -> String {
        rule.label(ru: ru) + (ru ? " · Повтор \(number)" : " · Occurrence \(number)")
    }
}

extension PersonalTaskRepeat {
    func cadence(ru: Bool) -> String {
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

    func label(ru: Bool, remaining: Int? = nil) -> String {
        let name = cadence(ru: ru)
        if let until { return name + (ru ? " · До " : " · Until ") + until.value }
        if let remaining { return name + (ru ? " · Осталось: \(remaining)" : " · \(remaining) left") }
        if let count { return name + (ru ? " · Повторов: \(count)" : count == 1 ? " · 1 occurrence" : " · \(count) occurrences") }
        return name
    }
}

@MainActor @Observable final class AccountRepeatEditor: Identifiable {
    enum Field { case interval, count }
    var frequency: PersonalTaskRepeat.Frequency? { didSet { if frequency != oldValue { invalid = nil } } }
    var interval: String { didSet { if interval != oldValue { invalid = nil } } }
    private let original: PersonalTaskRepeat?
    private let firstWeekday: Int
    var workday: PersonalTaskRepeat.Workday
    var priorUntil: AccountDay? { original?.until }
    var end: AccountRepeatEnding.Choice { didSet { if end != oldValue { invalid = nil } } }
    var counted: Bool {
        get { end == .count }
        set { end = newValue ? .count : .never }
    }
    var count: String { didSet { if count != oldValue { invalid = nil } } }
    private(set) var invalid: Field?

    init(_ rule: PersonalTaskRepeat?, firstWeekday: Int = 2) {
        self.firstWeekday = firstWeekday
        workday = rule?.workday ?? .first
        frequency = rule?.frequency
        interval = String(rule?.interval ?? 1)
        original = rule
        end = rule?.count != nil ? .count : rule?.until != nil ? .date : .never
        count = String(rule?.count ?? 2)
    }

    func apply(_ accept: (PersonalTaskRepeat?) -> Void) {
        guard let frequency else { accept(nil); return }
        func number(_ text: String) -> Int {
            guard text.utf8.allSatisfy({ (48...57).contains($0) }) else { return 0 }
            return Int(text) ?? 0
        }
        do {
            let rule: PersonalTaskRepeat
            let day = frequency == .monthly ? workday : nil
            let total = counted ? number(count) : nil
            if let original {
                rule = try original.changingCadence(frequency, interval: number(interval),
                                                    workday: day, firstWeekday: firstWeekday)
                    .changingEnding(count: total, until: end == .date ? original.until : nil, firstWeekday: firstWeekday)
            } else {
                rule = try PersonalTaskRepeat(frequency, interval: number(interval), count: total,
                                              firstWeekday: firstWeekday, workday: day)
            }
            invalid = nil
            accept(rule)
        } catch PersonalTaskRepeat.Issue.interval { invalid = .interval }
        catch { invalid = .count }
    }
}

struct AccountRepeatPanel: View {
    @Bindable var editor: AccountRepeatEditor
    let ru: Bool
    let cancel: () -> Void
    let accept: (PersonalTaskRepeat?) -> Void
    @FocusState private var focus: AccountRepeatEditor.Field?

    private func apply() {
        editor.apply(accept)
        if let invalid = editor.invalid { focus = invalid }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Повтор" : "Repeat").font(.headline)
            Picker(ru ? "Частота" : "Frequency", selection: $editor.frequency) {
                Text(ru ? "Нет" : "None").tag(PersonalTaskRepeat.Frequency?.none)
                Text(ru ? "Ежедневно" : "Daily").tag(PersonalTaskRepeat.Frequency.daily)
                Text(ru ? "Еженедельно" : "Weekly").tag(PersonalTaskRepeat.Frequency.weekly)
                Text(ru ? "Ежемесячно" : "Monthly").tag(PersonalTaskRepeat.Frequency.monthly)
            }.pickerStyle(.menu).accessibilityIdentifier("RepeatFrequency")
            if let frequency = editor.frequency {
                HStack {
                    Text(ru ? "Интервал" : "Every")
                    TextField("1", text: $editor.interval)
                        .accessibilityLabel(ru ? "Интервал" : "Interval").accessibilityIdentifier("RepeatInterval")
                        .frame(width: 64).focused($focus, equals: .interval)
                    let unit = frequency == .monthly ? "month" : frequency == .weekly ? "week" : "day"
                    let short = frequency == .monthly ? "мес." : frequency == .weekly ? "нед." : "дн."
                    Text(ru ? short : unit + (editor.interval == "1" ? "" : "s"))
                }
                if frequency == .monthly {
                    Picker(ru ? "Рабочий день" : "By workday", selection: $editor.workday) {
                        Text(ru ? "Первый рабочий день" : "First workday").tag(PersonalTaskRepeat.Workday.first)
                        Text(ru ? "Последний рабочий день" : "Last workday").tag(PersonalTaskRepeat.Workday.last)
                    }.labelsHidden().frame(maxWidth: .infinity).accessibilityIdentifier("Workday")
                }
                Divider()
                Picker(ru ? "Окончание" : "Ends", selection: $editor.end) {
                    Text(ru ? "Никогда" : "Never").tag(AccountRepeatEnding.Choice.never)
                    Text(ru ? "Число повторов" : "After a fixed count").tag(AccountRepeatEnding.Choice.count)
                    if let day = editor.priorUntil {
                        Text((ru ? "До " : "Until ") + day.value).tag(AccountRepeatEnding.Choice.date)
                    }
                }.accessibilityIdentifier("RepeatEnd")
                if editor.counted {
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
                Text(field == .interval
                     ? (ru ? "Введите интервал от 1 до 365." : "Choose an interval from 1 to 365.")
                     : (ru ? "Введите число от 1 до 10 000." : "Choose a count from 1 to 10,000."))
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
