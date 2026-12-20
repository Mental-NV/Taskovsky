import SwiftUI
import TaskovskySync

struct ParkedDraftSheet: View {
    @ObservedObject var model: MacAccount
    let session: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var drafts: [ParkedDraft]?
    @State private var failed = false

    var body: some View {
        Group {
            if model.workspace?.session != session {
                Color.clear
            } else if let drafts {
                ParkedDraftContents(drafts: drafts)
            } else if failed {
                Text("The saved drafts could not be read.").padding()
            } else {
                ProgressView()
            }
        }
        .frame(minWidth: 340, idealWidth: 540, maxWidth: .infinity,
               minHeight: 280, idealHeight: 420, maxHeight: .infinity)
        .task(id: session) {
            do {
                let saved = try await model.client.parkedDrafts(session: session)
                guard !Task.isCancelled, model.workspace?.session == session else { return }
                drafts = saved
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
        .onChange(of: model.workspace?.session) { _, id in if id != session { dismiss() } }
        .onExitCommand { dismiss() }
        .overlay(alignment: .topTrailing) {
            if drafts == nil {
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction).padding()
            }
        }
    }
}

struct ParkedDraftContents: View {
    let drafts: [ParkedDraft]
    @Environment(\.dismiss) private var dismiss
    @State private var selection: String
    @State private var expanded = false

    init(drafts: [ParkedDraft]) {
        self.drafts = drafts
        _selection = State(initialValue: drafts.first?.id ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Parked drafts").font(.headline)
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if let draft = drafts.first(where: { $0.id == selection }) {
                Picker("Parked draft", selection: $selection) {
                    ForEach(drafts) { item in Text(verbatim: item.title).lineLimit(1).tag(item.id) }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity).accessibilityIdentifier("ParkedDraft")
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: [draft.reason.replacingOccurrences(of: "_", with: " "), draft.createdAt]
                            .compactMap { $0 }.joined(separator: " · "))
                            .foregroundStyle(.secondary)
                        Text("Saved content")
                        Text(verbatim: draft.content)
                            .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
                            .padding(8)
                            .background(Color(nsColor: .textBackgroundColor))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(nsColor: .separatorColor)))
                            .accessibilityIdentifier("SavedContent")
                        DisclosureGroup("All saved fields", isExpanded: $expanded) {
                            Text(verbatim: draft.savedFields)
                                .font(.system(.callout, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("SavedFields")
                        }.padding(.top, 4)
                    }
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, 4)
                }.id(selection)
            } else {
                Text("No parked drafts.")
                Spacer()
            }
        }.padding(16)
    }
}
