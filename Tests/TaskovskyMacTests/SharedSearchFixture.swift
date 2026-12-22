import Foundation
@testable import TaskovskySync
import XCTest

/// Two other devices drive invitations and membership on the disposable
/// service. The Mac under test only reads the shared endpoints.
struct SharedSearchDevice: Sendable {
    let http: DirectTransport
    let email: String
    let password: String
    let account: String
    let access: String

    static func register() async throws -> Self {
        guard ProcessInfo.processInfo.environment["TASKOVSKY_DISPOSABLE_FIXTURE"] != nil else {
            throw XCTSkip("Requires the disposable TaskovskyNet fixture")
        }
        let http = try DirectTransport(origin: ServerOrigin("http://127.0.0.1:55433"))
        let email = UUID().uuidString.lowercased() + "@example.invalid"
        let password = UUID().uuidString
        var auth: [String: WireValue] = ["email": .string(email), "password": .string(password)]
        let account = try await http.send("POST", path: "/v1/accounts", body: WireValue.object(auth).encoded(),
                                          access: nil, expected: 201)
        let id = try XCTUnwrap(WireValue.parse(account)["accountId"]?.string)
        auth["deviceId"] = .string(UUID().uuidString.lowercased())
        let login = try await http.send("POST", path: "/v1/sessions", body: WireValue.object(auth).encoded(),
                                        access: nil, expected: 200)
        let token = try XCTUnwrap(WireValue.parse(login)["accessToken"]?.string)
        for version in [2, 3] {
            _ = try await http.send("POST", path: "/v\(version)/me/upgrade", body: Data("{}".utf8),
                                    access: token, expected: 200)
        }
        return Self(http: http, email: email, password: password, account: id, access: token)
    }

    func read(_ path: String) async throws -> WireValue {
        let response = try await http.send("GET", path: "/v3/me/" + path, body: nil, access: access, expected: 200)
        return try WireValue.parse(response)
    }

    func logout() async throws {
        _ = try await http.send("DELETE", path: "/v1/sessions/current", body: nil, access: access, expected: 204)
    }

    func command(_ list: String, _ action: String, _ fields: [String: WireValue]) async throws {
        let body = WireValue.object(["requestId": .string(UUID().uuidString.lowercased()),
                                     "action": .string(action), "data": .object(fields)])
        let response = try await http.send("POST", path: "/v3/me/shared/" + list, body: body.encoded(),
                                           access: access, expected: 200)
        XCTAssertEqual(try WireValue.parse(response)["applied"], .bool(true))
    }

    func taskPayload(_ id: String, title: String) -> WireValue {
        .object([
            "projectId": .string(id), "title": .string(title), "content": .string("**Chart 4**"),
            "priority": .integer(3), "status": .string("open"), "lifecycle": .string("active"),
            "sortOrder": .string("1"), "completedAt": .null, "checklist": .array([]), "schedule": .null,
            "reminders": .array([]), "columnId": .null, "parentId": .null, "cardOrder": .string("0"),
            "siblingOrder": .string("0"), "tagIds": .array([]), "itemType": .string("task"), "pinned": .bool(false),
            "progress": .integer(0)
        ])
    }

    func seed(_ id: String, name: String, task: String, invitee: Self) async throws {
        try await command(id, "create", ["name": .string(name)])
        let payload = taskPayload(id, title: "Review the mooring survey")
        try await command(id, "task", ["taskId": .string(task), "baseVersion": .null, "payload": payload])
        try await command(id, "comment", ["taskId": .string(task), "commentId": .string(UUID().uuidString.lowercased()),
                                          "baseVersion": .null, "body": .string("Soundings confirmed")])
        let value = "Survey log for " + name
        let bytes = Data(value.utf8)
        let chunk = WireValue.object(["byteLength": .integer(Int64(bytes.count)), "data": .string(bytes.base64EncodedString())])
        _ = try await http.send("PUT", path: "/v3/me/files/" + digest(value) + "/chunks/0", body: chunk.encoded(),
                                access: access, expected: 200)
        try await command(id, "file", ["taskId": .string(task), "fileId": .string(UUID().uuidString.lowercased()),
                                       "commentId": .null, "name": .string(name + ".txt"),
                                       "mediaType": .string("text/plain"), "sha256": .string(digest(value))])
        try await command(id, "invite", ["email": .string(invitee.email), "permission": .string("read")])
    }
}

actor SharedSearchTransport: ServerTransport {
    let http: DirectTransport
    private var offline = false
    private var beforeDetail: (@Sendable () async throws -> Void)?
    private(set) var details = [String]()
    private(set) var writes = 0

    init(_ origin: ServerOrigin) { http = DirectTransport(origin: origin) }
    func disconnect(_ value: Bool) { offline = value }
    func intercept(_ action: @Sendable @escaping () async throws -> Void) { beforeDetail = action }

    func send(_ method: String, path: String, body: Data?, access: String?, expected: Int) async throws -> Data {
        guard !offline else { throw URLError(.notConnectedToInternet) }
        if path.hasPrefix("/v3/me/shared/") {
            if method == "GET" { details.append(path) } else { writes += 1 }
            if let action = beforeDetail {
                beforeDetail = nil
                try await action()
            }
        }
        return try await http.send(method, path: path, body: body, access: access, expected: expected)
    }
}
