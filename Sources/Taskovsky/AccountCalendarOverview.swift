import SwiftUI
import TaskovskySync

extension AccountWeekView {
    func month(_ page: AccountCalendarPage, today: AccountDay) -> some View {
        GeometryReader { proxy in
            let weekdays = (0..<7).map { (workspace.firstWeekday - 1 + $0) % 7 }
                .filter { display.includes(weekday: $0, in: timeline.mode) }
            let width = max(96, proxy.size.width / CGFloat(weekdays.count))
            let count = max(1, (page.days.count + 6) / 7)
            let height = max(90, (proxy.size.height - 36) / CGFloat(count))
            let rows = page.monthRows(capacity: Int((height - 28) / 22))
            let position = page.days.firstIndex(of: date) ?? 0
            let row = rows[position / 7].id
            let column = weekdays.firstIndex(of: date.weekday) ?? 0
            ScrollViewReader { columns in
                ScrollView(.horizontal) {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            ForEach(weekdays.indices, id: \.self) { i in
                                Text(gregorian.shortStandaloneWeekdaySymbols[weekdays[i]])
                                    .foregroundStyle(.secondary).font(.callout).frame(width: width, height: 36)
                                    .id(i)
                            }
                        }
                        ScrollViewReader { weeks in
                            ScrollView {
                                VStack(spacing: 0) {
                                    ForEach(rows) { week in
                                        monthRow(week, today: today, width: width, height: height).id(week.id)
                                    }
                                }
                            }
                            .onChange(of: row, initial: true) { _, value in weeks.scrollTo(value, anchor: .center) }
                            .onChange(of: proxy.size.height) { _, _ in weeks.scrollTo(row, anchor: .center) }
                        }
                    }
                    .frame(width: width * CGFloat(weekdays.count), height: proxy.size.height)
                }
                .onChange(of: column, initial: true) { _, index in columns.scrollTo(index, anchor: .center) }
                .onChange(of: proxy.size.width) { _, _ in columns.scrollTo(column, anchor: .center) }
            }
        }
        .accessibilityIdentifier("CalendarMonthGrid")
    }

    private func monthRow(_ row: AccountMonthRow, today: AccountDay, width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                ForEach(row.days.indices, id: \.self) { i in
                    let day = row.days[i]
                    let p = day.components
                    let first = p.day == 1
                    let name = first ? TaskDateText.day(day, ru: ru, year: false) : String(p.day)
                    VStack(spacing: 0) {
                        let second = i == 0 && showWeekNumbers
                            ? weekName(row.days.last ?? day) : workspace.additionalCalendar.caption(day, russian: ru)
                        HStack(spacing: 1) {
                            Text(name).font(.body.weight(.medium))
                                .foregroundStyle(day == today ? Color.white : day == date ? Color.accentColor :
                                    timeline.mode == .month && p.month != date.components.month ? Color.secondary : Color.primary)
                                .padding(.horizontal, 6).frame(minWidth: 22, minHeight: 22)
                                .background(day == today ? Color.accentColor : Color.clear, in: Capsule())
                                .accessibilityIdentifier((first ? "CalendarMonthBoundary-" : "CalendarDay-") + day.value)
                            if !second.isEmpty {
                                Spacer(minLength: 0)
                                Text(verbatim: second).font(.system(size: 11)).foregroundStyle(.secondary)
                                    .lineLimit(1).minimumScaleFactor(0.75).padding(.trailing, 5)
                                    .accessibilityIdentifier("CalendarSecondary-" + day.value)
                            }
                        }.frame(maxWidth: .infinity, minHeight: 28)
                        Spacer(minLength: 0)
                        if let more = row.overflow[i], let items = row.items[i] {
                            AccountCalendarOverflow(view: self, day: day, count: more, items: items)
                                .frame(height: 22)
                        }
                    }
                    .frame(width: width, height: height)
                    .arrangeSurface(.allDay(day), active: gesturesEnabled)
                    .background {
                        (day == date ? Color.accentColor.opacity(0.08) :
                            day.weekday == 0 || day.weekday == 6 ? Color.primary.opacity(0.03) : Color.clear)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { drill(day, timeline.selecting(.day)) }
                    }
                    .overlay(alignment: .leading) { Divider() }
                    .overlay(alignment: .top) { Divider() }
                    .accessibilityAction(named: Text(ru ? "Открыть день" : "Open day")) {
                        drill(day, timeline.selecting(.day))
                    }
                }
            }
            ForEach(row.visible, id: \.entry.record.calendarID) { span in
                block(span.entry, width: CGFloat(span.columns.count) * width - 4, height: 20, showsTime: true, instance: row.id)
                    .offset(x: CGFloat(span.columns.lowerBound) * width + 2, y: CGFloat(span.row) * 22 + 28)
            }
        }
        .frame(width: width * CGFloat(row.days.count), height: height, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("CalendarWeek-" + row.id.value)
    }

    func year(_ page: AccountCalendarPage, today: AccountDay) -> some View {
        let occupied = display.standardYear ? Set<AccountDay>() : page.occupiedDays()
        let start = page.days.first ?? date
        return GeometryReader { proxy in
            let count = min(4, max(1, Int(max(0, proxy.size.width - 32) / 172)))
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: count), spacing: 14) {
                    ForEach(0..<12, id: \.self) { i in
                        yearMonth(start.moving(months: i), occupied: occupied, today: today)
                    }
                }
                .padding(16)
            }
        }
        .accessibilityIdentifier("CalendarYear")
    }

    private func yearMonth(_ first: AccountDay, occupied: Set<AccountDay>, today: AccountDay) -> some View {
        let m = first.components.month
        let start = first.weekStart(workspace.firstWeekday)
        let names = gregorian.standaloneMonthSymbols
        return VStack(alignment: .leading, spacing: 4) {
            Button { drill(first, timeline.selecting(.month)) } label: {
                Text(names[m - 1]).font(.headline).frame(minHeight: 24).padding(.leading, 6)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("CalendarMonth" + String(m))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(0..<42, id: \.self) { i in
                    if let day = start.adding(days: i) {
                        let same = day.components.month == m
                        let marked = same && occupied.contains(day)
                        Button { drill(day, timeline.selecting(.week)) } label: {
                            Text(String(day.components.day)).font(.system(size: 11)).monospacedDigit()
                                .frame(width: 20, height: 20)
                                .foregroundStyle(today == day ? .white : same ? Color.primary : Color.secondary)
                                .background(today == day ? Color.accentColor :
                                            marked ? Color.accentColor.opacity(0.18) : .clear, in: Circle())
                                .frame(maxWidth: .infinity, minHeight: 22).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(day.value)
                        .accessibilityIdentifier("CalendarYearDay-" + String(m) + "-" + day.value)
                    } else { Color.clear.frame(height: 22) }
                }
            }
        }
    }

    func agenda(_ page: AccountCalendarPage) -> some View {
        let days = page.agenda(selected: date)
        return ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 36) {
                    // Showing completed habits can insert yesterday ahead of
                    // today. Keep each lazy section attached to its civil day.
                    ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                        let p = day.id.components
                        VStack(alignment: .leading, spacing: 12) {
                            if index > 0 && days[index - 1].id.monthStart != day.id.monthStart {
                                Text(gregorian.standaloneMonthSymbols[p.month - 1] + " " + String(p.year))
                                    .font(.title2.weight(.semibold))
                            }
                            HStack(spacing: 8) {
                                Text(String(p.day)).font(.title2.weight(.semibold))
                                Text(gregorian.weekdaySymbols[day.id.weekday]).font(.headline)
                                Text(TaskDateText.day(day.id, ru: ru, year: false)).foregroundStyle(.secondary)
                            }
                            .foregroundStyle(day.id == date ? Color.accentColor : Color.primary)
                            .accessibilityIdentifier("AgendaDay-" + day.id.value)
                            if day.entries.isEmpty {
                                Text(ru ? "На эту дату ничего не запланировано" : "Nothing scheduled for this date")
                                    .foregroundStyle(.secondary).padding(10)
                                    .accessibilityIdentifier("CalendarAgendaEmpty")
                            } else {
                                ForEach(day.entries, id: \.record.calendarID) { entry in
                                    GeometryReader { proxy in
                                        HStack(spacing: 6) {
                                            Text(entry.schedule.allDay ? (ru ? "Весь день" : "All day") :
                                                 TaskDateText.time(entry.schedule.start.second, ru: ru))
                                                .foregroundStyle(.secondary).monospacedDigit()
                                                .frame(width: 88, alignment: .leading)
                                            block(entry, width: max(1, proxy.size.width - 94), height: 36)
                                        }
                                    }.frame(height: 36)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: 800, alignment: .leading).padding(24)
            }
            .onChange(of: date, initial: true) { _, selected in reader.scrollTo(selected, anchor: .top) }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in
                reader.scrollTo(date, anchor: .top)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("CalendarAgenda")
    }
}

struct AccountCalendarOverflow: View {
    let view: AccountWeekView
    let day: AccountDay
    let count: Int
    let items: [AccountWeek.Entry]
    @State private var waiting: AccountRecord?
    @State private var visible = false
    @State private var fromKeyboard = false

    private var date: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: view.ru ? "ru_RU" : "en_US")
        formatter.timeZone = .gmt
        formatter.dateStyle = .full
        return formatter.string(from: day.utcMidnight)
    }

    private func choose(_ record: AccountRecord) {
        waiting = record
        visible = false
    }

    var body: some View {
        Button {
            fromKeyboard = false
            visible = true
        } label: {
            Text("+" + String(count)).frame(maxWidth: .infinity, minHeight: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(Color.accentColor)
        .accessibilityLabel((view.ru ? "Другие элементы, " : "More items for ") + date + " (\(count))")
        .accessibilityIdentifier("CalendarMore-" + day.value)
        .focusable(true, interactions: .edit).focused(view.$focusedOverflow, equals: day)
        .onKeyPress(keys: [.space, .return]) { _ in
            Task { @MainActor in
                fromKeyboard = true
                visible = true
            }
            return .handled
        }
        .popover(isPresented: $visible) {
            AccountCalendarOverflowList(view: view, items: items, date: date, fromKeyboard: fromKeyboard,
                                        choose: choose, close: { visible = false })
        }
        .onChange(of: visible) { _, shown in
            guard !shown else { return }
            view.focusedOverflow = day
            if let item = waiting {
                waiting = nil
                Task { @MainActor in
                    await Task.yield()
                    view.overflowOrigin = (day, item.calendarID)
                    view.openTask(item)
                }
            }
        }
    }
}

private struct AccountCalendarOverflowList: View {
    let view: AccountWeekView
    let items: [AccountWeek.Entry]
    let date: String
    let fromKeyboard: Bool
    let choose: (AccountRecord) -> Void
    let close: () -> Void
    @FocusState private var row: String?

    private var targets: [String] {
        items.filter { $0.hasCalendarAction || $0.preview != nil }.map(\.record.calendarID)
    }

    private func advance(_ direction: Int) {
        let ids = targets
        guard !ids.isEmpty else { return }
        if let row, let index = ids.firstIndex(of: row) {
            self.row = ids[(index + direction + ids.count) % ids.count]
        } else {
            row = direction > 0 ? ids.first : ids.last
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: date).font(.headline).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("CalendarOverflowDate")
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(items, id: \.record.calendarID) { entry in
                            let id = entry.record.calendarID
                            view.block(entry, width: 238, height: 25, showsTime: true,
                                       open: choose, rowFocus: $row)
                                .overlay {
                                    if row == id {
                                        RoundedRectangle(cornerRadius: 4).strokeBorder(Color.accentColor, lineWidth: 2)
                                            .allowsHitTesting(false)
                                    }
                                }
                                .id(id)
                        }
                    }.padding(3)
                }
                .frame(width: 252, height: min(202, CGFloat(items.count) * 28 + 3))
                .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
                    advance(press.key == .upArrow ? -1 : 1)
                    return .handled
                }
                .onChange(of: row) { _, next in
                    if let next { proxy.scrollTo(next) }
                }
                .onChange(of: targets) { _, ids in
                    if let row, !ids.contains(row) { self.row = ids.first }
                }
                .task {
                    guard fromKeyboard else { return }
                    await Task.yield()
                    row = targets.first
                }
            }
        }
        .padding(10)
        .onExitCommand(perform: close)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(date)
        .accessibilityIdentifier("CalendarOverflowMenu")
    }
}
