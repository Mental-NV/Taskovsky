import SwiftUI
import TaskovskySync

enum AccountCalendarWeekday {
    static func label(_ weekday: Int, locale: Locale) -> String {
        switch locale.language.languageCode?.identifier {
        case "ru": return ["ВС,", "ПН.", "ВТ.", "СР.", "ЧТ.", "ПТ.", "СБ."][weekday]
        case "en": return ["S", "M", "T", "W", "T", "F", "S"][weekday]
        default:
            var calendar = Calendar(identifier: .gregorian)
            calendar.locale = locale
            return calendar.veryShortStandaloneWeekdaySymbols[weekday]
        }
    }
}

struct AccountCalendarSidebar: View {
    let workspace: AccountWorkspace
    let selected: AccountDay
    let showFuture: Bool
    let hidden: Set<String>
    let select: (AccountDay) -> Void
    let toggle: (String?) -> Void
    var clock = AccountClock(zone: .autoupdatingCurrent)
    var now: Date = Date()
    var showCountdowns = true
    var showCompleted = false
    var display = AccountCalendarDisplay()
    @State private var browsing: AccountDay?
    @Environment(\.locale) private var locale
    @FocusState private var focused: String?
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar
    }

    var body: some View {
        let pivot = (browsing ?? selected).monthStart
        let today = clock.local(now).day
        let month = AccountMiniCalendar(workspace, at: pivot, clock: clock, showFuture: showFuture, hidden: hidden,
                                        showCountdowns: showCountdowns, showCompleted: showCompleted, display: display)
        let lists = AccountCalendarLists(workspace, hidden: hidden)
        VStack(spacing: 0) {
            header(pivot, today)
                .padding(.horizontal, 12).padding(.bottom, 8)
            grid(month, pivot, today).padding(.horizontal, 10)
            Divider().padding(.horizontal, 10).padding(.vertical, 10)
            ScrollView {
                VStack(spacing: 0) {
                    filter(nil, state: lists.state).disabled(lists.rows.isEmpty)
                    ForEach(lists.rows) { row in
                        filter(row, state: hidden.contains(row.id) ? .none : .all)
                    }
                }
                .padding(.horizontal, 10).padding(.bottom, 12)
            }
        }
        .onChange(of: selected) { _, _ in browsing = nil }
        .accessibilityIdentifier("CalendarNavigation")
    }

    private func header(_ pivot: AccountDay, _ today: AccountDay) -> some View {
        let parts = pivot.components
        let previous = AccountTimeline(.month).previous(pivot)
        let next = AccountTimeline(.month).next(pivot)
        return HStack(spacing: 3) {
            Text(calendar.shortStandaloneMonthSymbols[parts.month - 1] + " " + String(parts.year))
                .font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                .accessibilityIdentifier("CalendarMiniMonth")
            Spacer(minLength: 0)
            step("CalendarMiniPrevious", ru ? "Предыдущий месяц" : "Previous month", "chevron.left") {
                browsing = previous
            }.disabled(previous == nil)
            step("CalendarMiniToday", ru ? "Перейти к сегодняшней дате" : "Go to today", "circle") {
                browsing = nil
                select(today)
            }
            step("CalendarMiniNext", ru ? "Следующий месяц" : "Next month", "chevron.right") {
                browsing = next
            }.disabled(next == nil)
        }
    }

    private func step(_ id: String, _ label: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            focused = id
            action()
        } label: {
            Image(systemName: symbol).font(.system(size: 11)).frame(width: 21, height: 24).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .focusable(true, interactions: .edit).focused($focused, equals: id)
            .onKeyPress(keys: [.space, .return]) { _ in
                Task { @MainActor in action() }
                return .handled
            }
            .help(label).accessibilityLabel(label).accessibilityIdentifier(id)
    }

    private func grid(_ month: AccountMiniCalendar, _ pivot: AccountDay, _ today: AccountDay) -> some View {
        Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(0..<7, id: \.self) { i in
                    let weekday = (workspace.firstWeekday - 1 + i) % 7
                    Text(verbatim: AccountCalendarWeekday.label(weekday, locale: locale))
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                        .accessibilityLabel(calendar.standaloneWeekdaySymbols[weekday])
                        .frame(maxWidth: .infinity, minHeight: 18)
                }
            }
            ForEach(0..<6, id: \.self) { row in
                GridRow {
                    ForEach(0..<7, id: \.self) { column in
                        let index = row * 7 + column
                        if month.days.indices.contains(index) {
                            let day = month.days[index]
                            cell(day, current: day.components.month == pivot.components.month,
                                 today: day == today, scheduled: month.scheduled.contains(day))
                        } else { Color.clear.frame(height: 34) }
                    }
                }
            }
        }
    }

    private func cell(_ day: AccountDay, current: Bool, today: Bool, scheduled: Bool) -> some View {
        let id = "CalendarMini-" + day.value
        let occupied = ru ? "Есть запланированные дела" : "Scheduled items"
        let empty = ru ? "Нет запланированных дел" : "No scheduled items"
        let help = (today ? (ru ? "Сегодня. " : "Today. ") : "") + (scheduled ? occupied : empty)
        let choose = {
            focused = id
            browsing = nil
            select(day)
        }
        return Button(action: choose) {
            ZStack {
                if today { Circle().fill(Color.accentColor).frame(width: 30, height: 30) }
                VStack(spacing: 0) {
                    Text(String(day.components.day)).font(.system(size: 13, weight: today || day == selected ? .semibold : .regular))
                        .monospacedDigit().frame(width: 24, height: 24)
                        .background(day == selected && !today ? Color.accentColor.opacity(0.17) : Color.clear, in: Circle())
                        .foregroundStyle(today ? Color.white : day == selected ? Color.accentColor :
                                            current ? Color.primary : Color.secondary)
                    Circle().fill(today ? Color.white : Color.accentColor).frame(width: 4, height: 4).opacity(scheduled ? 1 : 0)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 34).contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(true, interactions: .edit).focused($focused, equals: id)
        .onKeyPress(keys: [.space, .return]) { _ in
            Task { @MainActor in choose() }
            return .handled
        }
        .accessibilityIdentifier(id)
        .accessibilityLabel(day.utcMidnight.formatted(Date.FormatStyle(date: .complete, time: .omitted,
                                                                       locale: locale, calendar: calendar, timeZone: .gmt)))
        .accessibilityAddTraits(day == selected ? .isSelected : []).help(help).accessibilityHint(help)
    }

    private func filter(_ row: AccountCalendarLists.Row?, state: AccountCalendarLists.State) -> some View {
        let title = row.map { $0.inbox ? (ru ? "Входящие" : "Inbox") : $0.name } ?? (ru ? "Все списки" : "All lists")
        let id = row.map { "CalendarList-" + $0.id } ?? "CalendarListAll"
        let mixed = state == .mixed
        let value = mixed ? (ru ? "Частично" : "Mixed") : state == .all ? (ru ? "Вкл." : "On") : (ru ? "Выкл." : "Off")
        return Button {
            focused = id
            toggle(row?.id)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: state == .all ? "checkmark.square.fill" : mixed ? "minus.square.fill" : "square")
                    .font(.system(size: 15)).foregroundStyle(state == .none ? Color.secondary : Color.accentColor)
                if let row {
                    Image(systemName: row.inbox ? "tray" : "list.bullet").frame(width: 16).foregroundStyle(.secondary)
                }
                Text(verbatim: title).lineLimit(1).fontWeight(row == nil ? .semibold : .regular)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 34).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .focusable(true, interactions: .edit).focused($focused, equals: id)
            .onKeyPress(keys: [.space, .return]) { _ in
                Task { @MainActor in toggle(row?.id) }
                return .handled
            }
            .help(title).accessibilityIdentifier(id).accessibilityLabel(title).accessibilityValue(value)
    }
}

/// The splitter keeps the mouse-down width even as its own frame moves.
struct CalendarDivider: NSViewRepresentable {
    let width: CGFloat
    let resize: (CGFloat) -> Void

    func makeNSView(context: Context) -> Grip { Grip() }
    func updateNSView(_ view: Grip, context: Context) {
        view.width = width
        view.resize = resize
    }

    final class Grip: NSView {
        var width: CGFloat = 0
        var resize: ((CGFloat) -> Void)?
        private var start: (x: CGFloat, width: CGFloat)?

        override func draw(_ dirtyRect: NSRect) {
            NSColor.separatorColor.setFill()
            NSRect(x: bounds.midX - 0.5, y: 0, width: 1, height: bounds.height).fill()
        }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { start = (event.locationInWindow.x, width) }
        override func mouseDragged(with event: NSEvent) {
            guard let start else { return }
            resize?(start.width + event.locationInWindow.x - start.x)
        }
        override func mouseUp(with event: NSEvent) {
            mouseDragged(with: event)
            start = nil
        }
    }
}
