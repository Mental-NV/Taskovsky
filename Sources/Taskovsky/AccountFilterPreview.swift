import SwiftUI
import TaskovskySync

/// Keep the editor's draft, but resolve results against the live account on
/// every refresh. Only the disclosure keys live as long as this preview.
struct AccountFilterPreview: View {
    @ObservedObject var model: MacAccount
    @Bindable var editor: AccountFilterEditor
    let ru: Bool
    let cancel: () -> Void
    private enum Target: Hashable { case project(String), task(RecordKey) }
    @FocusState private var focus: Target?

    var body: some View {
        let groups = model.filterPreview(editor)
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Предпросмотр" : "Preview").font(.title3.weight(.semibold))
            if groups.isEmpty {
                VStack(spacing: 7) {
                    Text(ru ? "Нет действующих задач." : "No active tasks.").font(.headline)
                    Text(ru ? "Задачи в этом фильтре будут отображаться здесь автоматически."
                            : "Tasks in this filter will appear here automatically.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityIdentifier("FilterPreviewEmpty")
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(groups) { group in section(group, proxy: proxy) }
                        }.padding(.horizontal, 4)
                    }
                    .accessibilityIdentifier("PreviewResults")
                    .task {
                        await Task.yield()
                        if let first = groups.first { focus = .project(first.id) }
                    }
                    .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                        move(press.key == .upArrow ? -1 : 1, in: groups, proxy: proxy)
                        return .handled
                    }
                }
            }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("CancelPreview")
                Button(ru ? "Сохранить" : "Save") { model.saveFilter(editor) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).accessibilityIdentifier("SaveFilter")
                    .disabled(model.workspace?.supportsFilterEditor != true || model.workspace?.state.paused != false)
            }
        }
    }

    @ViewBuilder private func section(_ group: AccountSearch.PreviewGroup, proxy: ScrollViewProxy) -> some View {
        let name = group.id == model.workspace?.inbox ? (ru ? "Входящие" : "Inbox") : group.name
        let folded = editor.foldedProjects.contains(group.id)
        disclosure(.project(group.id), folded: folded, proxy: proxy) {
            HStack(spacing: 7) {
                arrow(folded)
                Text(verbatim: name).lineLimit(1).font(.headline)
                Text(verbatim: String(group.rows.count)).font(.callout).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }.frame(height: 37).contentShape(Rectangle())
        }
        .help(name).accessibilityIdentifier("FilterPreviewProject-" + group.id)
        if !folded {
            ForEach(group.visibleRows(folded: editor.foldedTasks)) { row in
                let id = "FilterPreviewTask-" + row.id.searchID
                if row.hasChildren {
                    disclosure(.task(row.id), folded: editor.foldedTasks.contains(row.id), proxy: proxy) {
                        task(row, name: name)
                    }.accessibilityIdentifier(id)
                } else {
                    task(row, name: name)
                        .focusable(true, interactions: .edit).focused($focus, equals: .task(row.id))
                        .onKeyPress(keys: [.space, .return]) { _ in .handled }
                        .id(Target.task(row.id))
                        .accessibilityElement(children: .combine).accessibilityIdentifier(id)
                }
            }
        }
    }

    private func task(_ row: AccountSearch.PreviewGroup.Row, name: String) -> some View {
        let record = row.hit.record
        let title = record.title ?? ""
        let icon = row.hit.isNote ? "doc.text" : record.isCompleted ? "checkmark.square.fill" : "square"
        return HStack(spacing: 7) {
            arrow(editor.foldedTasks.contains(row.id)).opacity(row.hasChildren ? 1 : 0)
            Image(systemName: icon).frame(width: 15)
                .foregroundStyle(record.isCompleted ? Color.accentColor : Color.secondary)
                .accessibilityLabel(row.hit.isNote ? (ru ? "Заметка" : "Note") :
                                    record.isCompleted ? (ru ? "Выполнено" : "Completed") : (ru ? "Задача" : "Task"))
            Text(verbatim: title).lineLimit(1).layoutPriority(1)
            Spacer(minLength: 0)
            Text(verbatim: name).foregroundStyle(.secondary).font(.caption).lineLimit(1)
        }
        .padding(.leading, CGFloat(row.depth) * 16).frame(height: 34)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(nsColor: .separatorColor)).frame(height: 0.5).padding(.leading, 38)
        }
        .help(title).contentShape(Rectangle())
    }

    private func move(_ step: Int, in groups: [AccountSearch.PreviewGroup], proxy: ScrollViewProxy) {
        var targets = [Target]()
        for group in groups {
            targets.append(.project(group.id))
            if !editor.foldedProjects.contains(group.id) {
                targets += group.visibleRows(folded: editor.foldedTasks).map { .task($0.id) }
            }
        }
        guard !targets.isEmpty else { return }
        let at = focus.flatMap { targets.firstIndex(of: $0) } ?? -step
        let next = targets[max(0, min(at + step, targets.count - 1))]
        proxy.scrollTo(next)
        focus = next
    }

    private func arrow(_ folded: Bool) -> some View {
        Image(systemName: folded ? "chevron.right" : "chevron.down").font(.caption)
            .foregroundStyle(.secondary).frame(width: 12).accessibilityHidden(true)
    }

    private func disclosure<Content: View>(_ target: Target, folded: Bool, proxy: ScrollViewProxy,
                                           @ViewBuilder content: () -> Content) -> some View {
        func toggle() {
            switch target {
            case .project(let id):
                if !editor.foldedProjects.insert(id).inserted { editor.foldedProjects.remove(id) }
            case .task(let id):
                if !editor.foldedTasks.insert(id).inserted { editor.foldedTasks.remove(id) }
            }
            focus = target
            proxy.scrollTo(target)
        }
        return Button(action: toggle, label: content)
            .buttonStyle(.plain).focusable(true, interactions: .edit).focused($focus, equals: target)
            .onKeyPress(keys: [.space, .return]) { _ in toggle(); return .handled }
            .accessibilityValue(folded ? (ru ? "Свёрнуто" : "Collapsed") : (ru ? "Развёрнуто" : "Expanded"))
            .id(target)
    }
}
