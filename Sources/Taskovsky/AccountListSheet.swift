import AppKit
import SwiftUI
import TaskovskyCore
import TaskovskySync

@MainActor @Observable final class AccountFolderEditor: Identifiable {
    var draft = PersonalFolderDraft() {
        didSet {
            // Moving first responder can write the same text back through the binding.
            if draft != oldValue { failure = nil }
        }
    }
    var failure: String?
}

extension PersonalFolderDraft.Issue {
    var message: String {
        switch self {
        case .empty: "Folder name is empty."
        case .tooLong: "Shorten the folder name to 64 characters or fewer."
        case .invalidIcon: "Choose an icon from the list."
        }
    }
}

@MainActor @Observable final class AccountListEditor: Identifiable {
    let id = UUID()
    let session: UUID
    let generation: String
    let source: AccountRecord?
    var inbox: Bool { source?.isInbox == true }
    var heading: String { inbox ? "Edit Inbox" : (source == nil ? "Add List" : "Edit List") }
    var folderEditor: AccountFolderEditor?
    var confirmation: AccountArchiveEditor?
    var explainNotes = false
    var hasChild: Bool { folderEditor != nil || confirmation != nil || explainNotes }
    var touched = false
    var failure: String?
    var draft: PersonalListDraft {
        didSet {
            let changed = !draft.name.utf8.elementsEqual(oldValue.name.utf8)
            if changed { touched = true }
            if changed || draft != oldValue { failure = nil }
        }
    }

    init(workspace: AccountWorkspace, folder: String?, source: AccountRecord? = nil) {
        session = workspace.session
        generation = workspace.state.generation
        self.source = source
        draft = source.map(PersonalListDraft.init(editing:)) ?? PersonalListDraft(folder: folder)
    }

    func showError(_ error: Error) {
        switch error {
        case PersonalListChange.Issue.hasTasks:
            failure = "Move or permanently delete every task in this list, including History and Trash."
        case PersonalListChange.Issue.hasSections:
            failure = "Remove the remaining sections from this list before deleting it."
        case PersonalListChange.Issue.tooManyViews:
            failure = "There are too many saved views to delete this list in one change."
        case ReplicaError.staleRecord, ReplicaError.staleRequest:
            failure = "This list changed. Reopen it to edit its latest version."
        case let issue as PersonalListDraft.Issue: failure = issue.message
        default: failure = MacAccount.describe(error)
        }
    }

    func belongs(to workspace: AccountWorkspace) -> Bool {
        workspace.session == session && workspace.state.generation == generation && workspace.state.schema == 3
    }
}

extension PersonalListDraft.Kind {
    var label: String {
        switch self { case .task: "Task List"; case .note: "Note List"; case .mixed: "Tasks and Notes" }
    }
}

extension PersonalListDraft.Layout {
    var label: String {
        switch self { case .list: "List"; case .board: "Kanban"; case .timeline: "Timeline" }
    }
}

extension PersonalListDraft.Issue {
    var message: String {
        switch self {
        case .empty: "The list name can’t be empty."
        case .tooLong: "Shorten the name to fit the remaining space."
        case .invalidIcon: "Choose an icon from the list."
        case .leadingHash: "The list name can’t begin with #."
        case .punctuation: "Remove line breaks and any of these characters  \\ / \" : * ? > < |"
        case .duplicate: "This list name already exists."
        case .missingFolder: "That folder is no longer available. Choose another folder."
        case .invalidOrder: "Enter a whole number for list order."
        case .invalidLayout: "Choose List or Kanban for notes."
        case .invalidColor: "Choose a different color."
        }
    }
}

