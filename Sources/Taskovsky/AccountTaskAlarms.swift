import SwiftUI
import TaskovskyCore
import TaskovskySync
import UserNotifications

@MainActor protocol AccountReminderPosting: MacReminderPosting {
    func delivered() async -> [String]
    func remove(_ identifiers: [String])
}

/// Only installed by the normal app. Tests and isolated launches never consult
/// the user's notification settings or register a real notification.
@MainActor final class AccountSystemNotifications: AccountReminderPosting {
    private let center = UNUserNotificationCenter.current()

    func authorization() async -> MacReminderAuthorization {
        await withCheckedContinuation { result in
            center.getNotificationSettings { settings in
                switch settings.authorizationStatus {
                case .authorized, .provisional: result.resume(returning: .authorized)
                case .notDetermined: result.resume(returning: .notDetermined)
                default: result.resume(returning: .denied)
                }
            }
        }
    }

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound])
    }

    func delivered() async -> [String] {
        await withCheckedContinuation { result in
            center.getDeliveredNotifications { notices in
                result.resume(returning: notices.compactMap { notice in
                    guard notice.request.content.userInfo["source"] as? String == "personal-task-v1" else { return nil }
                    return notice.request.identifier
                })
            }
        }
    }

    func remove(_ identifiers: [String]) {
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    func add(_ request: MacReminderNotification) async throws {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.userInfo = request.metadata
        content.sound = .default
        try await center.add(UNNotificationRequest(identifier: request.identifier, content: content, trigger: nil))
    }
}

@MainActor final class AccountTaskAlarms: ObservableObject {
    private let client: AccountClient
    private let center: (any AccountReminderPosting)?
    private var workspace: AccountWorkspace?
    private var plan: [PersonalTaskAlert] = []
    private var zone = TimeZone.current
    private var handled = Set<String>()
    private var timer: Task<Void, Never>?
    private var sweeping = false
    private var needsHistoryCheck = true
    private static let prefix = "taskovsky.personal-task."
    @Published private(set) var alerts: [PersonalTaskAlert] = []
    @Published private(set) var failed = false
    @Published private(set) var systemFailed = false
    @Published private(set) var authorization: MacReminderAuthorization?
    @Published private(set) var requesting = false
    var visible: PersonalTaskAlert? { alerts.first }
    var supportsNotifications: Bool { center != nil }

    init(client: AccountClient, center: (any AccountReminderPosting)? = nil) {
        self.client = client
        self.center = center
    }

    deinit { timer?.cancel() }

    func start() {
        guard timer == nil else { return }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                await self?.tick(at: Date(), zone: .current, background: !NSApp.isActive || NSApp.keyWindow == nil)
                do { try await Task.sleep(for: .seconds(3)) } catch { break }
            }
        }
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    func checkPermission(request: Bool = false) async {
        guard let center, !requesting else { return }
        requesting = true
        defer { requesting = false }
        do {
            let current = try await center.authorization()
            if request, current == .notDetermined {
                authorization = try await center.requestAuthorization() ? .authorized : .denied
            } else { authorization = current }
            systemFailed = false
        } catch { systemFailed = true }
    }

    private func identifier(_ alert: PersonalTaskAlert) -> String { Self.prefix + alert.id }

    private static func owns(_ id: String) -> Bool {
        guard id.hasPrefix(prefix) else { return false }
        let hash = id.dropFirst(prefix.count).utf8
        return hash.count == 64 && hash.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private func replaceVisible(_ next: [PersonalTaskAlert]) {
        guard next != alerts else { return }
        let removed = alerts.filter { old in !next.contains(where: { old.sameOccurrence(as: $0) }) }
        if !removed.isEmpty { center?.remove(removed.map(identifier)) }
        alerts = next
    }

    func update(_ owner: AccountWorkspace?, zone: TimeZone = .current) {
        if owner?.session != workspace?.session || owner?.state.generation != workspace?.state.generation {
            replaceVisible([])
            handled.removeAll()
            needsHistoryCheck = true
            failed = false
            systemFailed = false
        }
        if workspace != nil, owner == nil, let center {
            Task { [weak self] in
                let history = await center.delivered()
                guard self?.workspace == nil else { return }
                center.remove(history.filter { Self.owns($0) })
            }
        }
        workspace = owner
        self.zone = zone
        let next = owner.map { PersonalTaskAlert.plan($0.state, zone: zone) } ?? []
        if plan != next { needsHistoryCheck = true }
        plan = next
        replaceVisible(alerts.compactMap { old in plan.first { old.sameOccurrence(as: $0) } })
    }

    func tick(at now: Date, zone: TimeZone, background: Bool) async {
        guard !sweeping, let owner = workspace else { return }
        sweeping = true
        defer { sweeping = false }
        if self.zone != zone { update(owner, zone: zone) }
        replaceVisible(alerts.filter { $0.due(at: now) })
        if needsHistoryCheck, let center {
            let previous = await center.delivered()
            guard current(owner), !Task.isCancelled else { return }
            let valid = Set(plan.filter { $0.due(at: now) }.map(identifier))
            center.remove(previous.filter { Self.owns($0) && !valid.contains($0) })
            needsHistoryCheck = false
        }
        guard plan.contains(where: { $0.fire <= now && !handled.contains($0.id) }) else { return }
        do {
            let sweep = try await client.claimTaskAlerts(session: owner.session, generation: owner.state.generation,
                                                         now: now, zone: zone)
            guard current(owner) else { return }
            failed = false
            handled.formUnion(sweep.handled)
            let new = sweep.deliveries.compactMap { item in plan.first { item.sameOccurrence(as: $0) } }
            guard !new.isEmpty else { return }
            alerts.append(contentsOf: new)
            guard background, let center, !Task.isCancelled else { return }
            await checkPermission()
            guard authorization == .authorized, !systemFailed else { return }
            for item in new {
                guard current(owner), !Task.isCancelled else { return }
                guard alerts.contains(where: { item.sameOccurrence(as: $0) }) else { continue }
                let id = identifier(item)
                // Never put profile names, task text or raw entity IDs on a lock screen.
                let message = AccountComposer.russian ? "У вас напоминание" : "You have a reminder"
                do {
                    try await center.add(.init(identifier: id, title: "Taskovsky", body: message,
                                               metadata: ["source": "personal-task-v1"]))
                    if !current(owner) || !alerts.contains(where: { item.sameOccurrence(as: $0) }) {
                        center.remove([id])
                    }
                } catch { if current(owner) { systemFailed = true } }
            }
        } catch { if current(owner) { failed = true } }
    }

    private func current(_ owner: AccountWorkspace) -> Bool {
        workspace?.session == owner.session && workspace?.state.generation == owner.state.generation
    }

    func dismiss(_ alert: PersonalTaskAlert) async {
        guard let owner = workspace, visible?.sameOccurrence(as: alert) == true else { return }
        do {
            try await client.dismissTaskAlert(alert, session: owner.session, generation: owner.state.generation)
            guard current(owner) else { return }
            replaceVisible(alerts.filter { !alert.sameOccurrence(as: $0) })
            failed = false
        } catch { if current(owner) { failed = true } }
    }
}

