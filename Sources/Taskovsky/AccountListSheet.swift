import AppKit
import SwiftUI
import TaskovskyCore
import TaskovskySync

@MainActor @Observable final class AccountListEditor: Identifiable {
    let id = UUID()
    let session: UUID
    let generation: String
    var touched = false
    var failure: String?
    var draft: PersonalListDraft {
        didSet {
            if !draft.name.utf8.elementsEqual(oldValue.name.utf8) { touched = true }
            failure = nil
        }
    }

    init(workspace: AccountWorkspace, folder: String?) {
        session = workspace.session
        generation = workspace.state.generation
        draft = PersonalListDraft(folder: folder)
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
        case .tooLong: "Shorten the name to fit the 64-character limit."
        case .leadingHash: "The list name can’t begin with #."
        case .punctuation: "Remove line breaks and any of these characters  \\ / \" : * ? > < |"
        case .duplicate: "This list name already exists."
        case .missingFolder: "That folder is no longer available. Choose another folder."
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
    private enum Field: Hashable { case name, color, view, folder, kind, smart, cancel, add }
    @FocusState private var focus: Field?

    private var issue: PersonalListDraft.Issue? { model.lists?.catalog.issue(editor.draft) }
    private var blocked: Bool { model.workspace?.state.paused != false }
    private var tint: Color { editor.draft.color.map { Color(hex: $0) } ?? .secondary }
    private var message: String? {
        if blocked { return "Update Taskovsky before adding a list." }
        if let failure = editor.failure { return failure }
        if issue == .empty && !editor.touched { return nil }
        return issue?.message
    }

    var body: some View {
        let preview = width >= 702
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Add List").font(.title2.weight(.semibold)).padding(.bottom, 16)
                TextField("Name", text: $editor.draft.name)
                    .focused($focus, equals: .name).textFieldStyle(.roundedBorder).controlSize(.large)
                    .accessibilityLabel("List name").accessibilityIdentifier("ListName")
                    .onSubmit { model.createList(editor) }
                if let message {
                    Text(message).foregroundStyle(.red).font(.callout).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 5).accessibilityIdentifier("ListError")
                }
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 15) {
                            swatches.id(Field.color)
                            layouts.id(Field.view)
                            choices
                        }.padding(.vertical, 16).padding(.horizontal, 4)
                    }
                    .onChange(of: focus) { _, field in
                        if let field { reader.scrollTo(field) }
                    }
                }
                HStack(spacing: 12) {
                    if model.operation == .creatingList { ProgressView().controlSize(.small) }
                    Spacer()
                    Button("Cancel") { model.cancelList(editor) }.keyboardShortcut(.cancelAction)
                        .focusable(true, interactions: .edit).focused($focus, equals: .cancel)
                        .onKeyPress(keys: [.space, .return]) { _ in
                            model.cancelList(editor)
                            return .handled
                        }
                    Button("Add") { model.createList(editor) }
                        .keyboardShortcut(.defaultAction)
                        .focusable(true, interactions: .edit).focused($focus, equals: .add)
                        .onKeyPress(.space) { model.createList(editor); return .handled }
                        .disabled(issue != nil || blocked || model.operation != nil)
                }.padding(.top, 8)
            }
            .padding(width < 390 ? 16 : 24)
            .frame(width: preview ? 406 : width)
            .disabled(model.operation == .creatingList)
            if preview {
                ListEditorPreview(name: editor.draft.name, symbol: "list.bullet", tint: tint,
                                  mode: TaskListViewMode(rawValue: editor.draft.layout.rawValue) ?? .list,
                                  kind: editor.draft.kind == .note ? .note : .task, fillHeight: true)
            }
        }
        .frame(width: width, height: height)
        .onAppear { focus = .name }
        .onExitCommand { model.cancelList(editor) }
        .interactiveDismissDisabled(model.operation == .creatingList)
    }

    private var choices: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                Text("Folder")
                Picker("Folder", selection: $editor.draft.folder) {
                    Text("None").tag(String?.none)
                    ForEach(model.lists?.catalog.folders ?? []) { folder in Text(folder.name).tag(Optional(folder.id)) }
                    if let id = editor.draft.folder, model.lists?.catalog.folders.contains(where: { $0.id == id }) != true {
                        Text("Unavailable").tag(Optional(id)).disabled(true)
                    }
                }.accessibilityIdentifier("ListGroup")
                    .listChoice($editor.draft.folder, values: [nil] + (model.lists?.catalog.folders ?? []).map { Optional($0.id) })
                    .focused($focus, equals: .folder).id(Field.folder)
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

    private static let colors: [(name: String, hex: String?)] = [
        ("No color", nil), ("Red", "#FF6161"), ("Orange", "#FFAC38"), ("Yellow", "#FFD324"),
        ("Lime", "#E6EA49"), ("Green", "#35D870"), ("Blue", "#4CA1FF"), ("Violet", "#6E75F4")
    ]

    private var swatches: some View {
        HStack(spacing: 0) {
            Text("Color")
            Spacer(minLength: 4)
            ForEach(Self.colors, id: \.name) { swatch in
                let selected = editor.draft.color == swatch.hex
                Button { editor.draft.color = swatch.hex } label: {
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
                editor.draft.color = String(format: "#%02X%02X%02X", bytes[0], bytes[1], bytes[2])
            }), supportsOpacity: false)
            .labelsHidden().help("Custom color").fixedSize().padding(.leading, 6)
        }
        .listChoice($editor.draft.color, values: Self.colors.map(\.hex))
        .focused($focus, equals: .color)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Color")
        .accessibilityValue(Self.colors.first { $0.hex == editor.draft.color }?.name ?? "Custom color")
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
