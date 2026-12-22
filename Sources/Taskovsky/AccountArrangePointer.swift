import AppKit
import SwiftUI
import TaskovskySync

/// Coordinates never leave this calendar. A tray row supplies its own
/// record, and a drop inside another profile or outside the view is ignored.
@MainActor
final class AccountArrangePointer: ObservableObject {
    enum Surface: Hashable {
        case tray, grid, hours, band
        case timed(AccountDay), allDay(AccountDay)
    }
    struct Frames: PreferenceKey {
        static var defaultValue: [Surface: CGRect] { [:] }
        static func reduce(value: inout [Surface: CGRect], nextValue: () -> [Surface: CGRect]) {
            value.merge(nextValue(), uniquingKeysWith: { _, last in last })
        }
    }

    struct Drag {
        let move: AccountArrange.Move
        let date: AccountDay
        let mode: AccountTimeline
        let sourceZone: TimeZone
    }
    struct Guide {
        let target: AccountArrange.Target
        let rect: CGRect
    }
    var frames = [Surface: CGRect]()
    @Published private(set) var drag: Drag?
    @Published private(set) var guide: Guide?
    @Published private(set) var point = CGPoint.zero
    private var cancelled = false

    func cancel() {
        cancelled = true
        guide = nil
        drag = nil
    }

    func reset() {
        cancel()
        cancelled = false
    }

    private func destination(_ p: CGPoint, fromTray: Bool, hour: CGFloat, gutter: CGFloat) -> Guide? {
        if !fromTray {
            guard let tray = frames[.tray], tray.contains(p) else { return nil }
            return Guide(target: .tray, rect: CGRect(x: tray.minX + 4, y: tray.minY + 4,
                                                     width: max(1, tray.width - 8), height: 28))
        }
        guard var grid = frames[.grid] else { return nil }
        // A horizontally scrolled column can extend under the fixed hour labels.
        if frames[.hours] != nil {
            grid = grid.divided(atDistance: gutter, from: .minXEdge).remainder
        }
        guard grid.contains(p) else { return nil }
        for (key, rect) in frames where rect.contains(p) {
            switch key {
            case .allDay(let day):
                if let band = frames[.band], !band.contains(p) { continue }
                return Guide(target: .allDay(day), rect: rect.intersection(grid).intersection(frames[.band] ?? grid))
            case .timed(let day):
                guard let hours = frames[.hours], hours.contains(p),
                      case let .timed(_, minute)? = AccountArrange.Target.slot(day, y: p.y - rect.minY, hour: hour)
                else { continue }
                let row = CGRect(x: rect.minX + 2, y: rect.minY + CGFloat(minute) * hour / 60,
                                 width: max(1, rect.width - 4), height: hour / 2)
                return Guide(target: .timed(day, minute: minute), rect: row.intersection(hours).intersection(grid))
            default: continue
            }
        }
        return nil
    }

    func update(_ location: CGPoint, task: AccountRecord, fromTray: Bool, view: AccountWeekView) {
        guard !cancelled, view.arrange.visible, view.selected == nil else { return }
        if drag == nil {
            guard let move = try? AccountArrange.Move(task, in: view.workspace, fromTray: fromTray) else { return }
            drag = Drag(move: move, date: view.date, mode: view.timeline, sourceZone: view.clock.zone)
        }
        guard let drag, task.key == drag.move.task.key, view.workspace.session == drag.move.session,
              view.date == drag.date, view.timeline == drag.mode, view.clock.zone == drag.sourceZone else { cancel(); return }
        point = location
        guide = destination(location, fromTray: drag.move.fromTray, hour: view.hour, gutter: view.gutter)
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
    func dragTask(_ task: AccountRecord, fromTray: Bool) -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .named("AccountArrange"))
            .updating($tracking) { _, flag, _ in flag = true }
            .onChanged { value in
                pointer.update(value.location, task: task, fromTray: fromTray, view: self)
            }
            .onEnded { value in
                defer { pointer.reset() }
                guard pointer.drag != nil else { return }
                pointer.update(value.location, task: task, fromTray: fromTray, view: self)
                guard let drag = pointer.drag, let guide = pointer.guide else { return }
                dropTask(drag.move, guide.target)
            }
    }

    @ViewBuilder func arrangeGuide(size: CGSize) -> some View {
        if let drag = pointer.drag {
            let guide = pointer.guide
            if let rect = guide?.rect, !rect.isEmpty, !rect.isNull {
                RoundedRectangle(cornerRadius: 4).fill(Color.accentColor.opacity(0.18))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.accentColor))
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
            }
            VStack(alignment: .leading, spacing: 3) {
                if let target = guide?.target {
                    Group {
                        switch target {
                        case .tray: Text(ru ? "Снять дату" : "Clear date")
                        case .allDay(let day): Text(TaskDateText.day(day, ru: ru, year: false))
                        case .timed(let day, let minute):
                            Text(TaskDateText.day(day, ru: ru, year: false) + " · " +
                                 TaskDateText.time(minute * 60, ru: ru))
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
            .accessibilityIdentifier("CalendarArrangePreview")
        }
    }
}
