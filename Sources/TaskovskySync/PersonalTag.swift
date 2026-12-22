import Foundation

/// A v3 personal tag keeps its record ID when its name, color or parent changes.
public struct PersonalTag: Sendable {
    public enum Issue: Error, Equatable { case empty, invalidName, duplicate, color, depth }
    public let session: UUID
    public let original: AccountRecord?
    public let key: RecordKey
    public let parents: [AccountRecord]
    public let allowsParent: Bool
    public var name: String
    public var color: String?
    public var parent: String?
    let generation: String
    private let tags: [AccountRecord]

    public init?(_ owner: AccountWorkspace, original: AccountRecord? = nil, parent: String? = nil, name: String = "") {
        guard owner.state.schema == 3, !owner.state.paused else { return nil }
        session = owner.session
        generation = owner.state.generation
        self.original = original
        if let original {
            guard original.key.kind == "tag", original.key.scope == .personal, !original.deleted,
                  owner.state.records[original.key]?.version == original.version,
                  owner.state.records[original.key]?.payload == original.payload else { return nil }
            key = original.key
        } else {
            guard let id = try? RecordKey(profile: owner.profile, scope: .personal, kind: "tag",
                                          id: UUID().uuidString.lowercased()) else { return nil }
            key = id
        }
        let source = owner.state.records.values.filter { $0.key.kind == "tag" && !$0.deleted }
        tags = source
        let own = key.id
        parents = source.filter { $0.key.id != own && $0.payload["parentTagId"]?.string == nil }.sorted(by: Self.precedes)
        allowsParent = !source.contains { $0.payload["parentTagId"]?.string == own }
        self.name = original?.payload["name"]?.string ?? name
        color = original?.payload["color"]?.string
        self.parent = original?.payload["parentTagId"]?.string ?? parent
    }

    static func ordered(in state: ReplicaSnapshot) -> [AccountRecord] {
        guard state.schema == 3 else { return [] }
        let labels = state.records.values.filter { $0.key.kind == "tag" && !$0.deleted }.sorted(by: precedes)
        let children = Dictionary(grouping: labels, by: { $0.payload["parentTagId"]?.string })
        return (children[nil] ?? []).flatMap { [$0] + (children[$0.key.id] ?? []) }
    }

    static func precedes(_ a: AccountRecord, _ b: AccountRecord) -> Bool {
        let x = a.rank ?? 0, y = b.rank ?? 0
        return x == y ? a.key.id.utf16.lexicographicallyPrecedes(b.key.id.utf16) : x < y
    }

    // StringComparison.OrdinalIgnoreCase compares one scalar at a time,
    // with no canonical normalization or expansions such as ß to SS.
    static func ordinalUpper(_ scalar: Unicode.Scalar) -> UInt32 {
        switch scalar.value {
        case 0x131, 0x17F: return scalar.value // no crossing to ASCII
        // The .NET 10 reference leaves these newer letters unchanged.
        case 0x16EBB...0x16ED3: return scalar.value
        default: break
        }
        let upper = scalar.properties.uppercaseMapping.unicodeScalars
        if upper.count == 1, let value = upper.first { return value.value }
        // Greek iota subscripts have a single titlecase form.
        let title = scalar.properties.titlecaseMapping.unicodeScalars
        return title.count == 1 ? title.first?.value ?? scalar.value : scalar.value
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var issue: Issue? { check(tags) }

    private func check(_ all: [AccountRecord]) -> Issue? {
        let value = trimmed
        guard !value.isEmpty else { return .empty }
        if original?.payload["name"]?.string?.utf8.elementsEqual(value.utf8) != true,
           !CaptureReference.validNewTag(value) { return .invalidName }
        let folded = value.unicodeScalars.map(Self.ordinalUpper)
        if all.contains(where: {
            $0.key != key && $0.payload["name"]?.string?.unicodeScalars.map(Self.ordinalUpper) == folded
        }) { return .duplicate }
        if let color, color.first != "#" || color.utf8.count != 7 ||
            color.dropFirst().contains(where: { !$0.isASCII || !$0.isHexDigit }) { return .color }
        if let parent {
            guard parent != key.id, !all.contains(where: { $0.payload["parentTagId"]?.string == key.id }),
                  all.contains(where: { $0.key.id == parent && $0.payload["parentTagId"]?.string == nil }) else {
                return .depth
            }
        }
        return nil
    }

    func change(in state: ReplicaSnapshot) throws -> WireValue? {
        let current = state.records[key]
        guard state.schema == 3, !state.paused, generation == state.generation,
              current?.version == original?.version,
              try current?.payload.encoded() == original?.payload.encoded() else { throw ReplicaError.staleRecord }
        let all = state.records.values.filter { $0.key.kind == "tag" && !$0.deleted }
        if let issue = check(all) { throw issue }
        var fields = current?.payload.object ?? [:]
        if current == nil {
            let last = all.compactMap(\.rank).max() ?? -1
            fields["sortOrder"] = .string(String(last == .max ? last : last + 1))
        }
        fields["name"] = .string(trimmed)
        fields["color"] = color.map(WireValue.string) ?? .null
        fields["parentTagId"] = parent.map(WireValue.string) ?? .null
        let result = WireValue.object(fields)
        return try result.encoded() == current?.payload.encoded() ? nil : result
    }
}

extension AccountRecord {
    public var tagName: String? { key.kind == "tag" ? payload["name"]?.string : nil }
    public var tagColor: String? { key.kind == "tag" ? payload["color"]?.string : nil }
    public var tagParent: String? { key.kind == "tag" ? payload["parentTagId"]?.string : nil }
}
