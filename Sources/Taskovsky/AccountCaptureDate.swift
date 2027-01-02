import SwiftUI
import TaskovskySync

/// Staged calendar state. Only Quick Add exposes recurrence.
@MainActor @Observable final class AccountCaptureDate {
    var day: AccountDay
    var pivot: AccountDay
    var rule: PersonalTaskRepeat?
    var form: AccountRepeatEditor?
    var ending: AccountRepeatEnding?
    let firstWeekday: Int
    let additional: AccountAlternateCalendar

    init(day: AccountDay, rule: PersonalTaskRepeat?, firstWeekday: Int, additional: AccountAlternateCalendar) {
        self.day = day
        pivot = day
        self.rule = rule
        self.firstWeekday = firstWeekday
        self.additional = additional
    }

    var days: [AccountDay?] {
        let start = pivot.monthStart
        let offset = (start.weekday + 8 - firstWeekday) % 7
        return (0..<42).map { start.adding(days: $0 - offset) }
    }
    var invalid: Bool { rule?.startIssue(day) != nil }
    var previews: Set<AccountDay> {
        guard let rule else { return [] }
        let visible = days.compactMap { $0 }
        guard let first = visible.first, let last = visible.last else { return [] }
        return rule.previewDates(start: day, first: first, last: last)
    }

    func choose(_ date: AccountDay) {
        day = date
        pivot = date
    }
}

struct AccountCaptureDateView: View {
    @Bindable var draft: AccountCaptureDate
    let ru: Bool
    let today: AccountDay
    @FocusState private var repeatFocused: Bool

    private func openRepeat() { draft.form = AccountRepeatEditor(draft.rule, start: draft.day, firstWeekday: draft.firstWeekday) }

