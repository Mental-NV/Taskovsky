import AppKit
import SwiftUI
import TaskovskySync

/// One in-window gesture. Never put account data on a drag pasteboard.
@MainActor @Observable
final class AccountTimelineDrop: AccountDragScroller {
    struct Grid: Equatable {
        let frame: CGRect
        let offset: CGPoint
        let step: CGFloat
        let days: [AccountDay]
        let rows: Int
        var header: CGFloat = 34
        var headings: Set<Int> = []
        static let lane: CGFloat = 160
        static let row: CGFloat = 34

        func target(at point: CGPoint) -> Target? {
            let x = point.x - frame.minX - Self.lane
            let y = point.y - frame.minY
            guard frame.contains(point), x >= 0, step > 0 else { return nil }
            let column = Int(floor((x + offset.x) / step))
            guard days.indices.contains(column) else { return nil }
            let contentY = y + offset.y
            let top: CGFloat
            if y < header {
                top = 0
            } else if rows == 0 {
                guard contentY < header + 100 else { return nil }
                top = header - offset.y
            } else {
                let index = Int(floor((contentY - header) / Self.row))
                guard index >= 0, index < rows, !headings.contains(index) else { return nil }
                top = header + CGFloat(index) * Self.row - offset.y
            }
            func shift(_ position: CGFloat, _ length: CGFloat, _ zone: CGFloat, _ limit: CGFloat) -> CGFloat {
                let delta = max(0, position - (length - zone)) - max(0, zone - position)
                return min(1, max(-1, delta / zone)) * limit
            }
            let edge = CGSize(width: shift(x, frame.width - Self.lane, 28, max(4, step / 6)),
                              height: shift(y, frame.height, 20, 12))
            return Target(day: days[column], left: CGFloat(column) * step - offset.x, top: top,
                          pointer: CGPoint(x: x, y: y), edge: edge)
        }
    }

    struct Target: Equatable {
        let day: AccountDay
        let left: CGFloat
        let top: CGFloat
        let pointer: CGPoint
        let edge: CGSize
    }

    @ObservationIgnored weak var scroll: NSScrollView?
    @ObservationIgnored private var grid: Grid?
    @ObservationIgnored private var point: CGPoint?
    @ObservationIgnored private var viewport: PersonalProjectTimeline.Viewport?
    private(set) var source: PersonalProjectTimeline.Placement?
    private(set) var preview: Target?

    func measure(_ grid: Grid) {
        self.grid = grid
        if let point { update(point) }
    }

    func begin(_ task: AccountRecord, owner: AccountWorkspace, view: PersonalProjectTimeline.Viewport, in model: MacAccount) {
        guard model.canChangeLists, !model.hasTaskDraft, !model.savingDetail,
              let current = model.workspace, let nav = model.navigation, nav.isProject,
              nav.project == task.projectID, let timeline = model.lists?.timelines[nav.project],
              nav.projectViewport(timeline) == view, let placement = PersonalProjectTimeline.Placement(task, in: owner),
              placement.isCurrent(in: current) else { return }
        model.cancelTaskDrag()
        source = placement
        viewport = view
    }

    func update(_ point: CGPoint) {
        guard source != nil else { return }
        self.point = point
        preview = grid?.target(at: point)
    }

    func release(at point: CGPoint, in model: MacAccount, placed: @escaping () -> Void) {
        defer { cancel() }
        update(point)
        guard let source, let viewport, let preview else { return }
        model.placeOnTimeline(source, on: preview.day, viewport: viewport, placed: placed)
    }

    func cancel() {
        source = nil
        point = nil
        preview = nil
        viewport = nil
    }
}

struct TimelineTrayGesture: ViewModifier {
    let model: MacAccount
    let task: AccountRecord
    let owner: AccountWorkspace
    let view: PersonalProjectTimeline.Viewport
    let placed: () -> Void
    @GestureState private var tracking = false
    @State private var started = false
    private var drop: AccountTimelineDrop { model.timelineDrop }

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 5, coordinateSpace: .named("TimelinePanel"))
                .updating($tracking) { _, active, _ in active = true }
                .onChanged { value in
                    // Once Escape has cancelled, ignore movement until mouse up.
                    if !started {
                        started = true
                        drop.begin(task, owner: owner, view: view, in: model)
                    }
                    drop.update(value.location)
                }
                .onEnded { value in
                    drop.release(at: value.location, in: model, placed: placed)
                    started = false
                }
        )
        .onChange(of: tracking) { _, active in
            if !active && started { drop.cancel(); started = false }
        }
        .onDisappear { if started { drop.cancel() } }
    }
}
