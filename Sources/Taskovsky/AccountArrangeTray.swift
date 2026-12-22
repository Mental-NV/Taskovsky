import SwiftUI
import TaskovskySync

extension AccountWeekView {
    func changeArrange(_ change: (inout AccountArrange.Options) -> Void) {
        var next = arrange
        change(&next)
        setArrange(next)
    }

    var arrangeButton: some View {
        let name = ru ? "Разместить" : "Arrange"
        return Button {
            changeArrange { $0.visible.toggle() }
        } label: {
            Image(systemName: "list.bullet.rectangle")
                .foregroundStyle(arrange.visible ? Color.accentColor : Color.primary)
                .frame(width: 20, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(name).accessibilityLabel(name).accessibilityIdentifier("CalendarArrange")
        .accessibilityAddTraits(arrange.visible ? .isSelected : [])
        .focusable(true, interactions: .edit).focused($arrangeFocused)
        .onKeyPress(keys: [.space, .return]) { _ in
            Task { @MainActor in changeArrange { $0.visible.toggle() } }
            return .handled
        }
        .disabled(selected != nil)
    }

    func closeArrange() {
        changeArrange { $0.visible = false }
        arrangeFocused = true
    }

    func tray(_ data: AccountArrange, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Text(ru ? "Разместить задачи" : "Arrange tasks")
                    .font(.system(size: width < 178 ? 12 : 13, weight: .semibold)).lineLimit(2)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                Menu {
                    Picker(ru ? "Группировка" : "Group by", selection: Binding(
                        get: { arrange.grouping }, set: { value in changeArrange { $0.grouping = value } }
                    )) {
                        Text(ru ? "Список" : "List").tag(AccountArrange.Options.Grouping.list)
                        Text(ru ? "Тег" : "Tag").tag(AccountArrange.Options.Grouping.tag)
                        Text(ru ? "Приоритет" : "Priority").tag(AccountArrange.Options.Grouping.priority)
                    }
                    Divider()
                    Toggle(ru ? "Показывать заметки" : "Show notes", isOn: Binding(
                        get: { arrange.notes }, set: { value in changeArrange { $0.notes = value } }
                    ))
                    Toggle(ru ? "Показывать иерархию" : "Show hierarchy", isOn: Binding(
                        get: { arrange.hierarchy }, set: { value in changeArrange { $0.hierarchy = value } }
                    )).disabled(arrange.grouping != .list)
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(ru ? "Параметры размещения" : "Arrange options")
                .accessibilityIdentifier("CalendarArrangeOptions")
                Button(action: closeArrange) { Image(systemName: "xmark") }
                    .buttonStyle(.plain).accessibilityIdentifier("CalendarCloseArrange")
                    .accessibilityLabel(ru ? "Закрыть" : "Close")
            }
            Text(ru ? "Без даты" : "Unscheduled").font(.callout).foregroundStyle(.secondary)
            switch arrange.grouping {
            case .priority: EmptyView()
            case .list:
                AccountChoiceField(identifier: "CalendarArrangeList", label: ru ? "Список" : "List",
                                   values: [("", ru ? "Все списки" : "All lists")] + data.lists.map { ($0.id, $0.name) },
                                   selection: Binding(get: { data.selectedList?.id ?? "" },
                                                      set: { id in changeArrange { $0.list = id } }))
            case .tag:
                AccountArrangeTags(data: data, ru: ru) { ids in changeArrange { $0.tags = ids } }
            }
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if data.groups.isEmpty {
                        Text(ru ? "Нет задач без даты" : "No unscheduled tasks").foregroundStyle(.secondary)
                    }
                    ForEach(data.groups) { group in
                        if let heading = group.heading {
                            let folded = arrange.folded.contains(group.id)
                            Button {
                                toggleFold(group.id)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: folded ? "chevron.right" : "chevron.down").font(.caption)
                                    Text(verbatim: groupTitle(heading)).font(.headline).lineLimit(1)
                                }.frame(maxWidth: .infinity, minHeight: 24, alignment: .leading).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityIdentifier("CalendarArrangeFold-" + group.id)
                        }
                        if group.heading == nil || !arrange.folded.contains(group.id) {
                            ForEach(group.rows) { row in trayRow(row) }
                        }
                    }
                }
            }
        }
        .padding(10).frame(width: width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.bar)
        .arrangeSurface(.tray, active: true)
        .accessibilityIdentifier("CalendarArrangeTray")
    }

    private func groupTitle(_ heading: AccountArrange.Group.Heading) -> String {
        switch heading {
        case .name(let value): value
        case .untagged: ru ? "Без тегов" : "Untagged"
        case .priority(let p):
            switch p {
            case -1: ru ? "Заметки" : "Notes"
            case 5: ru ? "Высокий приоритет" : "High priority"
            case 3: ru ? "Средний приоритет" : "Medium priority"
            case 1: ru ? "Низкий приоритет" : "Low priority"
            default: ru ? "Без приоритета" : "No priority"
            }
        }
    }

    private func toggleFold(_ id: String) {
        changeArrange {
            if !$0.folded.insert(id).inserted { $0.folded.remove(id) }
        }
    }

    private func trayRow(_ row: AccountArrange.Row) -> some View {
        let task = row.task
        let title = task.title ?? ""
        return HStack(spacing: 3) {
            if let expanded = row.expanded {
                Button { toggleFold(row.branch) } label: {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.caption)
                }.buttonStyle(.plain).accessibilityIdentifier("CalendarArrangeBranch-" + row.id)
            }
            if row.context {
                Text(verbatim: title).lineLimit(1).foregroundStyle(.secondary)
                    .accessibilityIdentifier("CalendarArrangeContext-" + row.id)
            } else {
                let allowed = workspace.canEditTitle(task)
                Button { openTask(task) } label: {
                    Text(verbatim: title).lineLimit(1)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                        .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 4))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(title)
                .focusable(true, interactions: .edit).focused($focusedTask, equals: task.key)
                .onKeyPress(keys: [.space, .return]) { _ in
                    Task { @MainActor in openTask(task) }
                    return .handled
                }
                .accessibilityIdentifier("CalendarTask-" + row.id)
                .highPriorityGesture(dragTask(task, fromTray: true), including: allowed ? .all : .subviews)
            }
        }.padding(.leading, CGFloat(min(5, row.depth) * 14))
    }
}

private struct AccountArrangeTags: View {
    let data: AccountArrange
    let ru: Bool
    let apply: (Set<String>) -> Void
    @State private var draft = Set<String>()
    @State private var visible = false

    var body: some View {
        let all = ru ? "Все теги" : "All tags"
        Button {
            draft = Set(data.selectedTags.map(\.id))
            visible = true
        } label: {
            Text(verbatim: data.selectedTags.isEmpty ? all : data.selectedTags.map(\.name).joined(separator: ", "))
                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("CalendarArrangeTags")
        .popover(isPresented: $visible) {
            VStack(alignment: .leading) {
                Button(all) { draft.removeAll() }
                ScrollView {
                    VStack(alignment: .leading) {
                        ForEach(data.tags) { tag in
                            Toggle(tag.name, isOn: Binding(get: { draft.contains(tag.id) }, set: { use in
                                if use { draft.insert(tag.id) } else { draft.remove(tag.id) }
                            }))
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(maxHeight: 180)
                Button(ru ? "Применить фильтр по тегам" : "Apply tag filter") {
                    apply(draft)
                    visible = false
                }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("CalendarArrangeApplyTags")
            }.padding(12).frame(width: 236)
                .onExitCommand { visible = false }
        }
    }
}
