import SwiftUI
import TaskovskySync

@MainActor final class AccountBatchDateEditor: Identifiable {
    let selection: PersonalBatchSelection
    let today: AccountDay
    let calendar: AccountCaptureDate

    init(_ selection: PersonalBatchSelection, owner: AccountWorkspace, today: AccountDay) {
        self.selection = selection
        self.today = today
        calendar = AccountCaptureDate(day: today, rule: nil, firstWeekday: owner.firstWeekday,
                                      additional: owner.additionalCalendar)
    }
}

struct AccountBatchDateCommands: View {
    @ObservedObject var model: MacAccount
    let selection: PersonalBatchSelection
    let ru: Bool

    var body: some View {
        Button(ru ? "Выбрать дату…" : "Choose Date…") { model.chooseGroupDate(selection) }
            .keyboardShortcut("d", modifiers: .command)
        quick(ru ? "Сегодня" : "Today", days: 0)
        quick(ru ? "Завтра" : "Tomorrow", days: 1)
        quick(ru ? "Через неделю" : "Next Week", days: 7)
        Button(ru ? "Очистить дату" : "Clear Date") { model.setGroupDate(nil, for: selection) }
            .keyboardShortcut("d", modifiers: [.command, .shift])
    }

    private func quick(_ name: String, days: Int) -> some View {
        Button(name) {
            if let day = model.batchToday.adding(days: days) { model.setGroupDate(day, for: selection) }
        }
    }
}

struct AccountBatchDateButton: View {
    @ObservedObject var model: MacAccount
    let compact: Bool
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var zone
    @FocusState private var focused: Bool
    @State private var restoreFocus = false

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let title = ru ? "Срок" : "Due Date"
        let selection = model.batchSelection
        let common = selection?.commonSchedule(clock: AccountClock(zone: zone))
        let caption = common.map {
            TaskDateText.day($0.start.day, ru: ru, year: true) +
                ($0.allDay ? "" : ", " + TaskDateText.time($0.start.second, ru: ru))
        } ?? title
        Button { if let selection { model.chooseGroupDate(selection) } } label: {
            HStack(spacing: 9) {
                Image(systemName: "calendar").frame(width: compact ? 24 : 16)
                if !compact {
                    Text(verbatim: caption).lineLimit(1)
                    Spacer()
                }
            }
            .foregroundStyle(common == nil ? Color.primary : Color.accentColor)
            .frame(minHeight: compact ? 26 : 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(title + " (⌘D)").accessibilityLabel(title)
        .accessibilityValue(common == nil ? "" : caption).accessibilityIdentifier("BatchDate")
        .focusable(true, interactions: .edit).focused($focused)
        .onKeyPress(keys: [.return, .space]) { _ in
            // SwiftUI processes this key during a view update.
            if let selection { Task { @MainActor in model.chooseGroupDate(selection) } }
            return .handled
        }
        .disabled(!model.canSetGroupDate)
        .popover(item: Binding(get: { model.batchDateEditor }, set: { editor in
            if editor == nil, let open = model.batchDateEditor { model.cancelGroupDate(open) }
        }), arrowEdge: .bottom) { editor in
            AccountBatchDatePanel(draft: editor.calendar, today: editor.today, ru: ru, cancel: { model.cancelGroupDate(editor) }) {
                model.applyGroupDate($0, from: editor)
            }
        }
        .onChange(of: model.batchDateEditor?.id) { old, next in
            if old != nil && next == nil { restoreFocus = true }
        }
        .onChange(of: model.canSetGroupDate && restoreFocus) { _, ready in
            guard ready else { return }
            restoreFocus = false
            focused = true
        }
    }
}

struct AccountBatchDatePanel: View {
    let draft: AccountCaptureDate
    let today: AccountDay
    let ru: Bool
    let cancel: () -> Void
    let apply: (AccountDay?) -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                quick("calendar", ru ? "Сегодня" : "Today", 0)
                quick("sunrise", ru ? "Завтра" : "Tomorrow", 1)
                quick("calendar.badge.plus", ru ? "Через неделю" : "Next Week", 7)
            }
            AccountDayGrid(draft: draft, ru: ru, today: today, selectsOnMove: true)
            Divider()
            HStack {
                Button(ru ? "Очистить" : "Clear") { apply(nil) }
                    .keyboardShortcut("d", modifiers: [.command, .shift]).accessibilityIdentifier("BatchDateClear")
                Spacer()
                Button(ru ? "Отмена" : "Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("BatchDateCancel")
                Button(ru ? "ОК" : "OK") { apply(draft.day) }
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("BatchDateApply")
            }
        }
        .padding(12).frame(width: 300)
        .onExitCommand(perform: cancel)
    }

    private func quick(_ icon: String, _ name: String, _ days: Int) -> some View {
        let date = today.adding(days: days)
        return Button { if let date { apply(date) } } label: {
            Image(systemName: icon).frame(maxWidth: .infinity, minHeight: 30)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(date == nil).accessibilityLabel(name).help(name)
        .accessibilityIdentifier("BatchDateQuick-\(days)")
    }
}
