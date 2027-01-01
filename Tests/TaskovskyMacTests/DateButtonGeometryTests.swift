import AppKit
import ImageIO
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import Taskovsky
@testable import TaskovskySync

extension MacAccountTests {
    // EXIT-01 negative control. Move the real SwiftUI anchor, never a saved image.
    func testDateButtonDisplacement() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Requires current-process window capture") }
        let (_, model, _) = try await populatedAccount(dates: true)
        defer { if model.workspace != nil { model.signOut() } }
        let task = try XCTUnwrap(model.visibleRows.first { $0.id == "D-range" }?.record)
        model.selection = task.key
        let pending = model.workspace?.state.pending
        let size = CGSize(width: 480, height: 110)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.backgroundColor = .white
        window.isOpaque = true
        window.appearance = NSAppearance(named: .aqua)
        window.center()
        defer { window.close() }
        let content = try XCTUnwrap(window.contentView)
        let button = NSHostingView(rootView: AccountTaskDateButton(model: model, item: task)
            .environment(\.locale, Locale(identifier: "en_US")))
        content.addSubview(button)
        button.setFrameSize(button.fittingSize)
        window.orderFrontRegardless()

        var edges = [[CGFloat]]()
        var frames = [Data]()
        for x in [24, 36] {
            button.setFrameOrigin(CGPoint(x: x, y: 24))
            window.display()
            try await Task.sleep(for: .milliseconds(200))
            let rect = button.convert(button.bounds, to: content)
            XCTAssertTrue(content.bounds.contains(rect))
            XCTAssertGreaterThan(rect.width, 40)
            XCTAssertGreaterThan(rect.height, 20)
            edges.append([rect.minX, size.height - rect.maxY, rect.maxX, size.height - rect.minY])

            // Limit capture to this test window, including the original margins at native scale.
            let own = try await SCShareableContent.currentProcess
            let source = try XCTUnwrap(own.windows.first { $0.windowID == CGWindowID(window.windowNumber) })
            let filter = SCContentFilter(desktopIndependentWindow: source)
            XCTAssertEqual(source.frame.size, size)
            let config = SCStreamConfiguration()
            config.width = Int(size.width * window.backingScaleFactor)
            config.height = Int(size.height * window.backingScaleFactor)
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            config.colorSpaceName = CGColorSpace.sRGB
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            XCTAssertEqual(image.width, config.width)
            XCTAssertEqual(image.height, config.height)
            let png = NSMutableData()
            let writer = try XCTUnwrap(CGImageDestinationCreateWithData(png, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(writer, image, nil)
            XCTAssertTrue(CGImageDestinationFinalize(writer))
            frames.append(png as Data)
        }
        XCTAssertEqual(zip(edges[1], edges[0]).map(-), [12, 0, 12, 0])
        XCTAssertNotEqual(frames[0], frames[1])
        XCTAssertNil(model.taskDateEditor)
        XCTAssertEqual(model.selection, task.key)
        XCTAssertEqual(model.workspace?.state.records[task.key]?.payload, task.payload)
        XCTAssertEqual(model.workspace?.state.pending, pending)
        if let path = ProcessInfo.processInfo.environment["TASKOVSKY_ACCOUNT_CAPTURES"] {
            let folder = URL(filePath: path)
            for (i, name) in ["before", "after"].enumerated() {
                try frames[i].write(to: folder.appending(path: "date-shift-\(name).png"), options: .withoutOverwriting)
            }
            let control: [String: Any] = ["name": "DetailDate", "reference": edges[0], "candidate": edges[1],
                                         "scale": window.backingScaleFactor]
            try JSONSerialization.data(withJSONObject: control, options: .sortedKeys)
                .write(to: folder.appending(path: "date-shift.json"), options: .withoutOverwriting)
        }
        model.signOut()
        try await waitForIdle(model)
    }
}
