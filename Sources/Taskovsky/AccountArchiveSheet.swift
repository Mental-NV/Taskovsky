import SwiftUI
import TaskovskySync

@MainActor @Observable final class AccountArchiveEditor: Identifiable {
    struct Choice: Identifiable {
        let record: AccountRecord
        let name: String
        var id: String { record.key.id }
    }

    let id = UUID()
    let session: UUID
    let generation: String
    let source: AccountRecord
    let name: String
    let needsReplacement: Bool
    let choices: [Choice]
    var selection: String

    init(workspace: AccountWorkspace, source: AccountRecord, entry: PersonalLists.ListEntry, lists: PersonalLists) {
        session = workspace.session
        generation = workspace.state.generation
        self.source = source
        name = entry.name
        needsReplacement = lists.defaultProjectID == entry.id
        selection = entry.id
        let others = lists.defaultCandidates.filter { $0.id != entry.id }
        choices = ([entry] + others).compactMap { item in
            guard let record = lists.projectsByID[item.id] else { return nil }
            return Choice(record: record, name: record.isInbox ? "Inbox" : item.name)
        }
    }

    var canConfirm: Bool {
        !needsReplacement || (selection != source.key.id && choices.contains { $0.id == selection })
    }

    func belongs(to workspace: AccountWorkspace) -> Bool {
        session == workspace.session && generation == workspace.state.generation && workspace.state.schema == 3
    }
}

struct AccountArchiveSheet: View {
    private enum Field { case replacement, cancel, confirm }
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountArchiveEditor
    let width: CGFloat
    let availableHeight: CGFloat
    @FocusState private var focus: Field?

    private var replacement: Bool { editor.needsReplacement }
    private var message: String {
        if replacement { return "New tasks currently go to \(editor.name)." }
        return "Move “\(editor.name)” to Archived lists. Its tasks stay available there, and smart lists and reminders exclude them until you restore the list."
    }
    var contentHeight: CGFloat {
        let prompt = NSTextField(wrappingLabelWithString: message)
        prompt.font = .systemFont(ofSize: 14)
        let size = prompt.sizeThatFits(NSSize(width: width - 58, height: .greatestFiniteMagnitude))
        return min(availableHeight, (replacement ? 206 : 140) + ceil(size.height))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(replacement ? "Default List cannot be archived" : "Archive list")
                .font(.system(size: 17, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                Text(message).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            if replacement {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Choose a new default list")
                    Picker("Choose a new default list", selection: $editor.selection) {
                        ForEach(editor.choices) { choice in
                            Text(choice.name).lineLimit(1).tag(choice.id)
                        }
                    }
                    .labelsHidden().pickerStyle(.menu).controlSize(.large)
                    .accessibilityIdentifier("ReplacementDefault")
                    .focusable(true, interactions: .edit).focused($focus, equals: .replacement)
                    .onKeyPress(.return) {
                        model.confirmArchive(editor)
                        return .handled
                    }
                    .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                        guard let index = editor.choices.firstIndex(where: { $0.id == editor.selection }) else { return .ignored }
                        let count = editor.choices.count
                        let step = press.key == .downArrow ? 1 : -1
                        editor.selection = editor.choices[(index + step + count) % count].id
                        return .handled
                    }
                }
            }
            HStack(spacing: 12) {
                Spacer()
                Button("Cancel") { model.cancelArchive(editor) }
                    .focusable(true, interactions: .edit).focused($focus, equals: .cancel)
                    .onKeyPress(keys: [.return, .space]) { _ in model.cancelArchive(editor); return .handled }
                    .accessibilityIdentifier("CancelArchive")
                Button(replacement ? "OK" : "Archive") { model.confirmArchive(editor) }
                    .focusable(true, interactions: .edit).focused($focus, equals: .confirm)
                    .onKeyPress(keys: [.return, .space]) { _ in model.confirmArchive(editor); return .handled }
                    .disabled(!editor.canConfirm)
                    .accessibilityIdentifier("AcceptArchive")
            }.controlSize(.large)
        }
        .padding(22).frame(width: width, height: contentHeight)
        .onExitCommand { model.cancelArchive(editor) }
        .task {
            await Task.yield()
            focus = replacement ? .replacement : .cancel
        }
    }
}
