import SwiftUI
import TaskovskySync

struct AccountTaskOptions: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountTaskDateEditor
    let ru: Bool
    @FocusState private var focus: AccountTaskDateEditor.Option?

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button { editor.advanced = false } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain).accessibilityLabel(ru ? "К календарю" : "Back to calendar")
                Spacer()
                Text(ru ? "Параметры даты" : "Date options").font(.headline)
                Spacer()
            }
            Picker(ru ? "Режим" : "Schedule", selection: Binding(get: { editor.draft.mode }, set: { mode in
                editor.draft.setMode(mode, device: editor.clock.zone)
            })) {
                Text(ru ? "Весь день" : "All day").tag(PersonalTaskDate.Mode.allDay)
                Text(ru ? "Местное время" : "Floating time").tag(PersonalTaskDate.Mode.floating)
                Text(ru ? "С часовым поясом" : "Zoned time").tag(PersonalTaskDate.Mode.instant)
            }.accessibilityIdentifier("Mode")
            if editor.draft.mode != .floating {
                Button { editor.chooseZone(recent: model.navigation?.taskZones ?? [], ru: ru) } label: {
                    HStack {
                        Image(systemName: "globe")
                        Text(verbatim: editor.draft.zone ?? (ru ? "Часовой пояс устройства" : "Device time zone"))
                            .lineLimit(1).minimumScaleFactor(0.82)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).focused($focus, equals: .zone).accessibilityIdentifier("PickZone")
            }
            SchedulePreview(text: TaskDateText.preview(editor.draft, ru: ru))
            VStack(spacing: 8) {
                if !editor.draft.note {
                    action(ru ? "Задать длительность…" : "Set duration…", .duration, .duration, "SetDuration")
                }
                action(ru ? "Перенести дату…" : "Advance or delay…", .shift, .shift, "ShiftDates")
                Button { editor.showReminders() } label: {
                    Text(ru ? "Напоминания…" : "Reminders…").frame(maxWidth: .infinity, minHeight: 20)
                }.focused($focus, equals: .reminders).accessibilityIdentifier("Reminders")
            }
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
        .task { await Task.yield(); focus = editor.optionFocus }
    }

    private func action(_ title: String, _ kind: PersonalTaskAdjustment.Kind, _ field: AccountTaskDateEditor.Option,
                        _ id: String) -> some View {
        Button { editor.adjust(kind) } label: {
            Text(verbatim: title).frame(maxWidth: .infinity, minHeight: 20)
        }
        .focusable(true, interactions: .edit).focused($focus, equals: field)
        .onKeyPress(.space) { editor.adjust(kind); return .handled }
        .accessibilityIdentifier(id)
    }
}

