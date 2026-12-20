import Foundation
import Security

protocol CredentialVault: Sendable {
    func read(_ key: String) throws -> String?
    func save(_ secret: String, for key: String) throws
    func remove(_ key: String) throws
}

/// A private keychain namespace per installation root also separates QA launches.
/// The bearer token never reaches this adapter.
struct DeviceKeychain: CredentialVault {
    let service: String

    init(root: URL) {
        service = "Taskovsky.sessions." + digest(root.standardizedFileURL.path)
    }

    private func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service, kSecAttrAccount as String: key,
         kSecAttrSynchronizable as String: false]
    }

    func read(_ key: String) throws -> String? {
        var request = query(key)
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let bytes = result as? Data,
              let token = String(data: bytes, encoding: .utf8) else { throw ServerError.credentials }
        return token
    }

    func save(_ secret: String, for key: String) throws {
        let attributes: [String: Any] = [
            kSecValueData as String: Data(secret.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let existing = query(key)
        let status = SecItemUpdate(existing as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let item = existing.merging(attributes) { _, new in new }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw ServerError.credentials }
        } else if status != errSecSuccess { throw ServerError.credentials }
    }

    func remove(_ key: String) throws {
        let status = SecItemDelete(query(key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw ServerError.credentials }
    }
}

struct Installation {
    let root: URL
    var marker: URL { root.appending(path: "active-account.json") }

    func device(for origin: ServerOrigin, create: Bool) throws -> UUID {
        let directory = root.appending(path: "Devices")
        let path = directory.appending(path: origin.directory)
        if create && !FileManager.default.fileExists(atPath: path.path) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            do { try Data(UUID().uuidString.lowercased().utf8).write(to: path, options: .withoutOverwriting) }
            catch CocoaError.fileWriteFileExists {}
        }
        guard let device = UUID(uuidString: try String(contentsOf: path, encoding: .utf8)) else {
            throw ServerError.identity
        }
        return device
    }
}
