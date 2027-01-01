import AppKit
import SwiftUI
import XCTest
@testable import TaskovskyVisualQA

final class DashboardTests: XCTestCase {
    @MainActor func testAccessStatesFitAndRender() async throws {
        _ = NSApplication.shared
        let settings = ProcessInfo.processInfo.environment
        let icon = settings["VISUAL_QA_ICON"].flatMap(NSImage.init(contentsOfFile:))
        for allowed in [false, true] {
            let host = NSHostingView(rootView: Dashboard(allowed: allowed, icon: icon)
                .environment(\.colorScheme, allowed ? .dark : .light))
            let size = host.fittingSize
            XCTAssertEqual(size.width, 508, accuracy: 0.1)
            XCTAssertTrue((320...560).contains(size.height))
            host.frame = CGRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.close() }
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let bytes = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            XCTAssertGreaterThan(bytes.count, 3000)
            if let dir = settings["VISUAL_QA_RENDER"] {
                let name = allowed ? "allowed.png" : "permission.png"
                try bytes.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name), options: .withoutOverwriting)
            }
        }
    }
}
