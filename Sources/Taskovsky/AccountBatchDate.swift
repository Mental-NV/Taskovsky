import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountBatchDateEditor: Identifiable {
    let selection: PersonalBatchSelection
    let today: AccountDay
    let calendar: AccountCaptureDate

    let direct: Bool
    var shift: PersonalBatchShift?

    init(_ selection: PersonalBatchSelection, owner: AccountWorkspace, today: AccountDay, direct: Bool) {
        self.direct = direct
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
        if !selection.dated.isEmpty {
            Button(ru ? "Сдвинуть даты…" : "Advance or Delay…") {
                model.chooseGroupDate(selection, shift: true)
            }
        }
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
    var direct = false
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var zone
    @FocusState private var focused: Bool
    @State private var restoreFocus = false

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let title = direct ? (ru ? "Сдвинуть даты" : "Advance or Delay") : (ru ? "Срок" : "Due Date")
        let selection = model.batchSelection
        let common = direct ? nil : selection?.commonSchedule(clock: AccountClock(zone: zone))
        let caption = common.map {
            TaskDateText.day($0.start.day, ru: ru, year: true) +
                ($0.allDay ? "" : ", " + TaskDateText.time($0.start.second, ru: ru))
        } ?? title
        Button { if let selection { model.chooseGroupDate(selection, shift: direct, direct: direct) } } label: {
            HStack(spacing: 9) {
                Image(systemName: direct ? "arrow.left.and.right" : "calendar").frame(width: compact ? 24 : 16)
                if !compact {
                    Text(verbatim: caption).lineLimit(1)
                    Spacer()
                }
            }
            .foregroundStyle(common == nil ? Color.primary : Color.accentColor)
            .frame(minHeight: compact ? 26 : 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(direct ? title : title + " (⌘D)").accessibilityLabel(title)
        .accessibilityValue(common == nil ? "" : caption).accessibilityIdentifier(direct ? "BatchShift" : "BatchDate")
        .focusable(true, interactions: .edit).focused($focused)
        .onKeyPress(keys: [.return, .space]) { _ in
            // SwiftUI processes this key during a view update.
            if let selection { Task { @MainActor in model.chooseGroupDate(selection, shift: direct, direct: direct) } }
            return .handled
        }
        .disabled(!model.canSetGroupDate)
        .popover(item: Binding(get: { presented }, set: { editor in
            if editor == nil, let open = presented { model.cancelGroupDate(open) }
        }), arrowEdge: .bottom) { editor in
            AccountBatchDateContent(model: model, editor: editor, ru: ru)
        }
        .onChange(of: presented?.id) { old, next in
            if old != nil && next == nil { restoreFocus = true }
        }
        .onChange(of: model.canSetGroupDate && restoreFocus) { _, ready in
            guard ready else { return }
            restoreFocus = false
            focused = true
        }
    }

    private var presented: AccountBatchDateEditor? {
        guard let open = model.batchDateEditor, open.direct == direct else { return nil }
        return open
    }
}

struct AccountBatchDateContent: View {
    @ObservedObject var model: MacAccount
    let editor: AccountBatchDateEditor
    let ru: Bool

    var body: some View {
        if let shift = editor.shift {
            AccountBatchShiftPanel(shift: shift, ru: ru, cancel: { model.cancelGroupDate(editor) }) {
                model.applyGroupShift($0, from: editor)
            }
        } else {
            AccountBatchDatePanel(draft: editor.calendar, today: editor.today, ru: ru,
                                  openShift: editor.selection.dated.isEmpty ? nil : {
                editor.shift = PersonalBatchShift(editor.selection)
            }, cancel: { model.cancelGroupDate(editor) }) {
                model.applyGroupDate($0, from: editor)
            }
        }
    }
}

struct AccountBatchDatePanel: View {
    let draft: AccountCaptureDate
    let today: AccountDay
    let ru: Bool
    var openShift: (() -> Void)? = nil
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
            if let openShift {
                Button(action: openShift) {
                    Label(ru ? "Сдвинуть даты…" : "Advance or Delay…", systemImage: "arrow.left.and.right")
                        .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityIdentifier("BatchChoice-shift")
            }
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
