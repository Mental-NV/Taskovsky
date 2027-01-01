import AppKit
import SwiftUI
import TaskovskySync

/// Calendar-local gestures never transfer a record through the pasteboard.
/// The grid owns the drag even when paging removes the original card.
@MainActor
final class AccountArrangePointer: ObservableObject {
    enum Surface: Hashable {
        case tray, grid, hours, band
        case timed(AccountDay), allDay(AccountDay)
        case source(RecordKey, AccountDay?, Bool, Int?)
    }
    struct Frames: PreferenceKey {
        static var defaultValue: [Surface: CGRect] { [:] }
        static func reduce(value: inout [Surface: CGRect], nextValue: () -> [Surface: CGRect]) {
            value.merge(nextValue(), uniquingKeysWith: { _, last in last })
        }
    }

    struct Drag: Identifiable {
        let id = UUID()
        let move: AccountArrange.Move
        let mode: AccountTimeline
        let clock: AccountClock
        let gripY: CGFloat
        let gripDays: Int
        let lane: CGRect?
    }
    struct Guide: Equatable {
        let target: AccountArrange.Target
        let rect: CGRect
    }
    var frames = [Surface: CGRect]()
    weak var scroll: NSScrollView?
    @Published private(set) var drag: Drag?
    @Published private(set) var guide: Guide?
    @Published private(set) var point = CGPoint.zero
    private var cancelled = false
    private var page: AccountDay?
    private var vertical = 0, horizontal = 0
    private var nextScroll = 0.0, nextPage = 0.0

    func cancel() {
        cancelled = true
        guide = nil
        drag = nil
        horizontal = 0
        vertical = 0
    }

    func reset() {
        cancel()
        cancelled = false
    }

    func dateChanged(_ value: AccountDay) {
        if drag != nil && value != page { cancel() }
    }

    private func viewport(gutter: CGFloat) -> CGRect {
        guard let grid = frames[.grid] else { return .null }
        let pinned = AccountWeekView.pinnedGutter(gutter, in: grid.width)
        return frames[.hours] == nil ? grid : grid.divided(atDistance: pinned, from: .minXEdge).remainder
    }

    private func source(at start: CGPoint, view: AccountWeekView) -> Drag? {
        guard viewport(gutter: view.gutter).contains(start) else { return nil }
        for (surface, rect) in frames where rect.contains(start) {
            guard case let .source(key, _, timed, index) = surface,
                  let root = view.workspace.state.records[key] else { continue }
            let task: AccountRecord
            if let index {
                guard let occurrence = root.eventOccurrence(index) else { continue }
                task = occurrence
            } else { task = root }
            guard let old = task.schedule(clock: view.clock) else { continue }
            if timed && frames[.hours]?.contains(start) != true { continue }
            if !timed, let band = frames[.band], !band.contains(start) { continue }
            let resize = timed ? start.y >= rect.maxY - 5 : start.x >= rect.maxX - 5
            guard let move = try? AccountArrange.Move(task, in: view.workspace, fromTray: false, resize: resize)
            else { return nil }
            let delta = timed && !resize ? max(0, start.y - rect.minY) : 0
            var lane: CGRect?
            var days = 0
            for (key, column) in frames where column.contains(start) {
                let day: AccountDay
                switch key {
                case .timed(let value) where timed:
                    day = value
                    if resize && column.width > 0 {
                        lane = CGRect(x: (rect.minX - column.minX) / column.width, y: 0,
                                      width: rect.width / column.width, height: 0)
                    }
                case .allDay(let value) where !timed: day = value
                default: continue
                }
                if !resize { days = max(0, old.start.day.days(until: day)) }
                break
            }
            return Drag(move: move, mode: view.timeline, clock: view.clock, gripY: delta, gripDays: days, lane: lane)
        }
        return nil
    }

