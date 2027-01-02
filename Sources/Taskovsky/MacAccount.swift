import Foundation
import SwiftUI
import Network
import TaskovskyCore
import TaskovskySync

/// No TaskStore is constructed for an account. Existing documents remain
/// reachable explicitly and retain their original file and preference policies.
@MainActor
final class MacWorkspaceMode: ObservableObject {
    let account: MacAccount
    let localURL: URL
    let isolated: Bool
    @Published var showsAccount: Bool
    private(set) lazy var local: TaskStore = {
        if isolated {
            let workspace = localURL
            if !FileManager.default.fileExists(atPath: workspace.path) {
                try? FileManager.default.createDirectory(at: workspace.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? Data("{\"tasks\":[],\"lists\":[],\"tags\":[],\"filters\":[]}".utf8).write(to: workspace)
            }
            return TaskStore(fileURL: workspace, settingsURL: LaunchIsolation.settingsOverride, seed: false)
        }
        AppMigration.migratePreferences()
        return TaskStore()
    }()

    init() {
        LaunchIsolation.warnIfNeeded()
        let isolated = LaunchIsolation.isIsolated
        self.isolated = isolated
        let workspace = isolated ? LaunchIsolation.workspaceOverride ?? LaunchIsolation.fallbackWorkspace : TaskStore.defaultFileURL
        localURL = workspace
        let root = isolated ? Self.isolatedAccountRoot(for: workspace) : workspace.deletingLastPathComponent()
        let notifications = !isolated && Bundle.main.bundleURL.pathExtension == "app" ? AccountSystemNotifications() : nil
        account = MacAccount(client: AccountClient(root: root), openingSavedAccount: Self.hasSavedAccount(root),
                             notifications: notifications)
        showsAccount = Self.startsInAccount(workspace: workspace, root: root, isolated: isolated,
                                            arguments: CommandLine.arguments)
    }

    static func isolatedAccountRoot(for workspace: URL) -> URL {
        // Standardize the existing parent before adding the new profile.
        // Otherwise /private/tmp can become /tmp only after the first login,
        // changing the installation's Keychain namespace at relaunch.
        workspace.deletingLastPathComponent().standardizedFileURL
            .appending(path: workspace.lastPathComponent + ".account", directoryHint: .isDirectory)
    }

    static func hasSavedAccount(_ root: URL) -> Bool {
        FileManager.default.fileExists(atPath: root.appending(path: "active-account.json").path)
    }

    static func startsInAccount(workspace: URL, root: URL, isolated: Bool, arguments: [String]) -> Bool {
        if hasSavedAccount(root) { return true }
        // Isolated launches normally select their designated local fixture.
        // Allow QA to exercise the same fresh sign-in without opening that file.
        if isolated { return arguments.contains("--account") }
        return !FileManager.default.fileExists(atPath: workspace.path)
    }
}

struct AccountFolderRemoval: Identifiable {
    let id = UUID()
    let session: UUID
    let generation: String
    let folder: AccountRecord
}

@MainActor
final class MacAccount: ObservableObject {
    let client: AccountClient
    let checklistAlarms = AccountChecklistAlarms()
    let taskAlarms: AccountTaskAlarms
    @Published private(set) var workspace: AccountWorkspace? {
        didSet {
            for editor in Array(taskWindows.values) { editor.refresh(workspace) }
            checklistAlarms.update(workspace)
            taskAlarms.update(workspace)
            if workspace?.session != oldValue?.session || workspace?.state.generation != oldValue?.state.generation {
                closeCaptures()
                navigationError = false
                calendarTask = nil
                matrixTask = nil
                matrixEditor = nil
                matrixError = nil
                arrangeError = nil
                filterEditor = nil
                filterRemoval = nil
                searchEditor = nil
                cancelTaskDrag()
                relativeDraft = nil
                rowFocus = nil
                showTaskNotice()
                taskDateEditor = nil
                occurrenceEditor = nil
                eventEditor = nil
                eventArchive = false
                countdownDetail = nil
                activityDetail = nil
                propertiesEditor = nil
                completionDateEditor = nil
                clearChecklistConversion()
                taskMoveEditor = nil
                parentPicker = nil
                cancelledParentRow = nil
                parentRowFocus = nil
                taskCopyPrompt = nil
                taskRemovalPrompt = nil
                defaultsEditor = nil
                tagEditor = nil
                sectionEditor = nil
                sectionTransfer = nil
                sectionRemoval = nil
                sectionCapture = nil
                tagMerge = nil
                tagRemoval = nil
                taskTags = nil
                selectionGroup = nil
                inboxReplacement = nil
                smartManager = nil
                viewOrderEditor = nil
                boardOptions = nil
            }
            guard let workspace else {
                picker = nil
                listEditor = nil
                copyEditor = nil
                archiveEditor = nil
                lists = nil
                navigation = nil
                visibleRows = []
                return
            }
            if let selection = activityDetail, !selection.belongs(to: workspace) { activityDetail = nil }
            if let detail = countdownDetail, workspace.countdown(for: detail.row) == nil { countdownDetail = nil }
            let projection = PersonalLists(workspace, now: localNow())
            if let listEditor, !listEditor.belongs(to: workspace) { self.listEditor = nil }
            if let copyEditor, !copyEditor.belongs(to: workspace) { self.copyEditor = nil }
            if let archiveEditor, !archiveEditor.belongs(to: workspace) { self.archiveEditor = nil }
            lists = projection
            if let current = calendarTask {
                let fresh = calendarItem(current.key)
                calendarTask = fresh ?? (detailDraft?.original.key == current.key ? current : nil)
            }
            var next: AccountNavigation
            if oldValue?.session == workspace.session, let navigation, navigation.belongs(to: workspace) {
                next = navigation
            } else {
                next = AccountNavigation.restore(workspace)
            }
            if next.inMatrix && !workspace.matrixVisible {
                next.open(next.smartPreferences.hidesInbox(workspace.inbox, in: projection)
                          ? projection.defaultProjectID ?? workspace.inbox : workspace.inbox)
            }
            if let task = matrixTask {
                matrixTask = matrixItem(task.key) ?? (detailDraft?.original.key == task.key ? task : nil)
            }
            next.reconcileFilter(in: workspace, lists: projection)
            visibleRows = next.reconcile(projection, inbox: workspace.inbox)
            if let editor = sectionEditor, editor.draft.isTimeline {
                // A sync can replace the Timeline while its editor has focus.
                // A hidden editor would otherwise keep every list control disabled.
                let project = editor.draft.order.project.key.id
                if !next.isProject || next.project != project || next.timelineDisplay.group != .section ||
                    projection.timelines[project] == nil || workspace.state.paused {
                    sectionEditor = nil
                }
            }
            if let editor = viewOrderEditor, editor.draft.scope == .smart(.tasks(.assigned)) {
                // A background sync can revoke access while View Options is open.
                let visible = Dictionary(uniqueKeysWithValues: visibleRows.map { ($0.id, $0) })
                if projection.smartOrders[.tasks(.assigned)] == nil || editor.draft.rows.contains(where: {
                    visible[$0.id]?.record.version != $0.record.version || visible[$0.id]?.joinedList != $0.joinedList
                }) {
                    viewOrderEditor = nil
                }
            }
            if next.searchQuery != nil {
                let index = AccountSearch(workspace)
                next.reconcileSearch(index)
                searchEditor?.refresh(index, teamFilters: workspace.supportsTeamFilters)
            }
            updateNavigation(next)
            if let picker {
                if picker.belongs(to: workspace) {
                    picker.refresh(workspace, projects: projection, history: next.history)
                } else {
                    self.picker = nil
                }
            }
        }
    }
    @Published private var accountStatus = ""
    @Published private var captureError: String?
    private(set) var status: String {
        get { captureError ?? accountStatus }
        set {
            accountStatus = newValue
            if captureError != nil { captureError = nil }
        }
    }
    @Published private(set) var operation: Operation?
    @Published private(set) var syncing = false
    @Published var server = "" {
        didSet {
            if oldValue != server, workspace == nil, operation == nil { status = "" }
        }
    }
    @Published var email = ""
    @Published var password = ""
    @Published var capture = CaptureDraft() {
        didSet { if captureError != nil { captureError = nil } }
    }
    var title: String {
        get { capture.text }
        set { capture = CaptureDraft(newValue) }
    }
    struct DetailDraft {
        let session: UUID
        let generation: String
        var original: AccountRecord
        var text: PersonalTaskText
        var error: String?
        var descriptionError = false
        var checklistError: String?
        var introducesStructure: Bool { original.supportsWriting && text.needsWritingProtection }
    }
    @Published private(set) var detailDraft: DetailDraft?
    @Published private(set) var savingDetail = false
    private var detailDelay: Task<Void, Never>?
    private var detailCompletions = [(Bool) -> Void]()
    private(set) var lists: PersonalLists?
    private(set) var visibleRows = [PersonalLists.Row]() {
        didSet {
            if let group = selectionGroup, !group.keys.isSubset(of: Set(visibleRows.map { $0.record.key })) {
                selectionGroup = nil
            }
        }
    }
    @Published private(set) var navigation: AccountNavigation? {
        didSet {
            if selectionGroup != nil && (oldValue?.selected != navigation?.selected || oldValue?.project != navigation?.project ||
                oldValue?.route != navigation?.route || oldValue?.tag != navigation?.tag || oldValue?.closedView != navigation?.closedView ||
                navigation?.searchQuery != nil || navigation?.inCalendar == true || navigation?.isProject == true &&
                navigation.flatMap({ lists?.boards[$0.project] }) != nil) { selectionGroup = nil }
            if sectionCapture != nil && (navigation?.isProject != true || navigation?.project != oldValue?.project) {
                sectionCapture = nil
            }
            if calendarTask != nil && navigation?.inCalendar != true { calendarTask = nil }
            if activityDetail != nil && (navigation?.inCalendar != true ||
                oldValue?.calendarDay != navigation?.calendarDay || oldValue?.timeline != navigation?.timeline ||
                oldValue?.activityLayers != navigation?.activityLayers) { activityDetail = nil }
            if countdownDetail != nil && (navigation?.inCalendar != true || navigation?.showCountdowns != true ||
                oldValue?.calendarDay != navigation?.calendarDay || oldValue?.timeline != navigation?.timeline) {
                countdownDetail = nil
            }
            if navigation?.inMatrix != true {
                if matrixTask != nil { matrixTask = nil }
                if matrixEditor != nil { matrixEditor = nil }
                if matrixError != nil { matrixError = nil }
            }
            if oldValue?.selected != navigation?.selected || oldValue?.inCalendar != navigation?.inCalendar {
                clearChecklistConversion()
            }
        }
    }
    @Published private(set) var picker: AccountPicker?
    @Published private(set) var filterEditor: AccountFilterEditor?
    @Published private(set) var searchEditor: AccountSearchEditor?
    @Published private(set) var propertiesEditor: AccountPropertiesEditor?
    @Published private(set) var occurrenceEditor: AccountOccurrenceEditor?
    @Published private(set) var taskDateEditor: AccountTaskDateEditor?
    @Published private(set) var defaultsEditor: AccountDefaultsEditor?
    @Published private(set) var archiveEditor: AccountArchiveEditor?
    @Published private(set) var copyEditor: AccountCopyEditor?
    @Published private(set) var listEditor: AccountListEditor?
    @Published private(set) var navigationError = false
    var selection: RecordKey? {
        get {
            if navigation?.inMatrix == true { return matrixTask?.key }
            if navigation?.inCalendar == true { return calendarTask?.key }
            return visibleRows.first { $0.id == navigation?.selected }?.record.key
        }
        set {
            selectionGroup = nil
            if selection == newValue { return }
            if hasTaskDraft {
                saveDetail { [weak self] saved in if saved { self?.selection = newValue } }
                return
            }
            guard var next = navigation else { return }
            if next.inMatrix {
                matrixTask = newValue.flatMap(matrixItem)
                clearChecklistConversion()
                return
            }
            if next.inCalendar {
                calendarTask = newValue.flatMap { calendarItem($0) }
                clearChecklistConversion()
                return
            }
            if let newValue, !visibleRows.contains(where: { $0.record.key == newValue }) { return }
            next.select(newValue?.searchID, in: visibleRows)
            updateNavigation(next)
        }
    }
    @Published var adding = false
    @Published var needsPassword = false
    @Published private(set) var readiness: Readiness?

    enum Readiness: String {
        case checking = "Checking the server…"
        case ready = "Server is ready."
        case maintenance = "Server is unavailable."
        case cancelled = "Check cancelled."
        case offline = "No connection"
        case failed = "The server could not complete the request."
    }

    enum Operation { case restoring, authenticating, checking, configuring, upgrading, signingOut, creatingList, creatingFolder, changingLists, changingTask }
    private var job: Task<Void, Never>?
    private var worker: Task<Void, Never>?
    private var debounce: Task<Void, Never>?
    private var revision = 0
    private var restored = false
    private var connectivity: NWPathMonitor?

