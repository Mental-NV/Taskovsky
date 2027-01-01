import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountEventEditor: Identifiable, AccountReminderEditing {
    var value: PersonalCalendarEvent
    var expanded: Bool
    var proposal: PersonalCalendarEvent.Proposal?
    var selected = PersonalCalendarEvent.Scope.this
    var repeatEditor: AccountRepeatEditor?
    var returnToSave = false
    var fromGesture = false
    var confirmRemoval = false

    func cancelScope() {
        proposal = nil
        returnToSave = true
    }
    var error: String?
    var reminderEditor: AccountReminderEditor?
    var zoneChoice: AccountTaskZoneChoice?
    var draft: PersonalTaskDate {
        get { value.date }
        set { value.date = newValue }
    }

    init(_ value: PersonalCalendarEvent) {
        self.value = value
        expanded = value.original == nil
    }

    static func message(_ error: Error) -> String {
        let ru = AccountComposer.russian
        switch error {
        case PersonalCalendarEvent.Issue.title:
            return ru ? "Введите название до 1024 символов." : "Enter an event title of up to 1,024 characters."
        case PersonalCalendarEvent.Issue.missingDate:
            return ru ? "Выберите дату события." : "Choose a date for this event."
        case PersonalCalendarEvent.Issue.invalidRule, PersonalCalendarEvent.Issue.scope, is PersonalTaskRepeat.Issue:
            return ru ? "Проверьте правило повтора и дату начала." : "Check the repeat rule and start date."
        case PersonalCalendarEvent.Issue.invalidEvent:
            return ru ? "Проверьте даты и напоминания." : "Check the event dates and reminder anchors."
        case PersonalTaskDate.Issue.invalidRange, PersonalTaskDate.Issue.outsideRange:
            return ru ? "Проверьте начало и конец события." : "Check the start and end of the event."
        case ReplicaError.staleRecord:
            return ru ? "Событие изменилось. Откройте его заново." : "The event changed. Reopen it before trying again."
        default: return MacAccount.describe(error)
        }
    }

    func setEndpoint(end: Bool, to date: Date?) {
        let local = date.map { AccountClock(zone: .gmt).local($0) }
        do {
            try draft.setEventEndpoint(end: end, day: local?.day, second: local?.second ?? 0)
            error = nil
        } catch { self.error = Self.message(error) }
    }

    func editReminder(_ rule: PersonalTaskReminder? = nil) {
        do {
            reminderEditor = AccountReminderEditor(try PersonalReminderForm(draft, existing: rule, device: .current))
            error = nil
        } catch { self.error = TaskDateText.reminderError(error, ru: AccountComposer.russian) }
    }

    func saveReminder(_ form: AccountReminderEditor) throws {
        guard reminderEditor === form else { return }
        _ = try draft.saveReminder(form.value)
        reminderEditor = nil
        error = nil
    }

    func removeReminder(_ rule: PersonalTaskReminder) {
        do {
            try draft.removeReminder(rule)
            error = nil
        } catch { self.error = TaskDateText.reminderError(error, ru: AccountComposer.russian) }
    }

    func selectZone(_ choice: AccountTaskZoneChoice) {
        guard zoneChoice === choice, let id = choice.selected else { return }
        do {
            try draft.selectZone(id.isEmpty ? nil : id)
            zoneChoice = nil
            error = nil
        } catch { self.error = Self.message(error) }
    }
}

