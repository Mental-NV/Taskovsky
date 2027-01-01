import SwiftUI
import TaskovskySync

extension PersonalProjectTimeline.Scale {
    func dayWidth(available: CGFloat) -> CGFloat {
        switch self { case .days: max(48, available / 12); case .weeks: 23; case .months: 12; case .years: 4 }
    }

    func markerIndices(_ days: [AccountDay], firstWeekday: Int) -> [Int] {
        // Calendar.firstWeekday starts at 1. AccountDay.weekday starts at 0.
        days.indices.filter { i in
            i == 0 || self == .days || (self == .weeks ? days[i].weekday + 1 == firstWeekday : days[i].components.day == 1)
        }
    }

    func page(from first: AccountDay, forward: Bool) -> AccountDay {
        first.adding(days: forward ? page : -page) ?? AccountDay(forward ? "9999-12-31" : "0001-01-01") ?? first
    }
}

struct AccountLayoutChoices: View {
    typealias Layout = PersonalListDraft.Layout
    let layout: Layout
    let notes: Bool
    let ru: Bool
    let choose: (Layout) -> Void

    var body: some View {
        Menu(ru ? "Вид" : "View") {
            choice(.list, ru ? "Список" : "List", "ListViewChoice")
            choice(.board, ru ? "Доска" : "Board", "ListBoardCommand")
            if !notes { choice(.timeline, ru ? "Таймлайн" : "Timeline", "ListTimelineChoice") }
        }.accessibilityIdentifier("ListLayoutChoices")
    }

    private func choice(_ value: Layout, _ title: String, _ id: String) -> some View {
        Button { choose(value) } label: {
            if layout == value { Label(title, systemImage: "checkmark") }
            else { Text(title) }
        }.accessibilityIdentifier(id)
    }
}

/// The axis and task bars share a scroller. Pin the labels and header
/// against its offset so they always describe the visible cells.
struct AccountProjectTimeline: View {
    typealias Scale = PersonalProjectTimeline.Scale
    private enum Control { case previous, today, next, range, display }
    @ObservedObject var model: MacAccount
    let workspace: AccountWorkspace
    let navigation: AccountNavigation
    let timeline: PersonalProjectTimeline
    let showDetail: () -> Void
    @Environment(\.locale) private var locale
    @State private var offset: CGPoint = .zero
    @State private var gridFrame: CGRect = .zero
    @State private var placedFromTray = false
    @FocusState private var sectionFocus: String?
    @FocusState private var trayFocus: RecordKey?
    @FocusState private var blockFocus: String?
    @FocusState private var control: Control?
    @State private var expanded = true
    @State private var filter = ""
    @State private var picker = false
    @State private var display = false
    @State private var reset = false
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var view: PersonalProjectTimeline.Viewport { navigation.projectViewport(timeline) }
    private var anchor: AccountDay { view.anchor ?? timeline.today }
    private var drop: AccountTimelineDrop { model.timelineDrop }
    private var labelWidth: CGFloat { AccountTimelineDrop.Grid.lane }
    private var settings: AccountTimelineDisplay { navigation.timelineDisplay }
    private var stackedWeeks: Bool {
        // At 12 points per day a partial first week can touch the next number.
        view.scale == .months && anchor.adding(days: 1).map { $0.weekday + 1 == workspace.firstWeekday } == true
    }
    private var headerHeight: CGFloat { settings.weeks ? (stackedWeeks ? 61 : 49) : 34 }
    private var paper: Color { Color(nsColor: .textBackgroundColor) }

