import SwiftUI
import TaskovskySync

/// Keep overlay visibility local to this window. A completed save must not
/// hide a row which was reopened or redocked while the write was pending.
@MainActor @Observable
final class AccountDetailPresentation {
    private(set) var hidden = false
    private var revision = 0

    func show() {
        revision += 1
        hidden = false
    }

    // Only the overlay observes this flag. A docked detail stays visible.
    func hideOverlay() {
        revision += 1
        hidden = true
    }

    func resize(docked: Bool, model: MacAccount) {
        show()
        guard !docked, model.relativeDraft == nil else { return }
        let request = revision
        model.saveDetail { [weak self] saved in
            guard let self, request == revision else { return }
            hidden = saved
        }
    }
}

struct AccountPanel: View {
    @ObservedObject var model: MacAccount
    @State private var prompt: AccountPrompt?
    @State private var showDrafts = false
    @State private var sidebarOpen = false
    @State private var editingBoard = false
    @State private var sidebarDrag: (start: Double, width: Double)?
    @State private var detailDrag: (start: Double, width: Double)?
    @State var presentation = AccountDetailPresentation()
    @StateObject private var captureEditor = AccountCaptureEditor()
    @State var writing = AccountWriting()
    @State private var writingHeight: CGFloat = 0
    let openLocal: () -> Void
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focus: Field?
    private enum Field { case server, email, password, cancel, title, listMore, taskTitle, taskBody, taskChecklist, taskMore, taskMove, check, dismiss, retry, drafts, sidebar }

    private func confirmRemoval(_ folder: AccountRecord) {
        if let request = model.removalPrompt(for: folder) { prompt = .removeFolder(request) }
    }

