import AppKit
import ScreenCaptureKit

struct Inventory: Encodable {
    let target: Target
    let windows: [WindowInfo]
    let displays: [Display]
    struct Display: Encodable {
        let bounds: CGRect
        let scale: CGFloat
    }
}

struct Focus: Codable {
    let role: String
    let frame: CGRect?
    // Accessibility is optional. Never request it, read user text or
    // substitute window focus for a specific focused control.
    static func read(pid: pid_t) -> Focus? {
        guard AXIsProcessTrusted() else { return nil }
        func attribute(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
            var result: CFTypeRef?
            return AXUIElementCopyAttributeValue(node, key as CFString, &result) == .success ? result : nil
        }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        guard let item = attribute(app, kAXFocusedUIElementAttribute),
              CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
        let node = item as! AXUIElement
        guard let role = attribute(node, kAXRoleAttribute) as? String else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard let p = attribute(node, kAXPositionAttribute), let s = attribute(node, kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID(),
              AXValueGetValue(p as! AXValue, .cgPoint, &origin), AXValueGetValue(s as! AXValue, .cgSize, &size)
        else { return Focus(role: role, frame: nil) }
        return Focus(role: role, frame: CGRect(origin: origin, size: size))
    }
}

struct CaptureMetadata: Encodable {
    let target: Target
    let bundle, version, build, candidate, planSHA256, state, requestedLocale: String
    let run: Int
    let dimensions: Dimensions
    let windows: [WindowInfo]
    let focus: Focus?
    let started, finished: Date
    let captureStartUptime, captureEndUptime: TimeInterval
    let pixels: CGSize
    let sha256: String
    let system = ProcessInfo.processInfo.operatingSystemVersionString
    let timeZone = TimeZone.current.identifier
    let colorSpace = "sRGB"
    let reviewed = false
}

@MainActor
enum Capture {
    static func screen(_ id: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }
    }

    static func query(_ target: Target) async throws -> (SCShareableContent, Inventory) {
        guard CGPreflightScreenCaptureAccess() else { throw QAError.permission }
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let windows = content.windows.compactMap { w -> WindowInfo? in
            guard let app = w.owningApplication, app.bundleIdentifier == target.bundle, w.isOnScreen,
                  !w.frame.isEmpty else { return nil }
            return WindowInfo(id: w.windowID, pid: app.processID, frame: w.frame, layer: w.windowLayer)
        }
        let displays = content.displays.compactMap { display in
            screen(display.displayID).map { Inventory.Display(bounds: display.frame, scale: $0.backingScaleFactor) }
        }
        return (content, Inventory(target: target, windows: windows, displays: displays))
    }

    static func frame(filter: SCContentFilter, dimensions: Dimensions, rect: CGRect? = nil) async throws -> Frame {
        guard filter.pointPixelScale == Float(dimensions.scale) else {
            throw QAError("The capture source does not match the requested scale.")
        }
        let config = SCStreamConfiguration()
        config.width = Int(dimensions.pixels.width)
        config.height = Int(dimensions.pixels.height)
        if let rect { config.sourceRect = rect }
        config.colorSpaceName = CGColorSpace.sRGB
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.capturesAudio = false
        config.showsCursor = false
        config.includeChildWindows = false
        config.ignoreShadowsDisplay = true
        config.ignoreShadowsSingleWindow = true
        config.shouldBeOpaque = true
        let background = CGColor(gray: 1, alpha: 1)
        config.backgroundColor = background
        defer { withExtendedLifetime(background) {} }
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        return try Frame(image, expected: dimensions.pixels)
    }

    static func save(_ request: CaptureRequest) async throws -> URL {
        let (content, inventory) = try await query(request.target)
        guard let app = NSRunningApplication(processIdentifier: request.pid), app.isActive,
              app.bundleIdentifier == request.target.bundle, let path = app.bundleURL,
              let bundle = Bundle(url: path), bundle.bundleIdentifier == request.target.bundle,
              let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String else {
            throw QAError("Verify the selected app is active and has the expected bundle identifier.")
        }
        try request.target.validate(version: version, build: build)
        guard let main = inventory.windows.first(where: { $0.id == request.ids.first && $0.pid == request.pid }),
              let display = content.displays.first(where: { $0.frame.contains(main.frame) }),
              let screen = screen(display.displayID) else { throw QAError("Window is missing or spans displays.") }
        let scale = screen.backingScaleFactor
        let selected = try request.resolve(inventory.windows, scale: scale, display: display.frame)
        let windows = content.windows.filter { request.ids.contains($0.windowID) }
        guard windows.count == selected.count else { throw QAError("Window selection is ambiguous.") }
        let focus = Focus.read(pid: request.pid)
        let started = Date(), startTime = ProcessInfo.processInfo.systemUptime
        let image: Frame
        if windows.count == 1 {
            let filter = SCContentFilter(desktopIndependentWindow: windows[0])
            guard filter.contentRect.size == main.frame.size else { throw QAError("Window bounds changed.") }
            image = try await frame(filter: filter, dimensions: request.dimensions)
        } else {
            let filter = SCContentFilter(display: display, including: windows)
            filter.includeMenuBar = false
            let rect = main.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
            image = try await frame(filter: filter, dimensions: request.dimensions, rect: rect)
        }
        let finished = Date(), endTime = ProcessInfo.processInfo.systemUptime
        let (after, latest) = try await query(request.target)
        guard app.isActive, !app.isTerminated,
              after.displays.contains(where: { $0.displayID == display.displayID && $0.frame == display.frame }),
              let newScale = Self.screen(display.displayID)?.backingScaleFactor,
              try request.resolve(latest.windows, scale: newScale, display: display.frame) == selected else {
            throw QAError("Window or display changed during capture. Recheck the state.")
        }
        let meta = CaptureMetadata(target: request.target, bundle: request.target.bundle, version: version,
            build: build, candidate: request.candidate, planSHA256: request.planSHA256, state: request.state,
            requestedLocale: request.locale, run: request.run, dimensions: request.dimensions, windows: selected,
            focus: focus, started: started, finished: finished, captureStartUptime: startTime, captureEndUptime: endTime,
            pixels: request.dimensions.pixels, sha256: image.digest)
        return try EvidenceStore.save([image], metadata: meta)
    }
}
