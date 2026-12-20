import SwiftUI
import TaskovskySync

struct AccountPanel: View {
    @ObservedObject var model: MacAccount
    @State private var prompt: AccountPrompt?
    @State private var showDrafts = false
    @State private var sidebarOpen = false
    @State private var sidebarDrag: (start: Double, width: Double)?
    @State private var detailDrag: (start: Double, width: Double)?
    @State private var overlayHidden = false
    let openLocal: () -> Void
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focus: Field?
    private enum Field { case server, email, password, cancel, title, check, dismiss, retry, drafts, sidebar }

    var body: some View {
        Group {
            if model.operation == .restoring || model.operation == .signingOut {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let workspace = model.workspace {
                workspaceView(workspace).id(workspace.session)
            } else {
                signIn
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onAppear { model.restore() }
        .onChange(of: model.operation) { previous, current in
            if current == .authenticating || current == .checking {
                focus = nil
                Task { @MainActor in
                    await Task.yield()
                    if model.operation == current { focus = .cancel }
                }
            }
            if current == nil && previous == .authenticating && model.workspace == nil { focus = .password }
            if current == nil && previous == .checking {
                focus = model.readiness == nil ? .check : (model.readiness == .ready ? .dismiss : .retry)
            }
        }
        .onChange(of: model.workspace?.session) { _, _ in showDrafts = false; sidebarOpen = false; overlayHidden = false }
        .onChange(of: model.adding) { _, adding in
            if !adding { focus = .title }
        }
        .onChange(of: phase) { _, phase in
            if phase == .active { model.sync() }
            else { sidebarOpen = false }
        }
        .task(id: model.workspace?.session) {
            guard model.workspace != nil else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                if phase == .active && !model.adding { model.sync() }
            }
        }
        .onDisappear { model.cancel() }
        .modifier(AccountPrompts(prompt: $prompt, model: model))
        .onExitCommand {
            if sidebarOpen { sidebarOpen = false }
            else if model.readiness != nil { model.dismissReadiness(); focus = .check }
            else if model.operation != nil { model.cancel() }
            else if model.selection != nil { model.selection = nil }
            else if focus == .title { model.title = ""; focus = nil }
        }
    }

    // Cancel and Retry must accept keyboard focus even when system-wide
    // keyboard navigation is off. The extra focus stop handles activation.
    private func actionButton<Label: View>(_ field: Field, action: @escaping () -> Void,
                                            @ViewBuilder label: () -> Label) -> some View {
        Button(action: action, label: label)
            .focusable(true, interactions: .edit)
            .focused($focus, equals: field)
            .onKeyPress(keys: [.space, .return], phases: .down) { _ in
                action()
                return .handled
            }
    }

    private var signIn: some View {
        GeometryReader { bounds in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Taskovsky").font(.system(size: 28, weight: .semibold)).padding(.bottom, 24)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Server").padding(.vertical, 4)
                        TextField("", text: $model.server).accessibilityLabel("Server").focused($focus, equals: .server)
                            .accessibilityIdentifier("Origin")
                        Text("Email").padding(.top, 12).padding(.bottom, 4)
                        TextField("", text: $model.email).accessibilityLabel("Email").focused($focus, equals: .email)
                            .accessibilityIdentifier("Email")
                        Text("Password").padding(.top, 12).padding(.bottom, 4)
                        SecureField("", text: $model.password).accessibilityLabel("Password").focused($focus, equals: .password)
                            .accessibilityIdentifier("Password")
                    }
                    .labelsHidden().textFieldStyle(AccountFieldStyle()).disabled(model.operation != nil)
                    HStack(spacing: 8) {
                        Button("Sign in") { model.authenticate(register: false) }
                            .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                            .disabled(model.operation != nil).accessibilityIdentifier("Login")
                        Button("Register") { model.authenticate(register: true) }
                            .disabled(model.operation != nil)
                        if model.operation == .authenticating {
                            actionButton(.cancel, action: model.cancel) { Text("Cancel") }
                                .keyboardShortcut(.cancelAction)
                        }
                    }.controlSize(.large).padding(.top, 16)
                    Text(model.status).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("AccountStatus").padding(.top, 10)
                    ConnectionButton(model: model) { focus = .server }
                        .buttonStyle(.borderless).foregroundStyle(Color.accentColor).padding(.top, 12)
                    Button("Open Local Workspace") {
                        model.password = ""
                        openLocal()
                    }
                    .buttonStyle(.link).padding(.top, 12).disabled(model.operation != nil)
                }
                .frame(width: 318, alignment: .leading)
                .padding(.vertical, 32)
                .frame(maxWidth: .infinity, minHeight: bounds.size.height)
            }
        }
        .font(.system(size: 14))
        .onAppear { focus = .server }
    }

    @ViewBuilder
    private func workspaceView(_ workspace: AccountWorkspace) -> some View {
        if let nav = model.navigation {
            GeometryReader { bounds in
                let layout = AccountLayout(width: bounds.size.width, folded: nav.sidebarFolded,
                                           requested: nav.sidebarWidth, ratio: nav.detailRatio)
                let item = model.visibleRows.first { $0.id == nav.selected }?.record
                HStack(spacing: 0) {
                    rail(workspace)
                    if layout.sidebar > 0 {
                        AccountSidebar(model: model, close: {}).padding(.top, 20).frame(width: layout.sidebar)
                        PanelDivider { x, ended in
                            let drag = sidebarDrag ?? (start: x, width: layout.sidebar)
                            sidebarDrag = ended ? nil : drag
                            model.adjustPanels(sidebar: drag.width + x - drag.start)
                        }
                        .frame(width: 3).accessibilityLabel("Resize lists")
                        .accessibilityAdjustableAction { direction in
                            model.adjustPanels(sidebar: layout.sidebar + (direction == .increment ? 10 : -10))
                        }
                    }
                    HStack(spacing: 0) {
                        taskArea(workspace, nav, layout)
                        if layout.docked {
                            detail(item).frame(width: layout.detail)
                                .overlay(alignment: .leading) {
                                    PanelDivider { x, ended in
                                        let drag = detailDrag ?? (start: x, width: layout.detail)
                                        detailDrag = ended ? nil : drag
                                        let width = max(312, min(layout.area - 320, drag.width + drag.start - x))
                                        model.adjustPanels(ratio: width / (layout.area - width))
                                    }
                                    .accessibilityLabel("Resize detail")
                                    .accessibilityAdjustableAction { direction in
                                        let width = max(312, min(layout.area - 320, layout.detail + (direction == .increment ? 10 : -10)))
                                        model.adjustPanels(ratio: width / (layout.area - width))
                                    }
                                }
                        }
                    }
                    .frame(width: layout.area)
                    .overlay(alignment: .trailing) {
                        if !layout.docked, !overlayHidden, let item {
                            detail(item).frame(width: layout.detail).background(.background)
                                .overlay(alignment: .leading) { Color(nsColor: .separatorColor).frame(width: 1) }
                        }
                    }
                }
                .background(AccountWindow(model: model, session: workspace.session, initial: nav.normalFrame)
                    .frame(width: 0, height: 0))
                .accessibilityHidden(sidebarOpen)
                .overlay(alignment: .topLeading) {
                    if sidebarOpen && layout.compact {
                        compactSidebar(height: bounds.size.height)
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: sidebarOpen)
                .onChange(of: layout.compact) { _, compact in if !compact { sidebarOpen = false } }
                .onChange(of: sidebarOpen) { _, open in
                    if !open { focus = .sidebar }
                }
                .onChange(of: layout.docked) { _, docked in overlayHidden = !docked }
                .onChange(of: nav.selected) { _, _ in overlayHidden = false }
            }
        }
    }

    private func compactSidebar(height: Double) -> some View {
        let entries = model.lists?.entries ?? []
        let folders = Set(entries.compactMap(\.folder)).count
        let contentHeight = Double(56 + 36 * entries.count + 30 * folders)
        return ZStack(alignment: .topLeading) {
            Color.clear.contentShape(Rectangle()).onTapGesture { sidebarOpen = false }
            AccountSidebar(model: model, compact: true) { sidebarOpen = false }
                .padding(.top, 4).padding(.bottom, 10)
                .frame(width: 244, height: min(contentHeight, 660, max(0, height - 72)))
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.1)))
                .shadow(color: .black.opacity(0.14), radius: 10, y: 3)
                .offset(x: AccountLayout.rail + 14, y: 60)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func rail(_ workspace: AccountWorkspace) -> some View {
        VStack(spacing: 0) {
            Menu {
                Text(workspace.email)
                Text(workspace.profile.origin.value)
                Divider()
                AccountActions(prompt: $prompt, model: model, workspace: workspace)
            } label: { Image(systemName: "person.crop.circle").font(.title2) }
            .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Account").frame(height: 64)
            .disabled(model.operation != nil || model.adding)
            Image(systemName: "checkmark.square").font(.title2).foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36).background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Tasks").accessibilityAddTraits(.isSelected)
            Spacer()
            if model.syncing { ProgressView().controlSize(.small).frame(height: 48) }
            else {
                Button { model.sync() } label: { Image(systemName: "arrow.clockwise").frame(width: 36, height: 48) }
                    .buttonStyle(.plain).disabled(model.operation != nil || model.needsPassword)
                    .help("Sync now").accessibilityLabel("Sync now")
            }
        }.frame(width: AccountLayout.rail).background(Color.primary.opacity(0.045))
    }

    private func taskArea(_ workspace: AccountWorkspace, _ nav: AccountNavigation, _ layout: AccountLayout) -> some View {
        let title = model.lists?.entries.first { $0.id == nav.project }?.name ?? "Inbox"
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                actionButton(.sidebar, action: {
                    if layout.compact { sidebarOpen.toggle() }
                    else {
                        model.adjustPanels(toggle: true)
                        focus = .sidebar
                    }
                }) {
                    Image(systemName: layout.compact ? "list.bullet" : "sidebar.left")
                        .font(.system(size: 16)).frame(width: 24, height: 24)
                }
                .buttonStyle(.plain).accessibilityLabel(layout.sidebar > 0 ? "Hide lists" : "Show lists")
                Text(title).font(.system(size: 20, weight: .semibold)).lineLimit(1).help(title)
                Spacer(minLength: 0)
            }
            if nav.project == workspace.inbox {
                HStack(spacing: 8) {
                    Button { model.add() } label: { Image(systemName: "plus").frame(width: 22) }
                        .buttonStyle(.plain).disabled(model.title.isEmpty).accessibilityLabel("Add task")
                    TextField("Add task", text: $model.title)
                        .textFieldStyle(.plain).font(.system(size: 14)).onSubmit { model.add() }
                        .focused($focus, equals: .title).accessibilityIdentifier("QuickAdd")
                }
                .padding(.horizontal, 8).frame(minHeight: 39)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                .disabled(workspace.state.paused || model.adding || model.operation == .upgrading)
            }
            AccountTaskList(model: model, workspace: workspace, navigation: nav) { overlayHidden = false }
                .id(nav.project).frame(maxWidth: .infinity, maxHeight: .infinity)
            if model.navigationError {
                Text("Could not save this view on your Mac.").font(.callout)
            }
            if workspace.state.drafts > 0 {
                HStack {
                    actionButton(.drafts, action: { showDrafts = true }) { Text("Parked drafts") }
                        .accessibilityIdentifier("DraftButton")
                    Text("\(workspace.state.drafts) parked").foregroundStyle(.secondary)
                }
                .sheet(isPresented: $showDrafts, onDismiss: { focus = .drafts }) {
                    ParkedDraftSheet(model: model, session: workspace.session)
                }
            }
            HStack {
                if let readiness = model.readiness {
                    Text(readiness.rawValue).accessibilityIdentifier("ConnectionStatus")
                    Spacer()
                    if readiness == .checking {
                        actionButton(.cancel, action: model.cancel) { Text("Cancel") }
                    } else if readiness != .ready {
                        actionButton(.retry, action: model.check) { Text("Retry") }
                            .disabled(model.operation != nil || model.syncing)
                    }
                    actionButton(.dismiss, action: {
                        model.dismissReadiness()
                        focus = .check
                    }) { Image(systemName: "xmark") }
                    .buttonStyle(.plain).accessibilityLabel("Dismiss connection status")
                } else {
                    Text(model.status).lineLimit(3).accessibilityIdentifier("SyncStatus")
                    Spacer()
                    actionButton(.check, action: model.check) { Text("Check connection") }
                        .disabled(model.operation != nil || model.syncing)
                }
            }.font(.callout)
        }
        .padding(.leading, 16).padding(.trailing, 21).padding(.top, 32).padding(.bottom, 19)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func detail(_ item: AccountRecord?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let item {
                HStack {
                    Spacer()
                    Button { model.selection = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(.plain).accessibilityLabel("Close detail")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(item.title ?? "").font(.title2.bold())
                        Text(verbatim: item.content ?? "")
                    }
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct AccountFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration.textFieldStyle(.plain).padding(.horizontal, 8).frame(height: 32)
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.4)))
    }
}