    private func destination(_ p: CGPoint, drag: Drag, hour: CGFloat, gutter: CGFloat) -> Guide? {
        if drag.move.task.key.kind == "task", !drag.move.fromTray, !drag.move.resize,
           let tray = frames[.tray], tray.contains(p) {
            return Guide(target: .tray, rect: CGRect(x: tray.minX + 4, y: tray.minY + 4,
                                                     width: max(1, tray.width - 8), height: 28))
        }
        let grid = viewport(gutter: gutter)
        guard grid.contains(p) else { return nil }
        for (key, rect) in frames where rect.contains(p) {
            switch key {
            case .allDay(let day):
                if let band = frames[.band], !band.contains(p) { continue }
                guard let target = day.adding(days: -drag.gripDays) else { return nil }
                let keep = drag.mode.mode == .month || drag.mode.mode == .multiWeek
                return Guide(target: keep ? .calendarDay(target) : .allDay(target),
                             rect: rect.intersection(grid).intersection(frames[.band] ?? grid))
            case .timed(let day):
                guard let hours = frames[.hours], hours.contains(p), let target = day.adding(days: -drag.gripDays),
                      case let .timed(_, minute)? = AccountArrange.Target.slot(
                        target, y: max(0, p.y - rect.minY - drag.gripY), hour: hour, resize: drag.move.resize)
                else { continue }
                let schedule = drag.move.task.schedule(clock: drag.clock)
                let relative = Double(minute) - Double(drag.gripDays * 1440)
                let first: Double
                let length: Double
                if drag.move.resize, let schedule {
                    first = Double(day.days(until: schedule.start.day) * 1440) + Double(schedule.start.second) / 60
                    length = relative - first
                } else {
                    first = relative
                    length = schedule.map { Double($0.start.seconds(until: $0.due ?? $0.start)) / 60 } ?? 0
                }
                let top = max(0, first * hour / 60)
                let bottom = max(top + 18, (first + length) * hour / 60)
                let offset = drag.lane.map { $0.minX * rect.width } ?? 2
                let width = drag.lane.map { $0.width * rect.width } ?? (rect.width - 5)
                let row = CGRect(x: rect.minX + offset, y: rect.minY + top, width: max(1, width), height: bottom - top)
                return Guide(target: .timed(target, minute: minute), rect: row.intersection(hours).intersection(grid))
            default: continue
            }
        }
        return nil
    }

    func update(_ value: DragGesture.Value, trayTask: AccountRecord?, view: AccountWeekView) {
        guard !cancelled, view.selected == nil else { return }
        if drag == nil {
            if let task = trayTask, view.arrange.visible,
               let move = try? AccountArrange.Move(task, in: view.workspace, fromTray: true) {
                drag = Drag(move: move, mode: view.timeline, clock: view.clock, gripY: 0, gripDays: 0, lane: nil)
            } else if trayTask == nil {
                drag = source(at: value.startLocation, view: view)
            }
            guard drag != nil else { cancel(); return }
            page = view.date
        }
        guard let drag, view.workspace.session == drag.move.session,
              view.timeline == drag.mode, view.clock.zone == drag.clock.zone else { cancel(); return }
        point = value.location
        refresh(drag, hour: view.hour, gutter: view.gutter)
    }

    private func refresh(_ drag: Drag, hour: CGFloat, gutter: CGFloat) {
        let next = destination(point, drag: drag, hour: hour, gutter: gutter)
        if guide != next { guide = next }
        let now = ProcessInfo.processInfo.systemUptime
        let grid = viewport(gutter: gutter)
        let inside = grid.contains(point) && guide != nil
        var across = 0, down = 0
        if inside {
            across = point.x < grid.minX + 10 ? -1 : point.x > grid.maxX - 10 ? 1 : 0
            if let hours = frames[.hours], hours.contains(point) {
                down = point.y < hours.minY + 24 ? -1 : point.y > hours.maxY - 24 ? 1 : 0
            }
        }
        if across != horizontal { horizontal = across; nextPage = now + 0.75 }
        if down != vertical { vertical = down; nextScroll = now + 0.25 }
    }

    func tick(_ id: UUID, view: AccountWeekView) {
        guard let drag, drag.id == id, let page else { return }
        let now = ProcessInfo.processInfo.systemUptime
        refresh(drag, hour: view.hour, gutter: view.gutter)
        if vertical != 0, now >= nextScroll, let scroll {
            let clip = scroll.contentView
            let end = max(0, 24 * view.hour - clip.bounds.height)
            let y = min(end, max(0, clip.bounds.minY + CGFloat(14 * vertical)))
            clip.scroll(to: CGPoint(x: 0, y: y))
            scroll.reflectScrolledClipView(clip)
            nextScroll = now + 0.1
        }
        if horizontal != 0, now >= nextPage {
            nextPage = now + 0.75
            if let next = horizontal > 0 ? drag.mode.next(page) : drag.mode.previous(page) {
                self.page = next
                view.select(next)
            }
        }
    }
}

