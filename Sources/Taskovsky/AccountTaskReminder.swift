import SwiftUI
import TaskovskySync

extension TaskDateText {
    static func summary(_ rule: PersonalTaskReminder, ru: Bool) -> String {
        let label = self.rule(rule, ru: ru)
        switch rule.alarm {
        case .original: return label
        case .skipped: return label + (ru ? " · Пропущено" : " · Skipped")
        case .snoozed(let fire):
            return label + (ru ? " · Отложено до " : " · Snoozed to ") + ISO8601DateFormatter().string(from: fire)
        }
    }

    static func rule(_ rule: PersonalTaskReminder, ru: Bool) -> String {
        let start = rule.anchor == .start
        let n = abs(rule.minutes)
        if n == 0 {
            return start ? (ru ? "В начале" : "At start") : (ru ? "В конце" : "At due")
        }
        if ru {
            let when = rule.minutes < 0 ? "За \(n) мин. до " : "Через \(n) мин. после "
            return when + (start ? "начала" : "окончания")
        }
        return "\(n) min " + (rule.minutes < 0 ? "before " : "after ") + (start ? "start" : "due")
    }

    static func reminderError(_ error: Error, ru: Bool) -> String {
        switch error as? PersonalTaskReminder.Issue {
        case .invalidDays: ru ? "Выберите от 0 до 60 дней." : "Choose between 0 and 60 days."
        case .invalidWeeks: ru ? "Выберите от 0 до 12 недель." : "Choose between 0 and 12 weeks."
        case .invalidTime: ru ? "Введите время, например 09:30." : "Enter a time such as 09:30."
        case .invalidAmount: ru ? "Укажите интервал от 0 до 365 дней." : "Choose a duration from zero to 365 days."
        case .limit: ru ? "Можно добавить до 16 напоминаний." : "You can set up to 16 reminders."
        case .duplicate: ru ? "Такое напоминание уже есть." : "This reminder is already set."
        case .outsideRange: ru ? "Дата вне допустимого диапазона." : "Choose a reminder within the supported dates."
        case .missingAnchor: ru ? "Выберите дату напоминания." : "Choose a date for this reminder."
        case nil: ru ? "Проверьте даты задачи." : "Check the task dates."
        }
    }

    static func dateTime(_ time: Date, zone: TimeZone, ru: Bool) -> String {
        let local = AccountClock(zone: zone).local(time)
        return day(local.day, ru: ru, year: true) + " " + self.time(local.second, ru: ru)
    }
}

@MainActor @Observable final class AccountReminderEditor {
    var value: PersonalReminderForm
    var error: String?
    init(_ value: PersonalReminderForm) { self.value = value }

    func preview(ru: Bool, explicitZone: String?) -> String? {
        guard let fire = try? value.preview() else { return nil }
        let zone = value.zone
        var caption = (ru ? "Напомнить " : "Remind at ") + TaskDateText.dateTime(fire, zone: zone, ru: ru)
        if let explicitZone { caption += " · " + explicitZone }
        let offset = zone.secondsFromGMT(for: fire)
        for day in [-86400.0, 86400.0] {
            let other = zone.secondsFromGMT(for: fire.addingTimeInterval(day))
            if other != offset, zone.secondsFromGMT(for: fire.addingTimeInterval(Double(offset - other))) == other {
                caption += " (" + TaskDateText.offset(offset) + ")"
                break
            }
        }
        return caption
    }
}

@MainActor @Observable final class AccountSnoozeEditor {
    let rule: PersonalTaskReminder
    let initial: Date
    var fire: Date?
    var error: String?

    init(rule: PersonalTaskReminder, now: Date) {
        self.rule = rule
        if case .snoozed(let saved) = rule.alarm { initial = saved }
        else { initial = now.addingTimeInterval(600) }
        fire = initial
    }
}

extension AccountTaskDateEditor {
    var selectedReminder: PersonalTaskReminder? { draft.rules.first { $0.id == selectedRule } }

    func showReminders() {
        optionFocus = .reminders
        returnToReminder = !advanced
        reminderPage = true
        if selectedReminder == nil { selectedRule = draft.rules.first?.id }
    }

