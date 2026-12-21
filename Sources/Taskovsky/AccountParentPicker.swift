import SwiftUI
import TaskovskySync

@MainActor
final class AccountParentPicker: ObservableObject, Identifiable {
    let link: PersonalParentLink
    let fromRow: Bool
    @Published private(set) var query = ""
    @Published private(set) var rows: [AccountSearch.Hit]
    @Published private(set) var selected: RecordKey?
    @Published var warning: AccountSearch.Hit?
    @Published var error: String?

    init(_ task: AccountRecord, in owner: AccountWorkspace, fromRow: Bool) throws {
        self.fromRow = fromRow
        link = try PersonalParentLink(task, in: owner)
        rows = link.results("")
    }

    var linked: AccountRecord? {
        query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? link.current : nil
    }

    func change(_ text: String) {
        query = text
        rows = link.results(text)
        if !rows.contains(where: { $0.id == selected }) { selected = nil }
    }

    func move(_ step: Int) {
        let start = rows.firstIndex { $0.id == selected } ?? (step > 0 ? -1 : rows.count)
        let next = start + step
        selected = rows.indices.contains(next) ? rows[next].id : nil
    }
}

struct AccountParentSheet: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var picker: AccountParentPicker
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    var body: some View {
        if let target = picker.warning {
            AccountTaskConfirmation(model: model,
                title: ru ? "Предел в пять уровней" : "Five-level limit",
                message: ru
                    ? "Если выбрать «\(target.record.title ?? "")», все задачи глубже пятого уровня перейдут на пятый уровень. Продолжить?"
                    : "Choosing “\(target.record.title ?? "")” will move every task beyond level five to level five. Continue?",
                action: ru ? "Продолжить" : "Continue", error: picker.error, errorID: "ParentLinkError",
                cancel: { model.cancelParent(picker) }, confirm: { model.confirmParent(picker) }, role: nil)
        } else {
            search
        }
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                AccountQueryField(text: picker.query, hint: ru ? "Найти родительскую задачу" : "Search parent tasks",
                                  tabMoves: true, change: picker.change, move: picker.move,
                                  cancel: { model.cancelParent(picker) }, enter: {
                    if let key = picker.selected { model.selectParent(picker, target: key) }
                })
                if !picker.query.isEmpty {
                    Button { picker.change("") } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel(ru ? "Очистить" : "Clear")
                }
                Button { model.cancelParent(picker) } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).accessibilityLabel(ru ? "Закрыть" : "Close")
            }
            .padding(.horizontal, 16).frame(height: 48)
            Divider()
            if let error = picker.error {
                Text(error).foregroundStyle(.red).padding(12).accessibilityIdentifier("ParentLinkError")
            }
            if let current = picker.linked {
                VStack(alignment: .leading, spacing: 6) {
                    Text(ru ? "Связанная родительская задача" : "Linked parent task")
                        .foregroundStyle(.secondary).font(.callout)
                    HStack {
                        Text(current.title ?? "").lineLimit(1).help(current.title ?? "")
                            .accessibilityIdentifier("LinkedParentName")
                        Spacer()
                        Button { model.selectParent(picker, target: nil) } label: {
                            Image(systemName: "minus.circle").frame(width: 24, height: 24)
                        }
                        .buttonStyle(.plain).accessibilityIdentifier("RemoveParentLink")
                        .help(ru ? "Отменить связь" : "Unlink parent task")
                        .accessibilityLabel(ru ? "Отменить связь" : "Unlink parent task")
                        .disabled(picker.error != nil)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                Divider()
            }
            if picker.rows.isEmpty {
                VStack(spacing: 8) {
                    Text(ru ? "Задачи не найдены" : "No tasks found").font(.headline)
                    Text(picker.link.results("").isEmpty
                         ? (ru ? "Сначала добавьте задачи" : "Add tasks first")
                         : (ru ? "Попробуйте другой запрос" : "Try a different keyword"))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(picker.rows) { hit in
                                result(hit).id(hit.id)
                            }
                        }
                    }
                    .onChange(of: picker.selected) { _, key in if let key { reader.scrollTo(key) } }
                    .onChange(of: picker.query) { _, _ in
                        if let key = picker.selected ?? picker.rows.first?.id { reader.scrollTo(key, anchor: .top) }
                    }
                }
            }
        }
        .frame(width: 352, height: 388)
        .background(Color(nsColor: .textBackgroundColor))
        .disabled(model.operation != nil)
        .interactiveDismissDisabled(model.operation != nil)
        .onExitCommand { model.cancelParent(picker) }
    }

    private func result(_ hit: AccountSearch.Hit) -> some View {
        let selected = picker.selected == hit.id
        return Button { model.selectParent(picker, target: hit.id) } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(hit.record.title ?? "").lineLimit(1)
                Text(hit.projectName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background(selected ? Color.accentColor.opacity(0.16) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(picker.error != nil)
        .accessibilityIdentifier("ParentChoice-" + hit.id.id)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help((hit.record.title ?? "") + " · " + hit.projectName)
    }
}