    private func observeConnectivity() {
        let monitor = NWPathMonitor()
        connectivity = monitor
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in
                guard let self, self.workspace != nil else { return }
                self.sync()
            }
        }
        monitor.start(queue: DispatchQueue(label: "Taskovsky.connectivity"))
    }

    deinit { connectivity?.cancel(); detailDelay?.cancel() }

    let openingSavedAccount: Bool

    init(client: AccountClient, openingSavedAccount: Bool = false, notifications: (any AccountReminderPosting)? = nil) {
        self.client = client
        taskAlarms = AccountTaskAlarms(client: client, center: notifications)
        self.openingSavedAccount = openingSavedAccount
        if openingSavedAccount { operation = .restoring }
    }

    var railStatus: String {
        if let message = relativeDraft?.error { return message }
        if syncing { return "Syncing…" }
        if !status.isEmpty { return status }
        if let workspace, !workspace.state.pending.isEmpty { return "Waiting to sync" }
        return ""
    }

    func toggleEditorSpelling() {
        guard var next = navigation else { return }
        next.toggleSpelling()
        updateNavigation(next)
    }

    func rememberEditorEmoji(_ glyph: String) {
        guard var next = navigation else { return }
        next.rememberIcon(glyph)
        updateNavigation(next)
    }

    private func updateNavigation(_ next: AccountNavigation) {
        guard let workspace, next != navigation else { return }
        navigation = next
        do {
            try next.persist(workspace)
            navigationError = false
        } catch { navigationError = true }
    }

    var editingLists: Bool {
        matrixEditor != nil || filterEditor != nil || filterRemoval != nil || sectionRemoval != nil || sectionTransfer != nil || sectionEditor != nil || tagRemoval != nil || tagMerge != nil || taskTags != nil || tagEditor != nil || inboxReplacement != nil || smartManager != nil || boardOptions != nil || viewOrderEditor != nil || activityDetail != nil || countdownDetail != nil || eventEditor != nil || taskDateEditor != nil || occurrenceEditor != nil || searchEditor != nil || defaultsEditor != nil || listEditor != nil || copyEditor != nil || archiveEditor != nil ||
            propertiesEditor != nil || parentPicker != nil || taskMoveEditor != nil || taskCopyPrompt != nil || completionDateEditor != nil ||
            relativeDraft != nil || checklistDate != nil || taskRemovalPrompt != nil || checklistWarning != nil || checklistTransferPrompt != nil
    }

    var canCreateList: Bool { canChangeLists }

    var canChangeLists: Bool {
        guard let workspace else { return false }
        return workspace.state.schema == 3 && !workspace.state.paused && operation == nil && !adding &&
            picker == nil && !editingLists
    }

    func moveListEntry(_ move: PersonalListMove) {
        let message = move.movesTag ? "This tag changed. Open its menu again." : "This list or folder changed. Reopen its menu."
        changeLists(staleMessage: message) { client, owner in
            try await client.moveListEntry(session: owner.session, generation: owner.state.generation, move: move)
        }
    }

    func chooseLayout(_ layout: PersonalListDraft.Layout, for source: AccountRecord) {
        guard let owner = workspace, let nav = navigation, nav.isProject, nav.project == source.key.id,
              source.key.profile == owner.profile, !source.isInbox || owner.supportsListPresentation,
              let entry = lists?.entries.first(where: { $0.id == nav.project }), !entry.archived,
              PersonalListDraft(editing: source).allows(layout) else { return }
        cancelTaskDrag()
        changeList(source, .layout(layout))
    }

    func setProjectViewport(_ next: PersonalProjectTimeline.Viewport, project: String, session: UUID) {
        changeTimeline(project: project, session: session) { $0.setProjectViewport(next) }
    }

    func setTimelineDisplay(_ display: AccountTimelineDisplay, project: String, session: UUID) {
        changeTimeline(project: project, session: session) { $0.timelineDisplay = display }
    }

    private func changeTimeline(project: String, session: UUID, apply: @escaping (inout AccountNavigation) -> Void) {
        guard canChangeLists, let current = navigation, current.isProject, current.project == project,
              workspace?.session == session, lists?.timelines[project] != nil else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, let owner = self.workspace, owner.session == session, let lists = self.lists,
                  lists.timelines[project] != nil, var nav = self.navigation, nav.isProject, nav.project == project else { return }
            self.timelineDrop.cancel()
            apply(&nav)
            self.visibleRows = nav.reconcile(lists, inbox: owner.inbox)
            self.updateNavigation(nav)
        }
    }

    func setTimelineWeekdays(_ visible: Bool, project: String, session: UUID) {
        guard canChangeLists, workspace?.session == session, var nav = navigation, nav.isProject,
              nav.project == project, lists?.timelines[project] != nil else { return }
        nav.timelineShowsWeekdays = visible
        updateNavigation(nav)
    }

    func changeList(_ source: AccountRecord, _ change: PersonalListChange) {
        changeLists { client, owner in
            try await client.changeList(session: owner.session, generation: owner.state.generation, list: source, change: change)
        }
    }

    func requestArchive(_ source: AccountRecord) {
        guard canChangeLists, let owner = workspace, source.key.kind == "project", PersonalListMove.allows(source),
              owner.state.records[source.key]?.deleted == false else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, let workspace = self.workspace, let lists = self.lists,
                  workspace.session == owner.session, workspace.state.generation == owner.state.generation,
                  let entry = lists.entries.first(where: { $0.id == source.key.id && !$0.archived }) else { return }
            self.archiveEditor = AccountArchiveEditor(workspace: workspace, source: source, entry: entry, lists: lists)
        }
    }

    func cancelArchive(_ editor: AccountArchiveEditor) {
        if listEditor?.confirmation === editor { listEditor?.confirmation = nil }
        if archiveEditor === editor { archiveEditor = nil }
    }

    func confirmArchive(_ editor: AccountArchiveEditor) {
        guard let workspace, editor.belongs(to: workspace), !workspace.state.paused,
              operation == nil, !adding, editor.canConfirm else { return }
        if let parent = listEditor, parent.confirmation === editor {
            parent.confirmation = nil
            if editor.needsReplacement {
                guard let target = editor.choices.first(where: { $0.id == editor.selection })?.record else { return }
                applyList(parent, replacingDefaultWith: target)
            } else if editor.deleting {
                requestDeletion(parent, confirmed: true)
            }
            return
        }
        guard archiveEditor === editor else { return }
        archiveEditor = nil
        if editor.needsReplacement {
            guard let replacement = editor.choices.first(where: { $0.id == editor.selection })?.record else { return }
            changeList(replacement, .makeDefault(replacing: editor.source.key.id))
        } else {
            changeList(editor.source, .archive(true))
        }
    }

    func removalPrompt(for folder: AccountRecord) -> AccountFolderRemoval? {
        guard canChangeLists, let workspace, folder.key.kind == "listGroup", !folder.deleted,
              workspace.state.records[folder.key]?.deleted == false else { return nil }
        return AccountFolderRemoval(session: workspace.session, generation: workspace.state.generation, folder: folder)
    }

    func removeFolder(_ request: AccountFolderRemoval) {
        guard workspace?.session == request.session, workspace?.state.generation == request.generation else { return }
        changeLists { client, _ in
            try await client.removeFolder(session: request.session, generation: request.generation, folder: request.folder)
        }
    }

    private func changeLists(staleMessage: String = "This list or folder changed. Reopen its menu.",
                             _ apply: @escaping @Sendable (AccountClient, AccountWorkspace) async throws -> AccountWorkspace) {
        guard canChangeLists, let owner = workspace else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, let current = self.workspace,
                  current.session == owner.session, current.state.generation == owner.state.generation else { return }
            self.operation = .changingLists
            self.revision += 1
            self.job = Task {
                defer { self.operation = nil }
                do {
                    let next = try await apply(self.client, current)
                    guard self.workspace?.session == owner.session else { return }
                    self.workspace = next
                    if !next.state.pending.isEmpty {
                        self.status = "Waiting to sync"
                        self.scheduleSync(after: .milliseconds(350))
                    }
                } catch {
                    guard self.workspace?.session == owner.session else { return }
                    if let problem = error as? ReplicaError, problem == .staleRecord || problem == .staleRequest {
                        self.status = staleMessage
                    } else { self.status = Self.describe(error) }
                }
            }
        }
    }

    func duplicateList(_ source: AccountRecord) {
        guard canChangeLists, source.key.kind == "project", PersonalListMove.allows(source), let owner = workspace,
              owner.state.records[source.key]?.deleted == false,
              let name = lists?.entries.first(where: { $0.id == source.key.id })?.name else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, let current = self.workspace,
                  current.session == owner.session, current.state.generation == owner.state.generation else { return }
            self.copyEditor = AccountCopyEditor(workspace: current, source: source, name: name)
        }
    }

    func cancelCopy(_ editor: AccountCopyEditor) {
        if editor === copyEditor && operation != .changingLists { copyEditor = nil }
    }

    func confirmCopy(_ editor: AccountCopyEditor) {
        guard editor === copyEditor, let workspace, editor.belongs(to: workspace),
              !workspace.state.paused, operation == nil, !adding else { return }
        let policy = editor.policy
        operation = .changingLists
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let next = try await client.duplicateList(session: editor.session, generation: editor.generation,
                                                          source: editor.source, policy: policy)
                guard editor === copyEditor, editor.belongs(to: next.workspace) else { return }
                self.workspace = next.workspace
                copyEditor = nil
                navigate(to: next.project)
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                guard editor === copyEditor else { return }
                if let issue = error as? ReplicaError, issue == .staleRecord || issue == .staleRequest {
                    editor.failure = "This list changed. Reopen its menu."
                } else { editor.failure = Self.describe(error) }
            }
        }
    }

    func editList(_ source: AccountRecord) {
        openListEditor(source: source, folder: nil)
    }

    func newList(folder: String? = nil) {
        openListEditor(source: nil, folder: folder)
    }

    private func openListEditor(source: AccountRecord?, folder: String?) {
        guard canCreateList, let owner = workspace else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canCreateList, let current = self.workspace,
                  current.session == owner.session, current.state.generation == owner.state.generation else { return }
            if let source, self.lists?.projectsByID[source.key.id]?.key != source.key { return }
            self.listEditor = AccountListEditor(workspace: current, folder: folder, source: source)
        }
    }

    func pickListIcon(_ glyph: String, in editor: AccountListEditor, remember: Bool) {
        guard editor === listEditor, let workspace, editor.belongs(to: workspace), operation == nil,
              glyph.isEmpty || ListIconCatalog.shared?.icon(glyph) != nil else { return }
        if let folder = editor.folderEditor { folder.draft.icon = glyph }
        else { editor.draft.emoji = glyph }
        if remember, !glyph.isEmpty, var next = navigation {
            next.rememberIcon(glyph)
            updateNavigation(next)
        }
    }

    func newFolder(in editor: AccountListEditor) {
        guard editor === listEditor, editor.folderEditor == nil, let workspace, editor.belongs(to: workspace),
              !workspace.state.paused, operation == nil else { return }
        editor.folderEditor = AccountFolderEditor()
    }

    func cancelFolder(in editor: AccountListEditor) {
        if editor === listEditor && operation != .creatingFolder { editor.folderEditor = nil }
    }

    func createFolder(in editor: AccountListEditor) {
        guard editor === listEditor, let folder = editor.folderEditor, let workspace, editor.belongs(to: workspace),
              !workspace.state.paused, operation == nil, !adding else { return }
        let draft = folder.draft
        if let issue = draft.issue {
            folder.failure = issue.message
            return
        }
        operation = .creatingFolder
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let next = try await client.createFolder(session: editor.session, generation: editor.generation, draft: draft)
                guard editor === listEditor, folder === editor.folderEditor, editor.belongs(to: next.workspace) else { return }
                self.workspace = next.workspace
                editor.draft.folder = next.folder
                editor.folderEditor = nil
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                guard editor === listEditor, folder === editor.folderEditor else { return }
                folder.failure = (error as? PersonalFolderDraft.Issue)?.message ?? Self.describe(error)
            }
        }
    }

    func cancelList(_ editor: AccountListEditor) {
        if listEditor === editor && !editor.hasChild && operation != .creatingList { listEditor = nil }
    }

    private func editable(_ editor: AccountListEditor) -> Bool {
        guard editor === listEditor, !editor.hasChild, let workspace, editor.belongs(to: workspace),
              !workspace.state.paused, operation == nil, !adding else { return false }
        return true
    }

    func saveList(_ editor: AccountListEditor) {
        guard editable(editor), let lists, let workspace else { return }
        editor.touched = true
        guard lists.catalog.issue(editor.draft, editing: editor.source) == nil else { return }
        if let source = editor.source, !source.isInbox {
            if editor.draft.archived, lists.defaultProjectID == source.key.id,
               let entry = lists.entries.first(where: { $0.id == source.key.id }) {
                editor.confirmation = AccountArchiveEditor(workspace: workspace, source: source, entry: entry, lists: lists)
                return
            }
            if editor.draft.kind == .note, PersonalListDraft(editing: source).kind != .note,
               var navigation, navigation.explainedNoteList != true {
                navigation.explainedNoteList = true
                updateNavigation(navigation)
                editor.explainNotes = true
                return
            }
        }
        applyList(editor)
    }

    func requestDeletion(_ editor: AccountListEditor) {
        requestDeletion(editor, confirmed: false)
    }

    private func requestDeletion(_ editor: AccountListEditor, confirmed: Bool) {
        guard editable(editor), let workspace, let lists, let source = editor.source, !source.isInbox else { return }
        do {
            try PersonalListChange.checkDeletion(source, in: workspace.state)
            guard let entry = lists.entries.first(where: { $0.id == source.key.id }) else { throw ReplicaError.staleRecord }
            if !confirmed || lists.defaultProjectID == entry.id {
                editor.confirmation = AccountArchiveEditor(workspace: workspace, source: source, entry: entry,
                                                           lists: lists, deleting: true)
            } else {
                applyList(editor, deleting: true)
            }
        } catch { editor.showError(error) }
    }

    private func applyList(_ editor: AccountListEditor, deleting: Bool = false,
                           replacingDefaultWith replacement: AccountRecord? = nil) {
        let draft = editor.draft
        operation = .creatingList
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let next: AccountWorkspace
                if let source = editor.source {
                    let change: PersonalListChange
                    if replacement != nil { change = .makeDefault(replacing: source.key.id) }
                    else { change = deleting ? .delete : .edit(draft) }
                    next = try await client.changeList(session: editor.session, generation: editor.generation,
                                                       list: replacement ?? source, change: change)
                } else {
                    next = try await client.createList(session: editor.session, generation: editor.generation, draft: draft)
                }
                guard editor === listEditor, editor.belongs(to: next) else { return }
                self.workspace = next
                // Choosing a new default is independent. Keep the pending form
                // so the user must explicitly request archive or deletion again.
                if replacement == nil { listEditor = nil }
                else { editor.failure = nil }
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                if editor === listEditor { editor.showError(error) }
            }
        }
    }

    func present(_ mode: AccountPicker.Mode) {
        guard let workspace, workspace.state.schema == 3, operation == nil, !adding, picker?.mode != mode,
              !editingLists else { return }
        let session = workspace.session
        saveDetail { [weak self] saved in
            guard saved, let self, let current = self.workspace, current.session == session,
                  let lists = self.lists, let navigation = self.navigation, self.picker?.mode != mode,
                  !self.editingLists else { return }
            self.picker = AccountPicker(mode, workspace: current, projects: lists, history: navigation.history)
        }
    }

    func dismissPicker(_ request: AccountPicker) {
        if picker === request { picker = nil }
    }

    func clearSearchHistory(_ request: AccountPicker) {
        guard picker === request, var next = navigation, let workspace, !workspace.state.paused,
              request.belongs(to: workspace), let lists else { return }
        next.clearHistory()
        updateNavigation(next)
        request.refresh(workspace, projects: lists, history: [])
    }

    func choose(_ choice: AccountPicker.Choice?, from request: AccountPicker) {
        guard picker === request, let choice, let workspace, request.belongs(to: workspace),
              var next = navigation, operation == nil, !adding else { return }
        let offered = request.rows.contains { row in
            if row.id == choice { return true }
            if request.mode == .search, case .project(let id) = choice { return row.project == id }
            return false
        }
        guard offered || (choice == .results && request.mode == .search) else { return }
        switch choice {
        case .history(let word): request.change(word); return
        case .moreTasks, .moreLists, .moreFilters: request.expand(choice); return
        case .search: present(.search); return
        default: break
        }
        picker = nil
        if request.mode == .search && !workspace.state.paused {
            next.remember(request.words)
            updateNavigation(next)
        }
        switch choice {
        case .quickAdd: captureAfterPicker = true
        case .calendar: showCalendar()
        case .tasks, .inbox: navigate(to: inboxNavigationTarget ?? workspace.inbox)
        case .project(let id): navigate(to: id)
        case .filter(let id): showFilter(id)
        case .task(let key): showResults(request.words, selected: key.searchID)
        case .results: showResults(request.words)
        default: break
        }
    }

    func showResults(_ query: String, selected: String? = nil, filters: AccountSearch.Filters = .init()) {
        guard let workspace, workspace.state.schema == 3, filters.issue == nil else { return }
        if detailDraft != nil {
            saveDetail { [weak self] saved in
                guard saved, let self, self.workspace?.session == workspace.session else { return }
                self.showResults(query, selected: selected, filters: filters)
            }
            return
        }
        guard var next = navigation else { return }
        next.search(query, task: selected, filters: filters)
        if selected != nil { next.reconcileSearch(AccountSearch(workspace)) }
        updateNavigation(next)
    }

    var savedFilters: [PersonalSavedFilter] { workspace.map(PersonalSavedFilter.all(in:)) ?? [] }
    var canAddFilter: Bool { canChangeLists && workspace?.supportsFilterEditor == true }

    @Published private(set) var filterRemoval: AccountFilterRemoval?

    func requestFilterRemoval(_ item: PersonalSavedFilter) {
        guard canAddFilter, let owner = workspace, let draft = PersonalFilterRemoval(item, in: owner) else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canAddFilter, let current = self.workspace,
                  draft.isCurrent(in: current) else { return }
            self.filterRemoval = AccountFilterRemoval(draft)
        }
    }

    func cancelFilterRemoval(_ prompt: AccountFilterRemoval) {
        if filterRemoval === prompt && operation == nil { filterRemoval = nil }
    }

    func confirmFilterRemoval(_ prompt: AccountFilterRemoval) {
        guard filterRemoval === prompt, operation == nil, !adding, !prompt.stale,
              let current = workspace, prompt.draft.isCurrent(in: current) else { return }
        operation = .changingLists
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let fresh = try await client.deleteFilter(prompt.draft)
                guard fresh.session == workspace?.session, filterRemoval === prompt else { return }
                workspace = fresh
                filterRemoval = nil
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch ReplicaError.staleRecord {
                prompt.stale = true
            } catch { prompt.error = Self.describe(error) }
        }
    }

    func toggleFilters() {
        guard var next = navigation else { return }
        next.filtersFolded = next.filtersFolded != true
        updateNavigation(next)
    }

    func newFilter(fromSearch: Bool = false) { presentFilter(fromSearch: fromSearch) }

    func editFilter(_ item: PersonalSavedFilter) { presentFilter(fromSearch: false, editing: item) }

    private func presentFilter(fromSearch: Bool, editing: PersonalSavedFilter? = nil) {
        guard canAddFilter, let owner = workspace else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canAddFilter, let current = self.workspace, current.session == owner.session,
                  current.state.generation == owner.state.generation, let nav = self.navigation else { return }
            var rule = PersonalFilterRule()
            if fromSearch {
                guard let query = nav.searchQuery, nav.filterID == nil else { return }
                rule = PersonalFilterRule(words: query, filters: nav.filters)
                guard !rule.empty else { return }
            }
            guard let draft = PersonalFilterDraft(current, seed: rule, editing: editing) else { return }
            self.filterEditor = AccountFilterEditor(draft)
        }
    }

    func cancelFilter(_ editor: AccountFilterEditor) {
        if filterEditor === editor, operation == nil { filterEditor = nil }
    }

    func showFilter(_ id: String, selected: String? = nil) {
        guard let owner = workspace, !editingLists else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, let current = self.workspace, current.session == owner.session,
                  let item = self.savedFilters.first(where: { $0.id == id }), item.rule != nil,
                  var next = self.navigation else { return }
            next.openFilter(item, task: selected)
            next.reconcileSearch(AccountSearch(current))
            self.updateNavigation(next)
        }
    }

    func previewFilter(_ editor: AccountFilterEditor) {
        guard filterEditor === editor, !editor.previewing, editor.canPreview, let current = workspace,
              current.session == editor.draft.session, current.supportsFilterEditor,
              current.state.schema == 3, !current.state.paused, operation == nil, !adding else { return }
        editor.foldedProjects.removeAll()
        editor.foldedTasks.removeAll()
        editor.previewing = true
    }

    func filterPreview(_ editor: AccountFilterEditor) -> [AccountSearch.PreviewGroup] {
        guard filterEditor === editor, editor.previewing, let owner = workspace, owner.session == editor.draft.session,
              owner.supportsFilterEditor, !owner.state.paused, let navigation else { return [] }
        return AccountSearch(owner).preview(editor.draft.rule, completed: navigation.showsCompleted, now: localNow())
    }

    func saveFilter(_ editor: AccountFilterEditor) {
        guard filterEditor === editor, let current = workspace, current.session == editor.draft.session,
              current.supportsFilterEditor, !current.state.paused, operation == nil, !adding else { return }
        if editor.previewing {
            editor.previewing = false
            editor.touched = true
        }
        guard editor.draft.issue == nil, editor.rejection == nil else { return }
        let draft = editor.draft
        operation = .changingLists
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let (fresh, matched) = try await client.saveFilter(draft)
                guard fresh.session == workspace?.session, filterEditor === editor else { return }
                workspace = fresh
                filterEditor = nil
                guard matched else {
                    status = "The filter changed. Your edit is in Parked drafts."
                    return
                }
                if var next = navigation, let item = savedFilters.first(where: { $0.key == draft.key }) {
                    next.openFilter(item)
                    if !draft.icon.isEmpty { next.rememberIcon(draft.icon) }
                    updateNavigation(next)
                }
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch let issue as PersonalFilterDraft.Issue {
                editor.rejection = issue
            } catch {
                editor.failed = true
            }
        }
    }

    func openSearchFilters() {
        guard let session = workspace?.session, operation == nil, !adding, !editingLists else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, let current = self.workspace, current.session == session,
                  let navigation = self.navigation, let query = navigation.searchQuery, !self.editingLists else { return }
            self.searchEditor = AccountSearchEditor(query: query, filters: navigation.filters, owner: current)
        }
    }

    func openFilterResult(_ hit: AccountSearch.Hit, from editor: AccountSearchEditor) {
        guard searchEditor === editor, let workspace, var next = navigation,
              editor.matches.contains(where: { $0.id == hit.id }) else { return }
        // SearchDialog.OpenResult writes history. Shell.OnSearchFilters
        // accepts AppliedQuery only, which is absent on a preview click.
        if !workspace.state.paused {
            next.remember(editor.query)
            updateNavigation(next)
        }
        searchEditor = nil
    }

    func closeSearchFilters(_ editor: AccountSearchEditor, apply: Bool = false) {
        guard searchEditor === editor else { return }
        if apply {
            guard editor.filters.issue == nil, let navigation, navigation.searchQuery != nil else { return }
            showResults(editor.query.trimmingCharacters(in: .whitespacesAndNewlines),
                        selected: navigation.searchSelection, filters: editor.filters)
        }
        searchEditor = nil
    }

    func setCalendarSidebar(_ visible: Bool) {
        guard var nav = navigation, nav.inCalendar else { return }
        nav.calendarSidebar = visible
        updateNavigation(nav)
    }

    func toggleCalendarList(_ id: String?) {
        guard let session = workspace?.session, navigation?.inCalendar == true, operation == nil, !editingLists else { return }
        saveDetail { [weak self] saved in
            guard let self, saved, let owner = self.workspace, owner.session == session,
                  var nav = self.navigation, nav.inCalendar else { return }
            let lists = AccountCalendarLists(owner, hidden: nav.hiddenCalendars)
            let next = lists.toggling(id)
            guard nav.hiddenCalendars != next else { return }
            if let project = self.calendarTask?.projectID, next.contains(project) { self.calendarTask = nil }
            nav.hiddenCalendars = next
            self.updateNavigation(nav)
        }
    }

    func setWeekNumbers(_ visible: Bool, session: UUID) {
        guard workspace?.session == session, var next = navigation else { return }
        next.showWeekNumbers = visible
        updateNavigation(next)
    }

    func setCalendarPreference(_ choice: AccountCalendarPreference, in owner: AccountWorkspace) {
        guard workspace?.session == owner.session else { return }
        changeLists(staleMessage: AccountComposer.russian
                    ? "Настройки календаря изменились." : "Calendar settings changed. Check the current value.") { client, _ in
            try await client.setCalendarPreference(choice, in: owner)
        }
    }

    func showCalendarCountdowns(_ visible: Bool, session: UUID) {
        guard workspace?.session == session, workspace?.state.schema == 3,
              var nav = navigation, nav.inCalendar, nav.showCountdowns != visible else { return }
        nav.showCountdowns = visible
        updateNavigation(nav)
    }

    func setCalendarZones(_ value: AccountCalendarZones, session: UUID) {
        guard workspace?.session == session, workspace?.state.schema == 3,
              var next = navigation, next.inCalendar, next.timelineZones != value else { return }
        next.timelineZones = value
        updateNavigation(next)
    }

    func setCalendarDisplay(_ value: AccountCalendarDisplay, session: UUID) {
        guard workspace?.session == session, workspace?.state.schema == 3, let nav = navigation,
              nav.inCalendar, nav.calendarOptions != value else { return }
        saveDetail { [weak self] saved in
            guard let self, saved, self.workspace?.session == session, var next = self.navigation,
                  next.inCalendar else { return }
            next.calendarOptions = value
            self.updateNavigation(next)
            if let row = self.calendarTask, self.calendarItem(row.key, step: self.calendarStepID) == nil {
                self.calendarTask = nil
            }
        }
    }

    func setCalendarActivity(_ value: AccountCalendarActivity, session: UUID) {
        guard workspace?.session == session, workspace?.state.schema == 3, var nav = navigation,
              nav.inCalendar, nav.activityLayers != value else { return }
        if !value.completed, calendarTask?.isClosed == true || calendarStepID != nil {
            saveDetail { [weak self] saved in
                guard saved, let self, self.workspace?.session == session,
                      var next = self.navigation, next.inCalendar else { return }
                next.activityLayers = value
                self.updateNavigation(next)
                if let row = self.calendarTask, self.calendarItem(row.key, step: self.calendarStepID) == nil {
                    self.calendarTask = nil
                }
            }
            return
        }
        nav.activityLayers = value
        updateNavigation(nav)
    }

    func showCalendarFuture(_ visible: Bool) {
        guard workspace?.state.schema == 3, var next = navigation, next.inCalendar else { return }
        next.setFuture(visible)
        updateNavigation(next)
    }

    @Published private(set) var matrixEditor: AccountMatrixEditor?
    @Published private(set) var matrixTask: AccountRecord?
    @Published private(set) var matrixError: String?

    var matrix: PersonalMatrix? {
        guard let workspace, let navigation, navigation.inMatrix else { return nil }
        let clock = AccountClock(zone: lists?.smart?.zone ?? .current)
        return PersonalMatrix(workspace, clock: clock, now: localNow(), folded: navigation.folded)
    }

    private func matrixItem(_ key: RecordKey) -> AccountRecord? {
        matrix?.quadrants.lazy.compactMap { $0.rows.first { $0.id == key }?.record }.first
    }

    func showMatrix(preset: PersonalMatrixRules.Action? = nil) {
        guard let owner = workspace, owner.matrixVisible, operation == nil, !adding, !editingLists else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, let current = self.workspace, current.session == owner.session,
                  current.state.generation == owner.state.generation, let rules = PersonalMatrixRules(current),
                  var next = self.navigation else { return }
            self.matrixTask = nil
            self.matrixError = nil
            next.showMatrix()
            self.visibleRows = []
            self.updateNavigation(next)
            if let preset { self.changeMatrix(preset, rules: rules) }
        }
    }

    var canChangeMatrixTask: Bool {
        guard let workspace, navigation?.inMatrix == true, workspace.matrixVisible,
              !workspace.state.paused, matrixTask == nil, !savingDetail else { return false }
        return operation == nil && !adding && picker == nil && !editingLists
    }

    func createMatrixTask(_ title: String, level: Int, rules: PersonalMatrixRules) async throws {
        guard canChangeMatrixTask, workspace?.session == rules.session else { throw ReplicaError.staleRequest }
        operation = .changingTask
        defer { operation = nil }
        matrixError = nil
        revision += 1
        let clock = AccountClock(zone: lists?.smart?.zone ?? .current)
        let fresh = try await client.createMatrixTask(title, level: level, rules: rules, clock: clock, now: localNow())
        guard workspace?.session == fresh.session else { throw ReplicaError.staleRequest }
        workspace = fresh
        status = "Waiting to sync"
        scheduleSync(after: .milliseconds(350))
    }

    func completeMatrixTask(_ task: AccountRecord) {
        guard canChangeMatrixTask, let owner = workspace, !task.isNote,
              matrixItem(task.key) != nil else { return }
        if task.schema < 3 {
            // Legacy workspaces have Matrix task actions but no v3 list editor.
            changeCompletion(task, in: owner, action: .toggle)
        } else { toggleCompletion(task) }
    }

    var canChangeMatrix: Bool {
        guard let workspace, workspace.state.schema >= 2, !workspace.state.paused else { return false }
        return operation == nil && !adding && picker == nil && !editingLists
    }

    func editQuadrant(_ level: Int, rules: PersonalMatrixRules, ru: Bool) {
        guard canChangeMatrix, matrixTask == nil, navigation?.inMatrix == true,
              let owner = workspace, rules.canEdit(in: owner), (1...4).contains(level),
              let draft = PersonalMatrixEdit(rules: rules, level: level,
                                             defaultName: AccountMatrixEditor.heading(level, ru: ru)) else { return }
        matrixError = nil
        matrixEditor = AccountMatrixEditor(draft, workspace: owner, ru: ru)
    }

    func pickQuadrantIcon(_ glyph: String, in editor: AccountMatrixEditor, remember: Bool) {
        guard matrixEditor === editor, operation == nil,
              glyph.isEmpty || ListIconCatalog.shared?.icon(glyph) != nil else { return }
        editor.draft.emoji = glyph
        if remember, !glyph.isEmpty, var next = navigation {
            next.rememberIcon(glyph)
            updateNavigation(next)
        }
    }

    func cancelQuadrant(_ editor: AccountMatrixEditor) {
        if editor === matrixEditor { matrixEditor = nil }
    }

    func saveQuadrant(_ editor: AccountMatrixEditor) {
        guard editor === matrixEditor, let owner = workspace, editor.draft.nameIssue == nil,
              operation == nil, navigation?.inMatrix == true, matrixTask == nil,
              editor.draft.rules.canEdit(in: owner), !adding, picker == nil else { return }
        matrixEditor = nil
        changeMatrix(.edit(editor.draft), rules: editor.draft.rules)
    }

    func changeMatrix(_ action: PersonalMatrixRules.Action, rules: PersonalMatrixRules) {
        guard canChangeMatrix, navigation?.inMatrix == true, let owner = workspace, matrixTask == nil,
              rules.canEdit(in: owner) else { return }
        operation = .changingLists
        matrixError = nil
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let fresh = try await client.applyMatrix(action, to: rules)
                guard fresh.session == workspace?.session else { return }
                workspace = fresh
                if !fresh.state.pending.isEmpty {
                    status = "Waiting to sync"
                    scheduleSync(after: .milliseconds(350))
                }
            } catch PersonalMatrixEdit.Issue.reference {
                matrixError = "A selected list, folder or tag is unavailable."
            } catch PersonalMatrixEdit.Issue.options {
                matrixError = "Check the quadrant conditions and selection limits."
            } catch ReplicaError.staleRecord {
                if case .move = action { matrixError = "The selection or quadrant rules changed. Check the Matrix and try again." }
                else { matrixError = "The quadrant rules changed. Check the Matrix and try again." }
            } catch { matrixError = Self.describe(error) }
        }
    }

    func foldMatrixTask(_ key: RecordKey, in level: Int, folded: Bool) {
        guard var next = navigation, next.inMatrix, matrixTask == nil, operation == nil,
              let quadrant = matrix?.quadrants.first(where: { $0.id == level }),
              quadrant.rows.contains(where: { $0.id == key && $0.hasChildren }) else { return }
        next.foldMatrixTask(key.id, folded: folded)
        updateNavigation(next)
    }

    @Published private(set) var calendarTask: AccountRecord? {
        didSet { if oldValue?.key != calendarTask?.key { calendarStepID = nil } }
    }
    private(set) var calendarStepID: String?

    private func calendarItem(_ key: RecordKey, step: String? = nil) -> AccountRecord? {
        guard key.kind == "task", key.scope == .personal, let owner = workspace,
              owner.profile == key.profile, let nav = navigation, nav.inCalendar, let day = nav.calendarDay else { return nil }
        let calendar = AccountWeek(owner, containing: day, clock: AccountClock(zone: .current), timeline: nav.timeline,
                                   hidden: nav.hiddenCalendars, activity: nav.activityLayers,
                                   display: nav.calendarOptions, now: localNow())
        // A dated step projects its owner, including when the owner has no date.
        if let row = calendar.entries.first(where: {
            $0.id == key && $0.preview == nil && (step == nil || $0.record.calendarID == step)
        }) { return row.record.calendarOwner }
        return step == nil ? trayItem(key, in: owner, options: nav.arrange) : nil
    }

    @Published private(set) var eventEditor: AccountEventEditor?
    @Published var eventArchive = false

    func archiveEvent(_ row: AccountRecord) {
        guard operation == nil, canChangeLists, let owner = workspace,
              navigation?.inCalendar == true, let day = navigation?.calendarDay else { return }
        do {
            let event = try PersonalCalendarEvent(in: owner, day: day, existing: row)
            writeCalendarEvent(event.archiving(), arranging: true)
        } catch { arrangeError = AccountEventEditor.message(error) }
    }

    func restoreEvent(_ draft: PersonalCalendarEvent) {
        guard eventArchive, canChangeLists, navigation?.inCalendar == true else { return }
        writeCalendarEvent(draft, arranging: true)
    }

    func archiveEvent(_ editor: AccountEventEditor) {
        guard eventEditor === editor, editor.value.original != nil else { return }
        writeCalendarEvent(editor.value.archiving(), editor: editor)
    }

    func removeEventOccurrence(_ editor: AccountEventEditor) {
        guard eventEditor === editor, editor.value.original?.eventIndex != nil else { return }
        editor.confirmRemoval = false
        writeCalendarEvent(editor.value.removingOccurrence(), editor: editor)
    }

    func newCalendarEvent() {
        editCalendarEvent(nil)
    }

    private func editCalendarEvent(_ item: AccountRecord?) {
        guard canChangeLists, let session = workspace?.session, navigation?.inCalendar == true,
              let day = navigation?.calendarDay else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, let owner = self.workspace, owner.session == session,
                  self.navigation?.inCalendar == true, self.navigation?.calendarDay == day else { return }
            do {
                let draft = try PersonalCalendarEvent(in: owner, day: day, existing: item)
                self.calendarTask = nil
                self.eventEditor = AccountEventEditor(draft)
            } catch { self.arrangeError = AccountEventEditor.message(error) }
        }
    }

    func cancelCalendarEvent(_ editor: AccountEventEditor) {
        if eventEditor === editor && operation == nil { eventEditor = nil }
    }

    func saveCalendarEvent(_ editor: AccountEventEditor) {
        guard eventEditor === editor, operation == nil else { return }
        do {
            if let proposal = try editor.value.proposal(), let first = proposal.scopes.first {
                editor.error = nil
                editor.selected = first
                if proposal.scopes.count > 1 {
                    editor.proposal = proposal
                } else {
                    writeCalendarEvent(editor.value.choosing(first), editor: editor)
                }
            } else { writeCalendarEvent(editor.value, editor: editor) }
        } catch { editor.error = AccountEventEditor.message(error) }
    }

    func cancelEventScope(_ editor: AccountEventEditor) {
        guard eventEditor === editor, operation == nil else { return }
        if editor.fromGesture { cancelCalendarEvent(editor) }
        else { editor.cancelScope() }
    }

    func applyEventScope(_ editor: AccountEventEditor) {
        guard eventEditor === editor, operation == nil,
              editor.proposal?.scopes.contains(editor.selected) == true else { return }
        writeCalendarEvent(editor.value.choosing(editor.selected), editor: editor)
    }

    private func writeCalendarEvent(_ event: PersonalCalendarEvent, editor: AccountEventEditor? = nil,
                                    arranging: Bool = false) {
        guard workspace?.session == event.session, operation == nil else { return }
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let next = try await client.saveCalendarEvent(event)
                guard workspace?.session == next.session else { return }
                if let editor, eventEditor === editor { eventEditor = nil }
                workspace = next
                if !next.state.pending.isEmpty {
                    status = "Waiting to sync"
                    scheduleSync(after: .milliseconds(350))
                }
            } catch {
                guard workspace?.session == event.session else { return }
                let message = AccountEventEditor.message(error)
                if let editor { editor.proposal = nil; editor.error = message }
                else if arranging { arrangeError = message }
                else { status = message }
            }
        }
    }

    @Published var activityDetail: AccountActivitySelection?

    private func openCalendarActivity(_ row: AccountRecord) {
        guard let session = workspace?.session, let nav = navigation, nav.inCalendar, let day = nav.calendarDay,
              !editingLists, !eventArchive, operation == nil, !adding else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, let owner = self.workspace, owner.session == session,
                  let active = self.navigation, active.inCalendar, active.calendarDay == day,
                  active.timeline == nav.timeline else { return }
            let now = self.localNow()
            guard owner.visibleActivity(row, on: day, timeline: active.timeline, layers: active.activityLayers,
                                        clock: .init(zone: .current), now: now),
                  let selection = AccountActivitySelection(row, owner: owner, now: now) else { return }
            self.calendarTask = nil
            self.activityDetail = selection
        }
    }

    func recordHabit(_ selection: AccountActivitySelection, action: PersonalHabitDay.Action) {
        guard activityDetail === selection, let day = selection.habit, workspace?.session == day.session,
              operation == nil, !adding, day.canRecord else { return }
        selection.error = nil
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let next = try await client.recordHabit(day, action: action, now: localNow())
                guard workspace?.session == next.session else { return }
                selection.habit = day.refreshed(in: next, now: localNow())
                selection.entering = false
                workspace = next
                if !next.state.pending.isEmpty {
                    status = "Waiting to sync"
                    scheduleSync(after: .milliseconds(350))
                }
            } catch {
                guard workspace?.session == day.session, activityDetail === selection else { return }
                selection.error = error
            }
        }
    }

    @Published var countdownDetail: AccountCountdownSelection?

    private func openCountdown(_ row: AccountRecord) {
        guard let session = workspace?.session, let nav = navigation, nav.inCalendar, nav.showCountdowns,
              let day = nav.calendarDay, let target = row.activityDay,
              !editingLists, !eventArchive, operation == nil, !adding else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, let owner = self.workspace, owner.session == session,
                  let current = self.navigation, current.inCalendar, current.showCountdowns,
                  current.calendarDay == day, current.timeline == nav.timeline,
                  current.timeline.dates(at: day, firstWeekday: owner.firstWeekday).contains(target),
                  let item = owner.countdown(for: row) else { return }
            self.calendarTask = nil
            self.countdownDetail = .init(row: row, item: item)
        }
    }

    func openCalendarTask(_ task: AccountRecord) {
        if task.key.kind == "habit" || task.key.kind == "focusRecord" {
            openCalendarActivity(task)
            return
        }
        if task.key.kind == "countdown" {
            openCountdown(task)
            return
        }
        if task.isEditableCalendarEvent {
            editCalendarEvent(task)
            return
        }
        let step = task.calendarStep == nil ? nil : task.calendarID
        guard navigation?.inCalendar == true, operation == nil, !adding,
              let fresh = calendarItem(task.key, step: step), fresh.version == task.version,
              task.occurrence?.index == fresh.occurrence?.index else { return }
        if hasTaskDraft, selection != fresh.key {
            saveDetail { [weak self] saved in if saved { self?.openCalendarTask(task) } }
            return
        }
        selection = fresh.key
        if calendarTask?.key == fresh.key { calendarStepID = step }
    }

    func showCalendar(on day: AccountDay? = nil, timeline: AccountTimeline? = nil) {
        guard let workspace, operation == nil, eventEditor == nil, !adding else { return }
        let session = workspace.session
        saveDetail { [weak self] saved in
            guard saved, let self, self.workspace?.session == session, var next = self.navigation else { return }
            let today = AccountClock(zone: .current).local(Date()).day
            if self.calendarTask != nil { self.calendarTask = nil }
            next.showCalendar(day ?? next.calendarDay ?? today, timeline: timeline)
            self.updateNavigation(next)
        }
    }

    @Published var arrangeError: String?

    func saveCalendarOffset(_ y: Double, session: UUID) {
        guard workspace?.session == session, var nav = navigation, nav.inCalendar, y.isFinite else { return }
        nav.hourOffset = max(0, y)
        updateNavigation(nav)
    }

    func setArrange(_ options: AccountArrange.Options) {
        guard var nav = navigation, nav.inCalendar, canChangeLists, calendarTask == nil else { return }
        nav.arrange = options
        updateNavigation(nav)
    }

    private func trayItem(_ key: RecordKey, in owner: AccountWorkspace, options: AccountArrange.Options) -> AccountRecord? {
        guard options.visible else { return nil }
        return AccountArrange(owner, options: options, hidden: navigation?.hiddenCalendars ?? []).groups.lazy
            .filter { $0.heading == nil || !options.folded.contains($0.id) }
            .flatMap(\.rows).first { $0.task.key == key && !$0.context }?.task
    }

    func arrange(_ move: AccountArrange.Move, on target: AccountArrange.Target, device: TimeZone = .current) {
        guard let owner = workspace, let nav = navigation, nav.inCalendar,
              move.session == owner.session, calendarTask == nil, eventEditor == nil else { return }
        do {
            guard canChangeLists, !savingDetail, let selected = nav.calendarDay else { throw ReplicaError.staleRecord }
            if let list = move.task.projectID, nav.hiddenCalendars.contains(list) { throw ReplicaError.staleRecord }
            let page = AccountCalendarPage(owner, containing: selected, clock: AccountClock(zone: device),
                                           timeline: nav.timeline, hidden: nav.hiddenCalendars,
                                           activity: nav.activityLayers, display: nav.calendarOptions)
            switch target {
            case .tray:
                guard nav.arrange.visible else { throw ReplicaError.staleRecord }
            case .allDay(let day), .calendarDay(let day), .timed(let day, _):
                // Grabbing the interior of a span can put its new start
                // before this page. At least the grabbed day must be visible.
                let visible = page.days.filter { nav.calendarOptions.includes(weekday: $0.weekday, in: nav.timeline.mode) }
                if !visible.contains(day) {
                    guard !move.fromTray, !move.resize, let first = visible.first(where: { $0 > day }),
                          let schedule = move.task.schedule(clock: AccountClock(zone: device)),
                          day.days(until: first) <= schedule.start.day.days(until: schedule.lastDay)
                    else { throw ReplicaError.staleRecord }
                }
                guard !move.fromTray || trayItem(move.task.key, in: owner, options: nav.arrange) != nil else {
                    throw ReplicaError.staleRecord
                }
            }
            let change = try move.dropping(on: target, in: owner, device: device)
            if move.task.isEditableCalendarEvent, case .date(let date) = change {
                var event = try PersonalCalendarEvent(in: owner, day: selected, existing: move.task)
                event.date = date
                if let proposal = try event.proposal(), let first = proposal.scopes.first {
                    if proposal.scopes.count == 1 {
                        writeCalendarEvent(event.choosing(first), arranging: true)
                    } else {
                        let editor = AccountEventEditor(event)
                        editor.fromGesture = true
                        editor.selected = first
                        editor.proposal = proposal
                        eventEditor = editor
                    }
                } else { writeCalendarEvent(event, arranging: true) }
            } else {
                writeTask(move.task, in: owner, change: change, arranging: true)
            }
        } catch {
            if move.task.isEditableCalendarEvent { arrangeError = AccountEventEditor.message(error); return }
            arrangeError = error as? ReplicaError == .staleRecord
                ? "The task changed. Start the drag again." : Self.describe(error)
        }
    }

    var localNow: () -> Date = Date.init

    struct SelectionGroup {
        var anchor: RecordKey
        var keys: Set<RecordKey>
    }

    @Published private(set) var selectionGroup: SelectionGroup? {
        didSet {
            if oldValue?.keys != selectionGroup?.keys { batchDateEditor = nil }
        }
    }
    @Published private(set) var batchDateEditor: AccountBatchDateEditor?
    @Published private(set) var taskTags: AccountTaskTagPicker?

    func extendSelection(to target: RecordKey, range: Bool) {
        guard canChangeLists, !savingDetail, target.scope == .personal, let owner = workspace,
              let anchor = selectionGroup?.anchor ?? selection, anchor.scope == .personal else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, self.workspace?.session == owner.session,
                  self.workspace?.state.generation == owner.state.generation,
                  (self.selectionGroup?.anchor ?? self.selection) == anchor else { return }
            let keys = self.visibleRows.map { $0.record.key }
            guard let start = keys.firstIndex(of: anchor), let end = keys.firstIndex(of: target) else { return }
            var next = self.selectionGroup ?? SelectionGroup(anchor: anchor, keys: [anchor])
            if range {
                next.keys = Set(keys[min(start, end)...max(start, end)])
            } else if !next.keys.insert(target).inserted {
                next.keys.remove(target)
                if next.anchor == target, let first = keys.first(where: next.keys.contains) { next.anchor = first }
            }
            guard next.keys.allSatisfy({ $0.scope == .personal }) else { return }
            if next.keys.count < 2 { self.selection = next.keys.first }
            else {
                if self.selection != next.anchor { self.selection = next.anchor }
                self.selectionGroup = next
            }
        }
    }

    func chooseTaskTags(_ task: AccountRecord, toggle: String? = nil) {
        guard selectionGroup == nil else { return }
        afterTaskText(task) { [weak self] item, current in
            guard let self, self.selection == item.key, let draft = PersonalTaskTags(current, selection: [item]) else { return }
            let picker = AccountTaskTagPicker(draft)
            self.taskTags = picker
            if let toggle {
                picker.draft.toggle(toggle)
                self.applyTaskTags(picker)
            }
        }
    }

    var batchSelection: PersonalBatchSelection? {
        guard let owner = workspace, let group = selectionGroup else { return nil }
        let rows = visibleRows.map(\.record).filter { group.keys.contains($0.key) }
        guard rows.count == group.keys.count else { return nil }
        return PersonalBatchSelection(owner, selection: rows)
    }

    var batchToday: AccountDay { AccountClock(zone: .current).local(localNow()).day }

    var canSetGroupDate: Bool {
        canChangeLists && !savingDetail && !hasTaskDraft && batchSelection?.dateKeys.isEmpty == false
    }

    func chooseGroupDate(_ batch: PersonalBatchSelection, shift: Bool = false, direct: Bool = false) {
        guard batchDateEditor == nil, canSetGroupDate, selectionGroup?.keys == batch.keys,
              let owner = workspace, owner.session == batch.session else { return }
        guard !direct || (shift && batch.showsShiftButton) else { return }
        let editor = AccountBatchDateEditor(batch, owner: owner, today: batchToday, direct: direct)
        if shift {
            guard let draft = PersonalBatchShift(batch) else { return }
            editor.shift = draft
        }
        batchDateEditor = editor
    }

    func cancelGroupDate(_ editor: AccountBatchDateEditor) {
        if batchDateEditor === editor { batchDateEditor = nil }
    }

    func applyGroupDate(_ date: AccountDay?, from editor: AccountBatchDateEditor) {
        guard batchDateEditor === editor, editor.shift == nil else { return }
        batchDateEditor = nil
        setGroupDate(date, for: editor.selection)
    }

    func applyGroupShift(_ change: PersonalBatchShift.Change, from editor: AccountBatchDateEditor) {
        guard batchDateEditor === editor, editor.shift != nil, let owner = workspace,
              owner.session == change.session, canSetGroupDate,
              selectionGroup?.keys == editor.selection.keys, change.keys.isSubset(of: editor.selection.dateKeys) else { return }
        batchDateEditor = nil
        if !change.keys.isEmpty { performBatch(.shift(change), in: owner) }
    }

    func setGroupDate(_ date: AccountDay?, for batch: PersonalBatchSelection) {
        guard batchDateEditor == nil, canSetGroupDate, selectionGroup?.keys == batch.keys,
              workspace?.session == batch.session else { return }
        changeLists(staleMessage: "The selection changed. Review it and try again.") { client, _ in
            try await client.applyBatch(.date(date), to: batch)
        }
    }

    var canSetGroupPriority: Bool {
        canChangeLists && !savingDetail && !hasTaskDraft && batchSelection?.priorityKeys.isEmpty == false
    }

    func setGroupPriority(_ priority: CapturePriority, for batch: PersonalBatchSelection) {
        guard canSetGroupPriority, selectionGroup?.keys == batch.keys, workspace?.session == batch.session else { return }
        changeLists(staleMessage: "The selection changed. Review it and try again.") { client, _ in
            try await client.applyBatch(.priority(priority), to: batch)
        }
    }

    var groupConversion: PersonalTaskConversion? {
        guard let owner = workspace, let group = selectionGroup else { return nil }
        let rows = visibleRows.map(\.record).filter { group.keys.contains($0.key) }
        guard rows.count == group.keys.count, rows.count >= 2 else { return nil }
        return PersonalTaskConversion(owner, selection: rows)
    }

    func convertSelection(_ change: PersonalTaskConversion) {
        guard let owner = workspace, canChangeLists, !savingDetail, !hasTaskDraft,
              let group = selectionGroup, group.keys == Set(change.keys) else { return }
        performBatch(.conversion(change), in: owner)
    }

    func convertTask(_ task: AccountRecord) {
        guard selectionGroup == nil else { return }
        afterTaskText(task) { [weak self] item, owner in
            guard let self, self.selectionGroup == nil, task.isNote == item.isNote,
                  let change = PersonalTaskConversion(owner, selection: [item]) else { return }
            self.performBatch(.conversion(change), in: owner)
        }
    }

    enum BatchChange {
        case conversion(PersonalTaskConversion)
        case shift(PersonalBatchShift.Change)

        var keys: Set<RecordKey> {
            switch self {
            case .conversion(let change): Set(change.keys)
            case .shift(let change): change.keys
            }
        }
    }

    struct BatchNotice: Identifiable {
        let id = UUID()
        let change: BatchChange
    }
    @Published private(set) var batchNotice: BatchNotice?

    func undoBatch(_ notice: BatchNotice) {
        guard batchNotice?.id == notice.id, canChangeLists, !savingDetail else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.batchNotice?.id == notice.id, self.canChangeLists,
                  let owner = self.workspace else { return }
            self.showTaskNotice()
            self.performBatch(notice.change, in: owner, undo: true)
        }
    }

    private func performBatch(_ change: BatchChange, in owner: AccountWorkspace, undo: Bool = false) {
        operation = .changingTask
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let next: AccountWorkspace
                switch change {
                case .conversion(let value): next = try await client.convertTasks(value, undo: undo)
                case .shift(let value): next = try await client.shiftTasks(value, undo: undo)
                }
                guard workspace?.session == next.session else { return }
                workspace = next
                if undo {
                    let visible = visibleRows.map(\.record.key).filter(change.keys.contains)
                    if let first = visible.first, navigation?.inCalendar != true, navigation?.inMatrix != true {
                        selection = first
                        if visible.count > 1 { selectionGroup = SelectionGroup(anchor: first, keys: Set(visible)) }
                    }
                } else {
                    showTaskNotice(batch: change)
                }
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                guard workspace?.session == owner.session else { return }
                status = error as? ReplicaError == .staleRecord
                    ? "The selection changed. Review it and try again." : Self.describe(error)
            }
        }
    }

    var groupTags: PersonalTaskTags? {
        guard let owner = workspace, let group = selectionGroup else { return nil }
        let items = visibleRows.map(\.record).filter { group.keys.contains($0.key) }
        guard items.count == group.keys.count else { return nil }
        return PersonalTaskTags(owner, selection: items)
    }

    func chooseGroupTags() {
        guard canChangeLists, !savingDetail, let draft = groupTags else { return }
        taskTags = AccountTaskTagPicker(draft)
    }

    func createTaskTag(_ picker: AccountTaskTagPicker) {
        guard taskTags === picker, operation == nil, !picker.stale, picker.creation == nil,
              picker.draft.canCreate(picker.query), let current = workspace,
              let draft = PersonalTag(current, name: picker.query.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
        picker.creation = AccountTagEditor(draft)
    }

    func cancelTaskTags(_ picker: AccountTaskTagPicker) {
        if taskTags === picker && operation == nil && picker.creation == nil { taskTags = nil }
    }

    func applyTaskTags(_ picker: AccountTaskTagPicker) {
        guard taskTags === picker, picker.draft.session == workspace?.session, operation == nil, !adding,
              !picker.stale, picker.creation == nil else { return }
        let draft = picker.draft
        operation = .changingTask
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let fresh = try await client.saveTaskTags(draft)
                guard fresh.session == workspace?.session else { return }
                workspace = fresh
                taskTags = nil
                if !fresh.state.pending.isEmpty {
                    status = "Waiting to sync"
                    scheduleSync(after: .milliseconds(350))
                }
            } catch ReplicaError.staleRecord {
                picker.stale = true
            } catch PersonalTaskTags.Issue.tooMany {
                picker.tooMany = true
            } catch { picker.error = Self.describe(error) }
        }
    }

    @Published private(set) var tagRemoval: AccountTagRemoval?

    func requestTagRemoval(_ source: AccountRecord) {
        guard canChangeLists, let owner = workspace, source.tagName != nil else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, let current = self.workspace, current.session == owner.session,
                  current.state.generation == owner.state.generation,
                  let draft = PersonalTag(current, original: source) else { return }
            self.tagRemoval = AccountTagRemoval(draft, source: source, generation: owner.state.generation)
        }
    }

    func cancelTagRemoval(_ prompt: AccountTagRemoval) {
        if tagRemoval === prompt && operation == nil { tagRemoval = nil }
    }

    func confirmTagRemoval(_ prompt: AccountTagRemoval) {
        guard tagRemoval === prompt, operation == nil, !adding, !prompt.stale, !prompt.tooMany,
              let owner = workspace, prompt.session == owner.session, prompt.generation == owner.state.generation else { return }
        operation = .changingLists
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let fresh = try await client.deleteTag(session: owner.session, generation: prompt.generation, source: prompt.source)
                guard fresh.session == workspace?.session else { return }
                workspace = fresh
                tagRemoval = nil
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch ReplicaError.staleRecord {
                prompt.stale = true
            } catch PersonalTagMerge.Issue.tooManyMembers {
                prompt.tooMany = true
            } catch { prompt.error = Self.describe(error) }
        }
    }

    @Published private(set) var tagMerge: AccountTagMerge?

    func canMergeTag(_ source: AccountRecord) -> Bool {
        guard canChangeLists, let owner = workspace, let draft = PersonalTagMerge(source, in: owner) else { return false }
        return !draft.candidates.isEmpty
    }

    func chooseTagMerge(_ source: AccountRecord) {
        guard canMergeTag(source), let owner = workspace else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, let active = self.workspace, owner.session == active.session,
                  owner.state.generation == active.state.generation, let draft = PersonalTagMerge(source, in: active),
                  !draft.candidates.isEmpty else { return }
            self.tagMerge = AccountTagMerge(draft)
        }
    }

    func cancelTagMerge(_ prompt: AccountTagMerge) {
        if tagMerge === prompt && operation == nil { tagMerge = nil }
    }

    func confirmTagMerge(_ prompt: AccountTagMerge) {
        guard tagMerge === prompt, operation == nil, !adding, !prompt.stale, let target = prompt.draft.destination,
              prompt.draft.session == workspace?.session else { return }
        let draft = prompt.draft
        operation = .changingLists
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let fresh = try await client.mergeTag(draft)
                guard fresh.session == workspace?.session else { return }
                let follow = navigation?.tag == draft.source.key.id
                workspace = fresh
                tagMerge = nil
                if follow, var next = navigation, let lists {
                    next.openTag(target.key.id)
                    visibleRows = next.reconcile(lists, inbox: fresh.inbox)
                    updateNavigation(next)
                }
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch ReplicaError.staleRecord {
                prompt.stale = true
            } catch PersonalTagMerge.Issue.target {
                prompt.stale = true
            } catch PersonalTagMerge.Issue.tooManyMembers {
                prompt.tooMany = true
            } catch { prompt.error = Self.describe(error) }
        }
    }

    @Published private(set) var tagEditor: AccountTagEditor?

    func toggleTags() {
        guard canChangeLists, var next = navigation else { return }
        next.tagsExpanded.toggle()
        updateNavigation(next)
    }

    func showTag(_ key: RecordKey) {
        guard canChangeLists, let owner = workspace, navigation?.tag != key.id else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, self.workspace?.session == owner.session,
                  self.workspace?.state.generation == owner.state.generation, let lists = self.lists,
                  lists.tags.contains(where: { $0.key == key }), var next = self.navigation else { return }
            next.openTag(key.id)
            self.visibleRows = next.reconcile(lists, inbox: owner.inbox)
            self.updateNavigation(next)
        }
    }

    func editTag(_ tag: AccountRecord? = nil, parent: AccountRecord? = nil) {
        guard canChangeLists, let owner = workspace else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, let current = self.workspace, current.session == owner.session,
                  current.state.generation == owner.state.generation,
                  let draft = PersonalTag(current, original: tag, parent: parent?.key.id) else { return }
            if let parent, !draft.parents.contains(where: { $0.key == parent.key }) { return }
            self.tagEditor = AccountTagEditor(draft)
        }
    }

    func cancelTag(_ editor: AccountTagEditor) {
        guard operation == nil else { return }
        if tagEditor === editor { tagEditor = nil }
        if taskTags?.creation === editor { taskTags?.creation = nil }
    }

    func saveTag(_ editor: AccountTagEditor) {
        guard tagEditor === editor || taskTags?.creation === editor,
              editor.draft.session == workspace?.session, operation == nil, !adding,
              editor.draft.issue == nil else { return }
        let draft = editor.draft
        operation = .changingLists
        revision += 1
        job = Task {
            var apply: AccountTaskTagPicker?
            defer {
                operation = nil
                if let apply { applyTaskTags(apply) }
            }
            do {
                let fresh = try await client.saveTag(draft)
                guard fresh.session == workspace?.session else { return }
                workspace = fresh
                tagEditor = nil
                if let picker = taskTags, picker.creation === editor {
                    picker.creation = nil
                    do {
                        try picker.draft.includeCreated(draft.key, in: fresh)
                        picker.query = ""
                        if picker.draft.batch { apply = picker }
                    } catch { picker.stale = true }
                } else if draft.original == nil, var next = navigation {
                    next.tagsExpanded = true
                    updateNavigation(next)
                }
                if !fresh.state.pending.isEmpty {
                    status = "Waiting to sync"
                    scheduleSync(after: .milliseconds(350))
                }
            } catch ReplicaError.staleRecord {
                editor.stale = true
            } catch let issue as PersonalTag.Issue {
                editor.issue = issue
            } catch { editor.error = Self.describe(error) }
        }
    }

    @Published private(set) var inboxReplacement: AccountInboxReplacement?

    var hidesInbox: Bool {
        guard let lists, let inbox = workspace?.inbox else { return false }
        return smartPreferences.hidesInbox(inbox, in: lists)
    }

    var inboxNavigationTarget: String? {
        hidesInbox ? lists?.defaultProjectID : workspace?.inbox
    }

    func visibleInSidebar(_ id: String) -> Bool {
        guard let lists, workspace?.inbox == id else { return true }
        return smartPreferences.showsInbox(id, in: lists, includingNotes: listDisplay.counts != .tasks)
    }

    func displayInbox(_ display: AccountSmartPreferences.Display, in manager: AccountSmartManager? = nil) {
        guard let owner = workspace, owner.state.schema == 3, !owner.state.paused, operation == nil,
              !adding, inboxReplacement == nil else { return }
        if let manager {
            guard smartManager === manager, manager.session == owner.session else { return }
        } else {
            guard canChangeLists else { return }
            if hasTaskDraft {
                saveDetail { [weak self] saved in
                    guard saved, self?.workspace?.session == owner.session else { return }
                    self?.displayInbox(display)
                }
                return
            }
        }
        if display == .hide {
            guard let current = lists?.defaultProjectID else { return }
            if current == owner.inbox && manager?.replacement == nil {
                inboxReplacement = AccountInboxReplacement(owner)
                return
            }
        }
        if let manager {
            manager.draft.inboxDisplay = display
            manager.error = nil
        } else {
            var next = smartPreferences
            next.inboxDisplay = display
            applySmartPreferences(next)
        }
    }

    private func applySmartPreferences(_ preferences: AccountSmartPreferences) {
        guard var next = navigation, let owner = workspace, let lists else { return }
        next.smartPreferences = preferences
        if next.isProject && next.project == owner.inbox,
           preferences.hidesInbox(owner.inbox, in: lists), let target = lists.defaultProjectID {
            next.open(target)
            visibleRows = next.reconcile(lists, inbox: owner.inbox)
        }
        updateNavigation(next)
    }

    func cancelInboxReplacement(_ prompt: AccountInboxReplacement) {
        if prompt === inboxReplacement && operation == nil { inboxReplacement = nil }
    }

    func acceptInboxReplacement(_ prompt: AccountInboxReplacement) {
        guard prompt === inboxReplacement, prompt.isValid(in: lists), prompt.session == workspace?.session,
              operation == nil else { return }
        if let manager = smartManager {
            manager.replacement = prompt
            manager.draft.inboxDisplay = .hide
            manager.error = nil
            inboxReplacement = nil
        } else {
            var next = smartPreferences
            next.inboxDisplay = .hide
            replaceDefault(prompt, preferences: next, manager: nil)
        }
    }

    private func replaceDefault(_ prompt: AccountInboxReplacement, preferences: AccountSmartPreferences,
                                manager: AccountSmartManager?) {
        guard operation == nil, !adding, prompt.session == workspace?.session else { return }
        guard prompt.isValid(in: lists), let target = lists?.projectsByID[prompt.choice] else {
            if let manager {
                manager.replacement = nil
                manager.draft.inboxDisplay = manager.original.inboxDisplay
                manager.error = Self.describe(ReplicaError.staleRecord)
            } else { prompt.error = Self.describe(ReplicaError.staleRecord) }
            return
        }
        operation = .changingLists
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let fresh = try await client.changeList(session: prompt.session, generation: prompt.generation,
                                                        list: target, change: .makeDefault(replacing: prompt.inbox))
                guard workspace?.session == fresh.session else { return }
                workspace = fresh
                applySmartPreferences(preferences)
                inboxReplacement = nil
                smartManager = nil
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                if let manager {
                    manager.replacement = nil
                    manager.draft.inboxDisplay = manager.original.inboxDisplay
                    manager.error = Self.describe(error)
                } else { prompt.error = Self.describe(error) }
            }
        }
    }

    @Published private(set) var smartManager: AccountSmartManager?
    @Published private(set) var viewOrderEditor: AccountViewOrderEditor?

    @Published private(set) var boardOptions: BoardOptionsOwner?
    var boardDisplay: AccountBoardDisplay { navigation?.boardDisplay ?? .init() }
    var currentBoard: String? {
        guard workspace?.state.schema == 3, let nav = navigation, nav.isProject,
              lists?.boards[nav.project] != nil else { return nil }
        return nav.project
    }

    func editBoardOptions() {
        guard canChangeLists, let session = workspace?.session, let project = currentBoard else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, self.workspace?.session == session,
                  self.currentBoard == project else { return }
            self.cancelTaskDrag()
            self.boardOptions = BoardOptionsOwner(session: session, project: project)
        }
    }

    func setBoardDisplay(_ display: AccountBoardDisplay, owner: BoardOptionsOwner) {
        guard boardOptions?.id == owner.id, currentBoard == owner.project,
              let workspace, workspace.session == owner.session,
              var next = navigation, next.belongs(to: workspace) else { return }
        next.boardDisplay = display
        updateNavigation(next)
    }

    func closeBoardOptions(_ owner: BoardOptionsOwner) {
        if boardOptions?.id == owner.id { boardOptions = nil }
    }

    var listDisplay: AccountListDisplay { navigation?.listDisplay ?? .init() }

    func setListDisplay(_ display: AccountListDisplay, session: UUID) {
        guard let workspace, workspace.session == session, workspace.state.schema == 3,
              var next = navigation, next.belongs(to: workspace) else { return }
        next.listDisplay = display
        updateNavigation(next)
    }

    var smartPreferences: AccountSmartPreferences { navigation?.smartPreferences ?? .init() }
    var smartSections: (top: [PersonalSmartRoute], bottom: [PersonalSmartRoute]) {
        smartPreferences.sections(lists, includingNotes: listDisplay.counts != .tasks)
    }
    var smartSidebar: [PersonalSmartView] {
        smartSections.top.compactMap { if case .tasks(let view) = $0 { return view }; return nil }
    }
    var smartOrder: PersonalSmartOrder? { navigation?.route.flatMap { lists?.smartOrders[$0] } }

    func setSmartVisibility(_ view: PersonalSmartView, show: Bool) {
        displaySmart(.tasks(view), as: show ? .show : .hide)
    }

    func displaySmart(_ route: PersonalSmartRoute, as display: AccountSmartPreferences.Display) {
        guard canChangeLists, lists?.smart != nil, var next = navigation else { return }
        next.smartPreferences[route] = display
        updateNavigation(next)
    }

    func pinSmart(_ route: PersonalSmartRoute, pinned: Bool) {
        guard canChangeLists, lists?.smart != nil, var next = navigation else { return }
        if pinned { next.smartPreferences.pins.insert(route) }
        else { next.smartPreferences.pins.remove(route) }
        updateNavigation(next)
    }

    func manageSmart(_ source: AccountSmartManager.Source) {
        guard canChangeLists, let session = workspace?.session else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, self.workspace?.session == session else { return }
            self.smartManager = AccountSmartManager(self.smartPreferences, session: session, source: source)
        }
    }

    func closeSmartManager(_ editor: AccountSmartManager, save: Bool) {
        guard editor === smartManager, operation == nil, inboxReplacement == nil else { return }
        if save {
            guard let owner = workspace, editor.session == owner.session, !owner.state.paused,
                  editor.original == smartPreferences else { return }
            if editor.draft.inboxDisplay == .hide, editor.original.inboxDisplay != .hide || editor.replacement != nil {
                if let prompt = editor.replacement {
                    replaceDefault(prompt, preferences: editor.draft, manager: editor)
                    return
                }
                guard let target = lists?.defaultProjectID else { return }
                if target == owner.inbox {
                    displayInbox(.hide, in: editor)
                    return
                }
            }
            applySmartPreferences(editor.draft)
        }
        smartManager = nil
    }

    func viewOrder(includingRows: Bool = false) -> PersonalViewOrderDraft? {
        guard let nav = navigation, let lists else { return nil }
        if let order = smartOrder {
            return PersonalViewOrderDraft(order, rows: includingRows ? lists.rows(order.route, includingCompleted: nav.showsCompleted) : [])
        }
        guard nav.isProject, let order = lists.orders[nav.project] else { return nil }
        let rows = includingRows ? nav.projectOrderRows(in: lists) : []
        return PersonalViewOrderDraft(order, rows: rows)
    }

    func editViewOrder() {
        guard canChangeLists, let session = workspace?.session, let scope = viewOrder()?.scope else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, self.workspace?.session == session,
                  let draft = self.viewOrder(includingRows: true), draft.scope == scope else { return }
            self.cancelTaskDrag()
            self.viewOrderEditor = AccountViewOrderEditor(draft, session: session)
        }
    }

    func chooseViewOrder(_ draft: PersonalViewOrderDraft, _ choice: PersonalListOrder.Choice) {
        guard viewOrder()?.scope == draft.scope else { return }
        cancelTaskDrag()
        var next = draft
        next.choose(choice)
        let change = next
        changeLists { client, owner in
            try await client.saveViewOrder(session: owner.session, draft: change)
        }
    }

    func cancelViewOrder(_ editor: AccountViewOrderEditor) {
        if editor === viewOrderEditor, operation == nil { viewOrderEditor = nil }
    }

    func saveViewOrder(_ editor: AccountViewOrderEditor) {
        guard editor === viewOrderEditor, operation == nil, !adding,
              let owner = workspace, owner.session == editor.session, owner.state.paused == false,
              editor.draft.scope == viewOrder()?.scope else { return }
        let draft = editor.draft
        operation = .changingLists
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let fresh = try await client.saveViewOrder(session: owner.session, draft: draft)
                guard workspace?.session == fresh.session else { return }
                workspace = fresh
                viewOrderEditor = nil
                if !fresh.state.pending.isEmpty {
                    status = "Waiting to sync"
                    scheduleSync(after: .milliseconds(350))
                }
            } catch {
                if error as? PersonalViewOrderDraft.Issue == .generatedOccurrence {
                    editor.error = AccountComposer.russian
                        ? "Нельзя изменить порядок для несохранённого повтора."
                        : "Manual order is unavailable for a generated occurrence."
                } else if error as? PersonalViewOrderDraft.Issue == .tooManyRows {
                    editor.error = AccountComposer.russian ? "Можно упорядочить до 1024 задач." : "Manual order supports up to 1,024 tasks."
                } else { editor.error = Self.describe(error) }
            }
        }
    }

    func showSmart(_ view: PersonalSmartView) {
        guard let owner = workspace, navigation?.smartView != view, canChangeLists,
              smartSidebar.contains(view) else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, let current = self.workspace, current.session == owner.session,
                  current.state.generation == owner.state.generation, let lists = self.lists,
                  self.smartSidebar.contains(view), var next = self.navigation else { return }
            next.openSmart(view)
            self.visibleRows = next.reconcile(lists, inbox: current.inbox)
            self.updateNavigation(next)
        }
    }

    func showHistory(_ view: ClosedTaskView) {
        guard let owner = workspace, navigation?.closedView != view, canChangeLists else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, let current = self.workspace, current.session == owner.session,
                  current.state.generation == owner.state.generation, let lists = self.lists,
                  lists.history != nil, var next = self.navigation else { return }
            next.openHistory(view)
            self.visibleRows = next.reconcile(lists, inbox: current.inbox)
            self.updateNavigation(next)
        }
    }

    func toggleHistoryDate(_ id: String) {
        guard let owner = workspace, navigation?.closedView == .completed, canChangeLists else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, let current = self.workspace, current.session == owner.session,
                  current.state.generation == owner.state.generation, var next = self.navigation,
                  next.closedView == .completed, let lists = self.lists,
                  let section = lists.history?.sections.first(where: { $0.id == id }) else { return }
            next.toggleDate(section)
            self.visibleRows = next.reconcile(lists, inbox: current.inbox)
            self.updateNavigation(next)
        }
    }

    func checkSmartDay() {
        guard !hasTaskDraft, let smart = lists?.smart else { return }
        let current = AccountClock(zone: .current)
        guard smart.today != current.local(localNow()).day || smart.zone != current.zone else { return }
        refreshHistoryClock()
    }

    func refreshHistoryClock(_ zone: TimeZone = .current) {
        guard let workspace, var next = navigation, workspace.state.schema == 3 || next.inMatrix else { return }
        if (next.smartView != nil || next.inMatrix) && hasTaskDraft {
            // A day change can remove the selected item. Keep invalid text
            // and its editor together until the user corrects or cancels it.
            return
        }
        let projection = PersonalLists(workspace, clock: AccountClock(zone: zone), now: localNow())
        objectWillChange.send()
        lists = projection
        if next.inMatrix, let task = matrixTask { matrixTask = matrixItem(task.key) }
        visibleRows = next.reconcile(projection, inbox: workspace.inbox)
        if next.searchQuery != nil {
            let index = AccountSearch(workspace)
            next.reconcileSearch(index, clock: AccountClock(zone: zone), now: localNow())
            searchEditor?.refresh(index, teamFilters: workspace.supportsTeamFilters)
        }
        updateNavigation(next)
    }

    func navigate(to id: String) {
        if hasTaskDraft {
            saveDetail { [weak self] saved in if saved { self?.navigate(to: id) } }
            return
        }
        guard let workspace, var next = navigation, let lists,
              lists.entries.contains(where: { $0.id == id }),
              !next.isProject || next.project != id else { return }
        next.open(id)
        visibleRows = next.reconcile(lists, inbox: workspace.inbox)
        updateNavigation(next)
    }

    func toggleListDetails() {
        guard canChangeLists, var next = navigation else { return }
        if hasTaskDraft {
            saveDetail { [weak self] saved in if saved { self?.toggleListDetails() } }
            return
        }
        next.toggleDetails()
        updateNavigation(next)
    }

    @Published private(set) var sectionRemoval: AccountSectionRemoval?

    func requestSectionRemoval(_ key: RecordKey, fromList: Bool) {
        requestSectionRemoval(key, layout: fromList ? .list : .board)
    }

    func removeTimelineSection(_ key: RecordKey, session: UUID) {
        guard workspace?.session == session, navigation?.timelineDisplay.group == .section else { return }
        requestSectionRemoval(key, layout: .timeline)
    }

    private func requestSectionRemoval(_ key: RecordKey, layout: PersonalListDraft.Layout) {
        guard canChangeLists, let owner = workspace, owner.supportsSectionActions else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, let current = self.workspace, current.session == owner.session,
                  current.state.generation == owner.state.generation, self.navigation?.isProject == true,
                  layout != .timeline || self.navigation?.timelineDisplay.group == .section,
                  let draft = PersonalSectionRemoval(key, layout: layout, in: current),
                  draft.column.projectID == self.navigation?.project else { return }
            self.cancelTaskDrag()
            if draft.offersChoices {
                self.sectionRemoval = AccountSectionRemoval(draft)
            } else {
                // With no eligible active items, keep every task and clear the heading.
                self.changeLists(staleMessage: "This section changed. Open it again.") { client, _ in
                    try await client.removeSection(draft)
                }
            }
        }
    }

    func cancelSectionRemoval(_ prompt: AccountSectionRemoval) {
        if sectionRemoval === prompt && operation == nil { sectionRemoval = nil }
    }

    func confirmSectionRemoval(_ prompt: AccountSectionRemoval) {
        let draft = prompt.draft
        guard sectionRemoval === prompt, operation == nil, !adding, !prompt.stale,
              workspace?.session == draft.session else { return }
        operation = .changingLists
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let fresh = try await client.removeSection(draft)
                guard sectionRemoval === prompt, workspace?.session == fresh.session else { return }
                sectionRemoval = nil
                workspace = fresh
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                if error is PersonalSectionRemoval.Issue || (error as? ReplicaError) == .staleRecord {
                    prompt.stale = true
                } else { prompt.error = Self.describe(error) }
            }
        }
    }

    @Published private(set) var sectionTransfer: AccountSectionTransfer?

    func chooseSectionDestination(_ key: RecordKey, fromList: Bool) {
        guard canChangeLists, let owner = workspace, owner.supportsSectionTransfers else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, let current = self.workspace, current.session == owner.session,
                  current.state.generation == owner.state.generation, self.navigation?.isProject == true,
                  let draft = PersonalSectionTransfer(key, fromList: fromList, in: current),
                  draft.source.key.id == self.navigation?.project, !draft.destinations.isEmpty else { return }
            self.cancelTaskDrag()
            self.sectionTransfer = AccountSectionTransfer(draft)
        }
    }

    func closeSectionTransfer(_ picker: AccountSectionTransfer) {
        if sectionTransfer === picker { sectionTransfer = nil }
    }

    func transferSection(_ picker: AccountSectionTransfer, to project: RecordKey) {
        let draft = picker.draft
        guard sectionTransfer === picker, navigation?.isProject == true,
              navigation?.project == draft.source.key.id, picker.options.contains(where: { $0.key == project }) else { return }
        sectionTransfer = nil
        changeLists(staleMessage: "This section changed. Open it again.") { client, _ in
            try await client.moveSection(draft, to: project)
        }
    }

    @Published private(set) var sectionEditor: AccountSectionEditor?

    func editSection(_ order: PersonalListOrder, editing id: String? = nil, beside anchor: String? = nil,
                     after: Bool = true) {
        guard let draft = PersonalListSection(order, editing: id, beside: anchor, after: after), !draft.isTimeline else { return }
        beginSectionEdit(draft)
    }

    func editTimelineSection(_ order: PersonalListOrder, session: UUID, editing id: String? = nil,
                             beside neighbor: String? = nil, after: Bool = true) {
        guard workspace?.session == session, navigation?.timelineDisplay.group == .section,
              let draft = PersonalListSection(order, editing: id, beside: neighbor, after: after), draft.isTimeline else { return }
        beginSectionEdit(draft)
    }

    func renameColumn(_ lane: PersonalBoard.Lane) {
        guard let owner = workspace, let draft = PersonalListSection(renaming: lane, in: owner) else { return }
        beginSectionEdit(draft)
    }

    private func beginSectionEdit(_ draft: PersonalListSection) {
        guard canChangeLists, let owner = workspace, navigation?.isProject == true,
              navigation?.project == draft.order.project.key.id else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, self.workspace?.session == owner.session,
                  self.workspace?.state.generation == owner.state.generation, self.navigation?.isProject == true,
                  self.navigation?.project == draft.order.project.key.id else { return }
            if draft.isTimeline {
                guard self.navigation?.timelineDisplay.group == .section,
                      self.lists?.timelines[draft.order.project.key.id] != nil else { return }
            }
            self.cancelTaskDrag()
            self.sectionEditor = AccountSectionEditor(draft, session: owner.session)
        }
    }

    func cancelSection(_ editor: AccountSectionEditor) {
        if sectionEditor === editor && operation == nil { sectionEditor = nil }
    }

    func finishSection(_ editor: AccountSectionEditor, blur: Bool = false) {
        guard sectionEditor === editor, operation == nil, !adding, let owner = workspace,
              owner.session == editor.session else { return }
        let draft = editor.draft
        if let issue = draft.issue {
            if blur { sectionEditor = nil } else { editor.issue = issue }
            return
        }
        if draft.unchanged { sectionEditor = nil; return }
        operation = .changingLists
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let fresh = try await client.saveSection(session: owner.session, draft: draft)
                guard sectionEditor === editor, fresh.session == workspace?.session else { return }
                sectionEditor = nil
                workspace = fresh
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch let issue as PersonalListSection.Issue {
                if blur { sectionEditor = nil } else { editor.issue = issue }
            } catch {
                editor.message = (error as? ReplicaError) == .staleRecord ? "This section changed. Open it again." : Self.describe(error)
                if blur || navigation?.project != draft.order.project.key.id {
                    status = editor.message ?? ""
                    sectionEditor = nil
                }
            }
        }
    }

    func moveSection(_ order: PersonalListOrder, id: String, beside anchor: String, after: Bool) {
        guard navigation?.isProject == true, navigation?.project == order.project.key.id,
              let draft = PersonalListSection(order, editing: id, beside: anchor, after: after) else { return }
        changeLists(staleMessage: "This section changed. Open it again.") { client, owner in
            try await client.saveSection(session: owner.session, draft: draft)
        }
    }

    func toggleSection(_ id: PersonalListOrder.Section) {
        guard canChangeLists else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, var next = self.navigation, let lists = self.lists, let owner = self.workspace,
                  let group = next.taskSections(in: lists).first(where: { $0.heading.id == id }) else { return }
            self.cancelTaskDrag()
            next.toggleSection(group)
            self.visibleRows = next.reconcile(lists, inbox: owner.inbox)
            self.updateNavigation(next)
        }
    }

    func toggleBranch(_ key: RecordKey) {
        if hasTaskDraft {
            saveDetail { [weak self] saved in if saved { self?.toggleBranch(key) } }
            return
        }
        guard let workspace, var next = navigation, let lists,
              visibleRows.contains(where: { $0.record.key == key }) else { return }
        next.toggle(key.id, in: visibleRows)
        visibleRows = next.reconcile(lists, inbox: workspace.inbox)
        updateNavigation(next)
    }

    func recordScroll(session: UUID, project: String, closedView: ClosedTaskView?, smartView: PersonalSmartView? = nil, tag: String? = nil,
                      id: String, offset: Double) {
        guard workspace?.session == session, var next = navigation, next.project == project, next.closedView == closedView,
              next.smartView == smartView, next.tag == tag,
              visibleRows.contains(where: { $0.id == id }) else { return }
        next.scroll(id, by: offset)
        updateNavigation(next)
    }

    func adjustPanels(sidebar: Double? = nil, ratio: Double? = nil, toggle: Bool = false) {
        guard var next = navigation else { return }
        if let sidebar { next.sidebarWidth = min(305, max(100, sidebar)) }
        if let ratio { next.detailRatio = ratio }
        if toggle { next.sidebarFolded.toggle() }
        updateNavigation(next)
    }

    func rememberWindow(_ frame: CGRect, session: UUID) {
        guard workspace?.session == session, var next = navigation, next.normalFrame != frame else { return }
        next.normalFrame = frame
        updateNavigation(next)
    }

    func restore() {
        guard !restored else { return }
        restored = true
        observeConnectivity()
        operation = .restoring
        job = Task {
            defer { operation = nil }
            do {
                guard let saved = try await client.resume() else { return }
                server = saved.profile.origin.value
                email = saved.email
                workspace = saved
                scheduleSync(after: .zero)
            } catch { status = Self.describe(error) }
        }
    }

    func authenticate(register: Bool) {
        guard operation == nil, workspace == nil else { return }
        operation = .authenticating
        status = register ? "Creating account and downloading your lists…" : "Signing in and downloading your lists…"
        let (address, mail, secret) = (server, email, password)
        job = Task {
            defer { password = ""; operation = nil }
            do {
                let value = try await client.signIn(origin: ServerOrigin(address), email: mail, password: secret, register: register)
                server = value.profile.origin.value
                email = value.email
                workspace = value
                status = "Up to date"
            } catch {
                status = Task.isCancelled ? "Cancelled." : Self.describe(error)
            }
        }
    }

    func cancel() {
        if operation == .authenticating || operation == .checking { job?.cancel() }
    }

    private(set) var taskWindows: [RecordKey: AccountTaskWindow] = [:]

    func openTaskWindow(_ task: AccountRecord, fromBoard: Bool = false, reveal: (() -> Void)? = nil) {
        guard let owner = workspace, owner.state.schema == 3, task.key.scope == .personal,
              task.key.kind == "task", task.occurrence == nil, !task.isTrashed, !task.deleted,
              canChangeLists else { return }
        let proposed = detailDraft.flatMap { $0.original.key == task.key ? $0.text : nil }
        saveDetail { [weak self] saved in
            guard saved, let self, canChangeLists, let current = workspace,
                  owner.session == current.session, owner.state.generation == current.state.generation,
                  let record = current.state.records[task.key], !record.isTrashed, !record.deleted,
                  proposed == nil || proposed == PersonalTaskText(record) else { return }
            if let existing = taskWindows[task.key] { existing.activate(); return }
            if fromBoard && (primaryWindow == nil || primaryWindow?.attachedSheet != nil ||
                             currentBoard != record.projectID) { return }
            // Keep the full reading pane available for date, checklist and property actions on return.
            if fromBoard {
                selection = record.key
                reveal?()
            }
            let editor = AccountTaskWindow(self, workspace: current, item: record, board: fromBoard)
            taskWindows[task.key] = editor
            editor.show()
        }
    }

    func rememberTaskWindow(_ editor: AccountTaskWindow, frame: CGRect) {
        let key = editor.item.key
        guard editor.belongs(to: workspace), taskWindows[key] === editor,
              var next = navigation, next.taskFrames?[key.id] != frame else { return }
        if next.taskFrames == nil { next.taskFrames = [:] }
        next.taskFrames?[key.id] = frame
        updateNavigation(next)
    }

    func forgetTaskWindow(_ editor: AccountTaskWindow) {
        if taskWindows[editor.item.key] === editor { taskWindows.removeValue(forKey: editor.item.key) }
    }

    func commitWindow(_ editor: AccountTaskWindow, text: PersonalTaskText) async throws -> AccountRecord {
        let original = editor.item
        guard taskWindows[original.key] === editor, editor.belongs(to: workspace), operation == nil, !adding,
              workspace?.canEditTitle(original) == true else { throw ReplicaError.staleRecord }
        revision += 1
        let next = try await client.saveTaskText(session: editor.session, generation: editor.generation,
                                                 original: original, text: text)
        guard editor.belongs(to: workspace), editor.belongs(to: next),
              let current = next.state.records[original.key] else { throw ReplicaError.staleRequest }
        workspace = next
        status = PersonalTaskText(current) == text ? "Waiting to sync" : "The task changed. Your edit is in Parked drafts."
        scheduleSync(after: .milliseconds(350))
        return current
    }

    var hasWindowDraft: Bool { taskWindows.values.contains { $0.dirty || $0.saving } }

    func saveAllEditors(_ completion: @escaping (Bool) -> Void) {
        saveDetail { [weak self] saved in
            guard saved, let self else { completion(false); return }
            for editor in taskWindows.values { editor.rememberFrame() }
            guard let next = taskWindows.values.first(where: { $0.dirty || $0.saving }) else {
                completion(true)
                return
            }
            next.save { [weak self, weak next] ok in
                guard ok, let self else { next?.activate(); completion(false); return }
                saveAllEditors(completion)
            }
        }
    }

    weak var primaryWindow: NSWindow?
    private(set) var listCapture: AccountComposer?
    private(set) var globalCapture: AccountComposer?
    private var captureAfterPicker = false

    func closeCaptures() {
        captureAfterPicker = false
        listCapture?.close()
        globalCapture?.close()
        listCapture = nil
        globalCapture = nil
    }

    private func captureProject(_ source: AccountComposer.Source) -> String? {
        guard let navigation, let lists else { return nil }
        if source == .global || !navigation.isProject {
            return lists.defaultProjectID
        }
        return lists.entries.first { !$0.archived && $0.id == navigation.project }?.id
    }

    func canCapture(_ source: AccountComposer.Source) -> Bool {
        canChangeLists && !creatingTag && captureProject(source) != nil
            && (source == .global || primaryWindow?.isVisible == true)
    }

    func showCapture(_ source: AccountComposer.Source) {
        guard canCapture(source), let workspace, let project = captureProject(source) else { return }
        if hasTaskDraft {
            saveDetail { [weak self] saved in if saved { self?.showCapture(source) } }
            return
        }
        let existing = source == .global ? globalCapture : listCapture
        if let existing, existing.belongs(to: workspace), source == .global || existing.initialProject == project {
            existing.present()
            return
        }
        guard let destination = workspace.captureLists(russian: AccountComposer.russian).first(where: { $0.key.id == project })
        else { return }
        existing?.close()
        let composer = AccountComposer(model: self, session: workspace.session, source: source, destination: destination)
        if source == .global { globalCapture = composer } else { listCapture = composer }
        composer.present()
    }

    func pickerClosed() {
        if captureAfterPicker {
            captureAfterPicker = false
            showCapture(.global)
        }
    }

    func discardCapture(_ composer: AccountComposer) {
        guard !composer.saving else { return }
        if composer === listCapture { listCapture = nil }
        if composer === globalCapture { globalCapture = nil }
        composer.close()
    }

    func submitBoard(_ capture: AccountBoardCapture) {
        guard let workspace, !capture.saving, !adding, !creatingTag, let target = capture.current,
              navigation?.isProject == true, navigation?.project == target.project.key.id else { return }
        guard !workspace.state.paused, operation == nil else {
            capture.error = Self.describe(workspace.state.paused ? ReplicaError.paused : ServerError.inProgress)
            return
        }
        if hasTaskDraft {
            saveDetail { [weak self, weak capture] saved in
                guard let capture, capture.current == target else { return }
                if saved { self?.submitBoard(capture) }
                else { capture.error = "Finish editing the selected task first." }
            }
            return
        }
        let draft = capture.draft
        guard !draft.title.isEmpty else { capture.error = Self.describe(WireError.unsupported("task")); return }
        capture.saving = true
        adding = true
        revision += 1
        Task {
            defer { adding = false; capture.saving = false }
            do {
                let next = try await client.createInboxTask(session: workspace.session, title: draft.title,
                    priority: draft.priority, day: draft.day, references: draft.references,
                    ignoresDefaultDay: draft.ignoresDefaultDay, board: target)
                guard self.workspace?.session == next.session else { return }
                self.workspace = next
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
                capture.editor.reset()
                capture.draft = CaptureDraft()
            } catch {
                capture.error = Self.describe(error)
            }
        }
    }

    func submitCapture(_ composer: AccountComposer, another: Bool) {
        guard let workspace, composer.belongs(to: workspace), !composer.saving, !adding, !creatingTag,
              composer === listCapture || composer === globalCapture else { return }
        guard !workspace.state.paused, operation == nil else {
            composer.error = Self.describe(workspace.state.paused ? ReplicaError.paused : ServerError.inProgress)
            return
        }
        if hasTaskDraft {
            saveDetail { [weak self, weak composer] saved in
                guard let composer else { return }
                if saved { self?.submitCapture(composer, another: another) }
                else { composer.error = "Finish editing the selected task first." }
            }
            return
        }
        let draft = composer.draft
        guard !draft.title.isEmpty else { composer.error = Self.describe(WireError.unsupported("task")); return }
        let description = composer.descriptionText
        let priority = draft.priority ?? composer.priority
        let references = composer.references
        composer.saving = true
        adding = true
        revision += 1
        Task {
            defer { adding = false; composer.saving = false }
            do {
                let next = try await client.createInboxTask(session: workspace.session, title: draft.title,
                    content: description, priority: priority, day: draft.day, references: references,
                    ignoresDefaultDay: draft.ignoresDefaultDay, excludedTags: draft.excludedTags, alarm: draft.alarm,
                    repetition: draft.repetition)
                guard self.workspace?.session == next.session else { return }
                self.workspace = next
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
                composer.saving = false
                discardCapture(composer)
                if another {
                    // Finish the old window's close and responder notifications first.
                    await Task.yield()
                    guard self.workspace?.session == next.session else { return }
                    adding = false
                    showCapture(composer.source)
                }
            } catch {
                composer.error = Self.describe(error)
            }
        }
    }

    private(set) var creatingTag = false

    func createCaptureTag(_ name: String) async -> CaptureReference? {
        guard let workspace, !creatingTag, !adding, operation == nil, !workspace.state.paused else { return nil }
        creatingTag = true
        defer { creatingTag = false }
        revision += 1
        do {
            let result = try await client.createCaptureTag(session: workspace.session, generation: workspace.state.generation,
                                                           name: name)
            guard self.workspace?.session == workspace.session else { return nil }
            self.workspace = result.workspace
            scheduleSync(after: .milliseconds(350))
            return result.tag
        } catch {
            if self.workspace?.session == workspace.session { captureError = Self.describe(error) }
            return nil
        }
    }

    func openDefaults(from source: AccountDefaultsEditor.Source) {
        guard canChangeLists, !creatingTag, let workspace else { return }
        saveDetail { [weak self] saved in
            guard let self, saved, self.canChangeLists, let active = self.workspace,
                  active.session == workspace.session, let settings = CaptureDefaults(active) else { return }
            self.defaultsEditor = AccountDefaultsEditor(settings, source: source, workspace: active)
        }
    }

    func closeDefaults(_ editor: AccountDefaultsEditor) {
        if defaultsEditor === editor && !editor.saving { defaultsEditor = nil }
    }

    func saveDefaults(_ editor: AccountDefaultsEditor) {
        guard defaultsEditor === editor, !editor.saving, operation == nil, !adding, !creatingTag,
              workspace?.session == editor.draft.session else { return }
        let draft = editor.draft
        do { _ = try draft.duration() }
        catch {
            editor.invalidDuration = true
            return
        }
        editor.saving = true
        revision += 1
        Task {
            defer { editor.saving = false }
            do {
                let next = try await client.saveCaptureDefaults(draft)
                guard self.workspace?.session == draft.session, defaultsEditor === editor else { return }
                self.workspace = next
                defaultsEditor = nil
                if !next.state.pending.isEmpty { status = "Waiting to sync" }
                scheduleSync(after: .milliseconds(350))
            } catch CaptureDefaults.Issue.stale {
                editor.stale = true
            } catch {
                editor.error = Self.describe(error)
            }
        }
    }

    var inlineTag: CaptureReference? {
        guard let id = navigation?.tag else { return nil }
        return workspace?.captureTags.first { $0.key.id == id }
    }

    struct SectionCapture {
        let id = UUID()
        let target: PersonalListSection.Capture
    }
    @Published private(set) var sectionCapture: SectionCapture?

    func cancelListCapture() {
        if sectionCapture != nil { sectionCapture = nil }
        title = ""
    }

    func addInSection(_ id: PersonalListOrder.Section) {
        guard allowsInlineCapture, canChangeLists, let nav = navigation, nav.isProject,
              let order = lists?.orders[nav.project], let target = PersonalListSection.Capture(order, section: id) else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.navigation?.isProject == true, self.navigation?.project == nav.project,
                  self.canChangeLists else { return }
            self.sectionCapture = SectionCapture(target: target)
        }
    }

    var allowsInlineCapture: Bool {
        guard let navigation, let owner = workspace else { return false }
        if navigation.tag != nil { return inlineTag != nil }
        if let route = navigation.smartView { return route != .assigned }
        guard navigation.isProject, lists?.boards[navigation.project] == nil,
              lists?.timelines[navigation.project] == nil else { return false }
        if navigation.project == owner.inbox { return true }
        // A note list accepts explicit capture even though it cannot be the task default.
        return owner.state.schema == 3 && lists?.entries.contains { $0.id == navigation.project && !$0.archived } == true
    }

    var inlineDefaultList: CaptureReference? {
        guard let navigation, allowsInlineCapture else { return nil }
        let target = navigation.isProject ? navigation.project : lists?.defaultProjectID
        guard let id = target, id != workspace?.inbox || !navigation.isProject else { return nil }
        return workspace?.captureLists(russian: AccountComposer.russian).first { $0.key.id == id }
    }

    var inlineCaptureDestination: CaptureReference? {
        capture.destinations.first { !$0.isTag } ?? inlineDefaultList
    }

    var smartCaptureDay: AccountDay? {
        navigation?.smartView?.captureDay(capture, today: AccountClock(zone: .current).local(localNow()).day)
    }

    func add() {
        if hasTaskDraft {
            saveDetail { [weak self] saved in if saved { self?.add() } }
            return
        }
        guard let workspace, operation == nil, !adding, !creatingTag,
              let navigation, allowsInlineCapture else { return }
        let input = capture
        var targets = input.destinations
        if !navigation.isProject || navigation.project != workspace.inbox, !targets.contains(where: { !$0.isTag }) {
            guard let destination = inlineDefaultList else { captureError = Self.describe(CaptureIssue.unavailableList); return }
            targets.append(destination)
        }
        let moment = CaptureMoment(now: localNow())
        let section = sectionCapture
        let contextTag = inlineTag
        let day = navigation.smartView?.captureDay(input, today: moment.today) ?? input.day
        guard !input.title.isEmpty else {
            captureError = Self.describe(WireError.unsupported("task"))
            return
        }
        adding = true
        revision += 1
        Task {
            defer { adding = false }
            do {
                let next = try await client.createInboxTask(session: workspace.session, title: input.title,
                                                            priority: input.effectivePriority, day: day, moment: moment,
                                                            references: targets, ignoresDefaultDay: input.ignoresDefaultDay,
                                                            excludedTags: input.excludedTags, contextTag: contextTag, alarm: input.alarm,
                                                            section: section?.target, repetition: input.repetition)
                guard self.workspace?.session == next.session else { return }
                self.workspace = next
                if sectionCapture?.id == section?.id { sectionCapture = nil }
                if capture == input && title.utf8.elementsEqual(input.text.utf8) { title = "" }
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch let error as CaptureIssue {
                captureError = Self.describe(error)
            } catch WireError.unsupported("task") {
                captureError = Self.describe(WireError.unsupported("task"))
            } catch { status = Self.describe(error) }
        }
    }

    @Published private(set) var taskCopyPrompt: AccountTaskCopyPrompt?

    func duplicateTask(_ task: AccountRecord, russian: Bool) {
        afterTaskText(task) { [weak self] item, current in
            guard let self else { return }
            do {
                let copy = try PersonalTaskCopy(item, in: current.state)
                let prompt = AccountTaskCopyPrompt(copy: copy, owner: current, russian: russian)
                if copy.asksForStatus { self.taskCopyPrompt = prompt }
                else { self.performTaskCopy(prompt, keep: false) }
            } catch { self.status = Self.describe(error) }
        }
    }

    func cancelTaskCopy(_ prompt: AccountTaskCopyPrompt) {
        if taskCopyPrompt === prompt, operation == nil { taskCopyPrompt = nil }
    }

    func confirmTaskCopy(_ prompt: AccountTaskCopyPrompt, keep: Bool) {
        guard taskCopyPrompt === prompt, let owner = workspace, owner.session == prompt.session,
              owner.state.generation == prompt.generation, operation == nil, !owner.state.paused else { return }
        performTaskCopy(prompt, keep: keep)
    }

    private func performTaskCopy(_ prompt: AccountTaskCopyPrompt, keep: Bool) {
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let result = try await client.duplicateTask(session: prompt.session, copy: prompt.copy, keep: keep,
                                                            suffix: prompt.russian ? "Копия" : "Copy")
                guard workspace?.session == result.workspace.session else { return }
                if taskCopyPrompt === prompt { taskCopyPrompt = nil }
                workspace = result.workspace
                showTaskNotice()
                if let project = result.workspace.state.records[result.key]?.projectID {
                    navigate(to: project)
                    selection = result.key
                }
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                let message = error as? ReplicaError == .staleRecord
                    ? "The task or its subtasks changed. Cancel and choose Duplicate again." : Self.describe(error)
                if taskCopyPrompt === prompt { prompt.error = message }
                else { status = message }
            }
        }
    }

    struct MoveNotice: Identifiable {
        let id = UUID()
        let project: String
        let name: String
    }

    @Published private(set) var moveNotice: MoveNotice?
    @Published private(set) var parentPicker: AccountParentPicker?

    private var cancelledParentRow: RecordKey?
    @Published private(set) var parentRowFocus: RowFocus?

    func chooseParent(_ task: AccountRecord, unlink: Bool = false, fromRow: Bool = false) {
        afterTaskText(task) { [weak self] item, owner in
            guard let self else { return }
            do {
                let picker = try AccountParentPicker(item, in: owner, fromRow: fromRow)
                self.cancelledParentRow = nil
                if unlink {
                    guard picker.link.current != nil else { return }
                    self.saveParent(picker, to: nil, direct: true)
                } else { self.parentPicker = picker }
            } catch { self.status = Self.describe(error) }
        }
    }

    func cancelParent(_ picker: AccountParentPicker) {
        guard parentPicker === picker, operation == nil else { return }
        if picker.fromRow { cancelledParentRow = picker.link.root.key }
        parentPicker = nil
    }

    // Wait until AppKit has finished restoring the sheet owner. The
    // context-clicked row need not be the selected task.
    func restoreParentRow() -> Bool {
        guard let key = cancelledParentRow else { return false }
        cancelledParentRow = nil
        guard visibleRows.contains(where: { $0.record.key == key }) else { return false }
        parentRowFocus = RowFocus(key: key)
        return true
    }

    func selectParent(_ picker: AccountParentPicker, target: RecordKey?) {
        guard parentPicker === picker, operation == nil, picker.error == nil, picker.warning == nil else { return }
        do {
            if let target, try picker.link.needsConfirmation(target) {
                picker.warning = picker.rows.first { $0.id == target }
                return
            }
            saveParent(picker, to: target)
        } catch { picker.error = Self.describe(error) }
    }

    func confirmParent(_ picker: AccountParentPicker) {
        guard parentPicker === picker, picker.error == nil, let target = picker.warning else { return }
        saveParent(picker, to: target.id, flatten: true)
    }

    private func saveParent(_ picker: AccountParentPicker, to target: RecordKey?, flatten: Bool = false, direct: Bool = false) {
        guard operation == nil, workspace?.session == picker.link.session else { return }
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let result = try await client.linkParent(picker.link, to: target, flatten: flatten)
                guard workspace?.session == result.workspace.session else { return }
                parentPicker = nil
                workspace = result.workspace
                if let root = result.workspace.state.records[picker.link.root.key] { revealTask(root, showDetail: true) }
                if result.changed {
                    status = "Waiting to sync"
                    scheduleSync(after: .milliseconds(350))
                }
            } catch {
                let message = error as? ReplicaError == .staleRecord
                    ? "The tasks changed. Choose the parent again." : Self.describe(error)
                if direct { status = message } else { picker.error = message }
            }
        }
    }

    @Published private(set) var taskMoveEditor: AccountTaskMoveEditor?

    func openMoveDestination(_ notice: MoveNotice) {
        guard moveNotice?.id == notice.id, canChangeLists else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.moveNotice?.id == notice.id else { return }
            self.showTaskNotice()
            guard self.lists?.taskDestinations.contains(where: { $0.id == notice.project }) == true else { return }
            self.navigate(to: notice.project)
        }
    }

    func chooseTaskDestination(_ task: AccountRecord, preferred: String? = nil) {
        afterTaskText(task) { [weak self] item, current in
            guard let self, let choices = self.lists?.taskDestinations, item.schema == 3 else { return }
            self.taskMoveEditor = AccountTaskMoveEditor(task: item, owner: current, choices: choices, preferred: preferred)
        }
    }

    func cancelTaskMove(_ editor: AccountTaskMoveEditor) {
        if taskMoveEditor === editor, operation == nil { taskMoveEditor = nil }
    }

    func confirmTaskMove(_ editor: AccountTaskMoveEditor) {
        guard taskMoveEditor === editor, let owner = workspace, owner.session == editor.session,
              owner.state.generation == editor.generation, operation == nil, !owner.state.paused else { return }
        performMove(editor.move, in: owner, editor: editor)
    }

    func moveTask(_ task: AccountRecord, directlyTo project: String) {
        guard task.projectID != project, task.key == selection else { return }
        afterTaskText(task) { [weak self] item, current in
            self?.performMove(PersonalTaskMove(item, project: project, section: nil), in: current)
        }
    }

    private func performMove(_ move: PersonalTaskMove, in owner: AccountWorkspace, editor: AccountTaskMoveEditor? = nil) {
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let result = try await client.moveTask(session: owner.session, generation: owner.state.generation, move: move)
                guard workspace?.session == result.workspace.session else { return }
                if let editor, taskMoveEditor === editor { taskMoveEditor = nil }
                workspace = result.workspace
                guard result.changed else { return }
                if move.original.projectID != move.project, navigation?.isProject != true || navigation?.project != move.project,
                   let destination = lists?.taskDestinations.first(where: { $0.id == move.project }) {
                    showTaskNotice(destination: MoveNotice(project: destination.id, name: destination.name))
                }
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                let message = Self.describe(error)
                if let editor { editor.error = message } else { status = message }
            }
        }
    }

    struct TrashNotice: Identifiable {
        let id = UUID()
        let restore: PersonalTaskLifecycle
    }

    @Published private(set) var trashNotice: TrashNotice?
    @Published private(set) var taskRemovalPrompt: AccountTaskRemovalPrompt?

    func requestTaskTrash(_ task: AccountRecord) {
        guard canChangeLists, !savingDetail, let owner = workspace, owner.canEditTitle(task) else { return }
        taskRemovalPrompt = AccountTaskRemovalPrompt(task, owner: owner)
    }

    func requestTaskPurge(_ task: AccountRecord) {
        guard task.key == selection, canChangeLists, let owner = workspace, owner.canManageTrash(task) else { return }
        do {
            let command = try PersonalTaskLifecycle(task, action: .purge, in: owner)
            taskRemovalPrompt = AccountTaskRemovalPrompt(task, owner: owner, purge: command)
        } catch { status = Self.describe(error) }
    }

    func cancelTaskRemoval(_ prompt: AccountTaskRemovalPrompt) {
        if taskRemovalPrompt === prompt, operation == nil { taskRemovalPrompt = nil }
    }

    func confirmTaskRemoval(_ prompt: AccountTaskRemovalPrompt) {
        guard taskRemovalPrompt === prompt, prompt.error == nil, operation == nil,
              let owner = workspace, !owner.state.paused, owner.session == prompt.session,
              owner.state.generation == prompt.generation else { return }
        if let purge = prompt.purge {
            applyLifecycle(purge, in: owner, prompt: prompt)
        } else {
            taskRemovalPrompt = nil
            trashTask(prompt.task, offerUndo: true)
        }
    }

    func trashTask(_ task: AccountRecord, offerUndo: Bool = false) {
        afterTaskText(task) { [weak self] item, current in
            do {
                let command = try PersonalTaskLifecycle(item, action: .trash, in: current)
                self?.applyLifecycle(command, in: current, offerUndo: offerUndo)
            } catch { self?.status = Self.describe(error) }
        }
    }

    func restoreTask(_ task: AccountRecord, to project: String) {
        guard task.key == selection, canChangeLists, let owner = workspace, owner.canRestoreTrash(task) else { return }
        do {
            let command = try PersonalTaskLifecycle(task, action: .restore(project), in: owner)
            applyLifecycle(command, in: owner)
        } catch { status = Self.describe(error) }
    }

    func undoTrash(_ notice: TrashNotice) {
        guard notice.id == trashNotice?.id, canChangeLists, !savingDetail else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, let owner = self.workspace, notice.id == self.trashNotice?.id else { return }
            self.showTaskNotice()
            self.applyLifecycle(notice.restore, in: owner, selectRestored: true)
        }
    }

    private func applyLifecycle(_ command: PersonalTaskLifecycle, in owner: AccountWorkspace,
                                prompt: AccountTaskRemovalPrompt? = nil, offerUndo: Bool = false, selectRestored: Bool = false) {
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let result = try await client.changeLifecycle(session: owner.session, command: command)
                guard workspace?.session == result.session, workspace?.state.generation == result.state.generation else { return }
                if let prompt, taskRemovalPrompt === prompt { taskRemovalPrompt = nil }
                let close = selection == command.task.key
                workspace = result
                if close { selection = nil }
                if selectRestored, visibleRows.contains(where: { $0.record.key == command.task.key }) {
                    selection = command.task.key
                }
                if offerUndo, let item = result.state.records[command.task.key], let source = item.projectID,
                   let restore = try? PersonalTaskLifecycle(item, action: .restore(source), in: result) {
                    showTaskNotice(trash: TrashNotice(restore: restore))
                } else {
                    showTaskNotice()
                }
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                if let prompt { prompt.error = Self.describe(error) } else { status = Self.describe(error) }
            }
        }
    }

    struct CompletionNotice: Identifiable {
        let id = UUID()
        let change: PersonalTaskCompletion
    }

    @Published private(set) var completionNotice: CompletionNotice?
    private var noticeTimer: Task<Void, Never>?

    private func showTaskNotice(undo: PersonalTaskCompletion? = nil, destination: MoveNotice? = nil,
                                trash: TrashNotice? = nil, batch: BatchChange? = nil) {
        noticeTimer?.cancel()
        moveNotice = destination
        trashNotice = trash
        completionNotice = undo.map(CompletionNotice.init)
        batchNotice = batch.map(BatchNotice.init)
        guard let id = completionNotice?.id ?? moveNotice?.id ?? trashNotice?.id ?? batchNotice?.id else { return }
        noticeTimer = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            if self?.completionNotice?.id == id { self?.completionNotice = nil }
            if self?.trashNotice?.id == id { self?.trashNotice = nil }
            if self?.moveNotice?.id == id { self?.moveNotice = nil }
            if self?.batchNotice?.id == id { self?.batchNotice = nil }
        }
    }

    private func afterTaskText(_ task: AccountRecord, action: @escaping (AccountRecord, AccountWorkspace) -> Void) {
        guard let owner = workspace, owner.canEditTitle(task), canChangeLists, !savingDetail else { return }
        let edited = detailDraft.flatMap { $0.original.key == task.key ? $0.text : nil }
        saveDetail { [weak self] saved in
            guard saved, let self, self.canChangeLists, let current = self.workspace,
                  current.session == owner.session, current.state.generation == owner.state.generation,
                  let item = current.state.records[task.key], current.canEditTitle(item) else { return }
            if let edited, edited != PersonalTaskText(item) { return }
            action(edited == nil ? task : item, current)
        }
    }

    @Published private(set) var completionDateEditor: AccountCompletionDateEditor?

    func chooseCompletionDate(_ task: AccountRecord, zone: TimeZone) {
        guard task.isCompleted, workspace?.canToggleCompletion(task) == true else { return }
        afterTaskText(task) { [weak self] item, current in
            self?.completionDateEditor = AccountCompletionDateEditor(task: item, owner: current, zone: zone)
        }
    }

    func cancelCompletionDate(_ editor: AccountCompletionDateEditor) {
        if completionDateEditor === editor, operation == nil { completionDateEditor = nil }
    }

    func applyCompletionDate(_ editor: AccountCompletionDateEditor) {
        guard completionDateEditor === editor, editor.canApply, operation == nil, let owner = workspace,
              owner.session == editor.session, owner.state.generation == editor.generation, !owner.state.paused else { return }
        changeCompletion(editor.task, in: owner, action: .correct(editor.day), editor: editor)
    }

    func canComplete(_ task: AccountRecord) -> Bool {
        guard let workspace else { return false }
        if task.occurrence == nil { return workspace.canToggleCompletion(task) }
        return !workspace.state.paused && lists?.entries.contains { $0.id == task.projectID && !$0.archived } == true
    }

    func toggleCompletion(_ task: AccountRecord, action: PersonalTaskCompletion.Action = .toggle) {
        guard canComplete(task) else { return }
        if let occurrence = task.occurrence {
            guard action == .toggle || action == .complete, canChangeLists, !savingDetail, let owner = workspace else { return }
            if hasTaskDraft {
                saveDetail { [weak self] saved in if saved { self?.toggleCompletion(task, action: action) } }
                return
            }
            let selected = selection == task.key
            operation = .changingTask
            revision += 1
            Task {
                defer { operation = nil }
                do {
                    let next = try await client.completeOccurrence(session: owner.session, generation: owner.state.generation,
                                                                   task: task)
                    guard workspace?.session == next.session else { return }
                    let follow = selected && selection == task.key
                    if occurrence.linked, next.state.records[task.key]?.isCompleted == true,
                       var view = navigation, view.isProject, view.project == task.projectID {
                        view.revealCompleted()
                        updateNavigation(view)
                    }
                    workspace = next
                    if follow {
                        let head = visibleRows.first { $0.record.occurrence?.series == occurrence.series }?.record.key
                        selection = head ?? (occurrence.linked ? task.key : nil)
                    }
                    status = "Waiting to sync"
                    scheduleSync(after: .milliseconds(350))
                } catch {
                    if workspace?.session == owner.session { status = Self.describe(error) }
                }
            }
            return
        }
        afterTaskText(task) { [weak self] item, current in
            self?.changeCompletion(item, in: current, action: action)
        }
    }

    func openOccurrence(_ target: PersonalOccurrenceSkip, date: Bool) {
        guard canChangeLists, let owner = workspace, target.isCurrent(in: owner), !savingDetail, !hasTaskDraft else { return }
        if target.future {
            guard navigation?.inCalendar == true, navigation?.showFuture == true else { return }
        } else {
            guard selection == target.task.key else { return }
        }
        do {
            let form = date ? try AccountTaskDateEditor(task: target.task, owner: owner,
                clock: AccountClock(zone: .current), now: localNow(), occurrence: target) : nil
            occurrenceEditor = AccountOccurrenceEditor(target, date: form)
        } catch { status = Self.describe(error) }
    }

    func cancelOccurrenceEdit(_ editor: AccountOccurrenceEditor) {
        if occurrenceEditor === editor && operation == nil { occurrenceEditor = nil }
    }

    func proposeOccurrence(_ editor: AccountOccurrenceEditor, clear: Bool = false) {
        guard occurrenceEditor === editor, editor.proposal == nil, operation == nil,
              editor.date?.clockEntry == nil, editor.date?.ending == nil else { return }
        editor.problem = nil
        do {
            guard let owner = workspace, editor.target.isCurrent(in: owner) else { throw ReplicaError.staleRecord }
            let proposal = try editor.prepare(clear: clear)
            editor.selected = proposal.scopes[0]
            editor.proposal = proposal
            if proposal.scopes.count == 1 { applyOccurrence(editor) }
        } catch PersonalOccurrenceEdit.Issue.unchanged {
            cancelOccurrenceEdit(editor)
        } catch { editor.fail(error) }
    }

    func applyOccurrence(_ editor: AccountOccurrenceEditor) {
        guard occurrenceEditor === editor, let proposal = editor.proposal, operation == nil,
              proposal.scopes.contains(editor.selected), let owner = workspace else { return }
        let target = proposal.target
        guard target.isCurrent(in: owner),
              target.future ? navigation?.inCalendar == true && navigation?.showFuture == true : selection == target.task.key
        else { editor.fail(ReplicaError.staleRecord); return }
        let scope = editor.selected
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let next = try await client.editOccurrence(proposal, scope: scope)
                guard workspace?.session == next.session else { return }
                occurrenceEditor = nil
                if !target.future, selection == target.task.key { selection = nil }
                workspace = next
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                guard occurrenceEditor === editor else { return }
                editor.fail(error)
            }
        }
    }

    func skipOccurrence(_ skip: PersonalOccurrenceSkip) {
        guard canChangeLists, let owner = workspace, owner.session == skip.session,
              !savingDetail, taskDateEditor == nil, !hasTaskDraft else {
            if hasTaskDraft {
                status = AccountComposer.russian ? "Сохраните изменения перед пропуском повтора."
                    : "Save your edits before skipping this occurrence."
            }
            return
        }
        if skip.future {
            guard navigation?.inCalendar == true, navigation?.showFuture == true else { return }
        } else {
            guard selection == skip.task.key else { return }
        }
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let next = try await client.skipOccurrence(skip)
                guard workspace?.session == next.session else { return }
                if !skip.future, selection == skip.task.key { selection = nil }
                workspace = next
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                guard workspace?.session == owner.session else { return }
                if error as? ReplicaError == .staleRecord {
                    status = AccountComposer.russian ? "Повтор изменился. Откройте его заново."
                        : "This occurrence changed. Reopen it before skipping."
                } else {
                    status = Self.describe(error)
                }
            }
        }
    }

    func chooseTaskDate(_ task: AccountRecord, now: Date = Date(), zone: TimeZone = .current) {
        guard selection == task.key, task.schema == 3 else { return }
        afterTaskText(task) { [weak self] item, current in
            guard let self, self.selection == item.key else { return }
            do {
                self.taskDateEditor = try AccountTaskDateEditor(task: item, owner: current, clock: AccountClock(zone: zone), now: now)
            } catch { self.status = Self.describe(error) }
        }
    }

    func selectTaskZone(_ choice: AccountTaskZoneChoice, for editor: AccountTaskDateEditor) {
        guard taskDateEditor === editor || occurrenceEditor?.date === editor, editor.zoneChoice === choice, operation == nil,
              let workspace, workspace.session == editor.session, workspace.state.generation == editor.generation,
              selection == editor.task.key || occurrenceEditor?.date === editor, var next = navigation, let id = choice.selected,
              choice.rows.contains(where: { $0.id == id }) else { return }
        do {
            try editor.draft.selectZone(id.isEmpty ? nil : id)
            next.rememberZone(id)
            updateNavigation(next)
            editor.zoneChoice = nil
        } catch { editor.error = Self.describe(error) }
    }

    func respond(to alert: PersonalTaskAlert, alarm: PersonalTaskReminder.Alarm,
                 now: Date = Date(), zone: TimeZone = .current) {
        guard taskAlarms.visible?.sameOccurrence(as: alert) == true, let item = workspace?.state.records[alert.key] else { return }
        if item.isSingleCalendarEvent, let owner = workspace {
            guard operation == nil else { return }
            do {
                var event = try PersonalCalendarEvent(in: owner, day: AccountClock(zone: zone).local(now).day, existing: item)
                event.date = try alert.change(alarm, in: owner, zone: zone, now: now)
                writeCalendarEvent(event)
            } catch ReplicaError.staleRecord {
                taskAlarms.update(owner, zone: zone)
            } catch {
                status = AccountComposer.russian ? "Выберите будущее время." : "Choose a future time."
            }
            return
        }
        afterTaskText(item) { [weak self] _, owner in
            guard let self, self.taskAlarms.visible?.sameOccurrence(as: alert) == true,
                  let current = owner.state.records[alert.key] else { return }
            do {
                let draft = try alert.change(alarm, in: owner, zone: zone, now: now)
                self.writeTask(current, in: owner, change: .date(draft))
            } catch ReplicaError.staleRecord {
                self.taskAlarms.update(owner, zone: zone)
            } catch {
                self.status = AccountComposer.russian ? "Выберите будущее время." : "Choose a future time."
            }
        }
    }

    func cancelTaskDate(_ editor: AccountTaskDateEditor) {
        if taskDateEditor === editor && operation == nil { taskDateEditor = nil }
        if let draft = occurrenceEditor, draft.date === editor { cancelOccurrenceEdit(draft) }
    }

    func saveTaskDate(_ editor: AccountTaskDateEditor, clear: Bool = false) {
        if let draft = occurrenceEditor, draft.date === editor {
            proposeOccurrence(draft, clear: clear)
            return
        }
        guard taskDateEditor === editor, editor.clockEntry == nil, editor.ending == nil, operation == nil else { return }
        if !clear, let start = editor.draft.start?.day, let issue = editor.repetition?.startIssue(start) {
            editor.error = Self.describe(issue)
            return
        }
        guard let owner = workspace, owner.session == editor.session,
              owner.state.generation == editor.generation, selection == editor.task.key,
              owner.canEditTitle(editor.task) else {
            editor.error = Self.describe(ReplicaError.staleRecord)
            return
        }
        editor.error = nil
        writeTask(editor.task, in: owner, change: clear ? .clearDate : .date(editor.draft), date: editor)
    }

    func showTaskProperties(_ task: AccountRecord) {
        guard selection == task.key else { return }
        afterTaskText(task) { [weak self] item, current in
            guard let self, self.selection == item.key, item.schema == 3 else { return }
            self.propertiesEditor = AccountPropertiesEditor(task: item, owner: current)
        }
    }

    func cancelTaskProperties(_ editor: AccountPropertiesEditor) {
        if propertiesEditor === editor, operation == nil { propertiesEditor = nil }
    }

    func saveTaskProperties(_ editor: AccountPropertiesEditor) {
        guard propertiesEditor === editor, let owner = workspace, owner.session == editor.session,
              owner.state.generation == editor.generation, operation == nil, !owner.state.paused else { return }
        writeTask(editor.task, in: owner, change: .properties(pinned: editor.pinned, progress: editor.progress), editor: editor)
    }

    func changeTask(_ task: AccountRecord, _ change: PersonalTaskChange) {
        guard task.schema == 3 else { return }
        afterTaskText(task) { [weak self] item, current in
            self?.writeTask(item, in: current, change: change)
        }
    }

    func placeOnTimeline(_ source: PersonalProjectTimeline.Placement, at pointer: AccountDay, grip: Int,
                         viewport: PersonalProjectTimeline.Viewport, placed: @escaping () -> Void) {
        guard canChangeLists, !savingDetail, !hasTaskDraft, let owner = workspace, source.isCurrent(in: owner),
              let nav = navigation, nav.isProject, nav.project == source.project.key.id,
              let timeline = lists?.timelines[nav.project], nav.projectViewport(timeline) == viewport else { return }
        let page = nav.timelinePage(timeline)
        guard page.days.contains(pointer) else { return }
        if source.schedule != nil {
            guard page.scheduled.contains(where: { $0.entry == nil && $0.row.record.key == source.task.key }) else { return }
        } else {
            guard page.unscheduled.contains(where: { $0.record.key == source.task.key }) else { return }
        }
        let span = source.range(at: pointer, grip: grip)
        let day = source.resizing ? span.upperBound : span.lowerBound
        writeTask(source.task, in: owner, change: .timelinePlacement(source, day), placed: placed)
    }

    private func writeTask(_ task: AccountRecord, in owner: AccountWorkspace, change: PersonalTaskChange,
                           editor: AccountPropertiesEditor? = nil, date: AccountTaskDateEditor? = nil,
                           arranging: Bool = false, placed: (() -> Void)? = nil) {
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let next: AccountWorkspace
                if case .date(let value) = change, let rule = date?.repetition {
                    next = try await client.startTaskRepeat(session: owner.session, generation: owner.state.generation,
                                                            task: task, date: value, rule: rule)
                } else {
                    next = try await client.changeTask(session: owner.session, generation: owner.state.generation,
                                                       task: task, change: change)
                }
                guard workspace?.session == next.session else { return }
                if let editor, propertiesEditor === editor { propertiesEditor = nil }
                if let date, taskDateEditor === date { taskDateEditor = nil }
                workspace = next
                placed?()
                if !next.state.pending.isEmpty {
                    status = "Waiting to sync"
                    scheduleSync(after: .milliseconds(350))
                }
            } catch PersonalTaskChange.Issue.invalidProgress {
                editor?.issue = .invalidProgress
            } catch {
                let message = error as? ReplicaError == .staleRecord
                    ? "The task changed. Reopen it before trying again." : Self.describe(error)
                if let editor { editor.issue = .other(message) }
                else if let date { date.error = message }
                else if arranging, workspace?.session == owner.session { arrangeError = message }
                else { status = message }
            }
        }
    }

    func undoCompletion(_ notice: CompletionNotice) {
        guard notice.id == completionNotice?.id, canChangeLists, !savingDetail else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.completionNotice?.id == notice.id, self.canChangeLists,
                  let current = self.workspace else { return }
            self.showTaskNotice()
            guard let task = current.state.records[notice.change.key], notice.change.matches(task) else {
                self.status = "The task changed. Undo is no longer available."
                return
            }
            self.changeCompletion(task, in: current, undo: notice.change)
        }
    }

    private func changeCompletion(_ task: AccountRecord, in owner: AccountWorkspace,
                                  action: PersonalTaskCompletion.Action = .toggle,
                                  editor: AccountCompletionDateEditor? = nil, undo: PersonalTaskCompletion? = nil) {
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let next: AccountWorkspace
                if let undo {
                    next = try await client.undoCompletion(session: owner.session, change: undo)
                } else {
                    let result = try await client.toggleCompletion(session: owner.session, generation: owner.state.generation,
                                                                   task: task, action: action, zone: editor?.zone ?? .current)
                    next = result.workspace
                    guard workspace?.session == next.session else { return }
                    if let editor, completionDateEditor === editor { completionDateEditor = nil }
                    guard result.undo.outcome != .unchanged else { return }
                    if task.schema == 3 { showTaskNotice(undo: result.undo) }
                }
                guard workspace?.session == next.session else { return }
                if var nextView = navigation, nextView.isProject, nextView.project == task.projectID, !task.isClosed {
                    nextView.revealCompleted()
                    updateNavigation(nextView)
                }
                workspace = next
                if var view = navigation, let closed = view.closedView, let lists, let history = lists.history {
                    if closed == .completed, editor != nil || undo != nil {
                        view.revealDate(of: task.key, in: history)
                        visibleRows = view.reconcile(lists, inbox: next.inbox)
                        updateNavigation(view)
                    }
                    if undo != nil || editor != nil { selection = task.key }
                } else if undo != nil, navigation?.smartView != nil || navigation?.project == task.projectID, navigation?.inCalendar == false,
                          navigation?.searchQuery == nil { selection = task.key }
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                let message = error as? ReplicaError == .staleRecord
                    ? "The task changed. Reopen it before trying again." : Self.describe(error)
                if let editor { editor.error = message }
                else { status = message }
                if error as? ReplicaError == .staleRecord { scheduleSync(after: .milliseconds(350)) }
            }
        }
    }

    enum CompletedAction { case toggleVisibility, fold, older(String) }

    func changeCompletedView(_ action: CompletedAction, reveal: ((RecordKey) -> Void)? = nil) {
        guard canChangeLists, let session = workspace?.session, let source = navigation else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, let workspace = self.workspace, workspace.session == session, let lists = self.lists,
                  var next = self.navigation, next.project == source.project, next.route == source.route,
                  next.tag == source.tag, next.isProject == source.isProject else { return }
            switch action {
            case .toggleVisibility:
                guard next.closedView == nil else { return }
                next.toggleCompleted()
            case .fold:
                guard lists.orders[next.project]?.showsSections != true,
                      let page = next.completedPage(in: lists), page.completedCount > 0 else { return }
                if !next.completedFolded && page.rows.contains(where: {
                    $0.record.isCompleted && ($0.id == next.selected || self.selectionGroup?.keys.contains($0.record.key) == true)
                }) { next.select(nil, in: []) }
                next.foldHistory()
            case .older(let id):
                guard !next.completedFolded || lists.orders[next.project]?.showsSections == true,
                      next.completedPage(in: lists)?.nextID == id else { return }
                next.loadOlder()
            }
            self.visibleRows = next.reconcile(lists, inbox: workspace.inbox)
            if next.filterID != nil { next.reconcileSearch(AccountSearch(workspace)) }
            self.updateNavigation(next)
            if case .older(let id) = action, let row = self.visibleRows.first(where: { $0.id == id }) {
                reveal?(row.record.key)
            }
        }
    }

    func changeTitle(_ title: String, of item: AccountRecord) {
        changeText(of: item) { $0.title = title }
    }

    func changeDescription(_ content: String, of item: AccountRecord) {
        guard item.supportsWriting else { return }
        changeText(of: item) { $0.content = content }
    }

    let boardDrop = AccountBoardDrop()
    let timelineDrop = AccountTimelineDrop()

    func finishBoardMove(_ move: PersonalBoardMove, session: UUID) {
        guard canChangeLists, workspace?.session == session, !hasTaskDraft,
              let nav = navigation, nav.isProject, nav.project == move.target.project.key.id,
              lists?.boards[nav.project] != nil else { return }
        operation = .changingTask
        revision += 1
        job = Task {
            defer { operation = nil }
            do {
                let result = try await client.moveBoardCard(session: session, move: move)
                guard workspace?.session == session, result.changed else { return }
                workspace = result.workspace
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch {
                guard workspace?.session == session else { return }
                if error is PersonalBoardMove.Issue { status = "Moving repeating cards is unavailable." }
                else if error is ReplicaError { status = "The card or column changed. Choose a position again." }
                else { status = Self.describe(error) }
            }
        }
    }

    let branchDrop = AccountBranchDrop()

    func cancelTaskDrag() {
        boardDrop.cancel()
        timelineDrop.cancel()
        branchDrop.cancel()
        checklistDrop.cancel()
    }

    func finishBranchMove(_ drag: AccountBranchDrop.Drag, to point: PersonalTaskBranch.Position) {
        guard canChangeLists, workspace?.session == drag.session, selection == drag.selection else { return }
        saveDetail { [weak self] saved in
            guard let self, saved, self.canChangeLists, self.workspace?.session == drag.session,
                  self.navigation?.project == drag.tree.project, self.navigation?.isProject == true,
                  self.selection == drag.selection, self.visibleRows.map(\.id) == drag.rows.map(\.id) else { return }
            self.operation = .changingTask
            self.revision += 1
            Task {
                defer { self.operation = nil }
                do {
                    let result = try await self.client.moveBranch(session: drag.session, branch: drag.tree, to: point)
                    guard self.workspace?.session == drag.session, result.changed else { return }
                    self.workspace = result.workspace
                    if let root = result.workspace.state.records[drag.tree.root.key] { self.revealTask(root) }
                    self.status = "Waiting to sync"
                    self.scheduleSync(after: .milliseconds(350))
                } catch {
                    self.status = error as? ReplicaError == .staleRecord
                        ? "The list changed or the destination is unavailable. Choose a position again." : Self.describe(error)
                }
            }
        }
    }

    let checklistDrop = AccountChecklistDrop()
    @Published private(set) var checklistTransferPrompt: AccountChecklistTransferPrompt?

    func requestChecklistTransfer(_ drag: AccountChecklistDrop.Drag, at spot: AccountChecklistDrop.Spot) {
        saveDetail { [weak self] saved in
            guard let self, saved, self.canChangeLists, let current = self.workspace,
                  current.session == drag.owner.session, current.state.generation == drag.owner.state.generation,
                  self.selection == drag.destination.key, let destination = current.state.records[drag.destination.key] else { return }
            if let draft = drag.draft, draft != PersonalTaskText(destination) { return }
            do {
                // Capture the source tree from mouse-down. The target may
                // have gained the user's own edit while the grip was held.
                let source = try PersonalChecklistTransfer(roots: [drag.source], destination: drag.destination,
                                                            anchor: spot.id, above: spot.above, in: drag.owner)
                let move: PersonalChecklistTransfer
                if drag.draft != nil {
                    move = try source.afterSaving(destination, in: current)
                } else {
                    try source.validate(in: current)
                    move = source
                }
                self.checklistFailure = nil
                self.checklistTransferPrompt = AccountChecklistTransferPrompt(move)
            } catch { self.checklistFailure = Self.describe(error) }
        }
    }

    func cancelChecklistTransfer(_ prompt: AccountChecklistTransferPrompt) {
        if checklistTransferPrompt === prompt, operation == nil { checklistTransferPrompt = nil }
    }

    func confirmChecklistTransfer(_ prompt: AccountChecklistTransferPrompt) {
        guard checklistTransferPrompt === prompt, prompt.error == nil, operation == nil,
              selection == prompt.move.destination.key, workspace?.session == prompt.move.session else { return }
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let next = try await client.transferToChecklist(prompt.move)
                guard workspace?.session == next.session else { return }
                checklistTransferPrompt = nil
                workspace = next
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch { prompt.error = Self.describe(error) }
        }
    }

    @Published private(set) var checklistWarning: PersonalChecklistConversion?
    @Published private(set) var checklistFailure: String?
    @Published private(set) var lastConversion: PersonalChecklistConversion?
    private var focusConvertedList = false

    private func clearChecklistConversion() {
        checklistDrop.cancel()
        checklistDate = nil
        checklistTransferPrompt = nil
        checklistWarning = nil
        checklistFailure = nil
        lastConversion = nil
        focusConvertedList = false
    }

    func takeChecklistFocus(for task: AccountRecord) -> Bool {
        guard focusConvertedList, lastConversion?.task.key == task.key else { return false }
        focusConvertedList = false
        return true
    }

    func switchChecklist(_ item: AccountRecord) {
        guard let owner = workspace, owner.canToggleCompletion(item), canChangeLists, selection == item.key else { return }
        // Clicking the switch can first finish an AppKit field edit.
        if savingDetail {
            let text = detailDraft?.text
            saveDetail { [weak self] saved in
                guard let self, saved, let current = self.workspace, current.session == owner.session,
                      current.state.generation == owner.state.generation,
                      let row = current.state.records[item.key], text == PersonalTaskText(row) else { return }
                self.switchChecklist(row)
            }
            return
        }
        checklistFailure = nil
        do {
            let change = try PersonalChecklistConversion(detailDraft?.original ?? item, generation: owner.state.generation,
                                                         draft: detailDraft?.text, previous: lastConversion)
            if change.clearsDates {
                detailDelay?.cancel()
                checklistWarning = change
            } else {
                applyConversion(change, owner: owner)
            }
        } catch { checklistFailure = Self.describe(error) }
    }

    func cancelChecklistSwitch(_ change: PersonalChecklistConversion) {
        guard operation == nil, checklistWarning?.id == change.id else { return }
        checklistWarning = nil
        checklistFailure = nil
    }

    func confirmChecklistSwitch(_ change: PersonalChecklistConversion) {
        guard let owner = workspace, checklistWarning?.id == change.id, operation == nil else { return }
        applyConversion(change, owner: owner)
    }

    private func applyConversion(_ change: PersonalChecklistConversion, owner: AccountWorkspace) {
        guard selection == change.task.key, let current = owner.state.records[change.task.key],
              owner.canToggleCompletion(current), (detailDraft?.text ?? PersonalTaskText(current)) == change.draft else {
            checklistFailure = Self.describe(ReplicaError.staleRecord)
            return
        }
        let clearDates = checklistWarning?.id == change.id
        detailDelay?.cancel()
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let next = try await client.convertChecklist(session: owner.session, change: change, clearDates: clearDates)
                guard workspace?.session == next.session else { return }
                detailDraft = nil
                workspace = next
                if selection == change.task.key {
                    focusConvertedList = change.toChecklist
                    lastConversion = change
                    checklistWarning = nil
                    checklistFailure = nil
                }
                status = "Waiting to sync"
                scheduleSync(after: .milliseconds(350))
            } catch { checklistFailure = Self.describe(error) }
        }
    }

    @Published private(set) var checklistDate: AccountChecklistDate?

    func chooseChecklistDate(_ id: String, in item: AccountRecord, zone: TimeZone, now: Date = Date()) {
        afterTaskText(item) { [weak self] task, owner in
            guard let self, self.selection == task.key,
                  let entry = PersonalChecklist(task)?.entries.first(where: { $0.id == id }) else { return }
            self.checklistDate = AccountChecklistDate(entry: entry, task: task, owner: owner,
                                                      today: AccountClock(zone: zone).local(now).day)
        }
    }

    func cancelChecklistDate(_ editor: AccountChecklistDate) {
        if operation == nil, checklistDate === editor { checklistDate = nil }
    }

    func saveChecklistDate(_ editor: AccountChecklistDate, clear: Bool = false) {
        guard checklistDate === editor, operation == nil, let owner = workspace, owner.session == editor.session,
              owner.state.generation == editor.generation, selection == editor.task.key else { return }
        guard owner.canEditTitle(editor.task) else { editor.error = Self.describe(ReplicaError.staleRecord); return }
        let date = clear ? editor.draft.cleared() : editor.draft
        operation = .changingTask
        revision += 1
        Task {
            defer { operation = nil }
            do {
                let next = try await client.saveChecklistDate(session: editor.session, generation: editor.generation,
                                                              original: editor.task, date: date)
                guard workspace?.session == next.session else { return }
                workspace = next
                checklistDate = nil
                if next.state.pending.contains(editor.task.key) {
                    status = "Waiting to sync"
                    scheduleSync(after: .milliseconds(350))
                }
            } catch { editor.error = Self.describe(error) }
        }
    }

    struct RelativeDraft: Identifiable {
        let id = UUID()
        let session: UUID
        let insert: PersonalRelativeTask
        var title = ""
        var error: String?
        var focus = UUID()
    }

    struct RowFocus: Equatable {
        let id = UUID()
        let key: RecordKey
        var showDetail = false
    }

    @Published private(set) var relativeDraft: RelativeDraft?
    @Published private(set) var rowFocus: RowFocus?
    var hasTaskDraft: Bool { detailDraft != nil || relativeDraft != nil }

    func canInsert(_ task: AccountRecord, child: Bool) -> Bool {
        guard let owner = workspace, let nav = navigation, nav.isProject,
              nav.project == task.projectID, lists?.boards[nav.project] == nil else { return false }
        return (try? PersonalRelativeTask(task, child: child, in: owner.state)) != nil
    }

    func beginRelative(_ task: AccountRecord, child: Bool) {
        guard canInsert(task, child: child) else { return }
        afterTaskText(task) { [weak self] item, owner in
            guard let self, self.canInsert(item, child: child),
                  self.visibleRows.contains(where: { $0.record.key == item.key }) else { return }
            do {
                let insert = try PersonalRelativeTask(item, child: child, in: owner.state)
                self.revision += 1
                self.relativeDraft = RelativeDraft(session: owner.session, insert: insert)
                if var next = self.navigation {
                    next.select(item.key.id, in: self.visibleRows)
                    self.updateNavigation(next)
                }
            } catch { self.status = Self.describe(error) }
        }
    }

    func editRelative(_ draft: RelativeDraft, title: String) {
        guard let current = relativeDraft, current.id == draft.id, !savingDetail,
              !current.title.utf8.elementsEqual(title.utf8) else { return }
        relativeDraft?.title = title
        relativeDraft?.error = nil
    }

    func cancelRelative() {
        guard let draft = relativeDraft, !savingDetail else { return }
        relativeDraft = nil
        rowFocus = RowFocus(key: draft.insert.anchor.key)
        scheduleSync(after: .milliseconds(350))
    }

    private func saveRelative(_ draft: RelativeDraft, completion: ((Bool) -> Void)?) {
        if let completion { detailCompletions.append(completion) }
        guard !savingDetail else { return }
        if draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            cancelRelative()
            finishTaskSave()
            return
        }
        savingDetail = true
        Task {
            defer { finishTaskSave() }
            do {
                guard operation == nil, !adding, workspace?.session == draft.session else { throw ServerError.inProgress }
                let result = try await client.insertRelativeTask(session: draft.session, insert: draft.insert, title: draft.title)
                guard relativeDraft?.id == draft.id, workspace?.session == result.workspace.session else { return }
                relativeDraft = nil
                workspace = result.workspace
                if let item = result.workspace.state.records[result.key] { revealTask(item) }
                status = "Waiting to sync"
            } catch PersonalRelativeTask.Issue.title {
                relativeDraft?.error = "Use a task title of up to 1,024 characters."
            } catch { relativeDraft?.error = Self.describe(error) }
            if relativeDraft?.id == draft.id { relativeDraft?.focus = UUID() }
        }
    }

    func openParent(of task: AccountRecord) {
        guard let owner = workspace, let parent = owner.parent(of: task) else { return }
        saveDetail { [weak self] saved in
            guard saved, let self, self.workspace?.session == owner.session,
                  let current = self.workspace?.parent(of: task), current.key == parent.key else { return }
            self.revealTask(current)
        }
    }

    func rememberLinkSearch(_ query: String) {
        guard workspace?.state.paused == false, var next = navigation else { return }
        next.remember(query)
        updateNavigation(next)
    }

    func followTaskLink(_ address: String, from source: RecordKey, session: UUID, russian: Bool) {
        func selected() -> Bool {
            if navigation?.searchQuery != nil { return navigation?.searchSelection == source.searchID }
            return selection == source
        }
        guard let owner = workspace, owner.session == session, source.profile == owner.profile, selected(),
              operation == nil, !adding, relativeDraft == nil, detailDraft == nil || detailDraft?.original.key == source,
              owner.taskLinkID(address) != nil else { return }
        let missing = russian ? "Задача недоступна в этой учётной записи." : "This task is unavailable in this account."
        guard let destination = owner.taskLinkTarget(address) else { status = missing; return }
        saveDetail { [weak self] saved in
            guard saved, let self, let current = self.workspace, current.session == session,
                  current.state.generation == owner.state.generation, selected() else { return }
            guard let task = current.taskLinkTarget(address), task.key == destination.key else {
                self.status = missing
                return
            }
            if case .shared(let list) = task.key.scope {
                // Joined lists use the scoped, read-only review projection.
                var filters = AccountSearch.Filters()
                filters.project = "shared/" + list.uuidString.lowercased()
                self.showResults("", selected: task.key.searchID, filters: filters)
            } else {
                self.revealTask(task, showDetail: true, closedInHistory: true)
            }
        }
    }

    private func revealTask(_ task: AccountRecord, showDetail: Bool = false, closedInHistory: Bool = false) {
        guard let owner = workspace, let lists, var next = navigation else { return }
        if task.isAbandoned { next.openHistory(.abandoned) }
        else if closedInHistory && task.isCompleted { next.openHistory(.completed) }
        else { next.reveal(task, in: owner) }
        var rows = next.reconcile(lists, inbox: owner.inbox)
        if task.isAbandoned || (closedInHistory && task.isCompleted), let history = lists.history {
            next.revealDate(of: task.key, in: history)
            rows = next.reconcile(lists, inbox: owner.inbox)
        }
        guard rows.contains(where: { $0.record.key == task.key }) else {
            status = "This task is no longer visible."
            return
        }
        next.select(task.key.id, in: rows)
        visibleRows = rows
        updateNavigation(next)
        rowFocus = RowFocus(key: task.key, showDetail: showDetail)
    }

    func moveChecklistItem(_ id: String, to index: Int, in list: PersonalChecklist, of item: AccountRecord) {
        // A failed title commit must leave the saved order alone. Recheck
        // the dragged IDs and the row payloads after flushing the editor.
        afterTaskText(item) { [weak self] task, _ in
            guard let self, self.selection == task.key, var next = PersonalChecklist(task), next == list else { return }
            do {
                try next.move(id, to: index)
                self.changeChecklist(next, of: task, commit: true)
            } catch { self.status = Self.describe(error) }
        }
    }

    func changeChecklist(_ list: PersonalChecklist, of item: AccountRecord, commit: Bool) {
        guard selection == item.key, let current = workspace?.state.records[item.key],
              let original = PersonalChecklist(item), original.isVisible,
              detailDraft != nil || PersonalChecklist(current) == original else { return }
        changeText(of: item, delaySave: false) { $0.checklist = list }
        if commit { saveDetail() }
    }

    private func changeText(of item: AccountRecord, delaySave: Bool = true, _ edit: (inout PersonalTaskText) -> Void) {
        let selected = navigation?.searchQuery == nil ? selection == item.key :
            navigation?.searchSelection == item.key.id && item.key.scope == .personal
        guard relativeDraft == nil, let workspace, selected, workspace.canEditTitle(item),
              detailDraft == nil || detailDraft?.original.key == item.key else { return }
        let source = detailDraft?.text ?? PersonalTaskText(item)
        var next = source
        edit(&next)
        // Becoming first responder can echo the initial value.
        guard source != next else { return }
        checklistFailure = nil
        detailDelay?.cancel()
        if detailDraft == nil {
            // A simultaneous pull can still advance SQLite. Keep the editor's
            // original image until save rechecks it inside the transaction.
            revision += 1
            detailDraft = DetailDraft(session: workspace.session, generation: workspace.state.generation,
                                      original: item, text: next)
        } else {
            detailDraft?.text = next
            detailDraft?.error = nil
            detailDraft?.checklistError = nil
        }
        if savingDetail { return }
        if next == PersonalTaskText(item) { cancelDetail(); return }
        // Do not turn a partially typed link into a read-only field during
        // a pause. Explicit Save and navigation still commit the source.
        // An active checklist title is committed on blur or an explicit action.
        if !delaySave || detailDraft?.introducesStructure == true { return }
        detailDelay = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(800)) } catch { return }
            self?.saveDetail()
        }
    }

    func cancelDetail() {
        guard detailDraft != nil, !savingDetail else { return }
        checklistFailure = nil
        detailDelay?.cancel()
        detailDraft = nil
        scheduleSync(after: .milliseconds(350))
    }

    func saveDetail(_ completion: ((Bool) -> Void)? = nil) {
        if let draft = relativeDraft { saveRelative(draft, completion: completion); return }
        detailDelay?.cancel()
        guard detailDraft != nil else { completion?(true); return }
        guard checklistWarning == nil else { completion?(false); return }
        if let completion { detailCompletions.append(completion) }
        guard !savingDetail else { return }
        savingDetail = true
        Task {
            defer { finishTaskSave() }
            do {
                while let draft = detailDraft {
                    guard operation == nil, !adding, workspace?.session == draft.session else {
                        throw ServerError.inProgress
                    }
                    let next = try await client.saveTaskText(session: draft.session, generation: draft.generation,
                                                              original: draft.original, text: draft.text)
                    guard workspace?.session == next.session else { return }
                    let current = next.state.records[draft.original.key]
                    let matched = current.map(PersonalTaskText.init) == draft.text
                    if detailDraft?.text == draft.text {
                        detailDraft = nil
                    } else if matched, let current {
                        // Typing continued while the local transaction ran.
                        detailDraft?.original = current
                    } else {
                        throw ReplicaError.staleRecord
                    }
                    workspace = next
                    status = matched ? "Waiting to sync" : "The task changed. Your edit is in Parked drafts."
                }
            } catch {
                switch error {
                case PersonalChecklist.Issue.emptyTitle(let id), PersonalChecklist.Issue.tooLong(let id):
                    detailDraft?.checklistError = id
                default: break
                }
                detailDraft?.descriptionError = error is PersonalTaskText.Issue
                detailDraft?.error = Self.describe(error)
            }
        }
    }

    private func finishTaskSave() {
        savingDetail = false
        let callbacks = detailCompletions
        detailCompletions.removeAll()
        let saved = !hasTaskDraft
        if saved { scheduleSync(after: .milliseconds(350)) }
        for callback in callbacks { callback(saved) }
    }

    private func scheduleSync(after delay: Duration) {
        debounce?.cancel()
        debounce = Task {
            do { try await Task.sleep(for: delay) } catch { return }
            sync()
        }
    }

    func syncNow() {
        saveDetail { [weak self] saved in if saved { self?.sync() } }
    }

    func sync() {
        guard let session = workspace?.session, operation == nil, !syncing, !needsPassword, !adding, !hasTaskDraft else { return }
        debounce?.cancel()
        debounce = nil
        let requested = revision
        syncing = true
        worker = Task {
            defer {
                syncing = false
                if requested != revision { scheduleSync(after: .milliseconds(350)) }
            }
            do {
                let next = try await client.synchronize(session: session)
                guard workspace?.session == session, requested == revision else { return }
                workspace = next
                status = next.state.pending.isEmpty ? "Up to date" : "Waiting to sync"
            } catch {
                guard workspace?.session == session, operation != .signingOut else { return }
                if case ServerError.reauthenticate = error { needsPassword = true }
                if let saved = try? await client.localWorkspace(session: session),
                   requested == revision && workspace?.session == session {
                    workspace = saved
                }
                // A newer local action owns the status, even if the older
                // refresh failed while its selection was being validated.
                if workspace?.session == session, requested == revision { status = Self.describe(error) }
            }
        }
    }

    func check() {
        guard let session = workspace?.session, operation == nil, !syncing else { return }
        operation = .checking
        readiness = .checking
        job = Task {
            defer { operation = nil }
            do {
                let ready = try await client.checkReadiness(session: session)
                try Task.checkCancellation()
                if readiness != nil { readiness = ready ? .ready : .maintenance }
            } catch {
                guard readiness != nil else { return }
                readiness = Task.isCancelled ? .cancelled : (error is URLError ? .offline : .failed)
            }
        }
    }

    func dismissReadiness() {
        if operation == .checking { cancel() }
        readiness = nil
    }

    struct ConnectionTarget: Identifiable {
        let id = UUID()
        let origin: ServerOrigin
        let session: UUID?
    }

    func beginConnection() -> ConnectionTarget? {
        guard operation == nil, !adding else { return nil }
        do {
            let origin = try workspace?.profile.origin ?? ServerOrigin(server.trimmingCharacters(in: .whitespacesAndNewlines))
            operation = .configuring
            return ConnectionTarget(origin: origin, session: workspace?.session)
        } catch {
            status = Self.describe(error)
            return nil
        }
    }

    func finishConnection(_ target: ConnectionTarget, saved: Bool) {
        guard operation == .configuring, workspace?.session == target.session else { return }
        operation = nil
        if saved {
            readiness = nil
            server = target.origin.value
            if workspace == nil { status = "" }
        }
        if saved || workspace?.state.pending.isEmpty == false { sync() }
    }

    func upgrade() {
        if hasTaskDraft {
            saveDetail { [weak self] saved in if saved { self?.upgrade() } }
            return
        }
        guard let session = workspace?.session, operation == nil, !syncing, !adding else { return }
        operation = .upgrading
        status = "Upgrading workspace…"
        job = Task {
            defer { operation = nil }
            do {
                workspace = try await client.upgrade(session: session)
                status = "Up to date"
            } catch {
                if let saved = try? await client.localWorkspace(session: session) { workspace = saved }
                if case ServerError.reauthenticate = error { needsPassword = true }
                status = Self.describe(error)
            }
        }
    }

    func signOut() {
        if hasTaskDraft || hasWindowDraft {
            saveAllEditors { [weak self] saved in if saved { self?.signOut() } }
            return
        }
        guard let session = workspace?.session, operation == nil, !adding else { return }
        operation = .signingOut
        readiness = nil
        debounce?.cancel()
        worker?.cancel()
        job = Task {
            defer { operation = nil }
            await worker?.value
            status = ""
            do { try await client.signOut(session: session) }
            catch {
                status = Self.describe(error)
                if (try? await client.localWorkspace(session: session)) != nil { return }
            }
            workspace = nil
            title = ""
            needsPassword = false
        }
    }

    private static let offlineStatus = "Offline · server unavailable"

    func displayStatus(russian: Bool) -> String {
        guard russian else { return status }
        switch status {
        case "The selection changed. Review it and try again.": return "Выбранные элементы изменились. Проверьте их и повторите попытку."
        case "The note would be too long. Shorten the description or checklist.": return "Заметка слишком длинная. Сократите описание или список."
        case Self.offlineStatus: return "Нет связи с сервером"
        case "Waiting to sync": return "Ожидание синхронизации"
        case "Up to date": return "Синхронизировано"
        default: return status
        }
    }

    static func describe(_ error: Error) -> String {
        switch error {
        case PersonalTaskConversion.Issue.contentTooLong: return "The note would be too long. Shorten the description or checklist."
        case WireError.unsupported("origin"): return "Enter a server origin. HTTP is available only on loopback."
        case WireError.unsupported("Email"): return "Enter a valid email address."
        case WireError.unsupported("Password"): return "Use 15 to 128 characters for the password."
        case WireError.unsupported("task"): return "Enter a title of 1 to 1,024 characters."
        case PersonalChecklistTransfer.Issue.unavailable: return "This server does not support moving tasks into checklists."
        case PersonalChecklistTransfer.Issue.changedBranch: return "The branch changed. Choose a position again."
        case PersonalChecklistTransfer.Issue.invalidBranch: return "Choose a separate task branch in this list."
        case PersonalChecklistTransfer.Issue.repeating: return "Move repeating tasks separately."
        case PersonalChecklistTransfer.Issue.tooManyTasks: return "Move at most 63 tasks at a time."
        case PersonalChecklistTransfer.Issue.missingAnchor: return "The checklist item is no longer available."
        case PersonalChecklistTransfer.Issue.tooManyTags: return "The destination can hold up to 64 tags."
        case PersonalChecklistConversion.Issue.protectedSource:
            return "This switch could change Markdown or split an item. The original text and checklist are unchanged."
        case PersonalChecklistConversion.Issue.entryLimit:
            return "Use up to 200 checklist items of at most 1,024 characters each."
        case PersonalChecklistConversion.Issue.textLimit:
            return "The resulting description would exceed 32,768 characters."
        case PersonalChecklist.Issue.emptyTitle: return "Enter a checklist item title."
        case PersonalChecklist.Issue.tooLong: return "A checklist item can contain up to 1,024 characters."
        case PersonalChecklist.Issue.tooMany: return "The checklist can hold up to 200 entries."
        case PersonalChecklist.Issue.invalidCaret: return "Place the cursor between characters."
        case PersonalTaskText.Issue.tooLong: return "Enter a description of up to 32,768 characters."
        case PersonalTaskText.Issue.recordTooLarge: return "This task exceeds 65,536 bytes. Shorten its title or description."
        case PersonalTaskText.Issue.protectedSource: return "This description contains protected Markdown."
        case PersonalTaskRepeat.Issue.unsupported: return "Choose a task list and a supported start date or remove the repeat rule."
        case PersonalTaskRepeat.Issue.selection:
            return AccountComposer.russian ? "Даты повтора должны быть после начала." : "Repeat dates must follow the start."
        case PersonalTaskRepeat.Issue.ending:
            return AccountComposer.russian ? "Проверьте окончание повтора." : "Check the repeat ending."
        case PersonalTaskRepeat.Issue.missingStart: return "Choose a start date before repeating."
        case PersonalSectionRemoval.Issue.changed: return "The section contents changed. Reopen it before deleting."
        case PersonalSectionTransfer.Issue.requiresTasks: return "Choose a task list for this section."
        case PersonalSectionTransfer.Issue.changed: return "The section contents changed. Reopen it before moving."
        case PersonalSectionTransfer.Issue.invalidDestination: return "Choose a different destination list."
        case CaptureIssue.missingSection: return "The section no longer exists."
        case CaptureIssue.unavailableList: return "That list is unavailable. Choose another list."
        case CaptureIssue.deletedTag: return "A selected tag was deleted. Remove it from Quick Add."
        case CaptureIssue.invalidTag: return "Enter a valid tag name of up to 64 characters."
        case CaptureIssue.missingDate: return "Choose a date for this reminder."
        case CaptureIssue.tooManyTags: return "Choose at most 64 tags."
        case PersonalTaskCompletion.Issue.missingDay: return "This date does not exist in your time zone."
        case PersonalTaskCompletion.Issue.futureDay: return "Choose today or an earlier date."
        case PersonalTaskLifecycle.Issue.changedRelated: return "Related items changed. Open the task again before deleting it."
        case PersonalTaskLifecycle.Issue.tooManyRelated: return "This deletion affects more than 63 related records."
        case PersonalTaskMove.Issue.missingList: return "Choose an active destination list."
        case PersonalTaskMove.Issue.missingSection: return "The destination section is unavailable."
        case PersonalTaskMove.Issue.tooManyRelated: return "This move affects more than 63 related records. Move some tasks separately."
        case PersonalListChange.Issue.defaultList:
            return "This is now the default list. Reopen its menu and choose a replacement."
        case PersonalListChange.Issue.tooManySnoozes:
            return "More than 63 tasks have snoozed reminders. Clear some snoozes before archiving."
        case FolderRemovalError.tooManyRelatedRecords:
            return "This change affects more than 63 related records. Move some lists separately."
        case PersonalTaskDate.Issue.invalidRange: return "Check the dates, times and reminder settings."
        case PersonalTaskDate.Issue.outsideRange: return "The selected time is outside the supported dates."
        case ReplicaError.staleRecord: return "This task changed. Cancel the draft to reload the task."
        case ServerError.inProgress: return "Wait for the current operation, then save again."
        case WireError.unsupported, ReplicaError.paused: return "Update required. Your saved data is unchanged."
        case ServerError.response(_, "invalid_credentials", _): return "Incorrect email or password."
        case ServerError.response(407, _, _): return "The proxy rejected the user name or password."
        case ConnectionError.invalidSettings: return "Could not read connection settings."
        case ServerError.response(429, _, _): return "Too many requests. Try again later."
        case ServerError.response(503, _, _): return "Server is unavailable."
        case ServerError.response(_, "reserved_entity_id", _): return "A task ID beginning with occ_ prevents this upgrade."
        case ServerError.response(_, "email_exists", _): return "This email is registered. Sign in instead."
        case ServerError.credentials: return "Could not access Keychain."
        case ServerError.reauthenticate: return "Sign in again to sync. Your local changes are saved."
        case ServerError.invalidResponse, WireError.malformed: return "Unexpected server response."
        case is URLError: return offlineStatus
        default: return "Could not complete the operation. Please try again."
        }
    }
}
