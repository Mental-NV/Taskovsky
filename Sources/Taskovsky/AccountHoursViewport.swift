import AppKit
import SwiftUI

/// The timeline has its own vertical viewport inside the horizontal day
/// scroller. Use only its clip view for restoration and stationary edge drags.
struct AccountHoursViewport: NSViewRepresentable {
    let pointer: AccountArrangePointer
    let initial: Double
    let save: (Double) -> Void

    func makeNSView(context: Context) -> Observer { Observer() }
    func updateNSView(_ view: Observer, context: Context) { view.attach(self) }
    static func dismantleNSView(_ view: Observer, coordinator: ()) { view.disconnect() }

    final class Observer: NSView {
        private var value: AccountHoursViewport?
        private weak var clip: NSClipView?
        private var waiting: Task<Void, Never>?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            disconnect()
            if let value { attach(value) }
        }

        func disconnect() {
            waiting?.cancel()
            NotificationCenter.default.removeObserver(self)
            if let pointer = value?.pointer, clip === pointer.scroll?.contentView { pointer.scroll = nil }
            clip = nil
        }

        func attach(_ next: AccountHoursViewport) {
            value = next
            guard window != nil, clip == nil else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.clip == nil, self.window != nil, let value = self.value,
                      let scroll = self.enclosingScrollView else { return }
                let clip = scroll.contentView
                self.clip = clip
                value.pointer.scroll = scroll
                let maxY = max(0, (scroll.documentView?.bounds.height ?? 0) - clip.bounds.height)
                clip.scroll(to: CGPoint(x: 0, y: min(maxY, max(0, value.initial))))
                scroll.reflectScrolledClipView(clip)
                clip.postsBoundsChangedNotifications = true
                NotificationCenter.default.addObserver(self, selector: #selector(self.scrolled),
                    name: NSView.boundsDidChangeNotification, object: clip)
            }
        }

        @objc private func scrolled() {
            guard let clip, let value, window != nil else { return }
            let y = max(0, clip.bounds.minY)
            waiting?.cancel()
            waiting = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(90))
                guard !Task.isCancelled, self?.clip === clip else { return }
                value.save(y)
            }
        }
    }
}