    var body: some View {
        let page = navigation.timelinePage(timeline)
        GeometryReader { size in
            let showsTray = placedFromTray || !page.unscheduled.isEmpty
            let beside = size.size.width >= 800 && expanded && showsTray
            let available = max(1, size.size.width - labelWidth - (beside ? 212 : 0))
            let step = view.scale.dayWidth(available: available)
            let first = min(page.days.count - 1, max(0, Int(offset.x / step)))
            let last = min(page.days.count - 1, max(first, Int((offset.x + available - 1) / step)))
            VStack(alignment: .leading, spacing: 6) {
                toolbar(page.days[first], through: page.days[last])
                if let editor = model.sectionEditor, editor.draft.isTimeline,
                   editor.draft.order.project.key.id == navigation.project {
                    AccountSectionNameField(model: model, editor: editor) {
                        // Let the field resign and the heading menu re-enable first.
                        Task { @MainActor in
                            guard model.sectionEditor == nil, model.navigation?.project == navigation.project,
                                  model.workspace?.session == workspace.session else { return }
                            sectionFocus = editor.draft.headingID
                        }
                    }.id(editor.id)
                }
                HStack(alignment: .top, spacing: 8) {
                    grid(page, step: step)
                    if beside { tray(page.unscheduled).frame(width: 204) }
                }.frame(maxHeight: .infinity)
                if !beside && showsTray {
                    tray(page.unscheduled).frame(maxHeight: expanded ? min(150, size.size.height * 0.45) : 26)
                }
            }.frame(width: size.size.width, height: size.size.height, alignment: .topLeading)
        }
        .sheet(isPresented: $display, onDismiss: { control = .display }) {
            AccountTimelineDisplayControls(model: model, project: navigation.project, session: workspace.session, ru: ru) {
                display = false
            }
        }
        .coordinateSpace(name: "TimelinePanel")
        .onChange(of: drop.source?.task.key) { _, key in
            guard let key else { return }
            if drop.source?.schedule == nil { trayFocus = key }
            else { blockFocus = key.id }
        }
        .onKeyPress(.escape) {
            guard drop.source != nil else { return .ignored }
            drop.cancel()
            return .handled
        }
        .background {
            if drop.source != nil {
                CompactSidebarEscapeInput { drop.cancel() }.frame(width: 0, height: 0)
            }
        }
        .onChange(of: filter) { _, _ in drop.cancel() }
        .onChange(of: expanded) { _, _ in drop.cancel() }
        .onChange(of: view) { _, _ in drop.cancel() }
        .onChange(of: settings) { _, _ in drop.cancel() }
        .onChange(of: page.scheduled.map(\.id)) { _, _ in drop.cancel() }
        .onChange(of: workspace.state.sequence) { _, _ in drop.cancel() }
        .onChange(of: page.unscheduled.map(\.id)) { _, _ in drop.cancel() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { event in
            if let window = event.object as? NSWindow, window === drop.scroll?.window { drop.cancel() }
        }
        .onDisappear { drop.cancel() }
        .task(id: drop.preview?.edge) {
            guard let edge = drop.preview?.edge, edge != .zero else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(80)) } catch { return }
                guard drop.preview?.edge == edge else { return }
                drop.advance(by: edge)
            }
        }
    }

    private func jump(_ date: AccountDay, scale: Scale? = nil) {
        let next = PersonalProjectTimeline.Viewport(date, scale: scale ?? view.scale)
        if view == next { reset.toggle() }
        model.setProjectViewport(next, project: navigation.project, session: workspace.session)
    }

    private func open(_ row: PersonalLists.Row) {
        guard model.workspace?.session == workspace.session, model.navigation?.project == navigation.project,
              model.visibleRows.contains(where: { $0.record.key == row.record.key }) else { return }
        model.selection = row.record.key
        showDetail()
    }

    private func format(_ day: AccountDay, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .gmt
        formatter.dateFormat = pattern
        return formatter.string(from: day.utcMidnight)
    }

    private func toolbar(_ first: AccountDay, through last: AccountDay) -> some View {
        let controls = HStack(spacing: 5) {
            AccountChoiceField(identifier: "TimelineScale", label: ru ? "Масштаб" : "Scale",
                values: [(Scale.days.rawValue, ru ? "Дни" : "Days"), (Scale.weeks.rawValue, ru ? "Недели" : "Weeks"),
                         (Scale.months.rawValue, ru ? "Месяцы" : "Months"), (Scale.years.rawValue, ru ? "Годы" : "Years")],
                selection: Binding(get: { view.scale.rawValue }, set: { value in
                    if let scale = Scale(rawValue: value) { jump(first, scale: scale) }
                }), allowsBoundaryKeys: true)
                .frame(width: ru ? 98 : 93)
            stepButton(first, forward: false)
            Button(ru ? "Сегодня" : "Today") {
                control = .today
                jump(AccountClock(zone: .current).local(model.localNow()).day)
            }
            .focusable(true, interactions: .edit).focused($control, equals: .today)
            .onKeyPress(.space) {
                Task { @MainActor in jump(AccountClock(zone: .current).local(model.localNow()).day) }
                return .handled
            }
            .accessibilityIdentifier("TimelineToday")
            stepButton(first, forward: true)
        }
        let range = Button {
            control = .range
            picker = true
        } label: {
            Text(format(first, ru ? "d MMM" : "MMM d") + " – " + format(last, ru ? "d MMM yyyy" : "MMM d, yyyy"))
                .lineLimit(1).fixedSize()
        }
        .buttonStyle(.plain).help(ru ? "Перейти к дате" : "Go to a date").accessibilityIdentifier("TimelineRange")
        .focusable(true, interactions: .edit).focused($control, equals: .range)
        .onKeyPress(.space) { picker = true; return .handled }
        .popover(isPresented: $picker) {
            AccountDatePicker(initial: first, firstWeekday: workspace.firstWeekday, label: ru ? "Дата" : "Date") { day in
                picker = false
                jump(day)
            }
            .accessibilityIdentifier("TimelineDatePicker").onExitCommand { picker = false }
        }
        .onChange(of: picker) { _, open in if !open { control = .range } }
        let options = Button {
            control = .display
            display = true
        } label: {
            Label(ru ? "Отображение" : "Display", systemImage: "slider.horizontal.3").labelStyle(.iconOnly)
        }
        .help(ru ? "Отображение шкалы времени" : "Timeline display")
        .accessibilityIdentifier("TimelineDisplay")
        .focusable(true, interactions: .edit).focused($control, equals: .display)
        .onKeyPress(.space) { display = true; return .handled }
        let group = AccountChoiceField(identifier: "TimelineGroup", label: ru ? "Группировка" : "Group by",
            values: [("ungrouped", ru ? "Без группировки" : "Ungrouped"),
                     ("priority", ru ? "Приоритет" : "Priority"),
                     ("tag", ru ? "Тег" : "Tag"), ("section", ru ? "Раздел" : "Section")],
            selection: Binding(get: { settings.group.rawValue }, set: { value in
                guard let choice = PersonalProjectTimeline.Group(rawValue: value) else { return }
                var next = settings
                next.group = choice
                model.setTimelineDisplay(next, project: navigation.project, session: workspace.session)
            }), allowsBoundaryKeys: true)
            .frame(width: ru ? 157 : 123)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { controls; range; options; group }.fixedSize()
            VStack(alignment: .leading, spacing: 4) {
                controls
                ViewThatFits(in: .horizontal) {
                    HStack { range; options; group }.fixedSize()
                    VStack(alignment: .leading) { HStack { range; options }; group }
                }
            }
        }.disabled(!model.canChangeLists)
    }

    private func stepButton(_ first: AccountDay, forward: Bool) -> some View {
        let target = view.scale.page(from: first, forward: forward)
        let name = forward ? (ru ? "Следующая страница" : "Next page") : (ru ? "Предыдущая страница" : "Previous page")
        return Button {
            control = forward ? .next : .previous
            jump(target)
        } label: {
            Image(systemName: forward ? "chevron.right" : "chevron.left")
        }.disabled(target == first)
        .focusable(true, interactions: .edit).focused($control, equals: forward ? .next : .previous)
        .onKeyPress(.space) {
            Task { @MainActor in jump(target) }
            return .handled
        }
        .accessibilityIdentifier(forward ? "TimelineNext" : "TimelinePrevious")
        .accessibilityLabel(name).help(name)
    }

    private func heading(_ id: PersonalProjectTimeline.Heading) -> String {
        switch id {
        case .ungrouped: ""
        case .tag(let name): name ?? (ru ? "Без тега" : "No tag")
        case .section(_, let name): name ?? (ru ? "Без раздела" : "Unassigned")
        case .priority(.none): ru ? "Без приоритета" : "No priority"
        case .priority(.high): ru ? "Высокий" : "High"
        case .priority(.medium): ru ? "Средний" : "Medium"
        case .priority(.low): ru ? "Низкий" : "Low"
        }
    }

    private func groupHeading(_ id: PersonalProjectTimeline.Heading) -> some View {
        let name = heading(id)
        let label = Text(name).fontWeight(.semibold).lineLimit(1).help(name)
            .accessibilityAddTraits(.isHeader)
        let order = timeline.sectionOrder
        let session = workspace.session
        return HStack(spacing: 4) {
            if case .section(let column, _) = id {
                let key = column ?? ""
                let item = order.columns.first { $0.key.id == column }
                label.accessibilityIdentifier("timeline-group-" + key)
                    .overlay {
                        if let column, model.canChangeLists {
                            BoardHeadingInput(title: name) {
                                model.editTimelineSection(order, session: session, editing: column)
                            }
                        }
                    }
                Spacer(minLength: 0)
                if model.canChangeLists {
                    TimelineSectionMenu(model: model, order: order, column: item, session: session,
                                        label: name, canRemove: workspace.supportsSectionActions, ru: ru)
                        .frame(width: 24, height: 24)
                        .focused($sectionFocus, equals: key)
                } else if !workspace.state.paused {
                    Image(systemName: "ellipsis").foregroundStyle(.tertiary)
                        .frame(width: 24, height: 24).accessibilityHidden(true)
                }
            } else {
                label.accessibilityIdentifier("timeline-group-" + name)
            }
        }
        .padding(.horizontal, 8)
        .frame(width: labelWidth, height: 34, alignment: .leading)
        .accessibilityElement(children: .contain)
        .background(paper).offset(x: offset.x)
    }

    private func blockRow(_ block: PersonalProjectTimeline.Block, step: CGFloat, width: CGFloat) -> some View {
        let label = Text(block.title).font(.system(size: 14)).lineLimit(1)
            .strikethrough(block.done && navigation.listDisplay.strikeClosed)
            .foregroundStyle(model.selection == block.row.record.key ? Color.accentColor : Color.primary)
            .help(block.title)
        let fill = Color(hex: settings.hex(block, list: timeline.color)).opacity(0.48)
        let span = max(12, CGFloat(block.length) * step - 4)
        let editable = block.entry == nil && model.canChangeLists && workspace.canEditTitle(block.row.record)
        let dragging = drop.preview != nil && editable && drop.source?.task.key == block.row.record.key
        let hiding = dragging && drop.source?.resizing == true
        let caption = Button { open(block.row) } label: {
            label.padding(.horizontal, min(5, span / 6))
                .frame(width: editable ? span - 8 : span, height: 24, alignment: .leading)
                .clipped()
                .frame(width: span, height: 24, alignment: .leading)
                .opacity(hiding ? 0 : 1).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("timeline-task-" + block.id)
        .focusable(true, interactions: .edit).focused($blockFocus, equals: block.id)
        .focusEffectDisabled(dragging)
        .onKeyPress(keys: [.return, .space]) { _ in
            guard drop.source == nil else { return .handled }
            open(block.row)
            return .handled
        }
        return HStack(spacing: 0) {
            Button { open(block.row) } label: {
                label.padding(.horizontal, 8)
                    .frame(width: labelWidth, height: 34, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).background(paper).offset(x: offset.x).zIndex(1)
            .accessibilityIdentifier("timeline-label-" + block.id)
            Group {
                if editable {
                    caption.modifier(TimelineGesture(model: model, origin: .block(block),
                                                     owner: workspace, view: view, placed: {}))
                        .overlay(alignment: .trailing) {
                            AccountResizeCursor(timed: false).frame(width: 8, height: 24)
                                .allowsHitTesting(false)
                                .accessibilityLabel(ru ? "Изменить окончание" : "Resize end")
                                .accessibilityIdentifier("timeline-end-" + block.id)
                        }
                } else { caption }
            }
            .background(hiding ? Color.clear : fill, in: RoundedRectangle(cornerRadius: 5))
            .opacity(dragging && !hiding ? 0.3 : 1)
            .offset(x: CGFloat(block.start) * step + 2)
            .frame(width: width, height: 34, alignment: .leading)
        }
        .overlay(alignment: .bottom) { Divider() }
    }

    private func grid(_ page: PersonalProjectTimeline.Page, step: CGFloat) -> some View {
        let width = CGFloat(page.days.count) * step
        var count = 0
        var headings = Set<Int>()
        for section in page.sections {
            if section.id != .ungrouped {
                headings.insert(count)
                count += 1
            }
            count += section.blocks.count
        }
        let geometry = AccountTimelineDrop.Grid(frame: gridFrame, offset: offset, step: step, days: page.days,
                                                rows: count, header: headerHeight, headings: headings)
        return ScrollView([.horizontal, .vertical]) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    paper.frame(width: labelWidth).offset(x: offset.x).zIndex(1)
                    VStack(spacing: 0) {
                        axis(page.days, step: step).frame(height: 34)
                        if settings.weeks { weekMarks(page.days, step: step).frame(height: headerHeight - 34) }
                    }.frame(width: width).accessibilityElement(children: .contain)
                }.frame(height: headerHeight).background(paper).offset(y: offset.y).zIndex(2)
                ForEach(page.sections) { section in
                    if section.id != .ungrouped {
                        groupHeading(section.id)
                            .frame(width: labelWidth + width, alignment: .leading)
                    }
                    ForEach(section.blocks) { block in blockRow(block, step: step, width: width) }
                }
                if geometry.rows == 0 { Color.clear.frame(height: 100).accessibilityIdentifier("TimelineEmptyDates") }
            }
            .frame(width: labelWidth + width, alignment: .leading)
            .background(AccountDragScrollProbe(drop: drop))
            .onGeometryChange(for: CGPoint.self) { $0.frame(in: .named("ProjectTimeline")).origin } action: {
                offset = CGPoint(x: max(0, -$0.x), y: max(0, -$0.y))
            }
        }
        .coordinateSpace(name: "ProjectTimeline")
        .accessibilityIdentifier("TimelineViewport")
        .id(anchor.value + view.scale.rawValue + String(reset))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("TimelinePanel")) } action: { gridFrame = $0 }
        .onChange(of: geometry, initial: true) { old, grid in
            drop.measure(grid)
            // Preserve a fractional first day when the Days ruler stretches.
            // A page jump or zoom creates a new scroller at the new anchor.
            if old.step != grid.step, old.days == grid.days, old.offset.x > 0 {
                let x = old.offset.x / old.step * grid.step
                drop.advance(by: CGSize(width: x - grid.offset.x, height: 0))
            }
        }
        .overlay {
            if let preview = drop.preview, let source = drop.source {
                let block = page.scheduled.first { $0.entry == nil && $0.row.record.key == source.task.key }
                feedback(preview, source: source, block: block)
                    .padding(.leading, labelWidth).allowsHitTesting(false)
            }
        }
        .clipped()
    }

    private func feedback(_ target: AccountTimelineDrop.Target, source: PersonalProjectTimeline.Placement,
                          block: PersonalProjectTimeline.Block?) -> some View {
        let fill = block.map { Color(hex: settings.hex($0, list: timeline.color)).opacity(0.48) }
            ?? Color(hex: timeline.color).opacity(0.72)
        let action = source.resizing ? (ru ? "Конец " : "End ") : (ru ? "Начало " : "Start ")
        return GeometryReader { size in
            Color.accentColor.frame(width: target.width, height: 2).offset(x: target.left, y: headerHeight - 2)
            Text(source.task.title ?? "").font(.callout).lineLimit(1).padding(.horizontal, 4)
                .frame(width: max(4, target.width - 4), height: 24, alignment: .leading)
                .background(fill, in: RoundedRectangle(cornerRadius: 5))
                .background(paper, in: RoundedRectangle(cornerRadius: 5))
                .offset(x: target.left + 2, y: target.top + 4)
                .accessibilityIdentifier("TimelineDragPreview")
            Text(action + format(target.day, ru ? "d.MM.yyyy" : "M/d/yyyy"))
                .font(.callout).lineLimit(1).padding(.vertical, 4)
                .frame(width: min(144, size.size.width))
                .background(paper, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.45)))
                .offset(x: max(0, min(target.pointer.x + 12, size.size.width - 148)),
                        y: max(0, min(target.pointer.y + 16, size.size.height - 30)))
                .accessibilityIdentifier("TimelineDragStatus")
        }.clipped()
    }

    private func weekMarks(_ days: [AccountDay], step: CGFloat) -> some View {
        let ticks = view.scale == .years ? [] : Scale.weeks.markerIndices(days, firstWeekday: workspace.firstWeekday)
        let minimum = Calendar.autoupdatingCurrent.minimumDaysInFirstWeek
        return ZStack(alignment: .leading) {
            Color.clear
            ForEach(ticks, id: \.self) { index in
                let number = days[index].weekNumber(firstWeekday: workspace.firstWeekday, minimumDays: minimum)
                Text((ru ? "Н" : "W") + String(number)).font(.system(size: 10)).foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("timeline-week-" + days[index].value)
                    .offset(x: CGFloat(index) * step + 4, y: stackedWeeks ? (index == 0 ? -6 : 6) : 0)
            }
        }.clipped()
    }

    private func axis(_ days: [AccountDay], step: CGFloat) -> some View {
        let scale = view.scale
        let numbered = scale == .days && !navigation.timelineShowsWeekdays
        let pattern = switch scale {
        case .days: numbered ? "d" : "EEE d"
        case .weeks: "MMM d"
        case .months: "MMMM"
        case .years: "MMM yyyy"
        }
        let markers = scale.markerIndices(days, firstWeekday: workspace.firstWeekday)
        let full = DateFormatter()
        full.locale = locale
        full.calendar = Calendar(identifier: .gregorian)
        full.timeZone = .gmt
        full.dateStyle = .full
        // Separate a partial first week or month from the following tick at a close boundary.
        let stagger = scale != .days && markers.count > 1 && CGFloat(markers[1]) * step < 82
        return ZStack(alignment: .leading) {
            Color.clear
            ForEach(markers, id: \.self) { i in
                let day = days[i]
                let caption = full.string(from: day.utcMidnight)
                VStack(alignment: .leading, spacing: 0) {
                    if numbered {
                        if i == 0 || day.components.day == 1 {
                            Text(format(day, "MMM")).font(.system(size: 10)).foregroundStyle(.secondary)
                                .accessibilityIdentifier("timeline-month-" + day.value)
                        } else { Color.clear.frame(width: 1, height: 12) }
                    }
                    Text(format(day, pattern)).font(.system(size: 11, weight: day == timeline.today ? .bold : .regular))
                }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(caption)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("timeline-day-" + day.value)
                    .lineLimit(1).padding(.leading, 4)
                    .frame(width: scale == .days ? step : nil, height: scale == .days ? 34 : nil, alignment: .leading)
                    .contentShape(Rectangle()).help(caption)
                    .offset(x: CGFloat(i) * step, y: stagger ? (i == 0 ? -8 : 8) : 0)
            }
        }.clipped().accessibilityElement(children: .contain).accessibilityIdentifier("TimelineAxis")
    }

    private func tray(_ rows: [PersonalLists.Row]) -> some View {
        let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = rows.filter { query.isEmpty || ($0.record.title ?? "").localizedCaseInsensitiveContains(query) }
        let amount = matches.count == rows.count ? String(rows.count) : "\(matches.count)/\(rows.count)"
        return DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 5) {
                if !rows.isEmpty {
                    TextField(ru ? "Фильтр задач без даты" : "Filter unscheduled tasks", text: $filter)
                        .textFieldStyle(.roundedBorder).accessibilityIdentifier("TimelineArrangeFilter")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        if rows.isEmpty {
                            Text(ru ? "Нет задач без даты." : "No unscheduled tasks.")
                                .foregroundStyle(.secondary).accessibilityIdentifier("TimelineArrangeEmpty")
                        } else if matches.isEmpty {
                            Text(ru ? "Нет задач без даты, соответствующих фильтру." : "No unscheduled tasks match this filter.")
                                .foregroundStyle(.secondary).accessibilityIdentifier("TimelineArrangeNoMatches")
                        }
                        ForEach(matches) { row in
                            Button(row.record.title ?? "") { open(row) }.lineLimit(1)
                                .focusable(true, interactions: .edit).focused($trayFocus, equals: row.record.key)
                                .opacity(row.record.isClosed ? 0.6 : 1).accessibilityIdentifier("arrange-" + row.id)
                                .modifier(TimelineGesture(model: model, origin: .tray(row.record), owner: workspace, view: view) {
                                    placedFromTray = true
                                })
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } label: {
            Text((ru ? "Распределить задачи" : "Arrange tasks") + " (" + amount + ")").fontWeight(.medium)
        }.accessibilityIdentifier("TimelineArrange")
    }
}