    var body: some View {
        Group {
            if model.operation == .restoring && model.openingSavedAccount {
                startup
            } else if model.operation == .restoring || model.operation == .signingOut {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let workspace = model.workspace {
                workspaceView(workspace).id(workspace.session)
            } else {
                signIn
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onAppear {
            captureEditor.today = { [weak model = model] in CaptureMoment(now: model?.localNow() ?? Date()).today }
            model.restore()
        }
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
        .onChange(of: model.workspace?.session) { _, _ in
            captureEditor.reset()
            showDrafts = false
            sidebarOpen = false
            // ListViewport restores keyboard focus after applying the saved
            // scroll offset. Keep that row visible even if we started narrow.
            if let nav = model.navigation, model.selection != nil, !nav.inCalendar, !nav.inMatrix, nav.searchQuery == nil,
               !nav.isProject || model.lists?.boards[nav.project] == nil {
                presentation.hideOverlay()
            } else {
                presentation.show()
            }
        }
        .onChange(of: model.adding) { _, adding in
            if !adding, model.navigation?.closedView == nil,
               model.navigation?.smartView != nil || model.lists?.boards[model.navigation?.project ?? ""] == nil,
               model.listCapture?.window?.isVisible != true,
               model.globalCapture?.window?.isVisible != true { focus = .title }
        }
        .onChange(of: phase) { _, phase in
            if phase == .active { model.checkSmartDay(); model.sync() }
            else { sidebarOpen = false; model.cancelTaskDrag() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            model.refreshHistoryClock()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            model.refreshHistoryClock()
        }
        .task(id: model.workspace?.state.schema) {
            guard model.workspace?.state.schema == 3 else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                if phase == .active { model.checkSmartDay() }
            }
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
            if model.boardDrop.drag != nil || model.timelineDrop.source != nil { model.cancelTaskDrag() }
            else if let prompt = model.filterRemoval { model.cancelFilterRemoval(prompt) }
            else if let editor = model.filterEditor { model.cancelFilter(editor) }
            else if let prompt = model.sectionRemoval { model.cancelSectionRemoval(prompt) }
            else if let picker = model.sectionTransfer { model.closeSectionTransfer(picker) }
            else if let editor = model.sectionEditor { model.cancelSection(editor); focus = .listMore }
            else if let prompt = model.tagRemoval { model.cancelTagRemoval(prompt) }
            else if let prompt = model.tagMerge { model.cancelTagMerge(prompt) }
            else if let editor = model.taskTags?.creation ?? model.tagEditor { model.cancelTag(editor) }
            else if let picker = model.taskTags { model.cancelTaskTags(picker) }
            else if let date = model.taskDateEditor { model.cancelTaskDate(date) }
            else if let picker = model.parentPicker { model.cancelParent(picker) }
            else if let prompt = model.taskRemovalPrompt { model.cancelTaskRemoval(prompt) }
            else if let editor = model.completionDateEditor { model.cancelCompletionDate(editor) }
            else if let prompt = model.taskCopyPrompt { model.cancelTaskCopy(prompt) }
            else if let editor = model.taskMoveEditor { model.cancelTaskMove(editor) }
            else if let editor = model.propertiesEditor { model.cancelTaskProperties(editor) }
            else if let editor = model.archiveEditor { model.cancelArchive(editor) }
            else if let editor = model.copyEditor { model.cancelCopy(editor) }
            else if let editor = model.listEditor { model.cancelList(editor) }
            else if let editor = model.searchEditor { model.closeSearchFilters(editor) }
            else if let picker = model.picker { model.dismissPicker(picker) }
            else if sidebarOpen { sidebarOpen = false }
            else if model.readiness != nil { model.dismissReadiness(); focus = .check }
            else if model.operation != nil { model.cancel() }
            else if captureEditor.cancel() { return }
            else if model.relativeDraft != nil { model.cancelRelative() }
            else if let key = writing.immersive { writing.switchPage(key) }
            else if model.detailDraft != nil { model.cancelDetail(); focus = .taskTitle }
            else if let query = model.navigation?.searchQuery, model.navigation?.searchSelection != nil {
                if let id = model.navigation?.filterID { model.showFilter(id) }
                else { model.showResults(query, filters: model.navigation?.filters ?? .init()) }
            }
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
            VStack(spacing: 0) {
                // Real siblings keep full-height list headers below any visible alerts.
                AccountTaskAlertBanner(model: model, delivery: model.taskAlarms)
                AccountChecklistBanner(delivery: model.checklistAlarms)
                panes(workspace, nav)
            }
        }
    }

    private func panes(_ workspace: AccountWorkspace, _ nav: AccountNavigation) -> some View {
        Group {
            GeometryReader { bounds in
                let layout = AccountLayout(width: bounds.size.width, folded: nav.sidebarFolded,
                                           requested: nav.sidebarWidth, ratio: nav.detailRatio)
                workspacePanes(workspace, nav, layout, size: bounds.size)
                .sheet(isPresented: Binding(get: { model.picker != nil }, set: { showing in
                    if !showing, let picker = model.picker { model.dismissPicker(picker) }
                }), onDismiss: model.pickerClosed) {
                    if let picker = model.picker {
                        AccountPickerView(model: model, picker: picker, width: min(600, max(340, bounds.size.width - 36)),
                                          height: min(500, max(280, bounds.size.height - 65)))
                            .id(picker.id)
                            .onExitCommand { model.dismissPicker(picker) }
                    }
                }
                .onChange(of: model.picker?.id) { _, id in if id != nil { sidebarOpen = false } }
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
                .onChange(of: layout.docked) { _, docked in
                    if writing.immersive == nil { presentation.resize(docked: docked, model: model) }
                    else { presentation.show() }
                }
                .onChange(of: model.savingDetail) { _, saving in
                    if !saving && model.detailDraft?.error != nil {
                        presentation.show()
                        if model.detailDraft?.checklistError == nil {
                            focus = model.detailDraft?.descriptionError == true ? .taskBody : .taskTitle
                        }
                    }
                }
                .onChange(of: nav.inCalendar) { _, _ in
                    sidebarOpen = false
                    presentation.show()
                }
                .onChange(of: nav.selected) { _, _ in presentation.show() }
                .onChange(of: model.rowFocus) { _, request in
                    guard let request, request.key == model.selection else { return }
                    if request.showDetail { presentation.show() }
                    else { presentation.hideOverlay() }
                }
            }
            .sheet(item: Binding(get: { model.checklistTransferPrompt }, set: { showing in
                if showing == nil, let prompt = model.checklistTransferPrompt { model.cancelChecklistTransfer(prompt) }
            })) { prompt in
                AccountChecklistTransferSheet(model: model, prompt: prompt)
            }
            .sheet(item: Binding(get: { model.checklistWarning }, set: { showing in
                if showing == nil, let change = model.checklistWarning { model.cancelChecklistSwitch(change) }
            }), onDismiss: {
                if let key = model.selection, let task = model.workspace?.state.records[key] {
                    focus = PersonalChecklist(task)?.isVisible == false && task.supportsWriting ? .taskBody : .taskChecklist
                }
            }) { change in
                AccountChecklistWarning(model: model, change: change)
            }
            .sheet(item: Binding(get: { model.taskRemovalPrompt }, set: { showing in
                if showing == nil, let prompt = model.taskRemovalPrompt { model.cancelTaskRemoval(prompt) }
            })) { prompt in
                AccountTaskTrashSheet(model: model, prompt: prompt)
            }
            .sheet(item: Binding(get: { model.completionDateEditor }, set: { showing in
                if showing == nil, let editor = model.completionDateEditor { model.cancelCompletionDate(editor) }
            })) { editor in
                AccountCompletionDateSheet(model: model, editor: editor)
            }
            .sheet(item: Binding(get: { model.taskCopyPrompt }, set: { showing in
                if showing == nil, let prompt = model.taskCopyPrompt { model.cancelTaskCopy(prompt) }
            }), onDismiss: { if model.selection != nil { focus = .taskMore } }) { prompt in
                AccountTaskCopySheet(model: model, prompt: prompt)
            }
            .sheet(item: Binding(get: { model.parentPicker }, set: { showing in
                if showing == nil, let picker = model.parentPicker { model.cancelParent(picker) }
            }), onDismiss: {
                if !model.restoreParentRow(), model.selection != nil { focus = .taskMore }
            }) { picker in
                AccountParentSheet(model: model, picker: picker)
            }
            .sheet(item: Binding(get: { model.taskMoveEditor }, set: { showing in
                if showing == nil, let editor = model.taskMoveEditor { model.cancelTaskMove(editor) }
            }), onDismiss: { if model.selection != nil { focus = .taskMove } }) { editor in
                AccountTaskMoveSheet(model: model, editor: editor)
            }
            .sheet(item: Binding(get: { model.propertiesEditor }, set: { showing in
                if showing == nil, let editor = model.propertiesEditor { model.cancelTaskProperties(editor) }
            }), onDismiss: { focus = .taskMore }) { editor in
                AccountTaskPropertiesSheet(model: model, editor: editor)
            }
        }
    }

    private func workspacePanes(_ workspace: AccountWorkspace, _ nav: AccountNavigation,
                                _ layout: AccountLayout, size: CGSize) -> some View {
        let item = model.visibleRows.first { $0.id == nav.selected }?.record
        let separateOverlay = nav.inMatrix || nav.inCalendar
        let hideWorkspace = separateOverlay && writing.immersive != nil
        return HStack(spacing: 0) {
            if writing.immersive == nil { rail(workspace) }
            if hideWorkspace {
                Color.clear
            } else if nav.inMatrix, let matrix = model.matrix {
                AccountMatrixView(model: model, matrix: matrix, navigation: nav, workspace: workspace,
                                  compactHeaders: size.width < 560)
                    .id(workspace.session.uuidString + workspace.state.generation)
            } else if nav.inCalendar, let day = nav.calendarDay {
                let ru = locale.language.languageCode?.identifier == "ru"
                let compact = size.width < 620
                if nav.calendarSidebar && !compact && workspace.state.schema == 3 {
                    let width = min(max(214, nav.sidebarWidth), min(305, size.width - 403))
                    AccountCalendarSidebar(workspace: workspace, selected: day, showFuture: nav.showFuture,
                                           hidden: nav.hiddenCalendars, select: { model.showCalendar(on: $0) },
                                           toggle: model.toggleCalendarList, showCountdowns: nav.showCountdowns,
                                           showCompleted: nav.activityLayers.completed, display: nav.calendarOptions)
                        .padding(.top, 24).frame(width: width)
                    CalendarDivider(width: width) { model.adjustPanels(sidebar: max(214, $0)) }
                        .frame(width: 9).frame(width: 3).zIndex(1)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(ru ? "Изменить ширину панели календаря" : "Resize calendar sidebar")
                        .accessibilityValue(String(Int(width)))
                        .accessibilityAdjustableAction { direction in
                            model.adjustPanels(sidebar: max(214, width + (direction == .increment ? 10 : -10)))
                        }
                }
                AccountWeekView(workspace: workspace, date: day, now: model.localNow(), timeline: nav.timeline,
                                setTimeline: { model.showCalendar(on: day, timeline: $0) },
                                drill: { model.showCalendar(on: $0, timeline: $1) },
                                selected: model.calendarTask?.key ?? model.eventEditor?.value.original?.key,
                                openTask: model.openCalendarTask, showFuture: nav.showFuture,
                                setFuture: { visible in
                                    if model.workspace?.session == workspace.session { model.showCalendarFuture(visible) }
                                }, skipOccurrence: model.skipOccurrence,
                                editOccurrence: { model.openOccurrence($0, date: $1) },
                                newEvent: model.newCalendarEvent, archiveEvent: { model.archiveEvent($0) },
                                showArchive: { model.eventArchive = true },
                                selectedEvent: model.eventEditor?.value.original?.calendarID ?? model.countdownDetail?.id
                                    ?? model.activityDetail?.id ?? model.calendarStepID,
                                showCountdowns: nav.showCountdowns,
                                setCountdowns: { model.showCalendarCountdowns($0, session: workspace.session) },
                                activity: nav.activityLayers,
                                setActivity: { model.setCalendarActivity($0, session: workspace.session) },
                                display: nav.calendarOptions, displaySaveFailed: model.navigationError,
                                setDisplay: { model.setCalendarDisplay($0, session: workspace.session) },
                                zones: nav.timelineZones,
                                setZones: { model.setCalendarZones($0, session: workspace.session) },
                                strikeClosed: nav.listDisplay.strikeClosed,
                                showWeekNumbers: nav.showWeekNumbers, hiddenLists: nav.hiddenCalendars,
                                sidebarVisible: nav.calendarSidebar, compactCalendar: compact,
                                setSidebar: model.setCalendarSidebar, toggleList: model.toggleCalendarList,
                                arrange: nav.arrange, setArrange: model.setArrange,
                                dropTask: { model.arrange($0, on: $1) }, hourOffset: nav.hourOffset,
                                saveOffset: { model.saveCalendarOffset($0, session: workspace.session) }) {
                    model.showCalendar(on: $0)
                }
                .sheet(item: Binding(get: { model.eventEditor }, set: { showing in
                    if showing == nil, let editor = model.eventEditor { model.cancelCalendarEvent(editor) }
                })) { editor in
                    AccountEventPanel(model: model, editor: editor, size: size)
                }
                .sheet(item: $model.countdownDetail) { detail in
                    AccountCountdownPanel(item: detail.item, size: size, now: model.localNow) {
                        model.countdownDetail = nil
                    }
                }
                .sheet(item: $model.activityDetail) { detail in
                    AccountActivityPanel(model: model, detail: detail, size: size)
                }
                .sheet(isPresented: $model.eventArchive) {
                    AccountEventArchive(model: model)
                }
                .alert("Taskovsky", isPresented: Binding(get: { !model.eventArchive && model.arrangeError != nil },
                    set: { if !$0 { model.arrangeError = nil } })) {
                    Button("OK") { model.arrangeError = nil }
                } message: { Text(verbatim: model.arrangeError ?? "") }
            } else if nav.searchQuery != nil {
                if nav.filterID != nil { listSidebar(layout) }
                AccountResultsView(model: model, workspace: workspace, navigation: nav, sidebar: {
                    if layout.compact { sidebarOpen.toggle() }
                    else { model.adjustPanels(toggle: true) }
                })
            } else {
                listPanes(workspace, nav, layout, item, width: size.width)
            }
        }
        .overlay(alignment: .trailing) {
            if separateOverlay {
                if let task = nav.inMatrix ? model.matrixTask : model.calendarTask {
                    detail(task)
                        .frame(width: writing.immersive == task.key ? size.width : min(384, max(1, size.width - AccountLayout.rail)))
                        .background(.background)
                        .overlay(alignment: .leading) { if writing.immersive == nil { Divider() } }
                        .shadow(color: .black.opacity(0.08), radius: 8, x: -3)
                }
            }
        }
        .background(AccountWindow(model: model, session: workspace.session, initial: nav.normalFrame)
            .frame(width: 0, height: 0))
        .accessibilityHidden(sidebarOpen)
        .modifier(AccountSmartSheets(model: model))
        .modifier(AccountFilterPresentation(model: model, size: size))
        .sheet(item: Binding(get: { model.occurrenceEditor }, set: { showing in
            if showing == nil, let editor = model.occurrenceEditor { model.cancelOccurrenceEdit(editor) }
        })) { editor in
            AccountOccurrenceSheet(model: model, editor: editor)
        }
        .sheet(item: Binding(get: { model.matrixEditor }, set: { value in
            if value == nil, let editor = model.matrixEditor { model.cancelQuadrant(editor) }
        })) { editor in
            AccountMatrixEditSheet(model: model, editor: editor,
                                   width: min(510, max(344, size.width - 32)),
                                   height: min(420, max(308, size.height - 70)))
        }
        .modifier(AccountTagPresentation(model: model))
        .modifier(AccountMergePresentation(model: model))
        .modifier(SectionRemovalPresentation(model: model))
        .modifier(AccountTaskTagsPresentation(model: model))
        .sheet(item: Binding(get: { model.defaultsEditor?.source == .inline ? model.defaultsEditor : nil },
            set: { value in
                if value == nil, let editor = model.defaultsEditor, editor.source == .inline { model.closeDefaults(editor) }
            }), onDismiss: captureEditor.restoreFocus) { editor in
            AccountDefaultsSheet(model: model, editor: editor, width: min(560, max(360, size.width - 30)),
                                 height: min(560, max(315, size.height - 70)))
        }
        .sheet(item: Binding(get: { model.archiveEditor }, set: { showing in
            if showing == nil, let editor = model.archiveEditor { model.cancelArchive(editor) }
        })) { editor in
            AccountArchiveSheet(model: model, editor: editor, width: min(440, max(330, size.width - 30)),
                                availableHeight: max(288, size.height - 65))
        }
        .sheet(item: Binding(get: { model.copyEditor }, set: { showing in
            if showing == nil, let editor = model.copyEditor { model.cancelCopy(editor) }
        })) { editor in
            AccountCopySheet(model: model, editor: editor, width: min(550, max(330, size.width - 12)),
                             availableHeight: max(280, size.height - 65))
        }
        .onChange(of: nav.smartView) { _, _ in sidebarOpen = false }
        .onChange(of: nav.inMatrix) { _, _ in sidebarOpen = false }
        .onChange(of: nav.filterID) { _, _ in sidebarOpen = false }
        .onChange(of: nav.tag) { _, _ in sidebarOpen = false }
        .onChange(of: nav.closedView) { _, _ in sidebarOpen = false }
        .onChange(of: nav.project) { _, _ in sidebarOpen = false }
        .sheet(item: Binding(get: { model.listEditor }, set: { showing in
            if showing == nil, let editor = model.listEditor { model.cancelList(editor) }
        })) { editor in
            AccountListSheet(model: model, editor: editor,
                             width: min(editor.inbox ? 380 : 774, max(350, size.width - 36)),
                             height: min(editor.inbox ? 198 : (editor.source == nil ? 460 : 552),
                                         max(300, size.height - 65)))
        }
    }

    @ViewBuilder private func listSidebar(_ layout: AccountLayout) -> some View {
        if layout.sidebar > 0 {
            AccountSidebar(model: model, requestRemoval: confirmRemoval, close: {}).padding(.top, 20).frame(width: layout.sidebar)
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
    }

    @ViewBuilder private func detailDivider(_ layout: AccountLayout) -> some View {
        if layout.docked {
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
        } else {
            Color(nsColor: .separatorColor).frame(width: 1)
        }
    }

    @ViewBuilder private func listPanes(_ workspace: AccountWorkspace, _ nav: AccountNavigation,
                                        _ layout: AccountLayout, _ item: AccountRecord?, width: CGFloat) -> some View {
        let inline = model.allowsInlineCapture
        let page = writing.immersive != nil
        if !page { listSidebar(layout) }
        // A transparent native scroll view still exposes its rows to VoiceOver.
        // Keep the overlay (and its NSTextView) mounted, replacing only the list.
        ZStack(alignment: .leading) {
            if page {
                Color.clear
            } else {
                taskArea(workspace, nav, layout, inline: inline)
                    .frame(width: layout.docked ? layout.area - layout.detail : layout.area)
            }
        }
            .frame(width: page ? width : layout.area, alignment: .leading)
            .overlay(alignment: .trailing) {
                if layout.docked || (!presentation.hidden && item != nil && model.relativeDraft == nil && model.selectionGroup == nil) {
                    detail(item, listHeader: inline)
                        .frame(width: page ? width : layout.detail)
                        .background(.background)
                        .disabled(model.relativeDraft != nil)
                        .accessibilityElement(children: .contain)
                        .overlay(alignment: .leading) {
                            if !page { detailDivider(layout) }
                        }
                }
            }
            // The list and detail headers supply their own top inset. Leave the rail,
            // sidebar and alert banners in the window's normal safe area.
            .ignoresSafeArea(.container, edges: inline ? .top : [])
            // Drag and hit testing measure from the list's leading edge, excluding the sidebar and rail.
            .coordinateSpace(name: "AccountChecklistDrop")
            .background {
                if model.checklistDrop.drag != nil || model.branchDrop.drag != nil {
                    CompactSidebarEscapeInput { model.cancelTaskDrag() }.frame(width: 0, height: 0)
                }
            }
    }

    private func compactSidebar(height: Double) -> some View {
        let routes = model.smartSections
        let hidden = model.workspace.map { !model.visibleInSidebar($0.inbox) } ?? false
        let tagCount = model.navigation?.tagsExpanded == true ? model.lists?.tags.count ?? 0 : 0
        let hint = model.navigation?.tagsExpanded == true && tagCount == 0 ? 90 : 0
        let tags = model.workspace?.state.schema == 3 ? 32 + 37 * tagCount + hint : 0
        let filterCount = model.savedFilters.count
        let filters = model.workspace?.state.schema == 3 ? 32 + (model.navigation?.filtersFolded == true ? 0 : max(56, 37 * filterCount)) : 0
        let contentHeight = AccountLayout.sidebarContentHeight(model.lists, smartCount: routes.top.count + routes.bottom.count)
            - (hidden ? 36 : 0) + Double(tags + filters)
        return ZStack(alignment: .topLeading) {
            Color.clear.contentShape(Rectangle()).onTapGesture { sidebarOpen = false }
            AccountSidebar(model: model, compact: true, requestRemoval: confirmRemoval) { sidebarOpen = false }
                .padding(.top, 4).padding(.bottom, 10)
                .frame(width: 244, height: min(contentHeight, 660, max(0, height - 72)))
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.1)))
                .shadow(color: .black.opacity(0.14), radius: 10, y: 3)
                .offset(x: AccountLayout.rail + 14, y: 60)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var startup: some View {
        HStack(spacing: 0) {
            rail(nil).disabled(true)
            Text("Opening workspace…")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("WorkspaceLoading")
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private func rail(_ workspace: AccountWorkspace?) -> some View {
        VStack(spacing: 0) {
            Menu {
                if let workspace {
                    Text(workspace.email)
                    Text(workspace.profile.origin.value)
                    Divider()
                    AccountActions(prompt: $prompt, model: model, workspace: workspace)
                }
            } label: {
                Image(systemName: "person.crop.circle").resizable().scaledToFit().frame(width: 32, height: 32)
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("Account").frame(height: 64)
            .accessibilityValue(workspace?.email ?? "")
            .help(workspace?.email ?? "Account")
            .disabled(model.operation != nil || model.adding)
            let matrix = model.navigation?.inMatrix == true
            let calendar = model.navigation?.inCalendar == true
            let search = model.navigation?.searchQuery != nil && model.navigation?.filterID == nil
            railButton("Tasks", icon: "checkmark.square", selected: workspace != nil && !calendar && !matrix && !search) {
                if let project = model.inboxNavigationTarget { model.navigate(to: project) }
            }
            railButton("Calendar", icon: "calendar", selected: calendar) { model.showCalendar() }
            if let workspace, let rules = PersonalMatrixRules(workspace) {
                let ru = locale.language.languageCode?.identifier == "ru"
                railButton(ru ? "Матрица Эйзенхауэра" : "Eisenhower Matrix", icon: "square.grid.2x2.fill", selected: matrix) {
                    model.showMatrix()
                }
                .focusable(true, interactions: .edit)
                .onKeyPress(keys: [.space, .return]) { _ in
                    Task { @MainActor in
                        if model.workspace?.session == workspace.session { model.showMatrix() }
                    }
                    return .handled
                }
                .contextMenu {
                    Menu(ru ? "Наборы правил" : "Rule presets") {
                        Button(ru ? "Простые правила" : "Simple rules") { model.showMatrix(preset: .simple) }
                            .accessibilityIdentifier("MatrixSimple")
                        Button(ru ? "Сложные правила" : "Complex rules") { model.showMatrix(preset: .complex) }
                            .accessibilityIdentifier("MatrixComplex")
                    }.disabled(!rules.canEdit(in: workspace) || !model.canChangeMatrix)
                }
            }
            if workspace == nil || workspace?.state.schema == 3 {
                railButton("Search", icon: "magnifyingglass", selected: search) { model.present(.search) }
            }
            Spacer()
            if model.syncing {
                ProgressView().controlSize(.small).frame(height: 48)
                    .accessibilityLabel(model.railStatus).help(model.railStatus)
            }
            else {
                Button { model.syncNow() } label: { Image(systemName: "arrow.clockwise").frame(width: 36, height: 48) }
                    .buttonStyle(.plain).disabled(model.operation != nil || model.needsPassword)
                    .help(model.railStatus.isEmpty ? "Sync now" : "Sync now · " + model.railStatus)
                    .accessibilityLabel("Sync now").accessibilityValue(model.railStatus)
            }
        }.frame(width: AccountLayout.rail).background(Color.primary.opacity(0.045))
    }

    private func railButton(_ title: String, icon: String, selected: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title2)
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .frame(width: 36, height: 36)
                .background(selected ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                .frame(height: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(title).help(title)
        .accessibilityIdentifier("AccountRail-" + title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityRemoveTraits(selected ? [] : .isSelected)
        // AppKit can otherwise keep the first button's selected state after
        // navigating by a command, even when its visual highlight is gone.
        .id(selected)
        .disabled(model.operation != nil || model.adding)
    }

    private func taskArea(_ workspace: AccountWorkspace, _ nav: AccountNavigation, _ layout: AccountLayout, inline: Bool) -> some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        let tagName = nav.tag.flatMap { id in model.lists?.tags.first { $0.key.id == id }?.tagName }
        let title = tagName ?? nav.smartView?.title(russian: ru) ?? nav.closedView?.title(russian: ru)
            ?? (nav.project == workspace.inbox && ru ? "Входящие" : model.lists?.entries.first { $0.id == nav.project }?.name)
            ?? "Inbox"
        // A 400 pt window leaves 40 pt of the list beside the detail overlay.
        // Keep the 6 pt row inset and the entire 20 pt drag grip in that strip.
        let leading: CGFloat = inline && layout.sidebar == 0 ? (layout.compact ? 14 : 28) : 16
        return VStack(alignment: .leading, spacing: inline ? 8 : 12) {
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
                if workspace.state.schema == 3 {
                    let orderDraft = model.viewOrder()
                    if let orderDraft {
                        AccountListOrderMenu(order: orderDraft) { model.chooseViewOrder(orderDraft, $0) }
                            .disabled(!model.canChangeLists)
                    }
                    Menu {
                        if nav.isProject, let source = model.lists?.projectsByID[nav.project],
                           !source.isInbox || workspace.supportsListPresentation,
                           let entry = model.lists?.entries.first(where: { $0.id == nav.project }), !entry.archived {
                            AccountLayoutChoices(layout: entry.layout, notes: entry.kind == .note, ru: ru) {
                                model.chooseLayout($0, for: source)
                            }
                            .disabled(editingBoard)
                            Divider()
                        }
                        if model.currentBoard != nil {
                            Button(ru ? "Параметры просмотра…" : "View Options…") { model.editBoardOptions() }
                                .accessibilityIdentifier("ListViewSettings").disabled(!model.canChangeLists)
                        } else if nav.route != nil || orderDraft != nil {
                            Button(ru ? "Настройки вида…" : "View Options…") { model.editViewOrder() }
                                .accessibilityIdentifier("ListViewSettings").disabled(orderDraft == nil)
                        }
                        if nav.closedView == nil {
                            if nav.isProject, let order = model.lists?.orders[nav.project] {
                                if order.supportsSections, order.group == .section {
                                    Button(ru ? "Добавить раздел" : "Add Section") { model.editSection(order) }
                                        .accessibilityIdentifier("ListAddSection")
                                }
                                Divider()
                            }
                            Button(nav.showsCompleted ? (ru ? "Скрыть выполненные" : "Hide Completed")
                                                      : (ru ? "Показать выполненные" : "Show Completed")) {
                                model.changeCompletedView(.toggleVisibility)
                            }
                        }
                        Button(nav.showsDetails ? (ru ? "Скрыть детали" : "Hide Details")
                                                : (ru ? "Показать детали" : "Show Details"),
                               action: model.toggleListDetails)
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 26, height: 24).contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .disabled(!model.canChangeLists)
                    .focused($focus, equals: .listMore)
                    .accessibilityLabel(ru ? "Ещё" : "More").accessibilityIdentifier("ListMore")
                }
            }
            .padding(.bottom, inline ? 4 : 0)
            if let group = model.selectionGroup, !layout.docked {
                AccountBatchPanel(model: model, count: group.keys.count, compact: true)
                    .padding(.horizontal, 8).frame(minHeight: 39)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
            } else if inline {
                HStack(spacing: 8) {
                    Button { model.add() } label: { Image(systemName: "plus").frame(width: 22) }
                        .buttonStyle(.plain).disabled(model.capture.title.isEmpty)
                        .accessibilityLabel(AccountCaptureField.addLabel(
                            note: model.inlineCaptureDestination?.isNoteList == true, russian: ru))
                    AccountCaptureField(model: model, editor: captureEditor)
                        .focused($focus, equals: .title)
                        .onChange(of: model.sectionCapture?.id) { _, id in if id != nil { captureEditor.focusTitle() } }
                    if workspace.state.schema == 3 {
                        CaptureDateButton(editor: captureEditor, day: model.smartCaptureDay ?? workspace.captureDay(model.capture, today: CaptureMoment(now: model.localNow()).today),
                                          firstWeekday: workspace.firstWeekday)
                        AccountQuickOptions(model: model, workspace: workspace, editor: captureEditor)
                    }
                }
                .padding(.horizontal, 8).frame(minHeight: 38)
                .background(focus == .title ? Color(nsColor: .textBackgroundColor) : Color.primary.opacity(0.05),
                            in: RoundedRectangle(cornerRadius: 6))
                .overlay {
                    if focus == .title {
                        RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor).allowsHitTesting(false)
                    }
                }
                .padding(.horizontal, 4)
                .overlay(alignment: .topLeading) {
                    if let menu = captureEditor.menu {
                        GeometryReader { proxy in
                            let width = min(292, proxy.size.width)
                            AccountCaptureSuggestions(menu: menu, selected: captureEditor.selected,
                                priority: model.capture.effectivePriority ?? workspace.defaultPriority,
                                choose: captureEditor.accept)
                                .frame(width: width)
                                .offset(x: min(max(0, captureEditor.anchor), proxy.size.width - width), y: 42)
                        }
                    }
                }
                .zIndex(1)
                .disabled(workspace.state.paused || model.adding || model.operation == .upgrading)
            }
            if let editor = model.sectionEditor, !editor.draft.isBoardRename, !editor.draft.isTimeline,
               nav.isProject, editor.draft.order.project.key.id == nav.project {
                AccountSectionNameField(model: model, editor: editor) { focus = .listMore }
                    .id(editor.id)
            }
            if nav.isProject, let timeline = model.lists?.timelines[nav.project] {
                AccountProjectTimeline(model: model, workspace: workspace, navigation: nav, timeline: timeline) { presentation.show() }
                    .id([workspace.session.uuidString, workspace.state.generation, nav.project])
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if nav.isProject, let board = model.lists?.boards[nav.project] {
                AccountBoard(model: model, workspace: workspace, board: board.showingCompleted(nav.showsCompleted)) { presentation.show() }
                    .id([workspace.session.uuidString, workspace.state.generation, nav.project])
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let covered = !layout.docked && !presentation.hidden && model.selection != nil && model.relativeDraft == nil && model.selectionGroup == nil
                AccountTaskList(model: model, workspace: workspace, navigation: nav,
                                overlayEdge: covered ? layout.area - layout.detail : nil) { presentation.show() }
                    .id([nav.project, nav.closedView?.rawValue ?? "", nav.smartView?.rawValue ?? "", nav.tag ?? ""]).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if model.selection == nil || (!layout.docked && (presentation.hidden || model.selectionGroup != nil)) {
                AccountTaskNotice(model: model)
            }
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
                    Text(model.relativeDraft?.error ?? model.displayStatus(russian: ru)).lineLimit(3)
                        .foregroundStyle(model.relativeDraft?.error == nil ? Color.primary : Color.red)
                        .accessibilityIdentifier("SyncStatus")
                    Spacer()
                    actionButton(.check, action: model.check) { Text(ru ? "Проверить подключение" : "Check connection") }
                        .disabled(model.operation != nil || model.syncing)
                }
            }.font(.callout)
        }
        .onPreferenceChange(BoardEditing.self) { editingBoard = $0 }
        .padding(.leading, leading)
        .padding(.trailing, inline ? 14 : 21).padding(.top, inline ? 22 : 32).padding(.bottom, 19)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func detail(_ item: AccountRecord?, listHeader: Bool = false) -> some View {
        let page = writing.immersive != nil && writing.immersive == item?.key
        return VStack(alignment: .leading, spacing: 14) {
            if let group = model.selectionGroup {
                AccountBatchPanel(model: model, count: group.keys.count)
                AccountTaskNotice(model: model)
            } else if let item, case .shared = item.key.scope {
                let ru = locale.language.languageCode?.identifier == "ru"
                let list = model.visibleRows.first { $0.record.key == item.key }?.joinedList
                HStack {
                    Label(list ?? "", systemImage: "person.2").lineLimit(1)
                    Spacer()
                    Button { model.selection = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(.plain).accessibilityLabel(ru ? "Закрыть" : "Close detail")
                        .accessibilityIdentifier("CloseSharedTask")
                }
                Text(ru ? "Только чтение" : "Read only").font(.caption).foregroundStyle(.secondary)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(verbatim: item.title ?? "").font(.title2.bold()).textSelection(.enabled)
                            .accessibilityIdentifier("SharedTaskTitle")
                        Text(verbatim: item.content ?? "").textSelection(.enabled)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.id(item.key)
            } else if let item {
                let ru = locale.language.languageCode?.identifier == "ru"
                if !page {
                    HStack(spacing: 8) {
                        if model.canComplete(item) {
                            AccountCompletionButton(model: model, item: item, identifier: "DetailComplete", square: listHeader)
                        }
                        if model.detailDraft != nil {
                            Button("Cancel") { model.cancelDetail(); focus = .taskTitle }
                                .disabled(model.savingDetail)
                            Button("Save") { model.saveDetail() }
                                .keyboardShortcut(.return, modifiers: .command)
                                .disabled(model.savingDetail)
                        } else if let owner = model.workspace, let skip = PersonalOccurrenceSkip(item, in: owner) {
                            let clock = AccountClock(zone: .current)
                            let date = item.schedule(clock: clock)?.listCaption(today: clock.local(model.localNow()).day, russian: ru)
                            Menu {
                                Button(ru ? "Изменить дату" : "Edit date") { model.openOccurrence(skip, date: true) }
                                    .accessibilityIdentifier("OccurrenceDate")
                                Button(ru ? "Изменить задачу" : "Edit task") { model.openOccurrence(skip, date: false) }
                                    .accessibilityIdentifier("OccurrenceTaskFields")
                                Divider()
                                Button(ru ? "Пропустить повтор" : "Skip this recurrence") { model.skipOccurrence(skip) }
                                    .accessibilityIdentifier("SkipOccurrence")
                            } label: {
                                Label(date ?? (ru ? "Дата" : "Date"), systemImage: "calendar")
                                    .lineLimit(1)
                            }
                            .menuStyle(.borderlessButton).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("DetailDate")
                            .disabled(!model.canChangeLists || model.savingDetail || model.hasTaskDraft)
                        } else if item.schema == 3 && model.workspace?.canEditTitle(item) == true {
                            AccountTaskDateButton(model: model, item: item).id(item.key)
                        } else if item.schema == 3 {
                            let clock = AccountClock(zone: .current)
                            let caption = item.schedule(clock: clock)?.listCaption(today: clock.local(model.localNow()).day, russian: ru)
                            Text(caption ?? (ru ? "Дата не задана" : "No date set"))
                                .foregroundStyle(.secondary).lineLimit(1).accessibilityElement(children: .ignore)
                                .accessibilityLabel(caption ?? (ru ? "Дата не задана" : "No date set"))
                                .accessibilityAddTraits(.isStaticText).accessibilityIdentifier("DetailDate")
                        }
                        Spacer(minLength: 0)
                        if model.workspace?.canToggleCompletion(item) == true {
                            AccountChecklistSwitch(model: model, task: item)
                                .focused($focus, equals: .taskChecklist)
                            AccountTaskPriority(model: model, item: item).id(item.key)
                        }
                        Button { model.selection = nil } label: { Image(systemName: "xmark") }
                            .buttonStyle(.plain).accessibilityLabel("Close detail")
                    }
                    .accessibilityElement(children: .contain)
                    .padding(.bottom, item.visibleProgress == nil ? 0 : 6)
                    .overlay(alignment: .bottomLeading) {
                        if let progress = item.visibleProgress {
                            ProgressView(value: Double(progress), total: 100).progressViewStyle(.linear)
                                .accessibilityLabel(ru ? "Прогресс" : "Progress")
                                .accessibilityValue(String(progress) + "%").accessibilityIdentifier("SavedTaskProgress")
                                .controlSize(.small).frame(height: 4).offset(y: 4)
                        }
                    }
                    .padding(.bottom, listHeader ? 12 : 0)
                    .overlay(alignment: .bottom) {
                        if listHeader { Divider().padding(.horizontal, -20) }
                    }
                    .padding(.bottom, listHeader ? 6 : 0)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !page, let parent = model.workspace?.parent(of: item), !item.isTrashed {
                            Button { model.openParent(of: item) } label: {
                                Label(parent.title ?? "", systemImage: "arrow.turn.up.left")
                                    .font(.callout).lineLimit(1).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).foregroundStyle(Color.accentColor)
                            .focusable(true, interactions: .edit)
                            .onKeyPress(keys: [.space, .return]) { _ in model.openParent(of: item); return .handled }
                            .accessibilityIdentifier("DetailParent").help(parent.title ?? "")
                            .contextMenu {
                                if model.workspace?.canToggleCompletion(item) == true {
                                    Button(ru ? "Изменить…" : "Edit…") { model.chooseParent(item) }
                                    Button(ru ? "Отменить связь с родительской задачей" : "Unlink Parent Task") {
                                        model.chooseParent(item, unlink: true)
                                    }
                                }
                            }
                        }
                        if !page, let occurrence = item.occurrence {
                            Label(occurrence.summary(ru: ru), systemImage: "repeat")
                                .font(.callout).foregroundStyle(.secondary).accessibilityIdentifier("RepeatSummary")
                        }
                        let showsChecklist = PersonalChecklist(item)?.isVisible == true
                        if model.workspace?.canEditTitle(item) == true {
                            let titleLabel = item.titleFieldLabel(ru: ru)
                            TextField(titleLabel, text: Binding(get: {
                                model.detailDraft?.text.title ?? item.title ?? ""
                            }, set: { model.changeTitle($0, of: item) }), axis: .vertical)
                                .textFieldStyle(.plain).font(.system(size: 19, weight: .semibold))
                                .frame(minHeight: 32, alignment: .topLeading)
                                .focused($focus, equals: .taskTitle)
                                .accessibilityLabel(titleLabel).accessibilityIdentifier("AccountTaskTitle")
                                .disabled(model.operation != nil || model.adding)
                                .onSubmit { model.saveDetail() }
                                .id(item.key)
                            if let issue = model.detailDraft?.error {
                                Text(issue).foregroundStyle(.red).font(.callout)
                                    .accessibilityIdentifier("AccountTaskTitleError")
                            }
                        } else {
                            Text(verbatim: item.title ?? "").font(.title2.bold()).textSelection(.enabled)
                        }
                        if let failure = model.checklistFailure, model.checklistWarning == nil {
                            Text(failure).foregroundStyle(.red).font(.callout).fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("ChecklistSwitchError")
                        }
                        if !page && showsChecklist {
                            AccountChecklistView(model: model, task: item).id(item.key.id + "-checklist")
                        }
                        if model.workspace?.canEditTitle(item) == true && item.supportsWriting {
                            if model.detailDraft?.introducesStructure == true {
                                Text("This Markdown will be read-only after saving.").font(.callout).foregroundStyle(.secondary)
                            }
                            let description = model.detailDraft?.text.content ?? item.content ?? ""
                            AccountDescriptionField(model: model, item: item, text: description, writing: writing)
                                .id(item.key).focused($focus, equals: .taskBody)
                                .onDisappear { writing.close(item.key) }
                                .frame(height: page ? max(100, writingHeight - 48) :
                                    min(showsChecklist ? 100 : 260, max(80, writingHeight - 48)))
                                .overlay(alignment: .topLeading) {
                                    if description.isEmpty {
                                        Text(locale.language.languageCode?.identifier == "ru" ? "Описание" : "Description")
                                            .foregroundStyle(.secondary).padding(.top, 4).allowsHitTesting(false)
                                    }
                                }
                                .disabled(model.operation != nil || model.adding)
                        } else if item.supportsWriting && item.content?.contains("/webapp/#p/") == true {
                            AccountDescriptionField(model: model, item: item, text: item.content ?? "", writing: writing, readOnly: true)
                                .frame(minHeight: 140, idealHeight: 260).id(item.key)
                        } else {
                            if item.schema == 3 && !item.supportsWriting {
                                Label("Read-only Markdown", systemImage: "lock")
                                    .font(.callout).foregroundStyle(.secondary)
                                    .accessibilityIdentifier("ProtectedDescription")
                            }
                            Text(verbatim: item.content ?? "").textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { writingHeight = $0 }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("AccountChecklistDrop")) } action: {
                    model.checklistDrop.viewport = $0
                }
                .onChange(of: model.lastConversion?.id) { _, _ in
                    guard let change = model.lastConversion, change.task.key == item.key, !change.toChecklist else { return }
                    focus = item.supportsWriting ? .taskBody : .taskChecklist
                }
                if writing.visible == item.key, item.supportsWriting, model.workspace?.canEditTitle(item) == true {
                    AccountFormatBar(writing: writing, key: item.key, ru: ru)
                        .disabled(!page && (model.operation != nil || model.adding || model.detailDraft?.introducesStructure == true))
                }
                if !page { AccountTaskNotice(model: model) }
                if !page, item.schema == 3, let list = model.lists?.entries.first(where: { $0.id == item.projectID }) {
                    Divider()
                    HStack {
                        if model.workspace?.canRestoreTrash(item) == true {
                            AccountTrashActions(model: model, task: item, sourceName: list.name)
                                .id(item.key)
                        } else if model.workspace?.canEditTitle(item) == true {
                            AccountTaskMenu(model: model, task: item, destination: list.name)
                                .frame(height: 24).focused($focus, equals: .taskMove)
                            Spacer(minLength: 4)
                            if item.supportsWriting {
                                AccountFormatButton(writing: writing, key: item.key, ru: ru)
                                    .disabled(model.operation != nil || model.adding)
                            }
                            AccountTaskMenu(model: model, task: item).frame(width: 26, height: 24)
                                .focused($focus, equals: .taskMore)
                        } else {
                            Label(list.name, systemImage: "list.bullet").lineLimit(1).foregroundStyle(.secondary)
                                .accessibilityElement(children: .ignore).accessibilityLabel(list.name)
                                .accessibilityAddTraits(.isStaticText).accessibilityIdentifier("DetailProject")
                        }
                    }
                    .accessibilityElement(children: .contain)
                }
            }
        }
        .padding(20)
        .padding(.top, page && listHeader ? 20 : 0)
        .frame(maxWidth: page ? 586 : .infinity, maxHeight: .infinity, alignment: .topLeading)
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
    case removeFolder(AccountFolderRemoval)

    var id: UUID {
        switch self {
        case .leave(let id, _), .upgrade(let id, _): return id
        case .removeFolder(let request): return request.id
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
                case .removeFolder(let request):
                    return Alert(title: Text("Delete folder"),
                                 message: Text("Move its lists to Ungrouped and delete this folder?"),
                                 primaryButton: .destructive(Text("Delete")) { model.removeFolder(request) },
                                 secondaryButton: .cancel())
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
                    Button("Sync now") { model.syncNow() }.disabled(model.syncing || model.operation != nil || model.needsPassword)
                    Text(model.status)
                    if workspace.state.schema == 3 {
                        Button(AccountComposer.russian ? "Параметры новых задач…" : "Task defaults…") {
                            model.openDefaults(from: .settings)
                        }.disabled(!model.canChangeLists).accessibilityIdentifier("TaskDefaults")
                    }
                    if workspace.state.schema == 3 && model.taskAlarms.supportsNotifications {
                        AccountTaskNotificationSettings(delivery: model.taskAlarms)
                    }
                    ConnectionButton(model: model)
                    AccountActions(prompt: $prompt, model: model, workspace: workspace)
                        .disabled(model.operation != nil || model.adding || model.editingLists)
                } else {
                    Text("Sign in from the Taskovsky window.")
                }
            }
            if let workspace = model.workspace, workspace.state.schema == 3 {
                AccountDisplaySettings(model: model, session: workspace.session)
                AccountSmartSettings(model: model)
                AccountCalendarSettings(model: model, workspace: workspace)
            }
        }.formStyle(.grouped).frame(minWidth: 400, minHeight: 320)
            .sheet(item: Binding(get: { model.defaultsEditor?.source == .settings ? model.defaultsEditor : nil },
                set: { value in
                    if value == nil, let editor = model.defaultsEditor, editor.source == .settings { model.closeDefaults(editor) }
                })) { editor in
                    AccountDefaultsSheet(model: model, editor: editor, width: 520, height: 510)
                }
            .modifier(AccountPrompts(prompt: $prompt, model: model))
    }
}
