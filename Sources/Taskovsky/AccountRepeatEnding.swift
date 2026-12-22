import SwiftUI
import TaskovskySync

extension PersonalTaskRepeat {
    func endingLabel(ru: Bool, full: Bool = false) -> String {
        if let count {
            if !full { return ru ? "После \(count)" : "After \(count)" }
            if ru { return count == 1 ? "Повтор закончится после 1 события" : "Окончание повтора · число событий \(count)" }
            return count == 1 ? "Repeat ends after 1 occurrence" : "Repeat ends after \(count) occurrences"
        }
        if let until {
            let date = TaskDateText.day(until, ru: ru, year: true)
            if full { return (ru ? "Окончание повтора · " : "Repeat ends on ") + date }
            return (ru ? "До " : "Until ") + date
        }
        if full { return ru ? "Повтор без окончания" : "Repeat has no end" }
        return ru ? "Без окончания" : "No end"
    }
}

@MainActor @Observable final class AccountRepeatEnding: Identifiable {
    enum Choice { case never, count, date }
    let initial: PersonalTaskRepeat
    let start: AccountDay
    let firstWeekday: Int
    var choice: Choice { didSet { if choice != oldValue { invalid = false } } }
    var number: String { didSet { if number != oldValue { invalid = false } } }
    var date: String { didSet { if date != oldValue { invalid = false } } }
    private(set) var invalid = false

    init(_ rule: PersonalTaskRepeat, from start: AccountDay, firstWeekday: Int) {
        initial = rule
        self.start = start
        self.firstWeekday = firstWeekday
        choice = rule.count != nil ? .count : rule.until != nil ? .date : .never
        number = String(rule.count ?? 2)
        date = rule.until?.value ?? ""
    }

    func apply(_ save: (PersonalTaskRepeat) -> Void) {
        let until = choice == .date ? AccountDay(date) : nil
        let count = choice == .count ? Int(number) : nil
        if choice == .date && (until == nil || (until ?? start) < start) ||
           choice == .count && (count == nil || !number.utf8.allSatisfy({ (48...57).contains($0) })) {
            invalid = true
            return
        }
        do {
            let rule = try PersonalTaskRepeat(initial.frequency, interval: initial.interval, count: count,
                                              until: until, firstWeekday: firstWeekday)
            invalid = false
            save(initial.until == rule.until && initial.count == rule.count ? initial : rule)
        } catch { invalid = true }
    }
}

struct AccountRepeatEndingPanel: View {
    @Bindable var editor: AccountRepeatEnding
    let ru: Bool
    let cancel: () -> Void
    let accept: (PersonalTaskRepeat) -> Void
    @FocusState private var focus: AccountRepeatEnding.Choice?
    @State private var calendarOpen = false

    private var message: String {
        if editor.choice == .date {
            return ru ? "Дата окончания должна совпадать с датой начала или быть позже." : "Choose an end date on or after the start."
        }
        return ru ? "Введите число повторов от 1 до 10 000." : "Choose between 1 and 10,000 occurrences."
    }

    private func done() {
        editor.apply(accept)
        if editor.invalid { focus = editor.choice }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Picker(ru ? "Окончание" : "Ends", selection: $editor.choice) {
                    Text(ru ? "Без окончания" : "Never").tag(AccountRepeatEnding.Choice.never)
                    Text(ru ? "Число повторов" : "After a fixed count").tag(AccountRepeatEnding.Choice.count)
                    Text(ru ? "По дату" : "On a date").tag(AccountRepeatEnding.Choice.date)
                }
                .labelsHidden().accessibilityIdentifier("Ending")
                .focusable(true, interactions: .edit).focused($focus, equals: .never)
                if editor.choice == .count {
                    TextField("2", text: $editor.number)
                        .multilineTextAlignment(.center).frame(width: 62)
                        .accessibilityLabel(ru ? "Число повторов" : "Total count")
                        .accessibilityIdentifier("TotalCount").focused($focus, equals: .count)
                        .help(editor.invalid ? message : "")
                } else if editor.choice == .date {
                    TextField("YYYY-MM-DD", text: $editor.date)
                        .frame(width: 101).focused($focus, equals: .date)
                        .accessibilityLabel(ru ? "Последняя дата повтора" : "Last repeat date")
                        .accessibilityIdentifier("Until").help(editor.invalid ? message : "")
                    Button { calendarOpen.toggle() } label: { Image(systemName: "calendar") }
                        .buttonStyle(.plain)
                        .accessibilityLabel(ru ? "Открыть календарь" : "Show calendar")
                        .popover(isPresented: $calendarOpen) {
                            AccountDatePicker(initial: max(AccountDay(editor.date) ?? editor.start, editor.start),
                                              firstWeekday: editor.firstWeekday,
                                              label: ru ? "Последняя дата повтора" : "Last repeat date", earliest: editor.start) {
                                editor.date = $0.value
                                calendarOpen = false
                            }
                        }
                }
            }
            if editor.invalid {
                Text(message).foregroundStyle(.red).font(.callout).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("RepeatError")
            }
            HStack(spacing: 8) {
                Button(action: done) { Text(ru ? "Готово" : "Done").frame(maxWidth: .infinity) }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("Apply")
                Button(action: cancel) { Text(ru ? "Отмена" : "Cancel").frame(maxWidth: .infinity) }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("Cancel")
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(12).frame(width: 290)
        .background(Color(nsColor: .windowBackgroundColor))
        .onSubmit(done)
        .onExitCommand(perform: cancel)
        .task {
            await Task.yield()
            focus = editor.choice == .count ? .count : .never
        }
    }
}

struct AccountRepeatEndingButton: View {
    let rule: PersonalTaskRepeat
    let day: AccountDay
    let firstWeekday: Int
    let ru: Bool
    @Binding var form: AccountRepeatEnding?
    let save: (PersonalTaskRepeat) -> Void
    @FocusState private var focused: Bool

    private func open() {
        guard form == nil else { return }
        form = AccountRepeatEnding(rule, from: day, firstWeekday: firstWeekday)
    }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                Image(systemName: "clock").frame(width: 18)
                Text(rule.endingLabel(ru: ru)).lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            .foregroundStyle(rule.count == nil && rule.until == nil ? Color.secondary : Color.accentColor)
            .frame(maxWidth: .infinity, minHeight: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(true, interactions: .edit).focused($focused)
        .onKeyPress(keys: [.space, .return]) { _ in
            Task { @MainActor in open() }
            return .handled
        }
        .accessibilityLabel(rule.endingLabel(ru: ru, full: true)).accessibilityIdentifier("PickerRepeatEnd")
        .popover(item: $form, arrowEdge: .top) { value in
            AccountRepeatEndingPanel(editor: value, ru: ru, cancel: { form = nil }) { revised in
                guard form === value, day == value.start, rule == value.initial else { return }
                form = nil
                save(revised)
            }
        }
        .onChange(of: form?.id) { old, new in
            if old != nil && new == nil { focused = true }
        }
    }
}