extension View {
    @ViewBuilder func arrangeSurface(_ key: AccountArrangePointer.Surface, active: Bool) -> some View {
        if active {
            background(GeometryReader { proxy in
                Color.clear.preference(key: AccountArrangePointer.Frames.self,
                                       value: [key: proxy.frame(in: .named("AccountArrange"))])
            })
        } else { self }
    }
}

extension AccountWeekView {
    func dragTask(_ task: AccountRecord? = nil) -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .named("AccountArrange"))
            .updating($tracking) { _, flag, _ in flag = true }
            .onChanged { value in
                pointer.update(value, trayTask: task, view: self)
            }
            .onEnded { value in
                defer { pointer.reset() }
                guard pointer.drag != nil else { return }
                pointer.update(value, trayTask: task, view: self)
                guard let drag = pointer.drag, let guide = pointer.guide else { return }
                dropTask(drag.move, guide.target)
            }
    }

    @ViewBuilder func arrangeGuide(size: CGSize) -> some View {
        if let drag = pointer.drag {
            ZStack(alignment: .topLeading) {
                if let guide = pointer.guide, !guide.rect.isEmpty, !guide.rect.isNull {
                    marker(drag, guide: guide)
                }
                if case .timed = pointer.guide?.target {
                    // The marker itself labels timed drops.
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        if let target = pointer.guide?.target {
                            Group {
                                switch target {
                                case .tray: Text(ru ? "Снять дату" : "Clear date")
                                case .allDay(let day), .calendarDay(let day): Text(TaskDateText.day(day, ru: ru, year: false))
                                case .timed: EmptyView()
                                }
                            }.font(.caption.bold()).foregroundStyle(Color.accentColor)
                        }
                        Text(verbatim: drag.move.task.title ?? "").lineLimit(1)
                    }
                    .padding(8).frame(width: min(190, size.width), alignment: .leading)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 7))
                    .shadow(radius: 4, y: 1)
                    .offset(x: max(0, min(size.width - 190, pointer.point.x + 12)),
                            y: max(0, min(size.height - 54, pointer.point.y - 58)))
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .accessibilityIdentifier("CalendarArrangePreview")
        }
    }

    private func marker(_ drag: AccountArrangePointer.Drag, guide: AccountArrangePointer.Guide) -> some View {
        let rect = guide.rect
        let minute: Int? = if case .timed(_, let minute) = guide.target { minute } else { nil }
        let placing = minute != nil && drag.move.fromTray
        let end = drag.move.resize && !arrange.visible
        let shape = RoundedRectangle(cornerRadius: placing ? 3 : 0)
        return shape.fill(Color.accentColor.opacity(placing ? 1 : 0.18))
            .overlay(shape.strokeBorder(Color.accentColor))
            .frame(width: rect.width, height: rect.height)
            .overlay(alignment: end ? .bottomTrailing : .topLeading) {
                if let minute, rect.width > 12 {
                    let time = TaskDateText.time(minute % 1440 * 60, ru: clockUses24Hours)
                    Text(verbatim: placing ? drag.move.task.title ?? "" : time)
                        .font(.system(size: 11)).lineLimit(1)
                        .foregroundStyle(placing ? Color.white : Color.primary)
                        .padding(.horizontal, 2).padding(.vertical, 1)
                        .background(end ? Color(nsColor: .windowBackgroundColor) : .clear, in: RoundedRectangle(cornerRadius: 3))
                        .padding(.horizontal, 2)
                }
            }
            .clipped()
            .overlay(alignment: .topLeading) {
                if let minute, placing {
                    Text(TaskDateText.time(minute % 1440 * 60, ru: clockUses24Hours))
                        .font(.system(size: 10, weight: .semibold)).fixedSize()
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(.background, in: RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.accentColor))
                        .offset(y: -17)
                }
            }
            .offset(x: rect.minX, y: rect.minY)
    }
}

/// A native cursor rectangle must not take the mouse-down from the grid.
struct AccountResizeCursor: NSViewRepresentable {
    let timed: Bool
    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ view: Handle, context: Context) {
        if view.timed != timed {
            view.timed = timed
            view.window?.invalidateCursorRects(for: view)
        }
    }
    final class Handle: NSView {
        var timed = false
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: timed ? .resizeUpDown : .resizeLeftRight)
        }
    }
}
