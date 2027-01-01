import AppKit
import SwiftUI

struct AccessStatus: Encodable {
    let screenRecording = CGPreflightScreenCaptureAccess()
    let accessibility = AXIsProcessTrusted()
    let identifier = Bundle.main.bundleIdentifier
    let app = Bundle.main.bundleURL.path
}

struct Output: Encodable {
    var ok: Bool = true
    var error: String?
    var access: AccessStatus?
    var inventory: Inventory?
    var directory: String?
    var test: Diagnostic?
}

@main
@MainActor
struct VisualQA {
    static func main() {
        umask(0o077)
        let app = NSApplication.shared
        if CommandLine.arguments.dropFirst().first == "--qa" {
            app.setActivationPolicy(.accessory)
            Task {
                let result: Output
                do {
                    switch try Command(Array(CommandLine.arguments.dropFirst(2))) {
                    case .status:
                        result = Output(access: AccessStatus())
                    case .windows(let target):
                        result = Output(inventory: try await Capture.query(target).1)
                    case .capture(let request):
                        result = Output(directory: try await Capture.save(request).path)
                    case .test(let scale):
                        let (path, test) = try await DiagnosticRun.run(scale: scale)
                        result = Output(directory: path.path, test: test)
                    }
                } catch {
                    result = Output(ok: false, error: error.localizedDescription)
                }
                guard let data = try? EvidenceStore.encode(result) else { exit(2) }
                FileHandle.standardOutput.write(data)
                FileHandle.standardOutput.write(Data([10]))
                exit(result.ok ? 0 : 1)
            }
            app.run()
        } else {
            let delegate = DashboardDelegate()
            app.setActivationPolicy(.regular)
            app.delegate = delegate
            withExtendedLifetime(delegate) { app.run() }
        }
    }
}

@MainActor
final class DashboardDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Taskovsky Visual QA", action: #selector(NSApp.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Taskovsky Visual QA", action: #selector(NSApp.terminate(_:)), keyEquivalent: "q")
        let item = NSMenuItem()
        item.submenu = appMenu
        menu.addItem(item)
        NSApp.mainMenu = menu
        let host = NSHostingController(rootView: Dashboard())
        let main = NSWindow(contentViewController: host)
        main.title = "Taskovsky Visual QA"
        main.styleMask = [.titled, .closable, .miniaturizable]
        main.isReleasedWhenClosed = false
        main.center()
        main.makeKeyAndOrderFront(nil)
        NSApp.activate()
        window = main
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
