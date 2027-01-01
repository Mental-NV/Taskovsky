import Foundation
import CoreGraphics

struct QAError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
    static let permission = QAError("Screen Recording is unavailable to Taskovsky Visual QA.")
}

enum Target: String, Codable {
    case ticktick, taskovsky
    var bundle: String { self == .ticktick ? "com.TickTick.task.mac" : "local.taskovsky.mac" }

    func validate(version: String?, build: String?) throws {
        if self == .ticktick && (version != "8.2.20" || build != "922") {
            throw QAError("TickTick differs from the reviewed 8.2.20 (922) reference. Recheck the pin.")
        }
    }
}

struct Dimensions: Equatable, Codable {
    let width, height, scale: Int
    var pixels: CGSize { CGSize(width: width * scale, height: height * scale) }
    var points: CGSize { CGSize(width: width, height: height) }

    init(_ value: String) throws {
        let p = value.split(omittingEmptySubsequences: false) { $0 == "x" || $0 == "@" }
        guard p.count == 3, let w = Int(p[0]), let h = Int(p[1]), let s = Int(p[2]),
              value == "\(w)x\(h)@\(s)", (1...8192).contains(w), (1...8192).contains(h),
              (1...2).contains(s), w * h * s * s <= 32_000_000 else {
            throw QAError("Expected native point bounds and scale such as 1440x900@1.")
        }
        width = w
        height = h
        scale = s
    }

    func check(_ frame: CGRect, scale: CGFloat) throws {
        guard frame.size == points, frame == frame.integral, scale == CGFloat(self.scale) else {
            throw QAError("The measured window bounds or backing scale differ from the request.")
        }
    }
}

struct WindowInfo: Codable, Equatable {
    let id: UInt32
    let pid: Int32
    let frame: CGRect
    let layer: Int
}

struct CaptureRequest {
    let target: Target
    let pid: Int32
    let ids: [UInt32]
    let dimensions: Dimensions
    let state: String
    let locale: String
    let run: Int
    let planSHA256: String
    let candidate: String

    init(_ args: [String]) throws {
        guard args.count == 10, args[9] == "--private-qa", let target = Target(rawValue: args[0]),
              let pid = Int32(args[1]), pid > 0, args[4].utf8.count <= 96,
              args[4].range(of: #"^[A-Z][A-Z0-9]+-[0-9]{2}/[a-z0-9-]+\z"#, options: .regularExpression) != nil,
              ["en-US", "ru-RU"].contains(args[5]), let run = Int(args[6]), [1, 2].contains(run),
              Self.hex(args[7], count: 64), Self.hex(args[8], count: 40) else {
            throw QAError("Expected target PID windowIDs WxH@scale workflow/state locale run planSHA256 candidateSHA --private-qa.")
        }
        let parts = args[2].split(separator: ",", omittingEmptySubsequences: false)
        let windows = parts.compactMap { UInt32($0) }
        guard (1...12).contains(parts.count), windows.count == parts.count,
              !windows.contains(0), Set(windows).count == windows.count else {
            throw QAError("Supply distinct window IDs, main window first.")
        }
        self.target = target
        self.pid = pid
        ids = windows
        dimensions = try Dimensions(args[3])
        state = args[4]
        locale = args[5]
        self.run = run
        planSHA256 = args[7]
        candidate = args[8]
    }

    private static func hex(_ input: String, count: Int) -> Bool {
        input.utf8.count == count && input.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    /// Require the exact set of visible windows for this process. In
    /// particular, never silently lose a detached picker when it appears.
    func resolve(_ inventory: [WindowInfo], scale: CGFloat, display: CGRect) throws -> [WindowInfo] {
        let owned = inventory.filter { $0.pid == pid }
        guard owned.count == ids.count, Set(owned.map(\.id)) == Set(ids) else {
            throw QAError("Window inventory changed. Check all visible windows and popovers again.")
        }
        let ordered = ids.compactMap { id in owned.first { $0.id == id } }
        guard let main = ordered.first, main.layer == 0, display.contains(main.frame) else {
            throw QAError("The first window must be a main window on one display.")
        }
        try dimensions.check(main.frame, scale: scale)
        guard ordered.allSatisfy({ !$0.frame.isEmpty && main.frame.contains($0.frame) }) else {
            throw QAError("A panel extends beyond the requested frame. No clipped capture was saved.")
        }
        return ordered
    }
}

enum Command {
    case status
    case test(Int?)
    case windows(Target)
    case capture(CaptureRequest)

    init(_ args: [String]) throws {
        if args == ["status"] { self = .status }
        else if args == ["self-test"] { self = .test(nil) }
        else if args.count == 2, args[0] == "self-test", ["1", "2"].contains(args[1]) {
            self = .test(Int(args[1]))
        }
        else if args.count == 2, args[0] == "windows", let target = Target(rawValue: args[1]) {
            self = .windows(target)
        } else if args.first == "capture" {
            self = .capture(try CaptureRequest(Array(args.dropFirst())))
        } else { throw QAError("Use status, self-test, windows or capture.") }
    }
}
