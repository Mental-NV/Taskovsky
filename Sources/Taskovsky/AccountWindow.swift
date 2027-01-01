import AppKit
import SwiftUI

/// AppKit frames use a bottom-left origin and include the native title bar.
/// Keep the last ordinary frame independent of full screen and zoom.
struct AccountWindow: NSViewRepresentable {
    let model: MacAccount
    let session: UUID
    let initial: CGRect?

    static func fitted(_ saved: CGRect, screens: [CGRect], fallback: CGRect,
                       minimum: CGSize = CGSize(width: 400, height: 400)) -> CGRect? {
        guard saved.width >= minimum.width, saved.height >= minimum.height, saved.origin.x.isFinite, saved.origin.y.isFinite,
              saved.width.isFinite, saved.height.isFinite else { return nil }
        func area(_ screen: CGRect) -> CGFloat {
            let visible = saved.intersection(screen)
            return visible.isNull ? 0 : visible.width * visible.height
        }
        let best = screens.max { area($0) < area($1) }
        let screen = best.flatMap { area($0) > 0 ? $0 : nil } ?? fallback
        guard screen.width >= minimum.width, screen.height >= minimum.height else { return nil }
        let width = min(saved.width, screen.width)
        let height = min(saved.height, screen.height)
        return CGRect(x: min(max(screen.minX, saved.minX), screen.maxX - width),
                      y: min(max(screen.minY, saved.minY), screen.maxY - height), width: width, height: height)
    }

    func makeNSView(context: Context) -> Observer {
        let observer = Observer()
        observer.initial = initial
        observer.remember = { [weak model] in model?.rememberWindow($0, session: session) }
        return observer
    }

    func updateNSView(_ view: Observer, context: Context) {}
    static func dismantleNSView(_ view: Observer, coordinator: ()) { view.stop() }

    final class Observer: NSView {
        var initial: CGRect?
        var remember: ((CGRect) -> Void)?
        private var changingSpace = false
        private var scheduled = false
        private var attached = false

        func stop() {
            NotificationCenter.default.removeObserver(self)
            attached = false
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard let window, window.styleMask.contains(.titled) else { return }
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window, self.window === window, !self.attached else { return }
                self.attached = true
                if let initial = self.initial, let screen = window.screen ?? NSScreen.main,
                   !window.styleMask.contains(.fullScreen),
                   let bounds = AccountWindow.fitted(initial, screens: NSScreen.screens.map(\.visibleFrame),
                                                     fallback: screen.visibleFrame) {
                    window.setFrame(bounds, display: true)
                }
                for name in [NSWindow.didEndLiveResizeNotification, NSWindow.didResizeNotification,
                             NSWindow.didMoveNotification, NSWindow.didChangeScreenNotification,
                             NSWindow.willEnterFullScreenNotification, NSWindow.didExitFullScreenNotification] {
                    NotificationCenter.default.addObserver(self, selector: #selector(self.changed(_:)), name: name, object: window)
                }
                self.scheduleSave()
            }
        }

        @objc private func changed(_ event: Notification) {
            if event.name == NSWindow.willEnterFullScreenNotification { changingSpace = true }
            if event.name == NSWindow.didExitFullScreenNotification { changingSpace = false }
            scheduleSave()
        }

        private func scheduleSave() {
            guard !scheduled else { return }
            scheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.scheduled = false
                guard self.attached, !self.changingSpace, let window = self.window,
                      !window.inLiveResize, !window.styleMask.contains(.fullScreen), !window.isZoomed,
                      !window.isMiniaturized, window.frame.width >= 400, window.frame.height >= 400 else { return }
                self.remember?(window.frame)
            }
        }
    }
}
