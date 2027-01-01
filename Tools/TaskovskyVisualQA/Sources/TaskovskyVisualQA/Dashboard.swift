import SwiftUI
import AppKit

struct Dashboard: View {
    private let icon: NSImage
    @State private var allowed: Bool

    init(allowed: Bool = CGPreflightScreenCaptureAccess(), icon: NSImage? = nil) {
        _allowed = State(initialValue: allowed)
        self.icon = icon ?? NSApplication.shared.applicationIconImage
    }
    @State private var checking = false
    @State private var requested = false
    @State private var result: Diagnostic?
    @State private var directory: URL?
    @State private var error: String?
    @State private var checked: Date = .now

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                Image(nsImage: icon)
                    .resizable().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Visual QA").font(.system(size: 24, weight: .semibold))
                    Text("Compare TickTick and Taskovsky on this Mac.")
                        .foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Label("Screen Recording", systemImage: "macwindow")
                        .font(.headline)
                    Spacer()
                    Label(allowed ? "Allowed" : "Access needed",
                          systemImage: allowed ? "checkmark.circle.fill" : "lock.fill")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(allowed ? Color.green : Color.secondary)
                        .accessibilityIdentifier("RecordingStatus")
                }
                Text(allowed
                     ? "Ready for selected windows. Run the QA command after checking the test data and window size."
                     : "Allow Taskovsky Visual QA to capture test windows. If macOS asks you to quit and reopen the app, do so and check again.")
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    if !allowed {
                        Button(requested ? "Open Settings…" : "Request Access…") {
                            if requested {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                                    NSWorkspace.shared.open(url)
                                }
                            } else {
                                requested = true
                                _ = CGRequestScreenCaptureAccess()
                                recheck()
                            }
                        }
                        .buttonStyle(.borderedProminent).accessibilityIdentifier("AskForAccess")
                    }
                    Button("Check Again", action: recheck)
                        .keyboardShortcut("r").accessibilityIdentifier("RecheckAccess")
                    Spacer()
                    Text(checked, format: .dateTime.hour().minute().second()).monospacedDigit()
                        .font(.caption).foregroundStyle(.secondary).accessibilityLabel("Last checked")
                }
                Divider()
                HStack {
                    Label("Lossless PNG test", systemImage: "viewfinder").font(.headline)
                    Spacer()
                    if checking { ProgressView().controlSize(.small) }
                    Button("Run Test", action: test).keyboardShortcut("t").disabled(checking)
                        .accessibilityIdentifier("TestPNG")
                }
                if let error {
                    Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                } else if let result, let directory {
                    Label("Two PNGs verified at \(result.dimensions.scale)× with a \(result.shiftPoints)-point shift.",
                          systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green).accessibilityIdentifier("PNGResult")
                    Button("Show Test Files") { NSWorkspace.shared.open(directory) }
                } else {
                    Text("Uses a synthetic window owned by this app. You can run it before granting access.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(20)
            .background(.background, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(.quaternary))
            Label("Private files on this Mac. No audio or automatic capture.", systemImage: "lock.shield")
                .foregroundStyle(.secondary).font(.callout)
        }
        .padding(24).frame(width: 508).fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            recheck()
        }
    }

    private func recheck() {
        allowed = CGPreflightScreenCaptureAccess()
        checked = .now
    }

    private func test() {
        checking = true
        error = nil
        Task { @MainActor in
            defer { checking = false }
            do {
                let (path, info) = try await DiagnosticRun.run()
                directory = path
                result = info
            } catch { self.error = error.localizedDescription }
        }
    }
}
