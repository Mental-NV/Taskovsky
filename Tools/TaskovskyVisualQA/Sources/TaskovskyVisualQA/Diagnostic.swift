import AppKit
import ScreenCaptureKit

struct Diagnostic: Encodable {
    let dimensions: Dimensions
    let buttonFrames: [CGRect]
    let hashes: [String]
    let shiftPoints: Int
    let fixture = "Synthetic window only"
}

@MainActor
enum DiagnosticRun {
    static func run(scale: Int? = nil) async throws -> (URL, Diagnostic) {
        let size = CGSize(width: 360, height: 176)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.title = "Taskovsky Visual QA test"
        window.isOpaque = true
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.backgroundColor = NSColor(srgbRed: 0.10, green: 0.21, blue: 0.45, alpha: 1)
        window.appearance = NSAppearance(named: .aqua)
        let label = NSTextField(labelWithString: "Taskovsky Visual QA")
        label.textColor = .white
        label.font = .systemFont(ofSize: 19, weight: .semibold)
        label.frame = CGRect(x: 28, y: 106, width: 300, height: 28)
        let button = NSButton(title: "Check alignment", target: nil, action: nil)
        button.bezelStyle = .rounded
        button.frame = CGRect(x: 24, y: 31, width: 162, height: 38)
        button.focusRingType = .none
        window.contentView?.addSubview(label)
        window.contentView?.addSubview(button)
        if let scale {
            guard let display = NSScreen.screens.first(where: { $0.backingScaleFactor == CGFloat(scale) }) else {
                throw QAError("No screen is connected at the requested native scale.")
            }
            let area = display.visibleFrame
            window.setFrameOrigin(CGPoint(x: floor(area.midX - size.width / 2), y: floor(area.midY - size.height / 2)))
        } else { window.center() }
        window.orderFrontRegardless()
        defer { window.close() }
        let dimensions = try Dimensions("360x176@\(scale ?? Int(window.backingScaleFactor))")
        var frames = [Frame]()
        var bounds = [CGRect]()
        for offset in [0, 12] {
            button.setFrameOrigin(CGPoint(x: 24 + offset, y: 31))
            window.display()
            try await Task.sleep(for: .milliseconds(200))
            let own = try await SCShareableContent.currentProcess
            guard let source = own.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else {
                throw QAError("The private test window is unavailable.")
            }
            let filter = SCContentFilter(desktopIndependentWindow: source)
            try dimensions.check(source.frame, scale: CGFloat(filter.pointPixelScale))
            frames.append(try await Capture.frame(filter: filter, dimensions: dimensions))
            bounds.append(button.frame)
        }
        let shift = Int(bounds[1].minX - bounds[0].minX)
        guard shift > 2, frames[0].digest != frames[1].digest else {
            throw QAError("The test button moved but the images did not reflect it.")
        }
        let info = Diagnostic(dimensions: dimensions, buttonFrames: bounds, hashes: frames.map(\.digest), shiftPoints: shift)
        return (try EvidenceStore.save(frames, metadata: info), info)
    }
}