private struct SchedulePreview: View {
    let text: String
    var body: some View {
        Text(verbatim: text).font(.callout.monospacedDigit()).lineSpacing(5)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(10)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct AccountTaskAdjustmentPanel: View {
    let editor: AccountTaskDateEditor
    @Binding var change: PersonalTaskAdjustment
    let ru: Bool
    var body: some View {
        AccountScheduleAdjustment(change: $change, ru: ru, allDay: editor.draft.allDay, zone: editor.draft.zone,
                                  preview: { input in
            try? TaskDateText.preview(editor.draft.adjusted(by: input), ru: ru)
        }, cancel: { editor.adjustment = nil }, commit: { _ in try editor.applyAdjustment() })
    }
}

struct AccountScheduleAdjustment: View {
    typealias Span = PersonalTaskAdjustment
    @Binding var change: Span
    let ru: Bool
    let allDay: Bool
    let zone: String?
    let preview: (Span) -> String?
    let cancel: () -> Void
    let commit: (Span) throws -> Void
    @FocusState private var presetFocused: Bool
    @FocusState private var unitFocused: Bool
    @FocusState private var focus: Span.Field?
    @State private var error: String?
    private var shifting: Bool { change.kind == .shift }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(shifting ? (ru ? "Перенос даты" : "Advance or delay") : (ru ? "Длительность" : "Set duration"))
                .font(.headline).frame(maxWidth: .infinity)
            if shifting {
                if let zone, !allDay {
                    Text(verbatim: (ru ? "Часовой пояс · " : "Time zone · ") + zone)
                        .font(.callout).foregroundStyle(.secondary).accessibilityIdentifier("ScheduleZone")
                }
                Picker(ru ? "Направление" : "Direction", selection: $change.advance) {
                    Text(ru ? "Позже" : "Delay").tag(false)
                    Text(ru ? "Раньше" : "Advance").tag(true)
                }.pickerStyle(.segmented).labelsHidden().accessibilityIdentifier("Direction")
            }
            Picker(ru ? "Длительность" : "Duration", selection: $change.preset) {
                ForEach(Span.presets(allDay: allDay), id: \.self) { value in
                    Text(verbatim: presetLabel(value)).tag(Optional(value))
                }
                Text(ru ? "Другая" : "Custom").tag(Int?.none)
            }
            .focusable(true, interactions: .edit)
            .focused($presetFocused).accessibilityIdentifier("Preset")
            .onKeyPress(.end) {
                guard shifting else { return .ignored }
                change.preset = nil
                return .handled
            }
            if change.preset == nil {
                if shifting {
                    HStack {
                        TextField(ru ? "Число" : "Amount", text: $change.amount)
                            .textFieldStyle(.roundedBorder).frame(width: 76)
                            .focused($focus, equals: .amount).accessibilityIdentifier("Amount")
                            .task { await Task.yield(); focus = .amount }
                            .onKeyPress(keys: [.tab]) { press in
                                guard press.modifiers.isEmpty else { return .ignored }
                                unitFocused = true
                                return .handled
                            }
                        Picker(ru ? "Единица" : "Unit", selection: $change.unit) {
                            if !allDay {
                                Text(ru ? "Минуты" : "Minutes").tag(Span.Unit.minutes)
                                Text(ru ? "Часы" : "Hours").tag(Span.Unit.hours)
                            }
                            Text(ru ? "Дни" : "Days").tag(Span.Unit.days)
                            Text(ru ? "Недели" : "Weeks").tag(Span.Unit.weeks)
                        }
                        .labelsHidden().focusable(true, interactions: .edit).focused($unitFocused)
                        .accessibilityIdentifier("Unit")
                        .onKeyPress(keys: [.tab, KeyEquivalent("\u{19}")]) { press in
                            guard press.modifiers.contains(.shift) || press.characters == "\u{19}" else { return .ignored }
                            focus = .amount
                            return .handled
                        }
                    }
                } else {
                    HStack {
                        input(ru ? "Дни" : "Days", "Days", .days, $change.days)
                        if !allDay {
                            input(ru ? "Часы" : "Hours", "Hours", .hours, $change.hours)
                            input(ru ? "Минуты" : "Minutes", "Minutes", .minutes, $change.minutes)
                        }
                    }
                }
            }
            if shifting, let text = preview(change) {
                SchedulePreview(text: text).accessibilityIdentifier("ShiftPreview")
            }
            if let error {
                Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("Error")
            }
            Divider()
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button(ru ? "Применить" : "Apply") { apply() }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("Apply")
            }
        }
        .onExitCommand(perform: cancel)
        .onChange(of: change) { error = nil }
        .task { await Task.yield(); presetFocused = true }
    }

    private func apply() {
        do { try commit(change) }
        catch let invalid as Span.Invalid {
            let a = invalid.range.lowerBound, b = invalid.range.upperBound
            error = ru ? "Введите число от \(a) до \(b)." : "Enter a number from \(a) to \(b)."
            focus = invalid.field
        } catch {
            self.error = (error as? PersonalTaskDate.Issue) == .invalidRange
                ? (ru ? "После смены времени срок раньше начала." : "The due time falls before the start after the clock change.")
                : (ru ? "Выберите дату с 1 по 9999 год." : "Choose a date between years 1 and 9999.")
        }
    }

    private func input(_ title: String, _ id: String, _ field: Span.Field, _ value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(verbatim: title).font(.callout)
            TextField(title, text: value).textFieldStyle(.roundedBorder)
                .focused($focus, equals: field).accessibilityIdentifier(id)
        }
    }

    private func presetLabel(_ minutes: Int) -> String {
        switch minutes {
        case 60: ru ? "1 час" : "1 hour"
        case 120: ru ? "2 часа" : "2 hours"
        case 1440: ru ? "1 день" : "1 day"
        case 10080: ru ? "1 неделя" : "1 week"
        default: ru ? "\(minutes) минут" : "\(minutes) minutes"
        }
    }
}
