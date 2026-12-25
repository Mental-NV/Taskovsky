import SwiftUI
import TaskovskySync

/// The account Board's choices live in the profile's navigation file.
struct AccountBoardDisplay: Equatable, Codable {
    enum Size: String, Codable {
        case small, medium, large
        var width: CGFloat {
            switch self {
            case .small: 242
            case .medium: 282
            case .large: 342
            }
        }
    }
    var size: Size = .medium
    var countdown = false
    var showsInput = false

    func caption(_ schedule: AccountSchedule, today: AccountDay, locale: Locale) -> String {
        let last = schedule.listDate
        let ru = locale.language.languageCode?.identifier == "ru"
        if countdown {
            let days = today.days(until: last.day)
            switch days {
            case 0: return ru ? "Сегодня" : "Today"
            case 1: return ru ? "Завтра" : "Tomorrow"
            case -1: return ru ? "Вчера" : "Yesterday"
            default: return (days > 0 ? "+" : "") + String(days) + (ru ? " дн." : " d")
            }
        }
        // AccountSchedule has already projected instants into display time.
        // Preserve the literal wall hour even across a local DST gap.
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .gmt
        formatter.dateFormat = ru ? "dd.MM.yyyy" : "M/d/yyyy"
        let day = last.day.utcMidnight.addingTimeInterval(Double(last.second))
        let date = formatter.string(from: day)
        guard !schedule.allDay else { return date }
        formatter.setLocalizedDateFormatFromTemplate("jm")
        return date + " " + formatter.string(from: day)
    }
}

struct BoardOptionsOwner: Identifiable {
    let id = UUID()
    let session: UUID
    let project: String
}

struct AccountBoardOptions: View {
    @ObservedObject var model: MacAccount
    let owner: BoardOptionsOwner
    @FocusState private var inputFocused: Bool
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    private func choice<Value>(_ key: WritableKeyPath<AccountBoardDisplay, Value>) -> Binding<Value> {
        Binding(get: { model.boardDisplay[keyPath: key] }, set: { new in
            var display = model.boardDisplay
            display[keyPath: key] = new
            model.setBoardDisplay(display, owner: owner)
        })
    }

    var body: some View {
        let countdown = choice(\.countdown)
        let size = choice(\.size)
        let input = choice(\.showsInput)
        let inputTitle = ru ? "Отобразить поле ввода" : "Show Input Box"
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(ru ? "Параметры просмотра" : "View Options").font(.system(size: 16, weight: .bold))
                Spacer()
                Button { model.closeBoardOptions(owner) } label: {
                    Image(systemName: "xmark").frame(width: 26, height: 24)
                }
                .buttonStyle(.plain).keyboardShortcut(.cancelAction)
                .accessibilityLabel(ru ? "Закрыть" : "Close").accessibilityIdentifier("CloseBoardOptions")
            }
            row("BoardShowDateBy", ru ? "Отображать дату как" : "Show Date by",
                [("time", ru ? "Время задачи" : "Task Time"), ("countdown", ru ? "Обратный отсчет" : "Countdown")],
                Binding(get: { countdown.wrappedValue ? "countdown" : "time" }, set: { countdown.wrappedValue = $0 == "countdown" }))
            row("BoardSize", ru ? "Размер канбана" : "Kanban Size",
                [("small", ru ? "Маленький" : "Small"), ("medium", ru ? "Средняя" : "Medium"), ("large", ru ? "Большой" : "Large")],
                Binding(get: { size.wrappedValue.rawValue }, set: { if let value = AccountBoardDisplay.Size(rawValue: $0) { size.wrappedValue = value } }))
            Button {
                inputFocused = true
                input.wrappedValue.toggle()
            } label: {
                HStack {
                    Text(inputTitle)
                    Spacer()
                    Toggle("", isOn: input).toggleStyle(.switch).labelsHidden().allowsHitTesting(false)
                }
                .padding(.horizontal, 18).frame(height: 48).contentShape(Rectangle())
            }
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
            .buttonStyle(.plain).focusable(true, interactions: .edit).focused($inputFocused)
            .onKeyPress(.space) {
                // SwiftUI delivers the key inside a view update. Save after
                // it completes, subject to the same sheet identity check.
                Task { @MainActor in input.wrappedValue.toggle() }
                return .handled
            }
            .accessibilityRepresentation {
                Toggle(inputTitle, isOn: input).accessibilityIdentifier("BoardShowInput")
            }
        }
        .font(.system(size: 14)).padding(.horizontal, 28).padding(.vertical, 20)
        .frame(width: 472)
        .onExitCommand { model.closeBoardOptions(owner) }
    }

    private func row(_ id: String, _ name: String, _ values: [(String, String)], _ selection: Binding<String>) -> some View {
        HStack {
            Text(name)
            Spacer()
            AccountChoiceField(identifier: id, label: name, values: values, selection: selection, allowsBoundaryKeys: true)
                .frame(width: ru ? 172 : 142, height: 28)
        }
        .padding(.horizontal, 18).frame(height: 48)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct BoardBadges: View {
    let tags: [AccountRecord]
    let maxWidth: CGFloat

    var body: some View {
        BadgeRows {
            ForEach(tags, id: \.key) { tag in
                let name = tag.tagName ?? ""
                Text(name).font(.callout).lineLimit(1).foregroundStyle(.secondary)
                    .padding(.horizontal, 7).padding(.vertical, 2).frame(maxWidth: maxWidth, alignment: .leading)
                    .background(tag.tagColor.map { Color(hex: $0).opacity(0.14) } ?? Color.primary.opacity(0.05),
                                in: Capsule())
                    .help(name)
            }
        }
    }

    private struct BadgeRows: Layout {
        func positions(width: CGFloat, subviews: Subviews) -> [CGRect] {
            var x = 0.0, y = 0.0, bottom = 0.0
            return subviews.map { badge in
                let size = badge.sizeThatFits(ProposedViewSize(width: min(width, badge.sizeThatFits(.unspecified).width),
                                                               height: nil))
                if x > 0 && x + size.width > width { x = 0; y = bottom + 2 }
                let rect = CGRect(origin: CGPoint(x: x, y: y), size: size)
                bottom = max(bottom, rect.maxY)
                x = rect.maxX + 4
                return rect
            }
        }

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let frames = positions(width: proposal.width ?? .infinity, subviews: subviews)
            return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            for (badge, frame) in zip(subviews, positions(width: bounds.width, subviews: subviews)) {
                badge.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                            proposal: ProposedViewSize(frame.size))
            }
        }
    }
}
