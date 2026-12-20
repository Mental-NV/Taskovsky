import Foundation

public enum ServerError: Error, Equatable, Sendable {
    case response(status: Int, code: String, retryAfter: Int?)
    case invalidResponse, identity, reauthenticate, inProgress, credentials
}

protocol ServerTransport: Sendable {
    func send(_ method: String, path: String, body: Data?, access: String?, expected: Int) async throws -> Data
}

final class DirectTransport: ServerTransport, Sendable {
    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private let origin: ServerOrigin
    private let session: URLSession

    init(origin: ServerOrigin) {
        self.origin = origin
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.connectionProxyDictionary = [:]
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 30
        session = URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
    }

    deinit { session.invalidateAndCancel() }

    func send(_ method: String, path: String, body: Data? = nil, access: String? = nil, expected: Int = 200) async throws -> Data {
        guard path.first == "/", !path.hasPrefix("//"), let url = URL(string: origin.value + path),
              url.host() == origin.url.host(), url.port == origin.url.port else { throw ServerError.invalidResponse }
        guard (body?.count ?? 0) <= 8 * 1024 * 1024 else { throw WireError.tooLarge }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        if body != nil { request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type") }
        if let access { request.setValue("Bearer " + access, forHTTPHeaderField: "Authorization") }
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw ServerError.invalidResponse }
        let limit = 24 * 1024 * 1024
        guard http.expectedContentLength <= limit else { bytes.task.cancel(); throw WireError.tooLarge }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { bytes.task.cancel(); throw WireError.tooLarge }
            data.append(byte)
        }
        guard http.statusCode == expected else {
            let code = (try? WireValue.parse(data))?["code"]?.string ?? "http_error"
            let retry = http.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init)
            throw ServerError.response(status: http.statusCode, code: code, retryAfter: retry)
        }
        return data
    }
}
