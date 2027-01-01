import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountTaskDateEditor: Identifiable {
    enum Field: Hashable {
        case date, duration, today, tomorrow, week, month, start, startTime, end, endTime, day, time, reminder, repetition, apply, clear
    }
    let task: AccountRecord
    let session: UUID
    let generation: String
    let today: AccountDay
    let firstWeekday: Int
    let additionalCalendar: AccountAlternateCalendar
    let clock: AccountClock
    var draft: PersonalTaskDate
    var pivot: AccountDay
    var months = false
    var error: String?
    var rangeError = false
    var rangeDates = false
    var showsCalendar: Bool { !draft.duration || rangeDates }
    var showsTimes: Bool { !showsCalendar && !draft.allDay }
    var clockEntry: AccountTimeEntry?
    var returnToClock: Field?

    func editTime(_ field: Field, ru: Bool) {
        guard clockEntry == nil else { return }
        var copy = draft
        if field != .time {
            guard showsTimes, field == .startTime || field == .endTime else { return }
            copy.selectEnd(field == .endTime)
        }
        clockEntry = AccountTimeEntry(field: field, seconds: copy.current.second, ru: ru)
    }

    func closeTime(_ entry: AccountTimeEntry, save: Bool) {
        guard entry === clockEntry else { return }
        if save {
            var next = draft
            if entry.field != .time { next.selectEnd(entry.field == .endTime) }
            guard let seconds = AccountWallTime.seconds(entry.text, twelveHour: !entry.ru),
                  (try? next.setTime(second: seconds)) != nil else {
                entry.invalid = true
                return
            }
            draft = next
            pivot = next.current.day
        }
        returnToClock = entry.field
        clockEntry = nil
    }

    enum Option { case zone, shift, duration, reminders }
    var reminderPage = false
    var repeatEditor: AccountRepeatEditor?
    var repetition: PersonalTaskRepeat?
    var ending: AccountRepeatEnding?
    var previews: Set<AccountDay> {
        guard canRepeat, let rule = repetition, let start = draft.start?.day else { return [] }
        let visible = days.compactMap { $0 }
        guard let first = visible.first, let last = visible.last else { return [] }
        return rule.previewDates(start: start, first: first, last: last)
    }
    var canRepeat: Bool { !draft.note && !task.isClosed && draft.start != nil }
    var returnToRepeat = false

    func chooseRepeat() {
        guard canRepeat, let start = draft.start?.day else { return }
        error = nil
        repeatEditor = AccountRepeatEditor(repetition, start: start, firstWeekday: firstWeekday)
    }

    func closeRepeat(_ form: AccountRepeatEditor) {
        guard repeatEditor === form else { return }
        returnToRepeat = true
        repeatEditor = nil
    }

    func applyRepeat(_ rule: PersonalTaskRepeat?, from form: AccountRepeatEditor) {
        guard repeatEditor === form, canRepeat else { return }
        repetition = rule
        closeRepeat(form)
    }

    var reminderEditor: AccountReminderEditor?
    var snooze: AccountSnoozeEditor?
    var selectedRule: String?
    var returnToReminder = false
    var optionFocus: Option = .shift
    var advanced = false
    var adjustment: PersonalTaskAdjustment?
    var zoneChoice: AccountTaskZoneChoice?
    var returnToTime = false

    func options() {
        returnToTime = true
        advanced = true
    }

    func chooseZone(recent: [String], ru: Bool) {
        guard draft.mode != .floating else { return }
        returnToTime = true
        optionFocus = .zone
        zoneChoice = AccountTaskZoneChoice(draft: draft, advanced: advanced, device: clock.zone, recent: recent, ru: ru)
    }

    func adjust(_ kind: PersonalTaskAdjustment.Kind) {
        guard advanced, kind != .duration || !draft.note else { return }
        optionFocus = kind == .duration ? .duration : .shift
        adjustment = PersonalTaskAdjustment(kind, for: draft)
    }

    func applyAdjustment() throws {
        guard let adjustment else { return }
        draft = try draft.adjusted(by: adjustment)
        pivot = draft.current.day
        months = false
        rangeError = false
        error = nil
        self.adjustment = nil
    }

    init(task: AccountRecord, owner: AccountWorkspace, clock: AccountClock, now: Date,
         occurrence: PersonalOccurrenceSkip? = nil) throws {
        self.task = task
        session = owner.session
        generation = owner.state.generation
        self.clock = clock
        today = clock.local(now).day
        firstWeekday = owner.firstWeekday
        additionalCalendar = owner.additionalCalendar
        let initial: PersonalTaskDate
        if let occurrence {
            guard occurrence.task.key == task.key, let rule = occurrence.rule else { throw ReplicaError.staleRecord }
            initial = try PersonalTaskDate(occurrence: occurrence, in: owner, today: today)
            repetition = rule
        } else {
            initial = try PersonalTaskDate(task, in: owner, today: today)
        }
        draft = initial
        pivot = initial.current.day
    }

    var days: [AccountDay?] {
        let start = pivot.adding(days: 1 - pivot.components.day) ?? pivot
        let offset = (start.weekday + 8 - firstWeekday) % 7
        return (0..<42).map { start.adding(days: $0 - offset) }
    }

    func next(_ field: Field?, backwards: Bool) -> Field {
        var order: [Field] = draft.note ? [] : [.date, .duration]
        if draft.duration {
            order += showsTimes ? [.start, .startTime, .end, .endTime] : [.start, .end]
        } else {
            order += [.today, .tomorrow, .week, .month]
        }
        if showsCalendar { order.append(.day) }
        order.append(.time)
        order.append(.reminder)
        if canRepeat { order.append(.repetition) }
        order += [.apply, .clear]
        let index = field.flatMap(order.firstIndex) ?? (backwards ? 0 : -1)
        return order[(index + (backwards ? order.count - 1 : 1)) % order.count]
    }

    func step(_ delta: Int) {
        pivot = months ? pivot.moving(months: delta) : pivot.adding(days: delta) ?? pivot
    }

    func page(_ delta: Int) {
        rangeDates = draft.duration
        pivot = pivot.moving(months: months ? delta * 12 : delta)
    }

    func select(_ day: AccountDay) {
        pivot = day
        if months { months = false; return }
        draft.pick(day)
    }

    func beginDuration(now: Date = Date()) {
        guard !draft.duration else { return }
        do {
            try draft.beginDuration(now: clock.local(now))
            rangeDates = true
            pivot = draft.current.day
            rangeError = false
        } catch { rangeError = true }
    }

    func quick(_ target: AccountDay) -> Bool {
        do {
            try draft.move(to: target)
            pivot = draft.current.day
            rangeError = false
            return true
        } catch { rangeError = true; return false }
    }
}

