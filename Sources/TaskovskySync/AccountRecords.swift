import CryptoKit
import Foundation

public struct ServerOrigin: Hashable, Sendable {
    public let url: URL
    public var value: String { url.absoluteString }
    var directory: String { digest(value) }

    public init(_ input: String) throws {
        guard input.range(of: #"(?i)\Ahttps?://[^/?#@\\%\s]+/?\z"#, options: .regularExpression) != nil,
              let parts = URLComponents(string: input), let scheme = parts.scheme?.lowercased(),
              let address = parts.encodedHost?.lowercased(), !address.isEmpty,
              !address.contains("%"), !input.hasSuffix(":"), !input.hasSuffix(":/"),
              (1...65535).contains(parts.port ?? 443) else { throw WireError.unsupported("origin") }
        let host: String
        if address.hasPrefix("[") {
            var binary = in6_addr()
            var output = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            guard address.hasSuffix("]"),
                  inet_pton(AF_INET6, String(address.dropFirst().dropLast()), &binary) == 1,
                  inet_ntop(AF_INET6, &binary, &output, socklen_t(INET6_ADDRSTRLEN)) != nil else {
                throw WireError.unsupported("origin")
            }
            host = "[" + String(cString: output) + "]"
        } else {
            guard address.range(of: #"\A[a-z0-9_-]+(?:\.[a-z0-9_-]+)*\.?\z"#, options: .regularExpression) != nil else {
                throw WireError.unsupported("origin")
            }
            host = address
        }
        if scheme == "http" {
            guard input.range(of: #"(?i)\Ahttp://(localhost|127\.0\.0\.1|\[::1\])(:[0-9]+)?/?\z"#,
                              options: .regularExpression) != nil else { throw WireError.unsupported("origin") }
        }
        let port = parts.port.flatMap { $0 == (scheme == "https" ? 443 : 80) ? nil : ":\($0)" } ?? ""
        guard let url = URL(string: "\(scheme)://\(host)\(port)") else { throw WireError.unsupported("origin") }
        self.url = url
    }
}

func digest(_ value: String) -> String {
    SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
}

public struct ProfileID: Hashable, Sendable {
    public let origin: ServerOrigin
    public let account: UUID

    public init(origin: ServerOrigin, account: UUID) {
        self.origin = origin
        self.account = account
    }
}

public struct RecordKey: Hashable, Sendable {
    public enum Scope: Hashable, Sendable {
        case personal
        case shared(list: UUID)
    }

    public let profile: ProfileID
    public let scope: Scope
    public let kind: String
    public let id: String

    public init(profile: ProfileID, scope: Scope, kind: String, id: String) throws {
        let contract = try Contract.load(3)
        try contract.validate("Kind", .string(kind))
        try contract.validate("EntityId", .string(id))
        self.profile = profile
        self.scope = scope
        self.kind = kind
        self.id = id
    }
}

/// A confirmed full image. Expose typed fields without reducing the stored
/// record to those fields. A tombstone retains its identity and version.
public struct AccountRecord: Sendable {
    public let key: RecordKey
    public let version: Int64
    public let schema: Int64
    let payload: WireValue

    public internal(set) var occurrence: PersonalTaskOccurrence?
    public private(set) var eventIndex: Int?
    public private(set) var activityDay: AccountDay?
    public private(set) var activityDone = false
    public private(set) var calendarStep: PersonalChecklist.Entry?
    private(set) var activityCheckIn: WireValue?
    private(set) var eventSource: WireValue?

    /// Calendar rows share their owner's durable key. Only the view identity
    /// includes the occurrence index or civil day. Projections never enter the record map.
    public var calendarID: String {
        if let step = calendarStep { return "checklist:" + key.id + ":" + step.id }
        if key.kind == "focusRecord" { return "focusRecord:" + key.id }
        if let day = activityDay { return key.kind + ":" + key.id + ":" + day.value }
        return (key.kind == "event" ? "event:" : "") + key.id + (eventIndex.map { ":\($0)" } ?? "")
    }

    func onCalendarDay(_ day: AccountDay, done: Bool = false, checkIn: WireValue? = nil) -> Self {
        var row = self
        row.activityDay = day
        row.activityDone = done
        row.activityCheckIn = checkIn
        return row
    }

    /// Keep a virtual series head intact when routing a projected step to detail.
    public var calendarOwner: Self {
        var row = self
        row.calendarStep = nil
        return row
    }

    func onCalendarStep(_ step: PersonalChecklist.Entry) -> Self {
        var row = self
        row.calendarStep = step
        return row
    }

    public var calendarTitle: String? {
        if let step = calendarStep { return step.title }
        return activityDay == nil || key.kind == "focusRecord" ? title : payload["name"]?.string
    }

