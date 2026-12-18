@testable import Authgear
import XCTest

/// A fake server for one test: answers requests with scripted responses, and records them.
/// Each server has its own host and URLSession, so a request is only ever answered by the server of the test that sent it.
/// Call `close()` in `tearDown`.
final class StubServer {
    struct Response {
        let status: Int
        let body: String
        var headers: [String: String] = ["Content-Type": "application/json"]
    }

    struct Request {
        let method: String
        let url: URL
        let headers: [String: String]
        let body: Data
    }

    let host: String
    let urlSession: URLSession
    var endpoint: String {
        "https://\(host)"
    }

    private let lock = NSLock()
    private var responses: [String: Response] = [:]
    private var recorded: [Request] = []

    init() {
        host = "\(UUID().uuidString.lowercased()).authgear.test"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        urlSession = URLSession(configuration: configuration)
        StubURLProtocol.register(self)
    }

    /// Answers every `method` request to `path` with `response`. A request with no response fails with `URLError(.unsupportedURL)`.
    func respond(to method: String, _ path: String, with response: Response) {
        lock.lock()
        defer { lock.unlock() }
        responses["\(method) \(path)"] = response
    }

    /// Serves the discovery document that the SDK reads before it calls an OIDC endpoint.
    func respondWithOpenIDConfiguration() {
        respond(to: "GET", "/.well-known/openid-configuration", with: .init(status: 200, body: """
        {"authorization_endpoint": "\(endpoint)/oauth2/authorize", "token_endpoint": "\(endpoint)/oauth2/token",
         "userinfo_endpoint": "\(endpoint)/oauth2/userinfo", "revocation_endpoint": "\(endpoint)/oauth2/revoke",
         "end_session_endpoint": "\(endpoint)/oauth2/end_session"}
        """))
    }

    /// The requests received, in order, including those that got no response.
    var requests: [Request] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func close() {
        StubURLProtocol.unregister(self)
        urlSession.invalidateAndCancel()
    }

    fileprivate func handle(_ request: Request) -> Response? {
        lock.lock()
        defer { lock.unlock() }
        recorded.append(request)
        return responses["\(request.method) \(request.url.path)"]
    }
}

/// A real `Authgear` whose only fakes are the transport (`server`) and the DPoP provider, as the test bundle has no keychain.
func makeTestAuthgear(
    clientId: String = "client-id",
    tokenStorage: TokenStorage = TransientTokenStorage(),
    isSSOEnabled: Bool = false,
    preAuthenticatedURLEnabled: Bool = false,
    app2AppOptions: App2AppOptions = App2AppOptions(isEnabled: false, authorizationEndpoint: nil),
    dpopProvider: DPoPProvider = FakeDPoPProvider()
) -> (authgear: Authgear, server: StubServer) {
    let server = StubServer()
    let authgear = Authgear(
        clientId: clientId,
        endpoint: server.endpoint,
        tokenStorage: tokenStorage,
        uiImplementation: ASWebAuthenticationSessionUIImplementation(),
        urlSession: server.urlSession,
        isSSOEnabled: isSSOEnabled,
        preAuthenticatedURLEnabled: preAuthenticatedURLEnabled,
        name: server.host,
        app2AppOptions: app2AppOptions,
        dpopProvider: dpopProvider
    )
    return (authgear, server)
}

/// Signs each request with a proof that shows what it signed, and returns a fixed thumbprint.
struct FakeDPoPProvider: DPoPProvider {
    func generateDPoPProof(htm: String, htu: String) throws -> String? {
        "proof \(htm) \(htu)"
    }

    func computeJKT() throws -> String? {
        "the-jkt"
    }
}

/// A form decoded with Go's url.ParseQuery rules: + is a space. Fails the test if a key is sent twice.
func serverForm(_ data: Data, file: StaticString = #filePath, line: UInt = #line) -> [String: String] {
    var result = [String: String]()
    for pair in String(data: data, encoding: .utf8)!.split(separator: "&") {
        let parts = pair.split(separator: "=", maxSplits: 1).map {
            String($0).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? String($0)
        }
        XCTAssertNil(result[parts[0]], "\(parts[0]) is sent twice", file: file, line: line)
        result[parts[0]] = parts.count > 1 ? parts[1] : ""
    }
    return result
}

private final class StubURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var servers: [String: StubServer] = [:]

    static func register(_ server: StubServer) {
        lock.lock()
        defer { lock.unlock() }
        servers[server.host] = server
    }

    static func unregister(_ server: StubServer) {
        lock.lock()
        defer { lock.unlock() }
        servers[server.host] = nil
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let url = request.url!
        let server: StubServer? = {
            Self.lock.lock()
            defer { Self.lock.unlock() }
            return Self.servers[url.host ?? ""]
        }()
        let response = server?.handle(StubServer.Request(
            method: request.httpMethod ?? "GET",
            url: url,
            headers: request.allHTTPHeaderFields ?? [:],
            body: Self.body(of: request)
        ))
        guard let response = response else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let httpResponse = HTTPURLResponse(url: url, statusCode: response.status, httpVersion: "HTTP/1.1", headerFields: response.headers)!
        client?.urlProtocol(self, didReceive: httpResponse, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(response.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// URLSession hands the body to a URLProtocol as a stream, not as httpBody.
    private static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else {
            return Data()
        }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 {
                break
            }
            data.append(buffer, count: count)
        }
        return data
    }
}
