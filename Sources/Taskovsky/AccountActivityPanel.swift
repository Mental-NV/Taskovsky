import SwiftUI
import TaskovskySync

@MainActor
final class AccountActivitySelection: ObservableObject, Identifiable {
    let id: String
    let row: AccountRecord
    let session: UUID
    let focus: AccountFocusRecord?
    @Published var habit: PersonalHabitDay?
    @Published var entering = false
    @Published var amount = ""
    @Published var log = ""
    @Published var error: Error?

    init?(_ row: AccountRecord, owner: AccountWorkspace, now: Date) {
        self.row = row
        id = row.calendarID
        session = owner.session
        focus = AccountFocusRecord(row)
        habit = PersonalHabitDay(row, in: owner, now: now)
        guard focus != nil || habit != nil else { return nil }
    }

    func belongs(to owner: AccountWorkspace) -> Bool {
        owner.session == session && owner.hasCurrentActivity(row) && (focus != nil || habit != nil)
    }

    func begin(quick: Bool, separator: String) {
        guard let habit else { return }
        error = nil
        amount = habit.initialAmount(quick: quick).replacingOccurrences(of: ".", with: separator)
        log = habit.log
        entering = true
    }

    func cancelEntry() {
        error = nil
        amount = ""
        log = ""
        entering = false
    }
}

