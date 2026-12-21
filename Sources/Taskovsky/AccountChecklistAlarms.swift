import CryptoKit
import SwiftUI
import TaskovskySync

/// Foreground delivery only. The profile directory is scoped to the origin,
/// account and device. An exclusive file creation claims one occurrence across
/// relaunches, without putting titles, IDs or reminder text on disk.
@MainActor
final class AccountChecklistAlarms: ObservableObject {
    @Published private(set) var visible: ChecklistAlarm?
    @Published private(set) var failed = false
    private var workspace: AccountWorkspace?
    private var plan = [ChecklistAlarm]()
    private var zone = TimeZone.current
    private var claimed = Set<ChecklistAlarm.ID>()
    private var next: Date?

    func update(_ owner: AccountWorkspace?, zone: TimeZone = .current) {
        if owner?.session != workspace?.session || owner?.state.generation != workspace?.state.generation {
            visible = nil
            failed = false
            claimed.removeAll()
        }
        workspace = owner
        self.zone = zone
        plan = owner.map { ChecklistAlarm.plan($0.state, zone: zone) } ?? []
        next = nil
        if let id = visible?.id { visible = plan.first { $0.id == id } }
    }

    private func claim(_ id: ChecklistAlarm.ID, in directory: URL) throws -> Bool {
        let root = directory.appending(path: "ChecklistAlarms", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let key = SHA256.hash(data: try encoder.encode(id)).map { String(format: "%02x", $0) }.joined()
        do {
            try Data().write(to: root.appending(path: key), options: .withoutOverwriting)
            return true
        } catch CocoaError.fileWriteFileExists { return false }
    }

    func tick(at now: Date, zone: TimeZone) {
        guard let workspace else { return }
        if self.zone != zone { update(workspace, zone: zone) }
        if let visible, !visible.due(at: now) { self.visible = nil }
        guard visible == nil, next.map({ $0 <= now }) ?? true else { return }
        do {
            for alarm in plan where !claimed.contains(alarm.id) {
                if alarm.id.instant > now { next = alarm.id.instant; break }
                let first = try claim(alarm.id, in: workspace.profileDirectory)
                claimed.insert(alarm.id)
                if first && alarm.due(at: now) {
                    visible = alarm
                    break
                }
            }
            if failed { failed = false }
        } catch {
            if !failed { failed = true }
        }
    }

    func dismiss(_ alarm: ChecklistAlarm) {
        if visible?.id == alarm.id { visible = nil }
    }
}

struct AccountChecklistBanner: View {
    @ObservedObject var delivery: AccountChecklistAlarms
    @Environment(\.locale) private var locale
    @Environment(\.controlActiveState) private var active

    var body: some View {
        let ru = locale.language.languageCode?.identifier == "ru"
        VStack(spacing: 0) {
            if let alarm = delivery.visible {
                HStack(spacing: 10) {
                    Image(systemName: "bell.fill").foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: alarm.title).fontWeight(.medium).lineLimit(2).help(alarm.title)
                        Text(verbatim: alarm.taskTitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Text(alarm.id.instant, style: .time).monospacedDigit()
                    Button(ru ? "Закрыть" : "Dismiss") { delivery.dismiss(alarm) }
                        .accessibilityIdentifier("DismissItemAlarm")
                }
                .padding(10).background(Color.accentColor.opacity(0.08))
                .accessibilityElement(children: .contain).accessibilityIdentifier("ItemAlarm")
                Divider()
            }
            if delivery.failed {
                Text(ru ? "Не удалось сохранить статус напоминания." : "Could not save reminder delivery on this Mac.")
                    .foregroundStyle(.red).padding(8)
            }
        }
        .task(id: active) {
            guard active == .key else { return }
            while !Task.isCancelled {
                delivery.tick(at: Date(), zone: .current)
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
            }
        }
    }
}