private enum AccountPrompt: Identifiable {
    case leave(UUID, switching: Bool)
    case upgrade(UUID, Int64)

    var id: UUID {
        switch self {
        case .leave(let id, _), .upgrade(let id, _): return id
        }
    }
}

private struct AccountActions: View {
    @Binding var prompt: AccountPrompt?
    @ObservedObject var model: MacAccount
    let workspace: AccountWorkspace

    var body: some View {
        if workspace.state.schema < 3 {
            Button("Upgrade workspace…") { prompt = .upgrade(workspace.session, workspace.state.schema) }
                .disabled(model.syncing)
        }
        Button(model.needsPassword ? "Sign in again" : "Switch account or server") {
            prompt = .leave(workspace.session, switching: true)
        }
        Button("Sign out") { prompt = .leave(workspace.session, switching: false) }
    }
}

private struct AccountPrompts: ViewModifier {
    @Binding var prompt: AccountPrompt?
    @ObservedObject var model: MacAccount

    func body(content: Content) -> some View {
        content
            .alert(item: $prompt) { prompt in
                switch prompt {
                case .leave(let id, let switching):
                    let action = switching ? (model.needsPassword ? "Sign in again" : "Switch account or server") : "Sign out"
                    let text = model.title.isEmpty ? "Queued changes stay on this Mac for this account."
                        : "The unsaved title will be discarded. Queued changes stay on this Mac for this account."
                    return Alert(title: Text(action + "?"), message: Text(text), primaryButton: .default(Text(action)) {
                        guard model.workspace?.session == id else { return }
                        model.signOut()
                    }, secondaryButton: .cancel())
                case .upgrade(let id, let schema):
                    return Alert(title: Text("Upgrade to v\(schema + 1)?"),
                                 message: Text("This upgrades the account on the server. Older clients may stop syncing. Pending changes will sync first."),
                                 primaryButton: .default(Text("Upgrade")) {
                        guard model.workspace?.session == id, model.workspace?.state.schema == schema else { return }
                        model.upgrade()
                    }, secondaryButton: .cancel())
                }
            }
    }
}

struct AccountSettings: View {
    @ObservedObject var model: MacAccount
    @State private var prompt: AccountPrompt?

    var body: some View {
        Form {
            Section("Account") {
                if let workspace = model.workspace {
                    LabeledContent("Email", value: workspace.email)
                    LabeledContent("Server", value: workspace.profile.origin.value)
                    LabeledContent("Account ID", value: workspace.profile.account.uuidString.lowercased())
                    LabeledContent("Inbox", value: "\(workspace.inboxTasks.count)")
                    LabeledContent("Pending edits", value: "\(workspace.state.pending.count)")
                    LabeledContent("Saved drafts", value: "\(workspace.state.drafts)")
                    Button("Sync now") { model.sync() }.disabled(model.syncing || model.operation != nil || model.needsPassword)
                    Text(model.status)
                    ConnectionButton(model: model)
                    AccountActions(prompt: $prompt, model: model, workspace: workspace)
                        .disabled(model.operation != nil || model.adding)
                } else {
                    Text("Sign in from the Taskovsky window.")
                }
            }
        }.formStyle(.grouped).frame(minWidth: 400, minHeight: 320)
            .modifier(AccountPrompts(prompt: $prompt, model: model))
    }
}