enum TaskDateText {
    static func time(_ seconds: Int, ru: Bool, precise: Bool = false) -> String {
        let hour = seconds / 3600
        let minute = String(format: ":%02d", seconds / 60 % 60)
        let suffix = precise && seconds % 60 != 0 ? String(format: ":%02d", seconds % 60) : ""
        if ru { return String(format: "%02d", hour) + minute + suffix }
        return String((hour + 11) % 12 + 1) + minute + suffix + (hour < 12 ? " AM" : " PM")
    }

    static func day(_ day: AccountDay, ru: Bool, year: Bool) -> String {
        let p = day.components
        if year {
            return ru ? String(format: "%02d.%02d.%04d", p.day, p.month, p.year) : "\(p.month)/\(p.day)/\(p.year)"
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: ru ? "ru_RU" : "en_US")
        let name = formatter.shortMonthSymbols[p.month - 1]
        return ru ? "\(p.day) \(name)" : "\(name) \(p.day)"
    }

    static func caption(_ task: AccountRecord, ru: Bool, today: AccountDay) -> String {
        guard let value = task.scheduleForEditing else {
            if task.isNote { return ru ? "Добавить напоминание" : "Set Reminder" }
            if task.isClosed { return ru ? "Дата не задана" : "No date set" }
            return ru ? "Срок" : "Due Date"
        }
        let first = value.start
        guard let last = value.due, !value.dueOnly, first != last else {
            if value.allDay, first.day == today.adding(days: 1) {
                return (ru ? "Завтра · " : "Tomorrow · ") + day(first.day, ru: ru, year: false)
            }
            return day(first.day, ru: ru, year: true) + (value.allDay ? "" : ", " + time(first.second, ru: ru))
        }
        let year = first.day.components.year != last.day.components.year
        let from = day(first.day, ru: ru, year: year)
        let to = day(last.day, ru: ru, year: year)
        if value.allDay { return from + " – " + to }
        let end = (first.day == last.day ? "" : to + ", ") + time(last.second, ru: ru)
        return from + ", " + time(first.second, ru: ru) + " – " + end
    }
}