    init(event root: AccountRecord, index: Int, fields: WireValue) {
        key = root.key
        version = root.version
        schema = root.schema
        eventIndex = index
        eventSource = root.payload
        var value = fields.object ?? [:]
        value["sortOrder"] = root.payload["sortOrder"]
        payload = .object(value)
    }
    public var deleted: Bool { payload == .null }
    public var title: String? { payload["title"]?.string }
    public var priority: CapturePriority? { payload["priority"]?.integer.flatMap(CapturePriority.init(rawValue:)) }
    public var content: String? { payload["content"]?.string }
    public var projectID: String? { payload["projectId"]?.string }
    public var rank: Int64? { payload["sortOrder"]?.string.flatMap(Int64.init) }
    public var isInbox: Bool { key.kind == "project" && payload["isInbox"] == .bool(true) }

    init(image: WireValue, profile: ProfileID, contract: Contract, scope: RecordKey.Scope = .personal) throws {
        try contract.validate("Entity", image)
        guard let kind = image["kind"]?.string, let id = image["entityId"]?.string,
              let version = image["version"]?.string.flatMap(Int64.init), let payload = image["payload"] else {
            throw WireError.unsupported("Entity")
        }
        key = try RecordKey(profile: profile, scope: scope, kind: kind, id: id)
        self.version = version
        self.schema = contract.version
        self.payload = payload
    }

    func retitled(_ title: String) throws -> Mutation {
        var edit = PersonalTaskText(self)
        edit.title = title
        return try edit.mutation(for: self)
    }
}

struct Mutation: Sendable {
    enum Operation: String, CaseIterable, Sendable {
        case put, delete, completeOccurrence, skipOccurrence, editOccurrence, copySeries
        case restoreRepeatingTask, purgeTrashedSeries, mergeTag, startTaskRepeat
        case moveTaskBranchToChecklist, removeSection, moveSection

        var target: String? {
            switch self {
            case .put, .delete: return nil
            case .mergeTag: return "tag"
            case .startTaskRepeat, .moveTaskBranchToChecklist: return "task"
            case .removeSection, .moveSection: return "column"
            default: return "series"
            }
        }
    }

    let id: UUID
    let key: RecordKey
    let payload: WireValue
    let bytes: Data

    init(key: RecordKey, schema: Int64, base: Int64?, operation: Operation, payload: WireValue,
         dependencies: [UUID] = [], id: UUID = UUID()) throws {
        let contract = try Contract.load(schema)
        guard key.scope == .personal, contract.accepts("Kind", .string(key.kind)),
              base.map({ $0 > 0 }) ?? true, dependencies.count <= 20, Set(dependencies).count == dependencies.count,
              !dependencies.contains(id) else { throw WireError.unsupported("mutation") }
        switch operation {
        case .put:
            guard contract.acceptsPayload(key.kind, payload),
                  !(schema == 3 && key.kind == "task" && base == nil && key.id.hasPrefix("occ_")) else {
                throw WireError.unsupported(key.kind)
            }
            let expected: String?
            switch key.kind {
            case "preference": expected = payload["key"]?.string
            case "matrixSettings": expected = "matrix"
            case "viewSort": expected = digest((payload["view"]?.string ?? "") + "/" + (payload["targetId"]?.string ?? ""))
            case "checkIn": expected = digest((payload["habitId"]?.string ?? "") + "/" + (payload["date"]?.string ?? ""))
            default: expected = nil
            }
            if let expected, key.id != expected { throw WireError.unsupported("entityId") }
        case .delete:
            guard base != nil, payload == .null else { throw WireError.unsupported("delete") }
        default:
            guard schema == 3, operation.target == key.kind, (base == nil) == (operation == .copySeries) else {
                throw WireError.unsupported("operation")
            }
            if operation == .purgeTrashedSeries {
                guard payload == .object([:]) else { throw WireError.unsupported("purgeTrashedSeries") }
            } else {
                let name = operation.rawValue
                try contract.validate(name.prefix(1).uppercased() + name.dropFirst(), payload)
            }
        }
        self.key = key
        self.id = id
        self.payload = payload
        bytes = try WireValue.object([
            "mutationId": .string(id.uuidString.lowercased()), "operation": .string(operation.rawValue),
            "kind": .string(key.kind), "entityId": .string(key.id), "schemaVersion": .integer(schema),
            "baseVersion": base.map { .string(String($0)) } ?? .null,
            "dependsOn": .array(dependencies.map { .string($0.uuidString.lowercased()) }), "payload": payload
        ]).encoded()
        guard bytes.count <= 8 * 1024 * 1024 else { throw WireError.tooLarge }
    }
}
