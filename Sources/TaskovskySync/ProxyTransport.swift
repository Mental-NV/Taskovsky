import Foundation
#if os(macOS)
import MacProxyHTTP

struct ProxyTransport: ServerTransport {
    let origin: ServerOrigin
    let endpoint: String
    let user: String
    let password: String

    init(origin: ServerOrigin, settings: ConnectionSettings) throws {
        let settings = try settings.validated(for: origin)
        guard settings.mode == .manual else { throw ConnectionError.invalidSettings }
        self.origin = origin
        endpoint = "http://" + settings.address + ":" + settings.port
        user = settings.domain.isEmpty ? settings.user : settings.domain + "\\" + settings.user
        password = settings.password
    }

    // The blocking handle belongs to one dispatch job. Cancellation only
    // touches its atomic flag and the job retains the handle until completion.
    private final class Transfer: @unchecked Sendable {
        let handle: OpaquePointer
        init() throws {
            guard let handle = tv_proxy_create() else { throw URLError(.cannotLoadFromNetwork) }
            self.handle = handle
        }
        deinit { tv_proxy_destroy(handle) }
    }

    func send(_ method: String, path: String, body: Data?, access: String?, expected: Int) async throws -> Data {
        let url = try origin.requestURL(path, body: body)
        let auth = access.map { "Authorization: Bearer " + $0 } ?? ""
        guard auth.rangeOfCharacter(from: .controlCharacters) == nil else { throw ServerError.invalidResponse }
        let transfer = try Transfer()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { response in
                DispatchQueue.global(qos: .utility).async {
                    var result = TVProxyResponse()
                    let status = (body ?? Data()).withUnsafeBytes { raw in
                        tv_proxy_send(transfer.handle, endpoint, user, password, method, url.absoluteString, auth,
                                      body == nil ? nil : raw.bindMemory(to: UInt8.self).baseAddress, raw.count, &result)
                    }
                    do {
                        switch status {
                        case TVProxySuccess: break
                        case TVProxyCancelled: throw CancellationError()
                        case TVProxyTooLarge: throw WireError.tooLarge
                        case TVProxyTimedOut: throw URLError(.timedOut)
                        case TVProxyLost: throw URLError(.networkConnectionLost)
                        case TVProxySetupFailed: throw ConnectionError.invalidSettings
                        default: throw URLError(.cannotConnectToHost)
                        }
                        let bytes = result.bytes.map { Data(bytes: $0, count: result.count) } ?? Data()
                        withExtendedLifetime(transfer) {}
                        try validateResponse(status: result.status, expected: expected, data: bytes,
                                             retry: result.retryAfter > 0 ? result.retryAfter : nil)
                        response.resume(returning: bytes)
                    } catch { response.resume(throwing: error) }
                }
            }
        } onCancel: { tv_proxy_cancel(transfer.handle) }
    }
}
#endif

extension ServerOrigin {
    func requestURL(_ path: String, body: Data?) throws -> URL {
        guard path.first == "/", !path.hasPrefix("//"), let request = URL(string: value + path),
              request.host() == url.host(), request.port == url.port, request.scheme == url.scheme else {
            throw ServerError.invalidResponse
        }
        guard (body?.count ?? 0) <= 8 * 1024 * 1024 else { throw WireError.tooLarge }
        return request
    }

    func connection(_ settings: ConnectionSettings) throws -> any ServerTransport {
        switch settings.mode {
        case .none: return DirectTransport(origin: self)
        case .system: return DirectTransport(origin: self, system: url.scheme == "https")
        case .manual:
            #if os(macOS)
            return try ProxyTransport(origin: self, settings: settings)
            #else
            throw ConnectionError.unsupportedPlatform
            #endif
        }
    }
}

func validateResponse(status: Int, expected: Int, data: Data, retry: Int?) throws {
    guard status != expected else { return }
    let code = (try? WireValue.parse(data))?["code"]?.string ?? "http_error"
    throw ServerError.response(status: status, code: code, retryAfter: retry)
}

extension ServerTransport {
    func ready() async throws -> Bool {
        do {
            let result = try await send("GET", path: "/health/ready", body: nil, access: nil, expected: 200)
            guard try WireValue.parse(result)["status"] == .string("ready") else { throw ServerError.invalidResponse }
            return true
        } catch ServerError.response(503, _, _) { return false }
    }
}
