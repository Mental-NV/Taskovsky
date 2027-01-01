import SwiftUI
import TaskovskySync

/// Calendar uses the profile projection even when the network is unavailable.
/// Narrow windows pan all visible days, keeping the header above its columns.
struct AccountWeekView: View {
    let workspace: AccountWorkspace
    let date: AccountDay
    var clock = AccountClock(zone: .autoupdatingCurrent)
    var now: Date = Date()
    let timeline: AccountTimeline
    let setTimeline: (AccountTimeline) -> Void
    let drill: (AccountDay, AccountTimeline) -> Void
    let selected: RecordKey?
    let openTask: (AccountRecord) -> Void
    let showFuture: Bool
    let setFuture: (Bool) -> Void
    var skipOccurrence: ((PersonalOccurrenceSkip) -> Void)?
    var editOccurrence: ((PersonalOccurrenceSkip, Bool) -> Void)?
    var newEvent: (() -> Void)?
    var archiveEvent: ((AccountRecord) -> Void)?
    var showArchive: (() -> Void)?
    var selectedEvent: String?
    var showCountdowns = true
    var setCountdowns: ((Bool) -> Void)?
    var activity = AccountCalendarActivity()
    var setActivity: ((AccountCalendarActivity) -> Void)?
    var display = AccountCalendarDisplay()
    var displaySaveFailed = false
    var setDisplay: (AccountCalendarDisplay) -> Void = { _ in }
    var zones = AccountCalendarZones()
    var setZones: (AccountCalendarZones) -> Void = { _ in }
    var strikeClosed = false
    var showWeekNumbers = false
    var hiddenLists = Set<String>()
    var sidebarVisible = false
    var compactCalendar = false
    var setSidebar: ((Bool) -> Void)?
    var toggleList: ((String?) -> Void)?
    @State private var miniOpen = false
    func weekName(_ day: AccountDay) -> String {
        let minimum = Calendar.autoupdatingCurrent.minimumDaysInFirstWeek
        let week = day.weekNumber(firstWeekday: workspace.firstWeekday, minimumDays: minimum)
        return (ru ? "Н" : "W") + String(week)
    }
    var arrange = AccountArrange.Options()
    var setArrange: (AccountArrange.Options) -> Void = { _ in }
    var dropTask: (AccountArrange.Move, AccountArrange.Target) -> Void = { _, _ in }
    var hourOffset: Double?
    var saveOffset: (Double) -> Void = { _ in }
    var gesturesEnabled: Bool {
        workspace.state.schema == 3 && !workspace.state.paused && timeline.mode != .year && timeline.mode != .agenda
    }
    @StateObject var pointer = AccountArrangePointer()
    @GestureState var tracking = false
    @FocusState var arrangeFocused: Bool
    let select: (AccountDay) -> Void
    @Environment(\.locale) var locale
    var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    private func editAction(for entry: AccountWeek.Entry) -> ((Bool) -> Void)? {
        guard let editOccurrence, let target = PersonalOccurrenceSkip(entry, in: workspace) else { return nil }
        return { editOccurrence(target, $0) }
    }

    private func skipAction(for entry: AccountWeek.Entry) -> (() -> Void)? {
        guard let skipOccurrence, let skip = PersonalOccurrenceSkip(entry, in: workspace) else { return nil }
        return { skipOccurrence(skip) }
    }

    @State private var displayOptions = false
    @State private var zoneDraft: AccountCalendarZoneEditor.Draft?
    @FocusState private var filterFocused: Bool
    @State private var jumping = false
    @State private var choosing = false
    @FocusState private var modeFocused: Bool
    @FocusState var focusedTask: String?
    @FocusState var focusedOverflow: AccountDay?
    @State var overflowOrigin: (day: AccountDay, item: String)?
    static let zoneWidth = 56.0