struct AccountEventPanel: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountEventEditor
    let size: CGSize
    @Environment(\.locale) private var locale
    private enum Field { case title, save }
    @FocusState private var focus: Field?
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var draft: PersonalTaskDate { editor.draft }
    private var panelWidth: CGFloat { min(430, max(360, size.width - 30)) }
    private var title: String {
        if editor.value.original == nil { return ru ? "Новое событие" : "New Calendar event" }
        return ru ? "Изменить событие" : "Edit Calendar event"
    }

    var body: some View {
        Group {
            if let proposal = editor.proposal {
                AccountScopePanel(title: editor.value.original?.title ?? "", before: proposal.before, after: proposal.after,
                                  scopes: proposal.scopes, selected: $editor.selected, ru: ru, event: true,
                                  cancel: { model.cancelEventScope(editor) },
                                  apply: { model.applyEventScope(editor) })
            } else if let form = editor.repeatEditor {
                AccountRepeatPanel(editor: form, ru: ru, cancel: { editor.repeatEditor = nil }, accept: {
                    editor.value.repetition = $0
                    editor.repeatEditor = nil
                    editor.error = nil
                }, event: true)
            } else if let form = editor.reminderEditor {
                AccountReminderPanel(editor: editor, form: form, ru: ru)
            } else if let choice = editor.zoneChoice {
                AccountTaskZonePanel(choice: choice, cancel: { editor.zoneChoice = nil },
                                     select: { editor.selectZone(choice) }, ru: ru)
            } else {
                eventForm
            }
        }
        .padding(editor.proposal == nil ? 18 : 0)
        .frame(width: editor.proposal == nil ? panelWidth : 354)
        .disabled(model.operation != nil)
        .interactiveDismissDisabled()
        .accessibilityIdentifier("CalendarEventEditor")
    }

    private var eventForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            TextField(ru ? "Название" : "Event title", text: $editor.value.title, axis: .vertical)
                .font(.system(size: 17, weight: .medium)).lineLimit(1...3)
                .textFieldStyle(.plain).focused($focus, equals: .title)
                .accessibilityIdentifier("CalendarEventTitle")
            Divider()
            summary
            Button {
                guard let day = draft.start?.day else { return }
                editor.repeatEditor = AccountRepeatEditor(editor.value.repetition, start: day,
                                                          firstWeekday: model.workspace?.firstWeekday ?? 1)
            } label: {
                HStack {
                    Label(ru ? "Повтор" : "Repeat", systemImage: "repeat")
                    Spacer()
                    Text(editor.value.repetition?.label(ru: ru) ?? (ru ? "Нет" : "None")).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.caption)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(draft.start == nil).accessibilityIdentifier("CalendarEventRepeat")
            DisclosureGroup(ru ? "Расписание" : "Scheduling", isExpanded: $editor.expanded) {
                let available = min(320, max(103, size.height - 330))
                ViewThatFits(in: .vertical) {
                    fields.padding(.vertical, 8).fixedSize(horizontal: false, vertical: true)
                    ScrollView { fields.padding(.vertical, 8) }.frame(height: available)
                }
                .frame(width: panelWidth - 36)
                .frame(maxHeight: available, alignment: .top)
            }
            if let error = editor.error {
                Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("Error")
            }
            Divider()
            HStack {
                if let original = editor.value.original {
                    Menu {
                        Button(original.eventIndex == nil ? (ru ? "Архивировать событие" : "Archive event") :
                               (ru ? "Архивировать повтор" : "Archive occurrence")) { model.archiveEvent(editor) }
                            .accessibilityIdentifier("ArchiveEvent")
                        if original.eventIndex != nil {
                            Button(ru ? "Удалить повтор" : "Delete occurrence", role: .destructive) {
                                editor.confirmRemoval = true
                            }.accessibilityIdentifier("DeleteEventOccurrence")
                        }
                    } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel(ru ? "Действия с событием" : "Event actions")
                    .accessibilityIdentifier("EventActions")
                }
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelCalendarEvent(editor) }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CloseCalendarEvent")
                Button(ru ? "Сохранить" : "Save") { model.saveCalendarEvent(editor) }
                    .keyboardShortcut(.defaultAction).focusable(true, interactions: .edit)
                    .focused($focus, equals: .save)
                    .onKeyPress(.space) { model.saveCalendarEvent(editor); return .handled }
                    .accessibilityIdentifier("SaveCalendarEvent")
            }
        }
        .onExitCommand { model.cancelCalendarEvent(editor) }
        .task {
            await Task.yield()
            focus = editor.returnToSave ? .save : .title
            editor.returnToSave = false
        }
        .alert(ru ? "Удалить повтор?" : "Delete occurrence?", isPresented: $editor.confirmRemoval) {
            Button(ru ? "Отмена" : "Cancel", role: .cancel) {}
            Button(ru ? "Удалить" : "Delete", role: .destructive) { model.removeEventOccurrence(editor) }
        } message: {
            Text(ru ? "Удалить только это событие и его напоминания?" : "Delete only this event and its reminders?")
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text(draft.start == nil && draft.due == nil
                     ? (ru ? "Выберите дату события." : "Choose a date for this event.")
                     : TaskDateText.preview(draft, ru: ru)).monospacedDigit()
                    .accessibilityIdentifier("CalendarEventScheduleSummary")
            } icon: { Image(systemName: "calendar") }
            Label {
                let rules = draft.rules.map { TaskDateText.summary($0, ru: ru) }
                Text(rules.isEmpty ? (ru ? "Нет напоминаний" : "No reminders") : rules.joined(separator: " · "))
                    .lineLimit(2).accessibilityIdentifier("CalendarEventReminderSummary")
            } icon: { Image(systemName: "bell") }
        }
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(ru ? "Режим" : "Mode", selection: Binding(get: { draft.mode }, set: {
                editor.draft.setMode($0, device: .current)
                editor.error = nil
            })) {
                Text(ru ? "Весь день" : "All day").tag(PersonalTaskDate.Mode.allDay)
                Text(ru ? "Местное время" : "Floating").tag(PersonalTaskDate.Mode.floating)
                Text(ru ? "Часовой пояс" : "Time zone").tag(PersonalTaskDate.Mode.instant)
            }.pickerStyle(.segmented).labelsHidden()
                .controlSize(ru && panelWidth < 410 ? .small : .regular)
                .accessibilityIdentifier("CalendarEventMode")
            endpoint(false)
            endpoint(true)
            if draft.mode != .floating {
                Button {
                    editor.zoneChoice = AccountTaskZoneChoice(draft: draft, advanced: true, device: .current, recent: [], ru: ru)
                } label: {
                    Label(draft.zone ?? (ru ? "Часовой пояс устройства" : "Device time zone"), systemImage: "globe")
                }.accessibilityIdentifier("CalendarEventZone")
            }
            Divider()
            HStack {
                Text(ru ? "Напоминания" : "Reminders").font(.headline)
                Spacer()
                Button { editor.editReminder() } label: { Image(systemName: "plus") }
                    .accessibilityLabel(ru ? "Добавить напоминание" : "Add reminder")
                    .accessibilityIdentifier("AddCalendarEventReminder")
                    .disabled(draft.reminderCount >= 16 || (draft.start == nil && draft.due == nil))
            }
            ForEach(draft.rules) { rule in
                HStack {
                    Button(TaskDateText.summary(rule, ru: ru)) { editor.editReminder(rule) }
                        .buttonStyle(.link)
                    Spacer()
                    Button { editor.removeReminder(rule) } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.plain).accessibilityLabel(ru ? "Удалить напоминание" : "Remove reminder")
                        .accessibilityIdentifier("RemoveCalendarEventReminder-" + rule.id)
                }
            }
        }
    }

    private func endpoint(_ end: Bool) -> some View {
        let label = end ? (ru ? "Конец" : "End") : (ru ? "Начало" : "Start")
        let current = end ? draft.due : draft.start
        let value = current ?? draft.start ?? draft.due ?? draft.current
        let wall = value.day.utcMidnight.addingTimeInterval(Double(value.second))
        // Use UTC for the controls only. The shared editor resolves the wall
        // components in the chosen zone and preserves an existing DST fold.
        return HStack {
            Toggle(label, isOn: Binding(get: { current != nil }, set: {
                editor.setEndpoint(end: end, to: $0 ? wall : nil)
            })).toggleStyle(.checkbox)
            Spacer()
            if current != nil {
                EventDateField(label: label, dayOnly: draft.allDay, value: wall) { editor.setEndpoint(end: end, to: $0) }
                    .accessibilityIdentifier(end ? "CalendarEventEnd" : "CalendarEventStart")
            }
        }
    }
}

