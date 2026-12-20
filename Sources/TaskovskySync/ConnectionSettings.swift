import Foundation

public enum ConnectionError: Error, Equatable, Sendable {
    case address, port, user, password, domain, localProxyRequired, unsupportedPlatform, invalidSettings
}

public struct ConnectionSettings: Equatable, Sendable {
    public enum Mode: String, Sendable { case none, manual, system }
    public var mode: Mode = .none
    public var address = ""
    public var port = ""
    public var user = ""
    public var password = ""
    public var domain = ""

    public init() {}

    public func validated(for origin: ServerOrigin) throws -> Self {
        var result = self
        result.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        result.user = user.trimmingCharacters(in: .whitespacesAndNewlines)
        result.domain = domain.trimmingCharacters(in: .whitespacesAndNewlines)
        guard mode == .manual else { return result }
        let host = result.address
        guard !host.isEmpty, !host.contains("/"), !host.contains("\\"),
              !host.contains("@"), !host.contains("?"), !host.contains("#"),
              !host.contains("%"), host.rangeOfCharacter(from: .controlCharacters) == nil else { throw ConnectionError.address }
        let literal = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
        guard let parts = URLComponents(string: "https://" + literal), parts.port == nil,
              !literal.hasSuffix(":"), let address = parts.encodedHost?.lowercased(),
              let checked = try? ServerOrigin("https://" + address), checked.url.host() != nil else {
            throw ConnectionError.address
        }
        if !address.hasPrefix("[") {
            let labels = address.split(separator: ".", omittingEmptySubsequences: false)
            guard address.utf8.count <= 254, labels.allSatisfy({ !$0.isEmpty && $0.utf8.count <= 63 &&
                !$0.hasPrefix("-") && !$0.hasSuffix("-") }) else { throw ConnectionError.address }
        }
        result.address = address
        guard port.utf8.allSatisfy({ (48...57).contains($0) }), let number = UInt16(port), number > 0 else {
            throw ConnectionError.port
        }
        result.port = String(number)
        if result.user.isEmpty && (!password.isEmpty || !result.domain.isEmpty) { throw ConnectionError.user }
        if result.user.rangeOfCharacter(from: .controlCharacters) != nil { throw ConnectionError.user }
        if result.domain.rangeOfCharacter(from: .controlCharacters) != nil { throw ConnectionError.domain }
        if password.contains("\0") { throw ConnectionError.password }
        if origin.url.scheme == "http" && !["127.0.0.1", "localhost", "[::1]"].contains(address) {
            throw ConnectionError.localProxyRequired
        }
        return result
    }
}

struct ConnectionStore {
    let root: URL
    let vault: any CredentialVault

    private func file(_ origin: ServerOrigin) -> URL {
        root.appending(path: "Connections").appending(path: origin.directory)
    }

    private func key(_ origin: ServerOrigin, _ id: UUID) -> String {
        "proxy/" + origin.directory + "/" + id.uuidString
    }

    func read(_ origin: ServerOrigin, initialize: Bool = false) throws -> ConnectionSettings {
        let url = file(origin)
        var result = ConnectionSettings()
        guard FileManager.default.fileExists(atPath: url.path) else {
            if FileManager.default.fileExists(atPath: root.appending(path: "Profiles").appending(path: origin.directory).path) {
                result.mode = .system
            }
            if initialize { try save(result, for: origin) }
            return result
        }
        let marker = try WireValue.parse(Data(contentsOf: url))
        guard marker["origin"]?.string == origin.value, let raw = marker["mode"]?.string,
              let mode = ConnectionSettings.Mode(rawValue: raw) else { throw ConnectionError.invalidSettings }
        result.mode = mode
        if let id = marker["credential"]?.string.flatMap(UUID.init(uuidString:)) {
            guard let secret = try vault.read(key(origin, id)) else { throw ServerError.credentials }
            let fields = try WireValue.parse(Data(secret.utf8))
            guard let address = fields["address"]?.string, let port = fields["port"]?.string,
                  let user = fields["user"]?.string, let domain = fields["domain"]?.string,
                  let password = fields["password"]?.string else { throw ConnectionError.invalidSettings }
            result.address = address
            result.port = port
            result.user = user
            result.domain = domain
            result.password = password
        } else if mode == .manual || marker["credential"] != .null { throw ConnectionError.invalidSettings }
        return try result.validated(for: origin)
    }

    func save(_ input: ConnectionSettings, for origin: ServerOrigin) throws {
        let settings = try input.validated(for: origin)
        let url = file(origin)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let old = (try? WireValue.parse(Data(contentsOf: url)))?["credential"]?.string.flatMap(UUID.init(uuidString:))
        var credential: WireValue = .null
        // Stage the new credential under a separate key. A failed file
        // replacement leaves the previous settings readable and active.
        let id = UUID()
        if !settings.address.isEmpty || !settings.user.isEmpty || !settings.password.isEmpty ||
            !settings.domain.isEmpty || !settings.port.isEmpty {
            let data = try WireValue.object([
                "address": .string(settings.address), "port": .string(settings.port), "user": .string(settings.user),
                "password": .string(settings.password), "domain": .string(settings.domain)
            ]).encoded()
            try vault.save(String(decoding: data, as: UTF8.self), for: key(origin, id))
            credential = .string(id.uuidString.lowercased())
        }
        do {
            try WireValue.object(["origin": .string(origin.value), "mode": .string(settings.mode.rawValue),
                                  "credential": credential]).encoded().write(to: url, options: .atomic)
        } catch {
            if credential != .null { try? vault.remove(key(origin, id)) }
            throw error
        }
        if let old { try? vault.remove(key(origin, old)) }
    }
}
