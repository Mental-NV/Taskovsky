import SwiftUI
import TaskovskySync

@MainActor
final class AccountChecklistDate: ObservableObject, Identifiable {
    let task: AccountRecord
    let session: UUID
    let generation: String
    let firstWeekday: Int
    let eligible: Bool
    @Published private(set) var draft: ChecklistDate
    @Published var error: String?

    init(entry: PersonalChecklist.Entry, task: AccountRecord, owner: AccountWorkspace, today: AccountDay) {
        self.task = task
        session = owner.session
        generation = owner.state.generation
        firstWeekday = owner.firstWeekday
        eligible = !task.isClosed && !entry.completed
        let date = ChecklistDate(entry)
        draft = date.replacingDay(date.day ?? today)
    }

    func choose(_ day: AccountDay) { draft = draft.replacingDay(day) }
    func time(_ minute: Int?) {
        do {
            if let minute { draft = try draft.at(minute: minute) }
            else { draft = draft.allDay() }
            error = nil
        } catch { self.error = MacAccount.describe(error) }
    }
}

struct AccountChecklistDateSheet: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var editor: AccountChecklistDate
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var allDay: String { ru ? "Весь день" : "All day" }
    private var timeLabel: String { ru ? "Время" : "Time" }
    private var minute: Int? { editor.draft.second.map { $0 / 60 } }

    // AppKit reports the native clock value to accessibility in the device
    // zone. Anchor the field to a regular local day to keep the visual and
    // spoken hours equal, even if the date being edited includes a DST gap.
    private var clockOrigin: Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        var probe = Date(timeIntervalSinceReferenceDate: 14 * 86400)
        while let day = calendar.dateInterval(of: .day, for: probe) {
            if day.duration == 86400 { return day.start }
            probe = day.end
        }
        return calendar.startOfDay(for: probe)
    }
    private func time(_ minute: Int) -> Date { clockOrigin.addingTimeInterval(Double(minute * 60)) }
    private func caption(_ minute: Int) -> String {
        let format = DateFormatter()
        format.locale = locale
        format.timeStyle = .short
        return format.string(from: time(minute))
    }
    private var custom: Binding<Date> {
        Binding(get: { time(minute ?? 540) }, set: { editor.time(AccountClock(zone: .current).local($0).second / 60) })
    }

    private var choices: some View {
        let presets = [9, 12, 15, 18, 21].map { $0 * 60 }
        let values = [("day", allDay)] + presets.map { (String($0), caption($0)) }
            + [("custom", ru ? "Другое время…" : "Custom time…")]
        let selected = Binding<String>(get: {
            guard let minute else { return "day" }
            return presets.contains(minute) ? String(minute) : "custom"
        }, set: { key in
            if key == "custom" { editor.time(minute ?? 540) }
            else { editor.time(Int(key)) }
        })
        return AccountChoiceField(identifier: "ItemTimeOptions", label: timeLabel, values: values,
                                  selection: selected).frame(width: 132, height: 24)
    }

    var body: some View {
        let draft = editor.draft
        let label = ru ? "Дата пункта" : "Item date"
        VStack(spacing: 8) {
            Text(label).font(.headline)
            Text(verbatim: draft.entry.title).lineLimit(2).truncationMode(.tail).help(draft.entry.title)
            if let day = draft.day {
                AccountDatePicker(initial: day, firstWeekday: editor.firstWeekday, label: label, select: editor.choose)
                    .accessibilityIdentifier("ItemCalendar")
                HStack {
                    Label(timeLabel, systemImage: "clock")
                    Spacer()
                    choices
                    if minute != nil {
                        DatePicker(timeLabel, selection: custom, displayedComponents: .hourAndMinute)
                            .environment(\.timeZone, .current).labelsHidden().fixedSize()
                            .accessibilityIdentifier("ItemTime")
                    }
                }
                if let zone = draft.zone { Text(verbatim: zone).font(.caption).foregroundStyle(.secondary) }
                if editor.eligible {
                    Group {
                        if let minute {
                            Label((ru ? "Напомнить " : "Remind on ") + day.value + " · " + caption(minute),
                                  systemImage: "bell.fill")
                        } else {
                            Text(ru ? "Выберите время для напоминания" : "Choose a time to set a reminder")
                        }
                    }
                    .font(.callout).foregroundStyle(.secondary).accessibilityIdentifier("ItemReminderHint")
                }
            }
            if let error = editor.error {
                Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("ItemDateError")
            }
            Divider()
            HStack {
                Button(ru ? "Очистить" : "Clear") { model.saveChecklistDate(editor, clear: true) }
                    .focusable(true, interactions: .edit)
                    .onKeyPress(keys: [.space, .return]) { _ in model.saveChecklistDate(editor, clear: true); return .handled }
                    .disabled(ChecklistDate(draft.entry).day == nil).accessibilityIdentifier("ClearItemDate")
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { model.cancelChecklistDate(editor) }
                    .focusable(true, interactions: .edit)
                    .onKeyPress(keys: [.space, .return]) { _ in model.cancelChecklistDate(editor); return .handled }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelItemDate")
                Button("OK") { model.saveChecklistDate(editor) }
                    .focusable(true, interactions: .edit)
                    .onKeyPress(keys: [.space, .return]) { _ in model.saveChecklistDate(editor); return .handled }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("ApplyItemDate")
            }
        }
        .padding(18).frame(width: 336).disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
    }
}