struct AccountActivityPanel: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var detail: AccountActivitySelection
    let size: CGSize
    @Environment(\.locale) private var locale
    @FocusState private var field: Field?
    private enum Field { case close, check, record, skip, amount, log, save }
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var separator: String { locale.decimalSeparator ?? "." }
    private var busy: Bool { model.operation != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(heading).font(.headline).foregroundStyle(.secondary)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let record = detail.focus { history(record) }
                    if let day = detail.habit { habit(day) }
                    if let error = detail.error {
                        Text(message(error)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("HabitRecordError")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            Divider()
            HStack {
                Spacer()
                action(closeLabel, "CloseCalendarActivity", .close) {
                    if detail.entering { detail.cancelEntry() }
                    else { model.activityDetail = nil }
                }
                .keyboardShortcut(.cancelAction)
                if detail.entering {
                    action(ru ? "Сохранить" : "Save", "SaveHabitRecord", .save) {
                        model.recordHabit(detail, action: .record(amount: detail.amount, log: detail.log,
                                                                   decimalSeparator: separator))
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(18)
        .frame(width: max(300, min(430, size.width - 30)), height: min(size.height - 54, detail.entering ? 402 : 344))
        .disabled(busy).interactiveDismissDisabled(busy || detail.entering)
        .onAppear { if !detail.entering { field = .close } }
        .onChange(of: detail.entering) { _, entering in
            if !entering { field = .record }
        }
    }

    private var heading: String {
        if detail.focus != nil { return ru ? "Привычки и время" : "Habits and time" }
        if detail.entering { return ru ? "Записать отметку" : "Record check-in" }
        return ru ? "Привычка" : "Habit"
    }

    private var closeLabel: String {
        if detail.entering { return ru ? "Отмена" : "Cancel" }
        return ru ? "Готово" : "Done"
    }

    private func action(_ label: String, _ id: String, _ focus: Field, perform: @escaping () -> Void) -> some View {
        Button(label, action: perform)
            .focusable(true, interactions: .edit).focused($field, equals: focus)
            .onKeyPress(keys: [.space, .return]) { _ in perform(); return .handled }
            .accessibilityIdentifier(id)
    }

    @ViewBuilder private func history(_ record: AccountFocusRecord) -> some View {
        Text(verbatim: record.name).font(.title3.weight(.semibold)).accessibilityIdentifier("ActivityName")
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
            GridRow {
                Text(ru ? "Начало (UTC)" : "Start (UTC)")
                Text(verbatim: historyTime(record.start)).monospacedDigit().accessibilityIdentifier("HistoryStart")
            }
            GridRow {
                Text(ru ? "Конец (UTC)" : "End (UTC)")
                Text(verbatim: historyTime(record.end)).monospacedDigit().accessibilityIdentifier("HistoryEnd")
            }
            GridRow {
                Text(ru ? "Фокус" : "Focused")
                Text(verbatim: String(record.seconds) + (ru ? " с" : " s")).accessibilityIdentifier("HistorySeconds")
            }
        }.textSelection(.enabled)
        if let note = record.note, !note.isEmpty { Text(verbatim: note).textSelection(.enabled) }
    }

    private func historyTime(_ stamp: String) -> String {
        String(stamp.prefix(19)).replacingOccurrences(of: "T", with: " ")
    }

    @ViewBuilder private func habit(_ day: PersonalHabitDay) -> some View {
        Text(verbatim: day.name).font(.title3.weight(.semibold)).accessibilityIdentifier("HabitDetailName")
        Text(TaskDateText.day(day.day, ru: ru, year: true)).foregroundStyle(.secondary)
            .accessibilityIdentifier("HabitCivilDay")
        if detail.entering {
            if day.measured {
                let label = (ru ? "Количество" : "Amount") + " (" + day.unit + ")"
                Text(label)
                TextField(label, text: $detail.amount)
                    .focused($field, equals: .amount).accessibilityIdentifier("HabitAmount")
                    .task {
                        await Task.yield()
                        if !Task.isCancelled { field = .amount }
                    }
            }
            let label = ru ? "Дневник привычки" : "Habit log"
            Text(label)
            TextEditor(text: $detail.log).frame(minHeight: 68)
                .focused($field, equals: .log).accessibilityLabel(label)
                .accessibilityIdentifier("HabitLogText")
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(.quaternary))
                .task {
                    await Task.yield()
                    if !Task.isCancelled && !day.measured { field = .log }
                }
        } else {
            Text(verbatim: day.progress).monospacedDigit().accessibilityIdentifier("HabitProgress")
            if day.canRecord {
                let check = day.completed ? (ru ? "Отменить отметку" : "Undo check-in") : (ru ? "Отметить" : "Check in")
                let skip = day.skipped ? (ru ? "Отменить пропуск" : "Undo skip") : (ru ? "Пропустить" : "Skip")
                ViewThatFits(in: .horizontal) {
                    HStack { commands(check, skip, day) }.fixedSize()
                    VStack(alignment: .leading, spacing: 6) { commands(check, skip, day) }
                }.disabled(model.workspace?.state.paused != false)
            }
            if !day.log.isEmpty { Text(verbatim: day.log).textSelection(.enabled) }
        }
    }

    @ViewBuilder private func commands(_ check: String, _ skip: String, _ day: PersonalHabitDay) -> some View {
        action(check, "DetailCheckIn", .check) {
            if day.promptsForRecord { detail.begin(quick: true, separator: separator) }
            else { model.recordHabit(detail, action: .quick) }
        }
        action(ru ? "Записать…" : "Record…", "HabitRecord", .record) {
            detail.begin(quick: false, separator: separator)
        }
        action(skip, day.skipped ? "HabitUnskip" : "HabitSkip", .skip) { model.recordHabit(detail, action: .skip) }
    }

    private func message(_ error: Error) -> String {
        switch error {
        case PersonalHabitDay.Issue.amount:
            return ru ? "От 0 до 1 000 000, до шести знаков после запятой." :
                "Enter 0 to 1,000,000 with up to six decimal places."
        case PersonalHabitDay.Issue.log:
            return ru ? "Сократите запись до 8192 символов." : "Shorten the log to 8,192 characters."
        case PersonalHabitDay.Issue.outsidePeriod:
            return ru ? "Дата вне периода отслеживания." : "Choose today or an earlier date in the tracking period."
        default:
            return ru ? "Не удалось сохранить запись. Откройте дату снова." : "Couldn’t save this check-in. Reopen the date."
        }
    }
}