/// AppKit's segmented field also exposes seconds, which are present in
/// floating and absolute event times.
private struct EventDateField: NSViewRepresentable {
    let label: String
    let dayOnly: Bool
    let value: Date
    let change: (Date) -> Void

    final class Coordinator: NSObject {
        var change: ((Date) -> Void)?
        @objc func edit(_ sender: NSDatePicker) { change?(sender.dateValue) }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSDatePicker {
        let picker = NSDatePicker()
        picker.datePickerStyle = .textFieldAndStepper
        let language = context.environment.locale.language.languageCode?.identifier
        picker.locale = Locale(identifier: language == "ru" ? "ru_RU" : "en_US")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        picker.calendar = calendar
        picker.timeZone = .gmt
        picker.target = context.coordinator
        picker.action = #selector(Coordinator.edit(_:))
        picker.setContentHuggingPriority(.required, for: .horizontal)
        picker.setContentCompressionResistancePriority(.required, for: .horizontal)
        picker.minDate = AccountDay("0001-01-01")?.utcMidnight
        picker.maxDate = AccountDay("9999-12-31")?.utcMidnight.addingTimeInterval(86399)
        return picker
    }

    func updateNSView(_ picker: NSDatePicker, context: Context) {
        context.coordinator.change = change
        picker.setAccessibilityLabel(label)
        let elements: NSDatePicker.ElementFlags = dayOnly ? .yearMonthDay : [.yearMonthDay, .hourMinuteSecond]
        if picker.datePickerElements != elements { picker.datePickerElements = elements }
        if picker.dateValue != value { picker.dateValue = value }
        picker.isEnabled = context.environment.isEnabled
    }
}

struct AccountEventArchive: View {
    @ObservedObject var model: MacAccount
    @Environment(\.locale) private var locale
    @State private var selection: String?
    @FocusState private var listFocused: Bool
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    var body: some View {
        let rows = model.workspace.map { PersonalCalendarEvent.archived(in: $0) } ?? []
        let current = rows.first { $0.original?.calendarID == selection }
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Архив календаря" : "Archived Calendar items").font(.headline)
            if rows.isEmpty {
                Text(ru ? "В архиве календаря пока нет элементов" : "No archived Calendar items")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 100)
            } else {
                List(selection: $selection) {
                    ForEach(rows, id: \.original?.calendarID) { row in
                        if let item = row.original {
                            HStack {
                                Text(verbatim: row.title).lineLimit(2)
                                Spacer()
                                if let day = (row.date.start ?? row.date.due)?.day {
                                    Text(TaskDateText.day(day, ru: ru, year: true)).foregroundStyle(.secondary)
                                }
                            }.tag(item.calendarID).accessibilityIdentifier("ArchivedCalendarItem-" + item.calendarID)
                        }
                    }
                }.frame(height: 195).listStyle(.bordered)
                    .accessibilityIdentifier("ArchivedCalendarItems")
                    .focused($listFocused)
                    .task {
                        selection = rows.first?.original?.calendarID
                        await Task.yield()
                        listFocused = true
                    }
            }
            if let error = model.arrangeError {
                Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button(ru ? "Восстановить" : "Restore") {
                    if let current { model.restoreEvent(current) }
                }.disabled(current == nil || !model.canChangeLists).keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("RestoreCalendarItem")
                Spacer()
                Button(ru ? "Закрыть" : "Close") {
                    model.arrangeError = nil
                    model.eventArchive = false
                }.keyboardShortcut(.cancelAction).accessibilityIdentifier("CloseCalendarArchive")
            }
        }
        .padding(18).frame(width: 360).disabled(model.operation != nil).interactiveDismissDisabled()
    }
}