struct AccountListSheet: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountListEditor
    let width: Double
    let height: Double
    private enum Field: Hashable {
        case icon, name, color, view, folder, order, kind, smart, pin, archive, delete, cancel, add
        case folderName, folderIcon, folderCancel, folderSave
    }
    private enum FolderChoice: Hashable { case existing(String?), create }
    private var folderChoice: Binding<FolderChoice> {
        Binding(get: { .existing(editor.draft.folder) }, set: { choice in
            switch choice {
            case let .existing(id): editor.draft.folder = id
            case .create: model.newFolder(in: editor)
            }
        })
    }
    private var covered: Bool { showingIcons || editor.hasChild }
    @FocusState private var focus: Field?
    @State private var showingIcons = false

    private var issue: PersonalListDraft.Issue? { model.lists?.catalog.issue(editor.draft, editing: editor.source) }
    private var blocked: Bool { model.workspace?.state.paused != false }
    private var tint: Color { editor.draft.color.map { Color(hex: $0) } ?? .secondary }
    private var message: String? {
        if blocked { return "Update Taskovsky before saving a list." }
        if let failure = editor.failure { return failure }
        if issue == .empty && !editor.touched { return nil }
        return issue?.message
    }

    var body: some View {
        let preview = !editor.inbox && width >= 702
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(editor.heading).font(.title2.weight(.semibold)).padding(.bottom, 16)
                if !editor.inbox {
                    HStack(spacing: 6) {
                        iconButton(folder: false)
                        TextField("Name", text: $editor.draft.name)
                            .focused($focus, equals: .name).textFieldStyle(.roundedBorder).controlSize(.large)
                            .accessibilityLabel("List name").accessibilityIdentifier("ListName")
                            .onSubmit { if !covered { model.saveList(editor) } }
                    }
                }
                if let message {
                    Text(message).foregroundStyle(.red).font(.callout).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 5).accessibilityIdentifier("ListError")
                }
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 15) {
                            swatches.id(Field.color)
                            if !editor.inbox {
                                layouts.id(Field.view)
                                choices
                                if editor.source != nil {
                                    HStack(spacing: 18) {
                                        Toggle("Pin list", isOn: $editor.draft.pinned)
                                            .focusable(true, interactions: .edit)
                                            .focused($focus, equals: .pin).id(Field.pin)
                                            .onKeyPress(.space) { editor.draft.pinned.toggle(); return .handled }
                                        Toggle("Archived", isOn: $editor.draft.archived)
                                            .focusable(true, interactions: .edit)
                                            .focused($focus, equals: .archive).id(Field.archive)
                                            .onKeyPress(.space) { editor.draft.archived.toggle(); return .handled }
                                    }
                                    .toggleStyle(.checkbox)
                                }
                            }
                        }.padding(.vertical, 16).padding(.horizontal, 4)
                    }
                    .onChange(of: focus) { _, field in
                        // Keep adjacent controls visible. AppKit otherwise
                        // skips clipped controls when resolving the next Tab.
                        if let field { reader.scrollTo(field, anchor: .center) }
                    }
                }
                HStack(spacing: 12) {
                    if editor.source != nil && !editor.inbox {
                        Button("Delete list", role: .destructive) { model.requestDeletion(editor) }
                            .accessibilityIdentifier("Delete")
                            .focusable(true, interactions: .edit).focused($focus, equals: .delete)
                            .onKeyPress(keys: [.space, .return]) { _ in
                                model.requestDeletion(editor)
                                return .handled
                            }
                            .disabled(blocked || model.operation != nil)
                    }
                    if model.operation == .creatingList { ProgressView().controlSize(.small) }
                    Spacer()
                    Button("Cancel") { model.cancelList(editor) }.keyboardShortcut(covered ? nil : .cancelAction)
                        .focusable(true, interactions: .edit).focused($focus, equals: .cancel)
                        .onKeyPress(keys: [.space, .return]) { _ in
                            model.cancelList(editor)
                            return .handled
                        }
                    Button(editor.source == nil ? "Add" : "Save") { model.saveList(editor) }
                        .keyboardShortcut(covered ? nil : .defaultAction)
                        .focusable(true, interactions: .edit).focused($focus, equals: .add)
                        .onKeyPress(.space) { model.saveList(editor); return .handled }
                        .disabled(issue != nil || blocked || model.operation != nil)
                }.padding(.top, 8)
            }
            .padding(width < 390 ? 16 : 24)
            .frame(width: preview ? 406 : width)
            .disabled(model.operation == .creatingList)
            if preview {
                ListEditorPreview(name: editor.draft.name,
                                  symbol: editor.draft.emoji.isEmpty ? "list.bullet" : editor.draft.emoji, tint: tint,
                                  mode: TaskListViewMode(rawValue: editor.draft.layout.rawValue) ?? .list,
                                  kind: editor.draft.kind == .note ? .note : .task, fillHeight: true)
            }
        }
        .frame(width: width, height: height)
        .disabled(covered)
        .accessibilityHidden(covered)
        .overlay {
            if let folder = editor.folderEditor {
                folderPanel(folder).disabled(showingIcons).accessibilityHidden(showingIcons)
            }
        }
        .overlay(alignment: .topLeading) { if showingIcons { iconPanel } }
        .onAppear { focus = editor.inbox ? .color : .name }
        .sheet(item: $editor.confirmation) { prompt in
            AccountArchiveSheet(model: model, editor: prompt, width: min(440, width), availableHeight: height)
                .onDisappear { focus = prompt.deleting ? .delete : .add }
        }
        .alert("Note List", isPresented: $editor.explainNotes) {
            Button("Cancel", role: .cancel) {}
            Button("OK") {
                editor.explainNotes = false
                model.saveList(editor)
            }
        } message: {
            Text("Existing tasks will stay tasks. New items in this list will be notes.")
        }
        .onChange(of: editor.folderEditor?.id) { _, id in
            if id == nil { focus = .folder }
        }
        .onChange(of: showingIcons) { _, open in
            if !open { focus = editor.folderEditor == nil ? .name : .folderName }
        }
        .onExitCommand {
            if showingIcons { showingIcons = false }
            else if editor.folderEditor != nil { model.cancelFolder(in: editor) }
            else { model.cancelList(editor) }
        }
        .interactiveDismissDisabled(covered || model.operation == .creatingList)
    }

    private func folderPanel(_ folder: AccountFolderEditor) -> some View {
        @Bindable var folder = folder
        func save() {
            model.createFolder(in: editor)
            if folder.failure != nil { focus = .folderName }
        }
        return ZStack {
            Color.black.opacity(0.18).contentShape(Rectangle())
            VStack(alignment: .leading, spacing: 14) {
                Text("New Folder").font(.title2.weight(.semibold))
                HStack(spacing: 6) {
                    iconButton(folder: true)
                    TextField("Name", text: $folder.draft.name)
                        .focused($focus, equals: .folderName).textFieldStyle(.roundedBorder).controlSize(.large)
                        .accessibilityLabel("Folder name").accessibilityIdentifier("FolderName")
                        .onSubmit { if !showingIcons { save() } }
                }
                if let failure = blocked ? "Update Taskovsky before adding a folder." : folder.failure {
                    Text(failure).foregroundStyle(.red).font(.callout).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("FolderError")
                }
                HStack(spacing: 12) {
                    if model.operation == .creatingFolder { ProgressView().controlSize(.small) }
                    Spacer()
                    Button("Cancel") { model.cancelFolder(in: editor) }
                        .keyboardShortcut(showingIcons ? nil : .cancelAction)
                        .focusable(true, interactions: .edit).focused($focus, equals: .folderCancel)
                        .onKeyPress(keys: [.space, .return]) { _ in
                            model.cancelFolder(in: editor)
                            return .handled
                        }
                    Button("Save", action: save)
                        .keyboardShortcut(showingIcons ? nil : .defaultAction)
                        .focusable(true, interactions: .edit).focused($focus, equals: .folderSave)
                        .onKeyPress(.space) { save(); return .handled }
                        .disabled(blocked || model.operation != nil)
                }.padding(.top, 4)
            }
            .padding(20).frame(width: min(380, width - 24))
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary))
            .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
            .disabled(model.operation == .creatingFolder)
            .task {
                // Finish the originating menu or arrow event before assigning the first responder.
                await Task.yield()
                if editor.folderEditor === folder && !showingIcons { focus = .folderName }
            }
        }
    }

    private func iconButton(folder: Bool) -> some View {
        let glyph = folder ? editor.folderEditor?.draft.icon ?? "" : editor.draft.emoji
        let label = folder ? "Folder icon" : "List icon"
        let placeholder = folder ? "folder" : "face.smiling"
        return Button { showingIcons.toggle() } label: {
            ListSymbol(symbol: glyph.isEmpty ? placeholder : glyph, size: 19)
                .foregroundStyle(glyph.isEmpty ? Color.secondary : Color.primary)
                .frame(width: 32, height: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label).accessibilityValue(glyph).help(label)
        .accessibilityIdentifier(folder ? "PickFolderIcon" : "PickEmoji")
        .focusable(true, interactions: .edit).focused($focus, equals: folder ? .folderIcon : .icon)
        .onKeyPress(keys: [.space, .return]) { _ in
            showingIcons = true
            return .handled
        }
    }

    private var iconPanel: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.contentShape(Rectangle()).onTapGesture { showingIcons = false }
            Group {
                if let catalog = ListIconCatalog.shared {
                    AccountListIconPicker(catalog: catalog, recent: model.navigation?.listIcons ?? [],
                                          selected: editor.folderEditor?.draft.icon ?? editor.draft.emoji, apply: { value, close in
                        if let value { model.pickListIcon(value, in: editor, remember: close) }
                        if close { showingIcons = false }
                    }, maxHeight: min(363, height - 16))
                } else {
                    Text("List icons are unavailable.").padding()
                }
            }
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary))
            .shadow(color: .black.opacity(0.18), radius: 9, y: 3)
            .padding(.top, max(8, min(94, height - 371)))
            .padding(.leading, width < 390 ? 16 : 24)
        }
    }

    private var choices: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                Text("Folder")
                let folders = model.lists?.catalog.folders ?? []
                Picker("Folder", selection: folderChoice) {
                    Text("None").tag(FolderChoice.existing(nil))
                    ForEach(folders) { folder in Text(folder.name).tag(FolderChoice.existing(folder.id)) }
                    if let id = editor.draft.folder, !folders.contains(where: { $0.id == id }) {
                        Text("Unavailable").tag(FolderChoice.existing(id)).disabled(true)
                    }
                    Divider()
                    Text("New Folder…").tag(FolderChoice.create)
                }.accessibilityIdentifier("ListGroup")
                    .listChoice(folderChoice, values: [.existing(nil)] + folders.map { .existing($0.id) } + [.create])
                    .focused($focus, equals: .folder).id(Field.folder)
            }
            if editor.source != nil {
                GridRow {
                    Text("List order")
                    TextField("List order", text: $editor.draft.order)
                        .textFieldStyle(.roundedBorder).accessibilityIdentifier("ListRank")
                        .focused($focus, equals: .order).id(Field.order)
                        .onSubmit { if !covered { model.saveList(editor) } }
                }
            }
            GridRow {
                Text("Type")
                Picker("Type", selection: $editor.draft.kind) {
                    ForEach(PersonalListDraft.Kind.allCases, id: \.self) { Text($0.label).tag($0) }
                }.accessibilityIdentifier("ListType")
                    .listChoice($editor.draft.kind, values: PersonalListDraft.Kind.allCases)
                    .focused($focus, equals: .kind).id(Field.kind)
            }
            GridRow {
                Text("Show in Smart List")
                Picker("Show in Smart List", selection: $editor.draft.showInSmartLists) {
                    Text("All tasks").tag(true)
                    Text("Do not show").tag(false)
                }.accessibilityIdentifier("SmartVisibility")
                    .listChoice($editor.draft.showInSmartLists, values: [true, false])
                    .focused($focus, equals: .smart).id(Field.smart)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
    }

    private var layouts: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("View")
            HStack(spacing: 8) {
                ForEach(PersonalListDraft.Layout.allCases, id: \.self) { layout in
                    let selected = editor.draft.layout == layout
                    Button { editor.draft.layout = layout } label: {
                        Text(layout.label).frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(selected ? Color.accentColor : Color.primary)
                            .background(selected ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.05),
                                        in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!editor.draft.allows(layout))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityRemoveTraits(selected ? [] : .isSelected)
                }
            }
            .listChoice($editor.draft.layout, values: PersonalListDraft.Layout.allCases.filter(editor.draft.allows))
            .focused($focus, equals: .view)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("View").accessibilityValue(editor.draft.layout.label)
        }
    }

    private var swatches: some View {
        AccountColorPalette(color: $editor.draft.color).focused($focus, equals: .color)
    }
}