    func editReminder(_ rule: PersonalTaskReminder? = nil, custom: Bool = false) {
        if let rule, !draft.rules.contains(rule) { return }
        do {
            let value = try PersonalReminderForm(draft, existing: rule, custom: custom, device: clock.zone)
            if !reminderPage { returnToReminder = true }
            reminderEditor = AccountReminderEditor(value)
            error = nil
        } catch { self.error = MacAccount.describe(error) }
    }

    func saveReminder(_ form: AccountReminderEditor) throws {
        guard reminderEditor === form else { return }
        selectedRule = try draft.saveReminder(form.value)
        reminderEditor = nil
        error = nil
    }

    func removeReminder(_ rule: PersonalTaskReminder) {
        do {
            try draft.removeReminder(rule)
            selectedRule = draft.rules.first?.id
            error = nil
        } catch { self.error = MacAccount.describe(error) }
    }

    func changeAlarm(_ alarm: PersonalTaskReminder.Alarm, on rule: PersonalTaskReminder) throws {
        try draft.setAlarm(alarm, on: rule)
        error = nil
    }

    func beginSnooze(now: Date = Date()) {
        guard let rule = selectedReminder, draft.canSnooze else { return }
        snooze = AccountSnoozeEditor(rule: rule, now: now)
    }

    func saveSnooze(_ form: AccountSnoozeEditor) throws {
        guard snooze === form, let time = form.fire else { throw PersonalTaskReminder.Issue.invalidTime }
        try changeAlarm(.snoozed(time), on: form.rule)
        snooze = nil
    }
}

@MainActor protocol AccountReminderEditing: AnyObject {
    var draft: PersonalTaskDate { get }
    var reminderEditor: AccountReminderEditor? { get set }
    func saveReminder(_ form: AccountReminderEditor) throws
}

extension AccountTaskDateEditor: AccountReminderEditing {}

