import SwiftUI
import TaskovskySync

struct AccountMatrixOptions: View {
    typealias Rules = PersonalMatrixRules
    @ObservedObject var model: MacAccount
    let rules: Rules
    let quadrant: PersonalMatrix.Quadrant
    let workspace: AccountWorkspace
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var level: Int { quadrant.id }
    private var layout: Rules.Arrangement { quadrant.arrangement }
    private var modern: Bool { rules.presentationEnabled }

    private func label(_ key: String) -> String {
        switch key {
        case "date": return ru ? "Дата" : "Date"
        case "project": return ru ? "Список" : "List"
        case "title": return ru ? "Название" : "Title"
        case "tag": return ru ? "Метка" : "Tag"
        case "priority": return ru ? "Приоритет" : "Priority"
        case "manual": return ru ? "Вручную" : modern ? "Custom" : "Manual"
        default: return ru ? "Нет" : "None"
        }
    }

    private var reset: String {
        if modern {
            switch layout.order {
            case .date: return ru ? "Вернуть порядок даты по умолчанию" : "Restore default date order"
            case .priority: return ru ? "Возобновить порядок приоритетов по умолчанию" : "Restore default priority order"
            case .tag: return ru ? "Сбросить порядок тегов на значения по умолчанию." : "Restore default tag order"
            default: break
            }
        }
        return ru ? "Сбросить ручной порядок" : "Reset manual order"
    }

    private func change(_ action: Rules.ArrangementChange) {
        model.changeMatrix(.arrange(level, action), rules: rules)
    }

    var body: some View {
        Menu {
            Button(workspace.state.schema < 3 ? "Edit quadrant" : (ru ? "Редактировать" : "Edit")) {
                model.editQuadrant(level, rules: rules, ru: ru)
            }.accessibilityIdentifier("MatrixEdit-\(level)")
            if modern {
                Menu {
                    Picker(ru ? "Группировать по" : "Group by", selection: Binding(
                        get: { layout.group }, set: { change(.group($0)) }
                    )) {
                        ForEach(Rules.Grouping.allCases, id: \.self) { group in
                            Text(verbatim: label(group.rawValue)).tag(group)
                                .accessibilityIdentifier("MatrixGroupBy-\(level)-\(group.rawValue)")
                        }
                    }.pickerStyle(.inline).labelsHidden()
                } label: {
                    Label((ru ? "Группировать по" : "Group by") + " · " + label(layout.group.rawValue),
                          systemImage: "square.grid.2x2")
                }.accessibilityIdentifier("MatrixGroupBy-\(level)")
            }
            Menu {
                Picker(ru ? "Сортировать по" : "Sort by", selection: Binding(
                    get: { layout.order }, set: { change(.sort($0)) }
                )) {
                    ForEach(layout.orders(presentation: modern), id: \.self) { order in
                        Text(verbatim: label(order.rawValue)).tag(order)
                            .accessibilityIdentifier("MatrixOrderBy-\(level)-\(order.rawValue)")
                    }
                }.pickerStyle(.inline).labelsHidden()
            } label: {
                Label((ru ? "Сортировать по" : "Sort by") + " · " + label(layout.order.rawValue),
                      systemImage: "arrow.up.arrow.down")
            }.accessibilityIdentifier("MatrixOrderBy-\(level)")
            if !modern || layout.hasOrder {
                Divider()
                Button(reset) { change(.reset) }.accessibilityIdentifier("MatrixResetOrder-\(level)")
            }
        } label: { Image(systemName: "ellipsis").frame(width: 21, height: 22) }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel(ru ? "Настройки квадранта" : "Quadrant options")
        .accessibilityIdentifier("matrix-more-\(level)")
        .disabled(!model.canChangeMatrix || !rules.canEdit(in: workspace))
    }
}