    // Pan the outer clocks with the days if pinning all of them would leave
    // less than a single usable day. Keep the device clock nearest the grid.
    static func pinnedGutter(_ gutter: Double, in width: Double) -> Double {
        min(gutter, max(0, floor((width - 110) / zoneWidth)) * zoneWidth)
    }
    var visibleZones: AccountCalendarZones {
        workspace.state.schema == 3 ? zones.normalized(for: clock.zone) : .init()
    }
    var gutter: Double {
        let saved = visibleZones
        return Self.zoneWidth * Double(1 + (saved.visible ? saved.ids.count : 0))
    }
    let hour = 44.0
    var gregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar
    }

    var body: some View {
        let week = AccountWeek(workspace, containing: date, clock: clock, showFuture: showFuture, timeline: timeline,
                               hidden: hiddenLists, showCountdowns: showCountdowns, activity: activity, display: display, now: now)
        let today = clock.local(now).day
        VStack(spacing: 0) {
            controls(week, today: today)
            Divider()
            GeometryReader { area in
                HStack(spacing: 0) {
                    Group {
                        switch timeline.mode {
                        case .month, .multiWeek:
                            month(week, today: today)
                        case .year:
                            year(week, today: today)
                        case .agenda:
                            agenda(week)
                        case .day, .week, .multiDay:
                            hours(week, today: today)
                        }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .arrangeSurface(.grid, active: gesturesEnabled)
                    .highPriorityGesture(dragTask(), including: gesturesEnabled && selected == nil ? .all : .subviews)
                    if arrange.visible {
                        Divider()
                        tray(AccountArrange(workspace, options: arrange, hidden: hiddenLists),
                             width: max(148, min(242, area.size.width * 0.39)))
                    }
                }
                .frame(width: area.size.width, height: area.size.height)
                .overlay(alignment: .topLeading) {
                    arrangeGuide(size: area.size).allowsHitTesting(false)
                }
                .coordinateSpace(name: "AccountArrange")
                .onPreferenceChange(AccountArrangePointer.Frames.self) { pointer.frames = $0 }
                .onChange(of: tracking) { _, active in
                    // A drag can leave the window itself as first responder.
                    // Keep Escape on the Calendar even when the bar moves off-screen.
                    if active { modeFocused = true }
                    else { pointer.reset() }
                }
                .onChange(of: date) { _, next in pointer.dateChanged(next) }
                .onChange(of: timeline) { _, _ in if tracking { pointer.cancel() } }
                .task(id: pointer.drag?.id) {
                    guard let id = pointer.drag?.id else { return }
                    while !Task.isCancelled, pointer.drag?.id == id {
                        try? await Task.sleep(for: .milliseconds(40))
                        if !Task.isCancelled { pointer.tick(id, view: self) }
                    }
                }
                .onChange(of: area.size) { _, _ in if tracking { pointer.cancel() } }
                .onChange(of: arrange) { _, _ in if tracking { pointer.cancel() } }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                    if tracking { pointer.cancel() }
                }
            }
            Divider()
            if displaySaveFailed {
                CalendarSaveWarning().padding(.horizontal, 14).padding(.top, 6)
            }
            Text(week.hasHiddenEvents
                 ? (ru ? "Личные задачи и события. Некоторые повторы скрыты." :
                    "Personal tasks and events. Some repeats are hidden.")
                 : (ru ? "Личные задачи и события." : "Personal tasks and events."))
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14).padding(.vertical, 7)
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("AccountCalendar")
        .onKeyPress(.escape) {
            guard zoneDraft == nil, !displayOptions, !miniOpen,
                  arrange.visible || tracking, selected == nil, !jumping, !choosing else { return .ignored }
            let cancel = tracking || pointer.drag != nil
            Task { @MainActor in
                if cancel { pointer.cancel() } else { closeArrange() }
            }
            return .handled
        }
        .onKeyPress(keys: ["d", "1", "w", "2", "m", "3", "y", "4", "a", "5"]) { press in
            guard zoneDraft == nil, !displayOptions, !miniOpen, press.modifiers.isEmpty,
                  !tracking, !jumping, !choosing, selected == nil else { return .ignored }
            let mode: AccountTimeline.Mode
            switch press.key {
            case "d", "1": mode = .day
            case "w", "2": mode = .week
            case "m", "3": mode = .month
            case "y", "4": mode = .year
            default: mode = .agenda
            }
            Task { @MainActor in setTimeline(timeline.selecting(mode)) }
            return .handled
        }
        .onChange(of: selectedEvent ?? selected?.id) { old, value in
            if let value {
                if overflowOrigin?.item != value { overflowOrigin = nil }
            } else if let origin = overflowOrigin, origin.item == old {
                overflowOrigin = nil
                focusedOverflow = origin.day
            } else {
                focusedTask = old
            }
        }
        .task {
            await Task.yield()
            if selected == nil { modeFocused = true }
        }
    }

    private func hours(_ week: AccountCalendarPage, today: AccountDay) -> some View {
        let rulers = visibleZones.columns(on: date, clock: clock)
        return GeometryReader { proxy in
            let pinned = Self.pinnedGutter(gutter, in: proxy.size.width)
            let available = max(1, proxy.size.width - pinned)
            let capacity = min(week.days.count, max(1, Int(available / 110)))
            let width = available / Double(capacity)
            let position = week.days.firstIndex(of: date) ?? 0
            let leading = week.days[max(0, position - capacity / 2)]
            let anchor = UnitPoint(x: pinned / max(1, proxy.size.width - width), y: 0)
            ScrollViewReader { scroller in
                ScrollView(.horizontal) {
                    VStack(spacing: 0) {
                        headers(week, today: today, width: width, rulers: rulers, pinned: pinned)
                        allDay(week, width: width, height: proxy.size.height, pinned: pinned)
                        Divider()
                        timeline(week, width: width, rulers: rulers, pinned: pinned)
                    }
                    .frame(width: gutter + width * Double(week.days.count), height: proxy.size.height)
                }
                .coordinateSpace(name: "AccountWeek")
                .onChange(of: leading, initial: true) { _, day in
                    scroller.scrollTo(day, anchor: anchor)
                }
                .onChange(of: proxy.size.width) { _, _ in scroller.scrollTo(leading, anchor: anchor) }
                .onChange(of: gutter) { _, _ in
                    if tracking { pointer.cancel() }
                    scroller.scrollTo(leading, anchor: anchor)
                }
            }
        }
    }

    private func controls(_ week: AccountWeek, today: AccountDay) -> some View {
        let middle = (timeline.mode == .week ? week.days[week.days.count / 2] : date).components
        let full = gregorian.standaloneMonthSymbols[middle.month - 1] + " " + String(middle.year)
        let short = gregorian.shortStandaloneMonthSymbols[middle.month - 1] + " " + String(middle.year)
        return HStack(spacing: 8) {
            Button {
                jumping.toggle()
            } label: {
                HStack(spacing: 5) {
                    ViewThatFits(in: .horizontal) {
                        Text(full).font(.system(size: 19, weight: .semibold)).fixedSize()
                        Text(short).font(.system(size: 16, weight: .semibold)).fixedSize()
                        Text(gregorian.shortStandaloneMonthSymbols[middle.month - 1] + "\n" + String(middle.year))
                            .font(.system(size: 12, weight: .semibold)).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Image(systemName: "chevron.down").font(.caption)
                }.frame(minHeight: 28)
            }.buttonStyle(.plain).accessibilityLabel(full)
                .help(ru ? "Перейти к дате" : "Jump to date").accessibilityIdentifier("AccountCalendarJump")
                .popover(isPresented: $jumping) {
                    AccountDatePicker(initial: date, firstWeekday: workspace.firstWeekday) { day in
                        jumping = false
                        select(day)
                    }
                }
            Spacer(minLength: 0)
            if workspace.state.schema == 3 {
                if let newEvent {
                    Button(action: newEvent) { Image(systemName: "plus").frame(width: 20, height: 24) }
                        .buttonStyle(.plain).disabled(workspace.state.paused)
                        .accessibilityLabel(ru ? "Новое событие" : "New event")
                        .help(ru ? "Новое событие" : "New event").accessibilityIdentifier("NewCalendarEvent")
                }
                arrangeButton
            }
            modeButton
            if workspace.state.schema == 3 {
                AccountCalendarFilters(view: self, showMini: { miniOpen = true }, options: { displayOptions = true }) {
                    zoneDraft = .init(id: workspace.session, device: clock.zone, saved: zones)
                }
                    .frame(width: 20, height: 24).focused($filterFocused)
                    .sheet(item: $zoneDraft, onDismiss: { filterFocused = true }) { draft in
                        AccountCalendarZoneEditor(draft: draft, ru: ru) { edited in
                            zoneDraft = nil
                            if let edited, draft.id == workspace.session, draft.saved == zones {
                                setZones(edited)
                            }
                        }
                    }
                    .onChange(of: workspace.session) { _, _ in zoneDraft = nil }
                    .sheet(isPresented: $displayOptions, onDismiss: { filterFocused = true }) {
                        if let setCountdowns {
                            AccountCalendarVisibility(showFuture: .init(get: { showFuture }, set: setFuture),
                                                      showCountdowns: .init(get: { showCountdowns }, set: setCountdowns),
                                                      activity: .init(get: { activity }, set: { setActivity?($0) }),
                                                      display: .init(get: { display }, set: setDisplay),
                                                      saveFailed: displaySaveFailed) {
                                displayOptions = false
                            }
                        }
                    }
                    .popover(isPresented: $miniOpen) {
                        if let toggleList {
                            AccountCalendarSidebar(workspace: workspace, selected: date, showFuture: showFuture,
                                                   hidden: hiddenLists, select: { miniOpen = false; select($0) },
                                                   toggle: toggleList, clock: clock, now: now, showCountdowns: showCountdowns,
                                                   showCompleted: activity.completed, display: display)
                                .padding(.top, 12).frame(width: 242, height: 378)
                        }
                    }
                    .onChange(of: compactCalendar) { _, value in if !value { miniOpen = false } }
            }
            step(timeline.previous(date), label: ru ? "Назад" : "Previous", icon: "chevron.left", id: "Previous")
            Button(ru ? "Сегодня" : "Today") { select(today) }.fixedSize().accessibilityIdentifier("CalendarToday")
            step(timeline.next(date), label: ru ? "Вперёд" : "Next", icon: "chevron.right", id: "Next")
        }
        .padding(.horizontal, 14).padding(.top, 22).padding(.bottom, 12)
    }

    private var modeButton: some View {
        Button { choosing = true } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 3) {
                    Text(timeline.mode.name(ru: ru)).lineLimit(1).fixedSize()
                    Image(systemName: "chevron.down").font(.caption2)
                }
                Image(systemName: "calendar.day.timeline.left").frame(width: 20)
            }
        }
        .buttonStyle(.plain)
        .focusable(true, interactions: .edit).focused($modeFocused)
        .onKeyPress(keys: [.space, .return]) { _ in
            Task { @MainActor in choosing = true }
            return .handled
        }
        .accessibilityIdentifier("CalendarMode")
        .accessibilityLabel(timeline.mode.name(ru: ru))
        .help(timeline.mode.name(ru: ru))
        .popover(isPresented: $choosing, arrowEdge: .bottom) {
            AccountTimelinePicker(timeline: timeline, choose: { value in
                choosing = false
                setTimeline(value)
            }, close: { choosing = false })
        }
        .onChange(of: choosing) { _, visible in
            if !visible { modeFocused = true }
        }
    }

    private func step(_ target: AccountDay?, label: String, icon: String, id: String) -> some View {
        return Button {
            if let target { select(target) }
        } label: { Image(systemName: icon).frame(width: 22, height: 28).contentShape(Rectangle()) }
            .buttonStyle(.plain).disabled(target == nil).accessibilityLabel(label).help(label).accessibilityIdentifier(id)
    }

    private func headers(_ week: AccountWeek, today: AccountDay, width: Double,
                         rulers: [AccountCalendarZones.Column], pinned: Double) -> some View {
        HStack(spacing: 0) {
            VStack(spacing: 1) {
                if showWeekNumbers, let start = week.days.first {
                    Text(weekName(start)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        .accessibilityIdentifier("CalendarWeekNumber")
                }
                if rulers.count > 1 { clockHeaders(rulers) }
            }.frame(width: gutter, height: 40).fixedWeekGutter(pinned: pinned)
            ForEach(week.days, id: \.self) { day in
                Button { select(day) } label: {
                    HStack(spacing: 3) {
                        Text(gregorian.shortWeekdaySymbols[day.weekday]).font(.callout)
                        Text(String(day.components.day)).fontWeight(.semibold).monospacedDigit()
                            .frame(width: 25, height: 25)
                            .background(day == today ? Color.accentColor : Color.clear, in: Circle())
                            .foregroundStyle(day == today ? Color.white : day == date ? Color.accentColor : .primary)
                    }
                    .frame(width: width, height: 40)
                    .background(day == date ? Color.accentColor.opacity(0.09) : Color.clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(day.value)
                .accessibilityAddTraits(day == date ? .isSelected : []).id(day)
            }
        }
    }

    private func allDay(_ week: AccountWeek, width: Double, height: Double, pinned: Double) -> some View {
        let rows = (week.spans.map(\.row).max() ?? -1) + 1
        let content = max(36, Double(rows) * 22 + 6)
        let band = min(content, min(100, max(48, height * 0.28)))
        return HStack(spacing: 0) {
            Text(ru ? "Весь день" : "All day").font(.caption).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(.secondary)
                .frame(width: gutter, height: band).fixedWeekGutter(pinned: pinned)
            ScrollView(.vertical) {
                ZStack(alignment: .topLeading) {
                    columns(week, width: width)
                    ForEach(week.spans, id: \.entry.record.calendarID) { span in
                        block(span.entry, width: Double(span.columns.count) * width - 4, height: 20)
                            .offset(x: width * Double(span.columns.lowerBound) + 2, y: 3 + 22 * Double(span.row))
                    }
                }.frame(height: content)
            }.frame(height: band)
                .arrangeSurface(.band, active: gesturesEnabled)
        }
    }

    private func columns(_ week: AccountWeek, width: Double, timed: Bool = false) -> some View {
        HStack(spacing: 0) {
            ForEach(week.days, id: \.self) { day in
                Rectangle()
                    .fill(day.weekday == 0 || day.weekday == 6 ? Color.primary.opacity(0.035) : Color.clear)
                    .frame(width: width)
                    .overlay(alignment: .leading) { Divider() }
                    .arrangeSurface(timed ? .timed(day) : .allDay(day), active: gesturesEnabled)
            }
        }
    }

    private func timeline(_ week: AccountWeek, width: Double, rulers: [AccountCalendarZones.Column], pinned: Double) -> some View {
        ScrollView {
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(0..<24, id: \.self) { index in
                        Rectangle().fill(Color.primary.opacity(0.11))
                            .frame(height: 0.5).frame(height: hour, alignment: .top)
                            .id(index)
                    }
                }
                columns(week, width: width, timed: true).padding(.leading, gutter)
                ForEach(week.days, id: \.self) { day in
                    let x = gutter + width * Double(week.days.firstIndex(of: day) ?? 0)
                    ForEach(WeekCell.layout(week.timed[day] ?? [], day: day, hour: hour), id: \.item.record.calendarID) { cell in
                        let unit = (width - 4) / Double(cell.count)
                        block(cell.item, width: max(1, unit - 1), height: cell.height, instance: day, timed: true)
                            .offset(x: x + 2 + unit * Double(cell.column), y: cell.top)
                    }
                }
            }
            .frame(height: 24 * hour)
            .overlay(alignment: .leading) {
                clockAxis(rulers).fixedWeekGutter(pinned: pinned)
            }
            .clipped()
            .background(AccountHoursViewport(pointer: pointer, initial: hourOffset ?? 7 * hour, save: saveOffset))
        }
        .arrangeSurface(.hours, active: gesturesEnabled)
    }

    @ViewBuilder
    func block(_ item: AccountWeek.Entry, width: Double, height: Double, showsTime: Bool = false,
               open: ((AccountRecord) -> Void)? = nil, instance: AccountDay? = nil, timed: Bool = false,
               rowFocus: FocusState<String?>.Binding? = nil) -> some View {
        let title = item.record.calendarTitle ?? ""
        let activityDescription: String? = {
            switch item.id.kind {
            case "habit": return (ru ? "Привычка" : "Habit") + " · " + title + " · " + (item.record.activityDay?.value ?? "")
            case "focusRecord": return (ru ? "Фокус-сессия" : "Focus record") + " · " + title
            default: return nil
            }
        }()
        let color = Color(hex: item.color ?? "#4772FA")
        let future = item.preview != nil
        let done = item.record.calendarDone
        let wash = timeline.mode == .agenda ? (display.modern ? 0.22 : 0.10) : (display.modern ? 0.33 : 0.19)
        let label = HStack(spacing: 3) {
            if let kind = item.record.calendarKind, display.icons.contains(kind) {
                CalendarItemIcon(kind: kind, record: item.record)
                    .accessibilityIdentifier((rowFocus == nil ? "CalendarItemIcon-" : "CalendarOverflowIcon-") + item.record.calendarID)
            }
            if future && width >= 55 {
                Image(systemName: "repeat").font(.caption2).foregroundStyle(color).accessibilityHidden(true)
            }
            if showsTime && !item.schedule.allDay {
                Text(TaskDateText.time(item.schedule.start.second, ru: clockUses24Hours))
                    .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize()
                    .accessibilityIdentifier("CalendarMonthTime-" + item.record.calendarID)
            }
            Text(verbatim: title).font(.system(size: 12, weight: .medium))
                .strikethrough(done && strikeClosed).foregroundStyle(done ? Color.secondary : Color.primary)
                .lineLimit(height < 32 ? 1 : 2)
        }
        .padding(.horizontal, min(5, width / 4))
        .frame(width: width, height: height, alignment: .leading)
        .background(color.opacity(wash))
        .overlay(alignment: .leading) {
            if future {
                RoundedRectangle(cornerRadius: 4).strokeBorder(color.opacity(0.75), style: StrokeStyle(lineWidth: 1, dash: [4, 2]))
            } else if !display.modern { color.frame(width: 2) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        if let preview = item.preview {
            AccountFutureBlock(entry: item, preview: preview, today: clock.local(now).day, content: label,
                               skip: skipAction(for: item), edit: editAction(for: item), rowFocus: rowFocus)
        } else {
            if item.hasCalendarAction {
                let control = Button { (open ?? openTask)(item.record) } label: { label.contentShape(Rectangle()) }
                    .buttonStyle(.plain).help(activityDescription ?? calendarHelp(title, record: item.record, timed: timed))
                    .focusable(true, interactions: .edit).focused(rowFocus ?? $focusedTask, equals: item.record.calendarID)
                    .onKeyPress(keys: [.space, .return]) { _ in
                        Task { @MainActor in (open ?? openTask)(item.record) }
                        return .handled
                    }
                    .accessibilityIdentifier((rowFocus == nil ? "CalendarTask-" : "CalendarOverflowItem-") + item.record.calendarID)
                    .accessibilityAddTraits((selectedEvent ?? selected?.id) == item.record.calendarID ? .isSelected : [])
                let button = Group {
                    if item.record.eventIndex != nil, let archiveEvent {
                        control.contextMenu {
                            Button(ru ? "Изменить событие" : "Edit event") { (open ?? openTask)(item.record) }
                            Button(ru ? "Архивировать повтор" : "Archive occurrence") { archiveEvent(item.record) }
                                .accessibilityIdentifier("ArchiveCalendarItem").disabled(workspace.state.paused)
                        }
                    } else { control }
                }
                if gesturesEnabled, open == nil, item.record.isEditableCalendarEvent || workspace.canEditTitle(item.record) {
                    button.arrangeSurface(.source(item.id, instance, timed, item.record.eventIndex), active: true)
                        .overlay(alignment: timed ? .bottom : .trailing) {
                            AccountResizeCursor(timed: timed)
                                .frame(width: timed ? nil : 5, height: timed ? 5 : nil)
                                .allowsHitTesting(false)
                                .accessibilityIdentifier("CalendarResize-" + item.record.calendarID)
                        }
                } else { button }
            } else { label.help(title) }
        }
    }
}

extension AccountCalendarPage.Entry {
    var hasCalendarAction: Bool {
        id.kind == "task" || record.isEditableCalendarEvent || record.activityDay != nil
    }
}

extension AccountTimeline.Mode {
    func name(ru: Bool) -> String {
        switch self {
        case .month: ru ? "Месяц" : "Month"
        case .multiWeek: ru ? "Несколько недель" : "Multi-week"
        case .year: ru ? "Год" : "Year"
        case .agenda: ru ? "Повестка дня" : "Agenda"
        case .week: ru ? "Неделя" : "Week"
        case .day: ru ? "День" : "Day"
        case .multiDay: ru ? "Несколько дней" : "Multi-day"
        }
    }
}

struct AccountTimelinePicker: View {
    let timeline: AccountTimeline
    let choose: (AccountTimeline) -> Void
    let close: () -> Void
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    @FocusState private var focused: AccountTimeline.Mode?

    var body: some View {
        VStack(spacing: 2) {
            mode(.day, id: "Day", keys: "D / 1")
            mode(.week, id: "Week", keys: "W / 2")
            mode(.month, id: "Month", keys: "M / 3")
            mode(.year, id: "Year", keys: "Y / 4")
            mode(.agenda, id: "Agenda", keys: "A / 5")
            Divider()
            HStack(spacing: 5) {
                mode(.multiDay, id: "MultiDay")
                change(-1, "minus", ru ? "Меньше дней" : "Fewer days")
                Text(String(timeline.days)).monospacedDigit().frame(minWidth: 18)
                change(1, "plus", ru ? "Больше дней" : "More days")
            }
            HStack(spacing: 5) {
                mode(.multiWeek, id: "MultiWeek")
                change(-1, "minus", ru ? "Меньше недель" : "Fewer weeks", weeks: true)
                Text(String(timeline.weeks)).monospacedDigit().frame(minWidth: 18)
                change(1, "plus", ru ? "Больше недель" : "More weeks", weeks: true)
            }
        }
        .padding(9).frame(width: 254)
        .onExitCommand(perform: close)
        .task {
            await Task.yield()
            focused = timeline.mode
        }
    }

    private func mode(_ value: AccountTimeline.Mode, id: String, keys: String? = nil) -> some View {
        let current = value == timeline.mode
        let target = timeline.selecting(value)
        return Button { choose(target) } label: {
            HStack(spacing: 7) {
                Image(systemName: "checkmark").font(.callout.weight(.medium))
                    .foregroundStyle(Color.accentColor).opacity(current ? 1 : 0)
                Text(value.name(ru: ru))
                Spacer(minLength: 0)
                if let keys { Text(keys).font(.caption).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 6).frame(minHeight: 30).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(true, interactions: .edit).focused($focused, equals: value)
        .onKeyPress(keys: [.space, .return]) { _ in
            Task { @MainActor in choose(target) }
            return .handled
        }
        .accessibilityAddTraits(current ? .isSelected : [])
        .accessibilityIdentifier("CalendarView" + id)
    }

    private func change(_ delta: Int, _ icon: String, _ label: String, weeks: Bool = false) -> some View {
        let value = (weeks ? timeline.weeks : timeline.days) + delta
        let next = weeks ? AccountTimeline(.multiWeek, days: timeline.days, weeks: value)
                         : AccountTimeline(.multiDay, days: value, weeks: timeline.weeks)
        return Button { choose(next) } label: {
            Image(systemName: icon).frame(width: 13, height: 16)
        }
        .disabled(!(weeks ? 2...6 : 1...14).contains(value)).accessibilityLabel(label)
        .accessibilityIdentifier((delta > 0 ? "CalendarMore" : "CalendarLess") + (weeks ? "MultiWeek" : "MultiDay"))
    }
}

struct AccountFutureBlock<Content: View>: View {
    let entry: AccountWeek.Entry
    let preview: AccountWeek.Preview
    let today: AccountDay
    let content: Content
    var skip: (() -> Void)?
    var edit: ((Bool) -> Void)?
    @Environment(\.locale) private var locale
    @State private var presenting = false
    var rowFocus: FocusState<String?>.Binding?
    @FocusState private var focused: String?
    private var hint: String {
        locale.language.languageCode?.identifier == "ru" ? "Будущее повторение" : "Future occurrence"
    }

    var body: some View {
        Button { presenting = true } label: { content.contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .focusable(true, interactions: .edit).focused(rowFocus ?? $focused, equals: entry.record.calendarID)
            .onKeyPress(keys: [.space, .return]) { _ in
                Task { @MainActor in presenting = true }
                return .handled
            }
            .accessibilityLabel(entry.record.title ?? "").accessibilityHint(hint).help(hint)
            .accessibilityIdentifier(rowFocus == nil ? "CalendarTask-" + entry.id.id : "CalendarOverflowItem-" + entry.record.calendarID)
            .popover(isPresented: $presenting) {
                AccountFutureDetail(entry: entry, preview: preview, today: today, close: { presenting = false }, skip: skip, edit: edit)
            }
            .onChange(of: presenting) { _, visible in
                if !visible { (rowFocus ?? $focused).wrappedValue = entry.record.calendarID }
            }
    }
}

struct AccountFutureDetail: View {
    let entry: AccountWeek.Entry
    let preview: AccountWeek.Preview
    let today: AccountDay
    let close: () -> Void
    var skip: (() -> Void)?
    var edit: ((Bool) -> Void)?
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    @FocusState private var closing: Bool
    private var summary: String {
        preview.rule.label(ru: ru) + (ru ? " · Повтор \(preview.index + 1) · Будущий повтор"
                                         : " · Occurrence \(preview.index + 1) · Future occurrence")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(TaskDateText.caption(entry.record, ru: ru, today: today), systemImage: "calendar")
                    .foregroundStyle(Color.accentColor).accessibilityIdentifier("DetailDateText")
                Spacer(minLength: 0)
                Button(action: close) { Image(systemName: "xmark").frame(width: 24, height: 24) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction)
                    .focusable(true, interactions: .edit).focused($closing)
                    .onKeyPress(.escape) { close(); return .handled }
                    .accessibilityLabel(ru ? "Закрыть" : "Close detail")
            }
            Label(summary, systemImage: "repeat").font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("RepeatSummary")
            if let edit {
                HStack {
                    Button(ru ? "Изменить дату" : "Edit date") { close(); edit(true) }
                        .accessibilityIdentifier("OccurrenceDate")
                    Button(ru ? "Изменить задачу" : "Edit task") { close(); edit(false) }
                        .accessibilityIdentifier("OccurrenceTaskFields")
                }
            }
            if let skip {
                Button(ru ? "Пропустить этот повтор" : "Skip this occurrence") {
                    close()
                    skip()
                }.accessibilityIdentifier("SkipOccurrence")
            }
            Text(verbatim: entry.record.title ?? "").font(.title3.bold()).lineLimit(4)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            if let body = entry.record.content, !body.isEmpty {
                Divider()
                ScrollView {
                    Text(verbatim: body).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 110)
            }
        }
        .task {
            await Task.yield()
            closing = true
        }
        .onExitCommand(perform: close)
        .padding(16).frame(width: 322)
        .accessibilityElement(children: .contain).accessibilityIdentifier("FuturePreview")
    }
}

struct WeekCell: Identifiable {
    let item: AccountWeek.Entry
    let top: Double
    let height: Double
    var column = 0
    var count = 1
    var id: RecordKey { item.id }

    // Layout uses painted bounds. A point gets 20 pt and a short duration at
    // least 10 pt. Adjacent slots can reuse a lane, including across midnight.
    static func layout(_ items: [AccountWeek.Entry], day: AccountDay, hour: Double) -> [WeekCell] {
        var cells = items.map { item -> WeekCell in
            let s = item.schedule
            let start = s.start.day == day ? s.start.second : 0
            let end = s.due.map { $0.day == day ? $0.second : 86400 } ?? start
            let top = Double(start) / 3600 * hour
            let height = end == start ? 20 : max(10, Double(end - start) / 3600 * hour)
            return WeekCell(item: item, top: top, height: height)
        }
        cells.sort {
            if $0.top != $1.top { return $0.top < $1.top }
            if $0.height != $1.height { return $0.height > $1.height }
            return ($0.item.record.rank ?? 0) < ($1.item.record.rank ?? 0)
        }
        var lanes = [Double]()
        var first = 0, bottom = 0.0
        for i in cells.indices {
            if cells[i].top >= bottom {
                for j in first..<i { cells[j].count = lanes.count }
                first = i
                lanes.removeAll(keepingCapacity: true)
            }
            let column = lanes.firstIndex { $0 <= cells[i].top } ?? lanes.count
            cells[i].column = column
            let end = cells[i].top + cells[i].height
            if column == lanes.count { lanes.append(end) } else { lanes[column] = end }
            bottom = max(bottom, end)
        }
        for i in first..<cells.count { cells[i].count = lanes.count }
        return cells
    }
}

private extension View {
    func fixedWeekGutter(pinned: Double) -> some View {
        background(Color(nsColor: .textBackgroundColor))
            .visualEffect { view, proxy in
                view.offset(x: max(0, pinned - proxy.frame(in: .named("AccountWeek")).maxX))
            }
            .zIndex(1)
    }
}

struct AccountDatePicker: View {
    let initial: AccountDay
    let firstWeekday: Int
    var label = "Jump to date"
    var latest: AccountDay?
    var earliest: AccountDay?
    let select: (AccountDay) -> Void
    private let clock = AccountClock(zone: .gmt)
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = clock.zone
        cal.firstWeekday = firstWeekday
        return cal
    }
    var body: some View {
        let parts = initial.components
        let date = calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day))
        let binding = Binding(get: { date ?? Date() }, set: { select(clock.local($0).day) })
        Group {
            if let end = latest?.components, let limit = calendar.date(from: DateComponents(
                year: end.year, month: end.month, day: end.day, hour: 23, minute: 59, second: 59)) {
                DatePicker(label, selection: binding, in: ...limit, displayedComponents: .date)
            } else if let start = earliest?.components, let limit = calendar.date(from: DateComponents(
                year: start.year, month: start.month, day: start.day)) {
                DatePicker(label, selection: binding, in: limit..., displayedComponents: .date)
            } else {
                DatePicker(label, selection: binding, displayedComponents: .date)
            }
        }
            .datePickerStyle(.graphical).labelsHidden()
            .environment(\.calendar, calendar).environment(\.timeZone, clock.zone)
            .padding(10)
    }
}