struct AccountReminderPanel: View {
    let editor: any AccountReminderEditing
    @Bindable var form: AccountReminderEditor
    let ru: Bool
    private typealias Span = PersonalReminderForm
    private enum Field { case preset, amount, time }
    private enum Choice: Hashable { case relative, custom, preset(Int) }
    @FocusState private var focus: Field?
    private var value: Span { form.value }
    private var civil: Bool { value.allDay && !value.relative }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(ru ? "Напоминание" : "Reminder").font(.headline).frame(maxWidth: .infinity)
            if editor.draft.start != nil && editor.draft.due != nil {
                Picker(ru ? "Относительно" : "Relative to", selection: $form.value.anchor) {
                    Text(ru ? "Начала" : "Start").tag(PersonalTaskReminder.Anchor.start)
                    Text(ru ? "Срока" : "Due").tag(PersonalTaskReminder.Anchor.due)
                }.accessibilityIdentifier("Anchor")
            }
            Picker(ru ? "Напомнить" : "Remind me", selection: Binding(get: {
                value.relative ? Choice.relative : value.preset.map(Choice.preset) ?? .custom
            }, set: { choice in
                form.value.relative = choice == .relative
                if case .preset(let minutes) = choice { form.value.preset = minutes }
                else { form.value.preset = nil; focus = .amount }
            })) {
                ForEach(value.allDay ? Span.dayPresets : Span.timedPresets, id: \.self) { preset in
                    Text(verbatim: label(preset)).tag(Choice.preset(preset))
                }
                Text(ru ? "Другое" : "Custom").tag(Choice.custom)
                if value.hasRelative { Text(ru ? "Смещение" : "Relative offset").tag(Choice.relative) }
            }
            .focused($focus, equals: .preset).accessibilityIdentifier("Preset")
            if value.preset == nil {
                if civil { civilFields } else { elapsedFields }
            }
            if let text = form.preview(ru: ru, explicitZone: editor.draft.zone) {
                Text(verbatim: text).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("ReminderFirePreview")
            }
            if let error = form.error {
                Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("Error")
            }
            Divider()
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { editor.reminderEditor = nil }.keyboardShortcut(.cancelAction)
                Button(ru ? "Сохранить" : "Save") { save() }.keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("Save")
            }
        }
        .onChange(of: value) { form.error = nil }
        .onExitCommand { editor.reminderEditor = nil }
        .task { await Task.yield(); focus = .preset }
    }

    private func label(_ n: Int) -> String {
        if value.allDay {
            switch n {
            case 0: return ru ? "В этот день (09:00)" : "On the day (09:00)"
            case 1: return ru ? "За 1 день (09:00)" : "1 day early (09:00)"
            case 7: return ru ? "За 7 дней (09:00)" : "7 days early (09:00)"
            default: return ru ? "За \(n) дня (09:00)" : "\(n) days early (09:00)"
            }
        }
        switch n {
        case 0: return ru ? "В указанное время" : "On time"
        case -60: return ru ? "За 1 час" : "1 hour before"
        case -1440: return ru ? "За 1 день" : "1 day before"
        default: return ru ? "За \(-n) минут" : "\(-n) minutes before"
        }
    }

    private var civilFields: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                Text(ru ? "Заранее" : "In advance")
                TextField("0", text: $form.value.advance).textFieldStyle(.roundedBorder)
                    .frame(width: 62).focused($focus, equals: .amount)
                    .accessibilityLabel(ru ? "Число" : "Number in advance").accessibilityIdentifier("AdvanceAmount")
                Picker(ru ? "Единица" : "Units", selection: $form.value.weeks) {
                    Text(ru ? "Дни" : "Days").tag(false)
                    Text(ru ? "Недели" : "Weeks").tag(true)
                }.labelsHidden().accessibilityIdentifier("AdvanceUnit")
            }
            GridRow {
                Text(ru ? "Время" : "Time")
                TextField("09:00", text: $form.value.time).textFieldStyle(.roundedBorder)
                    .frame(width: 62).focused($focus, equals: .time)
                    .accessibilityLabel(ru ? "Время напоминания" : "Reminder time").accessibilityIdentifier("ReminderTime")
            }
        }
    }

    private var elapsedFields: some View {
        HStack(spacing: 6) {
            TextField("0", text: $form.value.amount).textFieldStyle(.roundedBorder)
                .frame(width: 67).focused($focus, equals: .amount)
                .accessibilityLabel(ru ? "Число" : "Amount").accessibilityIdentifier("Amount")
            Picker(ru ? "Единица" : "Unit", selection: $form.value.unit) {
                Text(ru ? "Минуты" : "Minutes").tag(Span.Unit.minutes)
                Text(ru ? "Часы" : "Hours").tag(Span.Unit.hours)
                Text(ru ? "Дни" : "Days").tag(Span.Unit.days)
                Text(ru ? "Недели" : "Weeks").tag(Span.Unit.weeks)
            }.labelsHidden().accessibilityIdentifier("Unit")
            Picker(ru ? "Направление" : "Direction", selection: $form.value.after) {
                Text(ru ? "До" : "Before").tag(false)
                Text(ru ? "После" : "After").tag(true)
            }.labelsHidden().accessibilityIdentifier("Direction")
        }
    }

    private func save() {
        do { try editor.saveReminder(form) }
        catch {
            form.error = TaskDateText.reminderError(error, ru: ru)
            switch error as? PersonalTaskReminder.Issue {
            case .invalidDays, .invalidWeeks, .invalidAmount: focus = .amount
            case .invalidTime: focus = .time
            default: focus = .preset
            }
        }
    }
}

