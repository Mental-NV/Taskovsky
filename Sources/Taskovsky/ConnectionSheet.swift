import SwiftUI
import TaskovskySync

struct ConnectionButton: View {
    @ObservedObject var model: MacAccount
    var invalidOrigin: () -> Void = {}
    @State private var target: MacAccount.ConnectionTarget?
    @FocusState private var focused: Bool

    private func open() {
        guard model.operation == nil, !model.adding else { return }
        target = model.beginConnection()
        if target == nil { invalidOrigin() }
    }

    var body: some View {
        Button("Connection settings…", action: open)
            .focusable(true, interactions: .edit)
            .focused($focused)
            .onKeyPress(keys: [.space, .return], phases: .down) { _ in open(); return .handled }
            .disabled(model.operation != nil || model.adding)
            .sheet(item: $target, onDismiss: {
                Task { @MainActor in
                    await Task.yield()
                    if model.operation == nil { focused = true }
                }
            }) { choice in
                ConnectionSheet(model: model, target: choice)
                    .buttonStyle(.automatic)
            }
    }
}

struct ConnectionSheet: View {
    let model: MacAccount
    let target: MacAccount.ConnectionTarget
    @Environment(\.dismiss) private var dismiss
    @State private var settings = ConnectionSettings()
    @State private var loading = true
    @State private var status = ""
    @State private var request: Task<Void, Never>?
    @State private var saved = false
    @FocusState private var focus: Field?
    private enum Field { case mode, address, port, user, password, domain, test, cancel }
    private var busy: Bool { loading || request != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Proxy").font(.title2.weight(.semibold))
                Spacer()
                Button { cancel() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction)
                    .accessibilityLabel("Cancel").focusable(true, interactions: .edit)
                    .focused($focus, equals: .cancel)
            }
            Text("Server · \(target.origin.value)").foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.middle).help(target.origin.value)
            ScrollView {
                VStack(spacing: 0) {
                    row("Type") {
                        Picker("Type", selection: $settings.mode) {
                            Text("No proxy").tag(ConnectionSettings.Mode.none)
                            Text("HTTP proxy").tag(ConnectionSettings.Mode.manual)
                            Text("Use system settings").tag(ConnectionSettings.Mode.system)
                        }
                        .labelsHidden().accessibilityIdentifier("ProxyType")
                        .focusable(true, interactions: .edit).focused($focus, equals: .mode)
                    }
                    row("Address & port") {
                        manual {
                            TextField("Address", text: $settings.address)
                                .accessibilityIdentifier("ProxyHost").focused($focus, equals: .address)
                            TextField("Port", text: $settings.port)
                                .accessibilityIdentifier("ProxyPort").focused($focus, equals: .port)
                        }
                    }
                    row("Username & password") {
                        manual {
                            TextField("User name", text: $settings.user)
                                .accessibilityIdentifier("ProxyUser").focused($focus, equals: .user)
                            SecureField("Password", text: $settings.password)
                                .accessibilityIdentifier("ProxyPassword").focused($focus, equals: .password)
                        }
                    }
                    row("Domain") {
                        manual {
                            TextField("Domain", text: $settings.domain)
                                .accessibilityIdentifier("ProxyDomain").focused($focus, equals: .domain)
                        }
                    }
                }
                .textFieldStyle(.roundedBorder).disabled(busy)
                .onChange(of: settings) { _, _ in status = "" }
                .padding(4)
            }
            HStack {
                if busy { ProgressView().controlSize(.small) }
                Text(status).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("NetworkStatus")
            }.frame(minHeight: 32, alignment: .leading)
            HStack {
                Spacer()
                Button { run(save: false) } label: { Text("Test").frame(minWidth: 84) }
                    .accessibilityLabel("Test connection")
                    .focusable(true, interactions: .edit).focused($focus, equals: .test)
                    .onKeyPress(keys: [.space, .return], phases: .down) { _ in run(save: false); return .handled }
                    .disabled(settings.mode == .none)
                Button { run(save: true) } label: { Text("Save").frame(minWidth: 84) }
                    .keyboardShortcut(.defaultAction)
            }.disabled(busy)
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
        .frame(minWidth: 385, idealWidth: 460, minHeight: 330, idealHeight: 370)
        .task {
            do {
                let initial = try await model.client.connectionSettings(origin: target.origin, session: target.session)
                guard !Task.isCancelled else { return }
                settings = initial
            } catch {
                status = "Could not read the saved settings. Save to replace them."
            }
            loading = false
            focus = .mode
        }
        .onDisappear {
            request?.cancel()
            settings.password = ""
            model.finishConnection(target, saved: saved)
        }
    }

    private func row<Content: View>(_ label: String, @ViewBuilder controls: @escaping () -> Content) -> some View {
        GeometryReader { size in
            HStack(spacing: 8) {
                Text(label).frame(width: size.size.width * 0.44, alignment: .leading)
                controls()
            }.frame(height: 38)
        }.frame(height: 38)
    }

    private func manual<Content: View>(@ViewBuilder fields: () -> Content) -> some View {
        HStack(spacing: 6) { fields() }
            .disabled(settings.mode != .manual)
            .opacity(settings.mode == .manual ? 1 : 0.32)
    }

    private func cancel() {
        request?.cancel()
        dismiss()
    }

    private func run(save: Bool) {
        guard !busy, save || settings.mode != .none else { return }
        let input: ConnectionSettings
        do { input = try settings.validated(for: target.origin) }
        catch {
            switch error {
            case ConnectionError.address:
                status = "Enter the proxy host name or IP address."; focus = .address
            case ConnectionError.localProxyRequired:
                status = "A local HTTP server requires a local proxy. Use HTTPS for a remote connection."; focus = .address
            case ConnectionError.port:
                status = "Enter a port from 1 to 65535."; focus = .port
            case ConnectionError.password:
                status = "Enter a valid proxy password."; focus = .password
            case ConnectionError.domain:
                status = "Enter a valid domain."; focus = .domain
            default:
                status = "Enter the proxy user name."; focus = .user
            }
            return
        }
        status = save ? "Applying settings…" : "Checking connection…"
        focus = .cancel
        request = Task {
            defer { request = nil }
            do {
                if save {
                    try await model.client.applyConnection(input, origin: target.origin, session: target.session)
                    saved = true
                    dismiss()
                } else {
                    let ready = try await model.client.testConnection(input, origin: target.origin, session: target.session)
                    try Task.checkCancellation()
                    status = ready ? "Connected to the server." : "The server is under maintenance."
                    focus = .test
                }
            } catch {
                guard !Task.isCancelled else { return }
                if case ServerError.response(407, _, _) = error {
                    status = MacAccount.describe(error)
                    focus = .password
                } else {
                    status = save ? "Could not save these settings." : "Could not connect to the server."
                    focus = .mode
                }
            }
        }
    }
}