struct AccountTaskAlertBanner: View {
    @ObservedObject var model: MacAccount
    @ObservedObject var delivery: AccountTaskAlarms
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    var body: some View {
        VStack(spacing: 0) {
            if let alert = delivery.visible {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        label(alert).frame(minWidth: 200)
                        actions(alert).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        label(alert)
                        actions(alert)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(Color.accentColor.opacity(0.08))
                .accessibilityElement(children: .contain).accessibilityIdentifier("TaskAlert")
                Divider()
            }
            if delivery.failed {
                Text(ru ? "Не удалось сохранить статус напоминания." : "Could not save reminder delivery on this Mac.")
                    .foregroundStyle(.red).padding(8)
            }
        }
    }

    private func label(_ alert: PersonalTaskAlert) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "bell.fill").foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: alert.title).font(.headline).lineLimit(2).help(alert.title).accessibilityIdentifier("DeliveredTitle")
                Text(verbatim: TaskDateText.dateTime(alert.fire, zone: .current, ru: ru))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private func actions(_ alert: PersonalTaskAlert) -> some View {
        HStack(spacing: 7) {
            if !alert.repeats {
                Menu(ru ? "Отложить" : "Remind later") {
                    ForEach([15, 30, 60, 180], id: \.self) { minutes in
                        Button(laterLabel(minutes)) {
                            model.respond(to: alert, alarm: .snoozed(Date().addingTimeInterval(Double(minutes * 60))))
                        }.accessibilityIdentifier("DeliveredLater\(minutes)")
                    }
                    let later = alert.later(at: Date(), zone: .current)
                    if let slot = later.slot {
                        Button(TaskDateText.dateTime(slot, zone: .current, ru: ru)) {
                            model.respond(to: alert, alarm: .snoozed(slot))
                        }.accessibilityIdentifier("DeliveredLaterToday")
                    }
                    if later.tomorrow != nil {
                        Button(ru ? "Завтра" : "Tomorrow") {
                            if let tomorrow = alert.later(at: Date(), zone: .current).tomorrow {
                                model.respond(to: alert, alarm: .snoozed(tomorrow))
                            }
                        }.accessibilityIdentifier("DeliveredTomorrow")
                    }
                }
                .fixedSize().accessibilityIdentifier("DeliveredSnooze")
                .disabled(!model.canChangeLists || model.savingDetail)
                Button(ru ? "Пропустить" : "Skip occurrence") { model.respond(to: alert, alarm: .skipped) }
                    .disabled(!model.canChangeLists || model.savingDetail).accessibilityIdentifier("SkipDelivered")
            }
            Button(ru ? "Понятно" : "Got it") { Task { await delivery.dismiss(alert) } }
                .focusable(true, interactions: .edit)
                .onKeyPress(.space) { Task { await delivery.dismiss(alert) }; return .handled }
                .accessibilityIdentifier("DismissDelivered")
        }
    }

    private func laterLabel(_ minutes: Int) -> String {
        switch minutes {
        case 60: ru ? "1 час" : "1 hour"
        case 180: ru ? "3 часа" : "3 hours"
        default: ru ? "\(minutes) минут" : "\(minutes) minutes"
        }
    }
}

struct AccountTaskNotificationSettings: View {
    @ObservedObject var delivery: AccountTaskAlarms
    @Environment(\.locale) private var locale
    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            switch delivery.authorization {
            case .authorized:
                Text(ru ? "Уведомления о задачах разрешены" : "Task notifications allowed")
            case .denied:
                Text(ru ? "Уведомления выключены в настройках macOS." : "Task notifications are off in macOS Settings.")
            case .notDetermined:
                Button(ru ? "Разрешить уведомления о задачах…" : "Allow task notifications…") {
                    Task { await delivery.checkPermission(request: true) }
                }.disabled(delivery.requesting)
            case nil: EmptyView()
            }
            if delivery.systemFailed {
                Text(ru ? "Системные уведомления недоступны." : "System notifications are unavailable.")
                    .foregroundStyle(.red)
            }
            Text(ru ? "Напоминания доступны, пока приложение работает." : "Task reminders are available while Taskovsky is running.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .task { await delivery.checkPermission() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await delivery.checkPermission() }
        }
    }
}