    var body: some View {
        VStack(spacing: 5) {
            AccountDayGrid(draft: draft, ru: ru, today: today)
            Divider()
            Button(action: openRepeat) {
                Label(draft.rule?.pickerLabel(ru: ru) ?? (ru ? "Повтор…" : "Repeat…"), systemImage: "repeat")
                    .lineLimit(1).frame(maxWidth: .infinity, minHeight: 24, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(draft.rule == nil ? Color.secondary : Color.accentColor)
            .focusable(true, interactions: .edit).focused($repeatFocused)
            .accessibilityIdentifier("PickerRepeat")
            .onKeyPress(keys: [.space, .return]) { _ in openRepeat(); return .handled }
            .onKeyPress(keys: [.delete, .deleteForward, KeyEquivalent("\u{7f}")]) { _ in draft.rule = nil; return .handled }
            .sheet(item: $draft.form, onDismiss: { repeatFocused = true }) { edit in
                AccountRepeatPanel(editor: edit, ru: ru, cancel: { draft.form = nil }) {
                    draft.rule = $0
                    draft.form = nil
                }
            }
            if let rule = draft.rule {
                AccountRepeatEndingButton(rule: rule, day: draft.day, firstWeekday: draft.firstWeekday, ru: ru,
                                          form: $draft.ending) { draft.rule = $0 }
            }
            if draft.invalid {
                Text(draft.rule?.startIssue(draft.day) == .selection
                     ? (ru ? "Даты повтора должны быть после начала." : "Repeat dates must follow the start.")
                     : (ru ? "Окончание повтора раньше начала." : "The repeat end is before the start."))
                    .foregroundStyle(.red).font(.callout)
            }
        }
        .padding(.bottom, 6)
    }
}

struct AccountDayGrid: View {
    @Bindable var draft: AccountCaptureDate
    let ru: Bool
    let today: AccountDay
    var selectsOnMove = false
    @Environment(\.locale) private var locale
    @FocusState private var focused: Bool

    var body: some View {
        let start = draft.pivot.monthStart
        let visible = draft.days
        let previews = draft.previews
        let previous = AccountTimeline(.month).previous(start)
        let next = AccountTimeline(.month).next(start)
        VStack(spacing: 5) {
            HStack {
                Text(draft.pivot.utcMidnight.formatted(Date.FormatStyle(locale: locale, calendar: Calendar(identifier: .gregorian),
                                                                      timeZone: .gmt).month(.abbreviated).year()))
                    .fontWeight(.semibold)
                Spacer()
                Button { if let previous { draft.pivot = previous } } label: { Image(systemName: "chevron.left") }
                    .disabled(previous == nil).accessibilityLabel(ru ? "Назад" : "Previous").accessibilityIdentifier("DatePrevious")
                Button { draft.pivot = today } label: { Image(systemName: "circle") }
                    .accessibilityLabel(ru ? "Текущий месяц" : "Current month").accessibilityIdentifier("DateNow")
                Button { if let next { draft.pivot = next } } label: { Image(systemName: "chevron.right") }
                    .disabled(next == nil).accessibilityLabel(ru ? "Вперёд" : "Next").accessibilityIdentifier("DateNext")
            }.buttonStyle(.plain).padding(.horizontal, 6).frame(height: 26)
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(0..<7, id: \.self) { i in
                        Text(verbatim: AccountCalendarWeekday.label((draft.firstWeekday - 1 + i) % 7, locale: locale))
                            .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 18)
                    }
                }
                ForEach(0..<6, id: \.self) { row in
                    GridRow {
                        ForEach(0..<7, id: \.self) { column in
                            if let date = visible[row * 7 + column] {
                                cell(date, scheduled: previews.contains(date))
                            } else { Color.clear.frame(height: 28) }
                        }
                    }
                }
            }
            .focusable(true, interactions: .edit).focused($focused).focusEffectDisabled()
            .onKeyPress(keys: [.space, .return]) { key in
                if selectsOnMove && key.key == .return { return .ignored }
                draft.choose(draft.pivot)
                return .handled
            }
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .pageUp, .pageDown], phases: [.down, .repeat]) { key in
                if key.key == .pageUp || key.key == .pageDown {
                    draft.pivot = draft.pivot.moving(months: key.key == .pageUp ? -1 : 1)
                } else {
                    let step = key.key == .leftArrow ? -1 : key.key == .rightArrow ? 1 : key.key == .upArrow ? -7 : 7
                    draft.pivot = draft.pivot.adding(days: step) ?? draft.pivot
                }
                if selectsOnMove { draft.choose(draft.pivot) }
                return .handled
            }
            .task { if selectsOnMove { await Task.yield(); focused = true } }
        }
    }

    private func cell(_ date: AccountDay, scheduled: Bool) -> some View {
        let selected = date == draft.day
        let caption = draft.additional.caption(date, russian: ru, picker: true)
        let round = selectsOnMove && draft.additional == .none
        let shape = RoundedRectangle(cornerRadius: draft.additional == .none ? 22 : 9)
        let foreground = selected ? Color.white : date == today ? Color.accentColor :
            date.components.month == draft.pivot.components.month ? Color.primary : Color.secondary
        let fill = selected ? Color.accentColor : date == today ? Color.accentColor.opacity(0.1) :
            scheduled ? Color.primary.opacity(0.06) : Color.clear
        let description = date.value + (caption.isEmpty ? "" : " · " + caption) +
            (scheduled ? (ru ? " · Запланированный повтор" : " · Scheduled occurrence") : "")
        return Button { draft.choose(date); focused = true } label: {
            VStack(spacing: 0) {
                Text(String(date.components.day)).font(.callout.monospacedDigit())
                if !caption.isEmpty { Text(verbatim: caption).font(.system(size: 9)).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: draft.additional == .none ? 28 : 34)
            .background {
                if round { Circle().fill(fill) } else { shape.fill(fill) }
            }
            .overlay {
                if focused && date == draft.pivot {
                    let outline = selected ? Color.primary : Color.accentColor
                    if round { Circle().strokeBorder(outline, lineWidth: 1.5) }
                    else { shape.strokeBorder(outline, lineWidth: 1.5) }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
        .accessibilityIdentifier("PickerDay-" + date.value).accessibilityLabel(description)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