struct AccountTaskDateButton: View {
    @ObservedObject var model: MacAccount
    let item: AccountRecord
    @Environment(\.locale) private var locale
    @FocusState private var focused: Bool
    private var editor: AccountTaskDateEditor? {
        guard let value = model.taskDateEditor, value.task.key == item.key else { return nil }
        return value
    }

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let title = TaskDateText.caption(item, ru: ru, today: AccountClock(zone: .current).local(Date()).day)
        let shown = editor
        Button { model.chooseTaskDate(item) } label: {
            HStack(spacing: 4) {
                Image(systemName: "calendar")
                Text(verbatim: title.components(separatedBy: " – ").map {
                    $0.replacingOccurrences(of: " ", with: "\u{00a0}")
                }.joined(separator: " – "))
                .lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .font(.callout).frame(minHeight: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(item.scheduleForEditing == nil ? Color.secondary : Color.accentColor)
        .focusable(true, interactions: .edit).focused($focused)
        .onKeyPress(keys: [.space, .return]) { _ in
            // Opening publishes the popover binding. Let SwiftUI finish
            // handling the key before it builds that presentation.
            Task { @MainActor in model.chooseTaskDate(item) }
            return .handled
        }
        .accessibilityLabel(title).accessibilityIdentifier("DetailDate").help(title)
        .disabled(shown == nil && (!model.canChangeLists || model.savingDetail))
        .popover(item: Binding(get: { editor }, set: { value in
            if value == nil, let shown { model.cancelTaskDate(shown) }
        }), arrowEdge: .bottom) { value in
            AccountTaskDatePanel(model: model, editor: value)
        }
        .onChange(of: shown?.id) { old, next in
            if old != nil && next == nil { focused = true }
        }
        .onDisappear { if let shown { Task { @MainActor in model.cancelTaskDate(shown) } } }
    }
}

struct AccountTaskDatePanel: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountTaskDateEditor
    @Environment(\.locale) private var locale
    @FocusState private var focus: AccountTaskDateEditor.Field?
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var draft: PersonalTaskDate { editor.draft }
    private var pivot: AccountDay { editor.pivot }
    private var symbols: DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: ru ? "ru_RU" : "en_US")
        return f
    }
    private typealias Field = AccountTaskDateEditor.Field

    var body: some View {
        Group {
            if let entry = editor.clockEntry {
                AccountTimePanel(entry: entry) { editor.closeTime(entry, save: $0) }
            } else if let form = editor.repeatEditor {
                AccountRepeatPanel(editor: form, ru: ru, cancel: { editor.closeRepeat(form) }) {
                    editor.applyRepeat($0, from: form)
                }
            } else if let form = editor.reminderEditor {
                AccountReminderPanel(editor: editor, form: form, ru: ru)
            } else if let snooze = editor.snooze {
                AccountSnoozePanel(editor: editor, snooze: snooze, ru: ru)
            } else if editor.reminderPage {
                AccountReminderOptions(model: model, editor: editor, ru: ru)
            } else if let choice = editor.zoneChoice {
                AccountTaskZonePanel(choice: choice, cancel: { editor.zoneChoice = nil },
                                     select: { model.selectTaskZone(choice, for: editor) }, ru: ru)
            } else if let span = editor.adjustment {
                // SwiftUI can read the outgoing page during dismissal.
                AccountTaskAdjustmentPanel(editor: editor, change: Binding(get: {
                    editor.adjustment ?? span
                }, set: { value in
                    if editor.adjustment != nil { editor.adjustment = value }
                }), ru: ru)
            } else if editor.advanced {
                AccountTaskOptions(model: model, editor: editor, ru: ru)
            } else {
                calendarPanel
            }
        }
        .padding(14).frame(width: 336)
        .disabled(model.operation != nil)
    }

    private var calendarPanel: some View {
        VStack(spacing: 8) {
            if draft.note {
                Text(ru ? "Дата и напоминание" : "Date and Reminder").font(.headline)
            } else {
                HStack(spacing: 2) {
                    tab(ru ? "Дата" : "Date", id: "DateTab", field: .date, active: !draft.duration) {
                        editor.draft.singleDay()
                        editor.pivot = draft.current.day
                    }
                    tab(ru ? "Длительность" : "Duration", id: "DurationTab", field: .duration, active: draft.duration) {
                        editor.beginDuration()
                    }
                }
            }
            if draft.duration, let start = draft.start, let end = draft.due {
                endpoint(start, end: false)
                endpoint(end, end: true)
            } else {
                HStack(spacing: 8) {
                    quick(.today, editor.today, "PickerToday", "calendar", ru ? "Сегодня" : "Today")
                    quick(.tomorrow, editor.today.adding(days: 1), "PickerTomorrow", "sunrise", ru ? "Завтра" : "Tomorrow")
                    quick(.week, editor.today.adding(days: 7), "PickerNextWeek", "calendar.badge.plus", ru ? "Через неделю" : "Next Week")
                    quick(.month, editor.today.moving(months: 1), "PickerNextMonth", "calendar.badge.clock", ru ? "Через месяц" : "Next Month")
                }
            }
            if editor.showsCalendar { calendar }
            Divider()
            timeMenu
            reminders
            if !draft.note && !editor.task.isClosed {
                Button(action: editor.chooseRepeat) {
                    HStack {
                        Image(systemName: "repeat").frame(width: 18)
                        Text(ru ? "Повтор" : "Repeat")
                        Spacer(minLength: 4)
                        Text(editor.repetition?.pickerLabel(ru: ru) ?? (ru ? "Нет" : "None"))
                            .font(.callout).lineLimit(2).multilineTextAlignment(.trailing).minimumScaleFactor(0.85).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, minHeight: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain).focusable(true, interactions: .edit).focused($focus, equals: .repetition)
                .onKeyPress(keys: [.space, .return]) { _ in editor.chooseRepeat(); return .handled }
                .disabled(!editor.canRepeat).accessibilityIdentifier("PickerRepeat")
                if let rule = editor.repetition, let day = draft.start?.day {
                    AccountRepeatEndingButton(rule: rule, day: day, firstWeekday: editor.firstWeekday, ru: ru,
                                              form: $editor.ending) { editor.repetition = $0 }
                }
            }
            if let error = editor.error {
                Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            } else if editor.rangeError {
                Text(ru ? "Дата вне допустимого диапазона." : "The duration exceeds the last supported date.")
                    .font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Button(ru ? "Очистить" : "Clear") { model.saveTaskDate(editor, clear: true) }
                    .focused($focus, equals: .clear).accessibilityIdentifier("DateClear")
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelTaskDate(editor) }.keyboardShortcut(.cancelAction)
                Button("OK") { model.saveTaskDate(editor) }
                    .keyboardShortcut(.defaultAction).focusable(true, interactions: .edit)
                    .focused($focus, equals: .apply)
                    .onKeyPress(.space) { model.saveTaskDate(editor); return .handled }
                    .accessibilityIdentifier("DateApply")
            }
        }
        .onExitCommand { model.cancelTaskDate(editor) }
        .onKeyPress(keys: [.tab, .leftArrow, .rightArrow, .upArrow, .downArrow, .pageUp, .pageDown],
                    phases: [.down, .repeat]) { key in
            if key.key == .tab {
                focus = editor.next(focus, backwards: key.modifiers.contains(.shift))
            } else if key.key == .pageUp || key.key == .pageDown {
                editor.page(key.key == .pageUp ? -1 : 1)
                focus = .day
            } else if focus == .day {
                let step = editor.months ? 3 : 7
                editor.step(key.key == .leftArrow ? -1 : key.key == .rightArrow ? 1 : key.key == .upArrow ? -step : step)
            } else { return .ignored }
            return .handled
        }
        // A Mac backward Delete sends DEL (0x7f). SwiftUI's .delete is BS (0x08).
        .onKeyPress(keys: [.delete, .deleteForward, KeyEquivalent("\u{7f}")]) { _ in
            if focus == .time { editor.draft.clearTime() }
            else if focus == .reminder { editor.draft.removeReminders() }
            else if focus == .repetition { editor.repetition = nil }
            else { return .ignored }
            return .handled
        }
        .task {
            await Task.yield()
            if let field = editor.returnToClock {
                focus = field
                editor.returnToClock = nil
            } else if editor.returnToRepeat && editor.canRepeat { focus = .repetition }
            else if editor.returnToReminder { focus = .reminder }
            else if editor.returnToTime { focus = .time }
            else { focus = editor.showsCalendar ? .day : .start }
            editor.returnToRepeat = false
            editor.returnToReminder = false
            editor.returnToTime = false
        }
    }

    private func tab(_ label: String, id: String, field: Field, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: label).font(.callout.weight(.medium)).frame(maxWidth: .infinity, minHeight: 26)
                .foregroundStyle(active ? Color.accentColor : Color.primary)
                .background(active ? Color.accentColor.opacity(0.13) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(true, interactions: .edit).focused($focus, equals: field)
        .onKeyPress(keys: [.space, .return]) { _ in action(); return .handled }
        .accessibilityIdentifier(id).accessibilityAddTraits(active ? .isSelected : [])
    }

    private func quick(_ field: Field, _ date: AccountDay?, _ id: String, _ symbol: String, _ label: String) -> some View {
        func apply() {
            if let date, editor.quick(date) { model.saveTaskDate(editor) }
        }
        return Button(action: apply) {
            VStack(spacing: 4) {
                Image(systemName: symbol).foregroundStyle(Color.accentColor).frame(height: 17)
                Text(verbatim: label).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
            }.frame(maxWidth: .infinity, minHeight: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(true, interactions: .edit).focused($focus, equals: field)
        .onKeyPress(keys: [.space, .return]) { _ in apply(); return .handled }
        .disabled(date == nil).accessibilityIdentifier(id)
    }

    private func endpoint(_ value: PersonalTaskDate.Position, end: Bool) -> some View {
        let name = end ? (ru ? "Конец" : "End") : (ru ? "Начало" : "Start")
        let day = TaskDateText.day(value.day, ru: ru, year: value.day.components.year != editor.today.components.year)
        let time = TaskDateText.time(value.second, ru: ru)
        let title = day + (draft.allDay || editor.showsTimes ? "" : " · " + time)
        let label = TaskDateText.day(value.day, ru: ru, year: true) + (draft.allDay ? "" : " " + time)
        let target: Field = end ? .endTime : .startTime
        return HStack(spacing: 6) {
            tab(name + "   " + title, id: end ? "RangeEnd" : "RangeStart", field: end ? .end : .start,
                active: editor.showsCalendar && draft.editingEnd == end) {
                editor.draft.selectEnd(end)
                editor.rangeDates = true
                editor.pivot = value.day
                editor.months = false
            }
            .accessibilityLabel(name)
            .accessibilityValue(label)
            if editor.showsTimes {
                tab(time, id: end ? "RangeEndTime" : "RangeStartTime", field: target, active: false) {
                    editor.editTime(target, ru: ru)
                }
                .frame(width: 92).background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                .accessibilityLabel(end ? (ru ? "Время окончания" : "End time") : (ru ? "Время начала" : "Start time"))
                .accessibilityValue(time)
            }
        }
        .frame(minHeight: editor.showsTimes ? 36 : 28)
    }

    private var calendar: some View {
        let p = pivot.components
        let month = symbols.standaloneMonthSymbols[p.month - 1]
        return VStack(spacing: 4) {
            HStack(spacing: 15) {
                Button { editor.months.toggle() } label: {
                    HStack(spacing: 5) {
                        Text(verbatim: editor.months ? String(p.year) : month.capitalized + " " + String(p.year)).font(.headline)
                        Image(systemName: editor.months ? "chevron.up" : "chevron.down").font(.caption)
                    }
                }.accessibilityIdentifier("DateMonth")
                Spacer()
                Button { editor.page(-1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel(ru ? "Назад" : "Previous").accessibilityIdentifier("DatePrevious")
                Button { editor.pivot = editor.today; editor.months = false } label: { Image(systemName: "circle") }
                    .accessibilityLabel(ru ? "Текущий месяц" : "Current month").accessibilityIdentifier("DateNow")
                Button { editor.page(1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel(ru ? "Вперёд" : "Next").accessibilityIdentifier("DateNext")
            }.buttonStyle(.plain).padding(.horizontal, 6).frame(height: 26)
            if editor.months {
                let names = symbols.shortStandaloneMonthSymbols ?? []
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 5) {
                    ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                        cell(pivot.moving(months: index + 1 - p.month), label: name, month: true)
                    }
                }.frame(height: 187)
            } else {
                let names = symbols.standaloneWeekdaySymbols ?? []
                let days = editor.days
                let previews = editor.previews
                Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow {
                        ForEach(0..<7, id: \.self) { i in
                            let weekday = (editor.firstWeekday - 1 + i) % 7
                            Text(verbatim: AccountCalendarWeekday.label(weekday, locale: locale))
                                .accessibilityLabel(names[weekday])
                                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 19)
                        }
                    }
                    ForEach(0..<6, id: \.self) { row in
                        GridRow {
                            ForEach(0..<7, id: \.self) { col in
                                if let date = days[row * 7 + col] {
                                    cell(date, label: String(date.components.day), month: false, scheduled: previews.contains(date))
                                } else { Color.clear.frame(height: 28) }
                            }
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ru ? "Календарь" : "Calendar")
        .accessibilityValue(pivot.value)
        .accessibilityIdentifier("DateGrid")
        .focusable(true, interactions: .edit).focused($focus, equals: .day).focusEffectDisabled()
        .onKeyPress(keys: [.space, .return]) { _ in editor.select(pivot); return .handled }
    }

    private func cell(_ date: AccountDay, label: String, month: Bool, scheduled: Bool = false) -> some View {
        let selected = !month && (date == draft.start?.day || date == draft.due?.day)
        let inside = !month && draft.duration && date >= (draft.start?.day ?? date) && date <= (draft.due?.day ?? date)
        let border = date == pivot && focus == .day
        let mark = scheduled ? (ru ? " · Запланированный повтор" : " · Scheduled occurrence") : ""
        let fill = selected ? Color.accentColor : scheduled ? Color.primary.opacity(0.06) : Color.clear
        let secondary = month ? "" : editor.additionalCalendar.caption(date, russian: ru, picker: true)
        let twoLines = !month && editor.additionalCalendar != .none
        let shape = RoundedRectangle(cornerRadius: twoLines ? 9 : 22)
        let diameter: CGFloat? = month || twoLines ? nil : 28
        return Button { editor.select(date); focus = .day } label: {
            VStack(spacing: 0) {
                Text(verbatim: label).font(.callout.monospacedDigit())
                if !secondary.isEmpty {
                    Text(verbatim: secondary).font(.system(size: 9)).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
                .foregroundStyle(selected ? Color.white : date == editor.today ? Color.accentColor :
                                    month || date.components.month == pivot.components.month ? Color.primary : Color.secondary)
                .frame(maxWidth: .infinity, minHeight: month ? 42 : twoLines ? 34 : 28)
                .background { shape.fill(fill).frame(width: diameter) }
                .background(inside ? Color.accentColor.opacity(0.1) : Color.clear)
                .overlay { if border { shape.strokeBorder(selected ? Color.primary : Color.accentColor, lineWidth: 1.5).frame(width: diameter) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
        .accessibilityLabel(date.value + (secondary.isEmpty ? "" : " · " + secondary) + mark).accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier((month ? "PickerMonth-" : "PickerDay-") + date.value)
    }

    private var timeMenu: some View {
        let title = ru ? "Время" : "Time"
        let value = draft.allDay ? (ru ? "Весь день" : "All day") : TaskDateText.time(draft.current.second, ru: ru)
        return Menu {
            Button(ru ? "Весь день" : "All day") { editor.draft.clearTime() }
                .accessibilityIdentifier("PickerNoTime")
            ForEach([9, 12, 15, 18, 21], id: \.self) { hour in
                Button(TaskDateText.time(hour * 3600, ru: ru)) { try? editor.draft.setTime(minute: hour * 60) }
                    .accessibilityIdentifier("PickerTime-\(hour)")
            }
            Button(ru ? "Другое время…" : "Custom time…") { editor.editTime(.time, ru: ru) }
                .accessibilityIdentifier("PickerCustomTime")
            Divider()
            if draft.zone != nil {
                Button(ru ? "Часовой пояс…" : "Time zone…") {
                    editor.chooseZone(recent: model.navigation?.taskZones ?? [], ru: ru)
                }.accessibilityIdentifier("PickerZone")
            }
            Button(ru ? "Параметры даты и напоминания…" : "Date and reminder options…") {
                editor.options()
            }.accessibilityIdentifier("PickerAdvanced")
        } label: {
            HStack {
                Image(systemName: "clock").frame(width: 18)
                Text(verbatim: title)
                Spacer()
                Text(verbatim: value).foregroundStyle(.secondary)
                Image(systemName: "chevron.down").font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, minHeight: 24).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .focusable(true, interactions: .edit).focused($focus, equals: .time)
        .accessibilityIdentifier("PickerTime").accessibilityValue(value)
    }

    private var reminderSummary: String {
        if draft.reminderCount == 0 { return ru ? "Нет" : "None" }
        if draft.reminderCount == 1, let rule = draft.rules.first {
            return TaskDateText.summary(rule, ru: ru)
        }
        return String(draft.reminderCount)
    }

    private var reminders: some View {
        let none = ru ? "Нет" : "None"
        let count = draft.reminderCount
        return Menu {
            Button(none) { editor.draft.removeReminders() }.accessibilityIdentifier("PickerNoReminder")
            ForEach(draft.rules) { rule in
                Button(TaskDateText.summary(rule, ru: ru) + "…") { editor.editReminder(rule) }
                    .accessibilityIdentifier("PickerEditReminder-" + rule.id)
            }
            if !draft.allDay {
                ForEach([0, -5, -15, -30, -60], id: \.self) { minutes in
                    let label = minutes == 0 ? (ru ? "В указанное время" : "On time") :
                        (ru ? "За \(-minutes) мин." : "\(-minutes) minutes before")
                    Toggle(label, isOn: Binding(get: { draft.offsets.contains(minutes) }, set: { chosen in
                        if chosen != draft.offsets.contains(minutes) { editor.draft.toggleReminder(minutes) }
                    })).accessibilityIdentifier("PickerReminder-\(minutes)")
                    .disabled(count >= 16 && !draft.offsets.contains(minutes))
                }
            }
            Divider()
            Button(ru ? "Другое напоминание…" : "Custom reminder…") { editor.editReminder(custom: true) }
                .disabled(count >= 16).accessibilityIdentifier("PickerAddReminder")
            Button(ru ? "Параметры напоминания…" : "Reminder options…") { editor.showReminders() }
                .accessibilityIdentifier("PickerReminderOptions")
        } label: {
            HStack {
                Image(systemName: "bell").frame(width: 18)
                Text(ru ? "Уведомление" : "Reminder").fixedSize()
                Spacer(minLength: 2)
                Text(verbatim: reminderSummary).font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.down").font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, minHeight: 24).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .focusable(true, interactions: .edit).focused($focus, equals: .reminder)
        .accessibilityIdentifier("PickerReminder")
    }
}