/// A focusable SwiftUI Menu can show a ring and still ignore Space.
/// Keep the keyboard and mouse on the same native menu and responder.
struct TimelineSectionMenu: NSViewRepresentable {
    let model: MacAccount
    let order: PersonalListOrder
    let column: AccountRecord?
    let session: UUID
    let label: String
    let canRemove: Bool
    let ru: Bool
    @Environment(\.isEnabled) private var enabled

    final class Control: NSButton {
        var commands: [String: () -> Void] = [:]
        override var acceptsFirstResponder: Bool { isEnabled }
        override var canBecomeKeyView: Bool { isEnabled }

        @objc func openMenu() {
            guard isEnabled, let menu else { return }
            window?.makeFirstResponder(self)
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.maxY), in: self)
        }

        @objc func choose(_ item: NSMenuItem) {
            guard isEnabled, let id = item.identifier else { return }
            // Resign before SwiftUI replaces the heading control with the
            // disabled glyph. AppKit must not traverse a changing key loop.
            if window?.firstResponder === self { window?.makeFirstResponder(nil) }
            commands[id.rawValue]?()
        }

        override func keyDown(with event: NSEvent) {
            if [36, 49, 76, 125, 126].contains(event.keyCode),
               event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
                performClick(nil)
            } else { super.keyDown(with: event) }
        }
    }

    func makeNSView(context: Context) -> Control {
        let button = Control()
        button.target = button
        button.action = #selector(Control.openMenu)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: nil)
        return button
    }

    func updateNSView(_ button: Control, context: Context) {
        button.isEnabled = enabled
        button.setAccessibilityIdentifier("timeline-more-" + (column?.key.id ?? ""))
        button.setAccessibilityLabel((ru ? "Ещё" : "More") + " · " + label)
        let menu = NSMenu()
        button.commands.removeAll()
        func add(_ id: String, _ title: String, run: @escaping () -> Void) {
            let item = NSMenuItem(title: title, action: #selector(Control.choose(_:)), keyEquivalent: "")
            item.target = button
            item.identifier = .init(id)
            item.setAccessibilityIdentifier(id)
            button.commands[id] = run
            menu.addItem(item)
        }
        if let id = column?.key.id {
            add("SectionRename", ru ? "Переименовать" : "Rename") {
                model.editTimelineSection(order, session: session, editing: id)
            }
            add("SectionAbove", ru ? "Добавить секцию вверху" : "Add Section Above") {
                model.editTimelineSection(order, session: session, beside: id, after: false)
            }
        }
        add("SectionBelow", ru ? "Добавить секцию внизу" : "Add Section Below") {
            model.editTimelineSection(order, session: session, beside: column?.key.id)
        }
        if let column, canRemove {
            add("SectionDelete", ru ? "Удалить" : "Delete") {
                model.removeTimelineSection(column.key, session: session)
            }
        }
        button.menu = menu
    }
}