struct AccountColorPalette: View {
    @Binding var color: String?
    var ru = false
    private var tint: Color { color.map { Color(hex: $0) } ?? .secondary }

    private static let colors: [(name: String, hex: String?)] = [
        ("No color", nil), ("Red", "#FF6161"), ("Orange", "#FFAC38"), ("Yellow", "#FFD324"),
        ("Lime", "#E6EA49"), ("Green", "#35D870"), ("Blue", "#4CA1FF"), ("Violet", "#6E75F4")
    ]

    var body: some View {
        HStack(spacing: 0) {
            Text(ru ? "Цвет" : "Color")
            Spacer(minLength: 4)
            ForEach(Self.colors, id: \.name) { swatch in
                let selected = color == swatch.hex
                Button { color = swatch.hex } label: {
                    ZStack {
                        if let hex = swatch.hex { Circle().fill(Color(hex: hex)).frame(width: 18, height: 18) }
                        else { Image(systemName: "nosign").font(.system(size: 17)).foregroundStyle(.secondary) }
                        if selected { Circle().stroke(Color.accentColor, lineWidth: 1.5).frame(width: 23, height: 23) }
                    }.frame(width: 26, height: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(swatch.name).accessibilityLabel(swatch.name)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityRemoveTraits(selected ? [] : .isSelected)
            }
            ColorPicker("Custom color", selection: Binding(get: { tint }, set: { chosen in
                guard let rgb = NSColor(chosen).usingColorSpace(.sRGB) else { return }
                let bytes = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].map {
                    Int((min(max($0, 0), 1) * 255).rounded())
                }
                color = String(format: "#%02X%02X%02X", bytes[0], bytes[1], bytes[2])
            }), supportsOpacity: false)
            .labelsHidden().help("Custom color").fixedSize().padding(.leading, 6)
        }
        .listChoice($color, values: Self.colors.map(\.hex))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ru ? "Цвет" : "Color")
        .accessibilityValue(Self.colors.first { $0.hex == color }?.name ?? "Custom color")
    }
}

private extension View {
    /// One Tab stop per choice group, even without Full Keyboard Access.
    /// Keep native menu and pointer actions available on the controls.
    func listChoice<Value: Equatable>(_ selection: Binding<Value>, values: [Value]) -> some View {
        focusable(true, interactions: .edit)
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
                guard !values.isEmpty else { return .ignored }
                let reverse = press.key == .leftArrow || press.key == .upArrow
                let index = values.firstIndex(of: selection.wrappedValue) ?? (reverse ? 0 : -1)
                selection.wrappedValue = values[(index + (reverse ? -1 : 1) + values.count) % values.count]
                return .handled
            }
    }
}