struct AccountSnoozePanel: View {
    let editor: AccountTaskDateEditor
    @Bindable var snooze: AccountSnoozeEditor
    let ru: Bool
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Отложить напоминание" : "Snooze reminder").font(.headline).frame(maxWidth: .infinity)
            Text(ru ? "Напомнить по местному времени" : "Remind me at local time")
            HStack {
                if let fire = snooze.fire {
                    DatePicker(ru ? "Напомнить" : "Remind at", selection: Binding(get: {
                        snooze.fire ?? fire
                    }, set: { snooze.fire = $0; snooze.error = nil }), displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden().environment(\.timeZone, editor.clock.zone)
                        .focused($focused).accessibilityIdentifier("SnoozeTime")
                    Button { snooze.fire = nil } label: { Image(systemName: "xmark.circle") }
                        .buttonStyle(.plain).accessibilityLabel(ru ? "Очистить" : "Clear")
                } else {
                    Button(ru ? "Выбрать дату" : "Choose date") {
                        snooze.fire = snooze.initial
                        snooze.error = nil
                        focused = true
                    }.focused($focused).accessibilityIdentifier("SnoozeTime")
                }
            }
            if let error = snooze.error {
                Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("SnoozeError")
            }
            Divider()
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { editor.snooze = nil }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelSnooze")
                Button(ru ? "Отложить" : "Set snooze") {
                    do { try editor.saveSnooze(snooze) }
                    catch {
                        snooze.error = ru ? "Выберите дату и время напоминания." : "Choose a date and time for the snooze."
                        focused = true
                    }
                }.keyboardShortcut(.defaultAction).accessibilityIdentifier("SetSnooze")
            }
        }
        .onExitCommand { editor.snooze = nil }
        .task { await Task.yield(); focused = true }
    }
}

struct AccountReminderOptions: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountTaskDateEditor
    let ru: Bool
    @FocusState private var snoozeFocused: Bool
    private var selected: PersonalTaskReminder? { editor.selectedReminder }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button { editor.reminderPage = false } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain).accessibilityLabel(ru ? "Назад" : "Back")
                Spacer()
                Text(ru ? "Напоминания" : "Reminders").font(.headline)
                Spacer()
                Button { editor.editReminder() } label: { Image(systemName: "plus") }
                    .accessibilityLabel(ru ? "Добавить" : "Add reminder").accessibilityIdentifier("AddReminder")
                    .disabled(editor.draft.reminderCount >= 16)
            }
            List(editor.draft.rules, selection: $editor.selectedRule) { rule in
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: TaskDateText.rule(rule, ru: ru))
                    if case .snoozed(let fire) = rule.alarm {
                        Text(verbatim: (ru ? "Отложено до " : "Snoozed to ") +
                             TaskDateText.dateTime(fire, zone: editor.clock.zone, ru: ru))
                            .font(.caption).foregroundStyle(.secondary)
                    } else if rule.alarm == .skipped {
                        Text(ru ? "Пропущено" : "Skipped").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .tag(rule.id).accessibilityIdentifier(rule.id)
            }
            .listStyle(.bordered).frame(height: 154).accessibilityIdentifier("ReminderList")
            .overlay {
                if editor.draft.reminderCount == 0 {
                    Text(ru ? "Нет напоминаний" : "No reminders").foregroundStyle(.secondary)
                }
            }
            HStack {
                Button(ru ? "Изменить" : "Edit reminder") { if let selected { editor.editReminder(selected) } }
                    .accessibilityIdentifier("EditReminder")
                Button(ru ? "Удалить" : "Remove") { if let selected { editor.removeReminder(selected) } }
                    .accessibilityIdentifier("RemoveReminder")
                Spacer()
                Button(ru ? "Отложить…" : "Snooze…") { editor.beginSnooze() }
                    .disabled(!editor.draft.canSnooze).focused($snoozeFocused)
                    .accessibilityIdentifier("SnoozeReminder")
            }.disabled(selected == nil)
            HStack {
                Button(ru ? "Пропустить" : "Skip occurrence") { change(.skipped) }.accessibilityIdentifier("CancelAlarm")
                Button(ru ? "Вернуть время" : "Restore original") { change(.original) }.accessibilityIdentifier("OriginalAlarm")
                Spacer()
            }.disabled(selected == nil || !editor.draft.canSnooze)
            if let error = editor.error { Text(error).font(.callout).foregroundStyle(.red) }
            Divider()
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelTaskDate(editor) }.keyboardShortcut(.cancelAction)
                Button(ru ? "Применить" : "Apply") { model.saveTaskDate(editor) }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("ApplyDetailSheet")
            }
        }
        .onExitCommand { model.cancelTaskDate(editor) }
        .task { await Task.yield(); snoozeFocused = selected != nil }
    }

    private func change(_ alarm: PersonalTaskReminder.Alarm) {
        guard let selected else { return }
        do { try editor.changeAlarm(alarm, on: selected) }
        catch { editor.error = TaskDateText.reminderError(error, ru: ru) }
    }
}
