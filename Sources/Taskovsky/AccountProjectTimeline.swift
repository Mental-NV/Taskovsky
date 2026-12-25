import SwiftUI
import TaskovskySync

extension PersonalProjectTimeline.Scale {
    func dayWidth(available: CGFloat) -> CGFloat {
        switch self { case .days: max(48, available / 12); case .weeks: 23; case .months: 12; case .years: 4 }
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
    @ObservedObject var model: MacAccount
    let workspace: AccountWorkspace
    let navigation: AccountNavigation
    let timeline: PersonalProjectTimeline
    let showDetail: () -> Void
    @Environment(\.locale) private var locale
    @State private var offset: CGPoint = .zero
    @State private var expanded = true
    @State private var filter = ""
    @State private var picker = false
    @State private var reset = false
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var view: PersonalProjectTimeline.Viewport { navigation.projectViewport(timeline) }
    private var anchor: AccountDay { view.anchor ?? timeline.today }
    private var labelWidth: CGFloat { 160 }
    private var paper: Color { Color(nsColor: .textBackgroundColor) }

    var body: some View {
        let page = timeline.page(view, includingCompleted: navigation.showsCompleted)
        GeometryReader { size in
            let beside = size.size.width >= 800 && expanded && !page.unscheduled.isEmpty
            let available = max(1, size.size.width - labelWidth - (beside ? 212 : 0))
            let step = view.scale.dayWidth(available: available)
            let first = min(page.days.count - 1, max(0, Int(offset.x / step)))
            let last = min(page.days.count - 1, max(first, Int((offset.x + available - 1) / step)))
            VStack(alignment: .leading, spacing: 6) {
                toolbar(page.days[first], through: page.days[last])
                HStack(alignment: .top, spacing: 8) {
                    grid(page, step: step)
                    if beside { tray(page.unscheduled).frame(width: 204) }
                }.frame(maxHeight: .infinity)
                if !beside && !page.unscheduled.isEmpty {
                    tray(page.unscheduled).frame(maxHeight: expanded ? min(150, size.size.height * 0.45) : 26)
                }
            }.frame(width: size.size.width, height: size.size.height, alignment: .topLeading)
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
            Picker(ru ? "Масштаб" : "Scale", selection: Binding(get: { view.scale }, set: { jump(first, scale: $0) })) {
                Text(ru ? "Дни" : "Days").tag(Scale.days)
                Text(ru ? "Недели" : "Weeks").tag(Scale.weeks)
                Text(ru ? "Месяцы" : "Months").tag(Scale.months)
                Text(ru ? "Годы" : "Years").tag(Scale.years)
            }.labelsHidden().fixedSize().accessibilityIdentifier("TimelineScale")
            stepButton(first, forward: false)
            Button(ru ? "Сегодня" : "Today") { jump(AccountClock(zone: .current).local(model.localNow()).day) }
                .accessibilityIdentifier("TimelineToday")
            stepButton(first, forward: true)
        }
        let range = Button {
            picker = true
        } label: {
            Text(format(first, ru ? "d MMM" : "MMM d") + " – " + format(last, ru ? "d MMM yyyy" : "MMM d, yyyy"))
                .lineLimit(1).fixedSize()
        }
        .buttonStyle(.plain).help(ru ? "Перейти к дате" : "Go to a date").accessibilityIdentifier("TimelineRange")
        .popover(isPresented: $picker) {
            AccountDatePicker(initial: first, firstWeekday: workspace.firstWeekday, label: ru ? "Дата" : "Date") { day in
                picker = false
                jump(day)
            }
            .accessibilityIdentifier("TimelineDatePicker").onExitCommand { picker = false }
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { controls; range }.fixedSize()
            VStack(alignment: .leading, spacing: 4) { controls; range }
        }.disabled(!model.canChangeLists)
    }

    private func stepButton(_ first: AccountDay, forward: Bool) -> some View {
        let target = first.adding(days: forward ? view.scale.page : -view.scale.page)
        return Button { if let target { jump(target) } } label: {
            Image(systemName: forward ? "chevron.right" : "chevron.left")
        }.disabled(target == nil)
        .accessibilityIdentifier(forward ? "TimelineNext" : "TimelinePrevious")
        .accessibilityLabel(forward ? (ru ? "Следующая страница" : "Next page") : (ru ? "Предыдущая страница" : "Previous page"))
    }

    private func grid(_ page: PersonalProjectTimeline.Page, step: CGFloat) -> some View {
        let width = CGFloat(page.days.count) * step
        return ScrollView([.horizontal, .vertical]) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    paper.frame(width: labelWidth).offset(x: offset.x).zIndex(1)
                    axis(page.days, step: step).frame(width: width, height: 34)
                }.frame(height: 34).background(paper).offset(y: offset.y).zIndex(2)
                ForEach(page.scheduled) { block in
                    HStack(spacing: 0) {
                        Button { open(block.row) } label: {
                            title(block.row).padding(.horizontal, 8)
                                .frame(width: labelWidth, height: 34, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).background(paper).offset(x: offset.x).zIndex(1)
                        .accessibilityIdentifier("timeline-label-" + block.id)
                        Button { open(block.row) } label: {
                            title(block.row).padding(.horizontal, 5)
                                .frame(width: max(12, CGFloat(block.length) * step - 4), height: 24, alignment: .leading)
                                .background(Color(hex: timeline.color).opacity(0.48), in: RoundedRectangle(cornerRadius: 5))
                        }
                        .buttonStyle(.plain).accessibilityIdentifier("timeline-task-" + block.id)
                        .offset(x: CGFloat(block.start) * step + 2)
                        .frame(width: width, height: 34, alignment: .leading)
                    }
                    .overlay(alignment: .bottom) { Divider() }
                }
                if page.scheduled.isEmpty { Color.clear.frame(height: 100).accessibilityIdentifier("TimelineEmptyDates") }
            }
            .frame(width: labelWidth + width, alignment: .leading)
            .onGeometryChange(for: CGPoint.self) { $0.frame(in: .named("ProjectTimeline")).origin } action: {
                offset = CGPoint(x: max(0, -$0.x), y: max(0, -$0.y))
            }
        }
        .coordinateSpace(name: "ProjectTimeline")
        .id(anchor.value + view.scale.rawValue + String(reset))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private func title(_ row: PersonalLists.Row) -> some View {
        Text(row.record.title ?? "").font(.system(size: 14)).lineLimit(1)
            .strikethrough(row.record.isClosed && navigation.listDisplay.strikeClosed)
            .foregroundStyle(model.selection == row.record.key ? Color.accentColor : Color.primary)
            .help(row.record.title ?? "")
    }

    private func axis(_ days: [AccountDay], step: CGFloat) -> some View {
        let scale = view.scale
        let pattern = switch scale {
        case .days: "EEE d"
        case .weeks: "MMM d"
        case .months: "MMMM"
        case .years: "MMM yyyy"
        }
        let markers = days.indices.filter { i in
            i == 0 || scale == .days || (scale == .weeks ? days[i].weekday == workspace.firstWeekday : days[i].components.day == 1)
        }
        // Separate a partial first week or month from the following tick at a close boundary.
        let stagger = scale != .days && markers.count > 1 && CGFloat(markers[1]) * step < 82
        return ZStack(alignment: .leading) {
            Color.clear
            ForEach(markers, id: \.self) { i in
                let day = days[i]
                Text(format(day, pattern)).font(.system(size: 11, weight: day == timeline.today ? .bold : .regular))
                    .lineLimit(1).padding(.leading, 4)
                    .offset(x: CGFloat(i) * step, y: stagger ? (i == 0 ? -8 : 8) : 0)
                    .help(day.value).accessibilityIdentifier("timeline-day-" + day.value)
            }
        }.clipped().accessibilityIdentifier("TimelineAxis")
    }

    private func tray(_ rows: [PersonalLists.Row]) -> some View {
        let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = rows.filter { query.isEmpty || ($0.record.title ?? "").localizedCaseInsensitiveContains(query) }
        let amount = matches.count == rows.count ? String(rows.count) : "\(matches.count)/\(rows.count)"
        return DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 5) {
                TextField(ru ? "Фильтр задач без даты" : "Filter unscheduled tasks", text: $filter)
                    .textFieldStyle(.roundedBorder).accessibilityIdentifier("TimelineArrangeFilter")
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        if matches.isEmpty {
                            Text(ru ? "Нет задач без даты, соответствующих фильтру." : "No unscheduled tasks match this filter.")
                                .foregroundStyle(.secondary).accessibilityIdentifier("TimelineArrangeNoMatches")
                        }
                        ForEach(matches) { row in
                            Button(row.record.title ?? "") { open(row) }.lineLimit(1)
                                .opacity(row.record.isClosed ? 0.6 : 1).accessibilityIdentifier("arrange-" + row.id)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } label: {
            Text((ru ? "Распределить задачи" : "Arrange tasks") + " (" + amount + ")").fontWeight(.medium)
        }.accessibilityIdentifier("TimelineArrange")
    }
}
