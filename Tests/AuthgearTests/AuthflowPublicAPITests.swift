@testable import Authgear
import XCTest

/// Answers the requests of one test with scripted responses, and records them.
/// Each test gets its own host, so a request is only ever answered by the stub of the test that sent it.
private final class StubURLProtocol: URLProtocol {
    struct Response {
        let status: Int
        let body: String
    }

    struct Request {
        let method: String
        let url: URL
        let headers: [String: String]
        let body: Data
    }

    final class Stub {
        let responses: [String: Response]
        var requests: [Request] = []

        init(responses: [String: Response]) {
            self.responses = responses
        }
    }

    private static let lock = NSLock()
    private static var stubs: [String: Stub] = [:]

    static func register(_ stub: Stub, host: String) {
        lock.lock()
        defer { lock.unlock() }
        stubs[host] = stub
    }

    static func unregister(host: String) {
        lock.lock()
        defer { lock.unlock() }
        stubs[host] = nil
    }

    /// The requests the stub of `host` received, in order.
    static func requests(host: String) -> [Request] {
        lock.lock()
        defer { lock.unlock() }
        return stubs[host]?.requests ?? []
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let url = request.url!
        let response: Response? = {
            Self.lock.lock()
            defer { Self.lock.unlock() }
            guard let stub = Self.stubs[url.host ?? ""] else { return nil }
            stub.requests.append(Request(
                method: request.httpMethod ?? "GET",
                url: url,
                headers: request.allHTTPHeaderFields ?? [:],
                body: Self.body(of: request)
            ))
            return stub.responses[url.path]
        }()
        guard let response = response else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let httpResponse = HTTPURLResponse(url: url, statusCode: response.status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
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

/// The test bundle has no keychain, which the default provider keeps its key in.
private struct FakeDPoPProvider: DPoPProvider {
    func generateDPoPProof(htm: String, htu: String) throws -> String? {
        "proof \(htm) \(htu)"
    }

    func computeJKT() throws -> String? {
        "the-jkt"
    }
}

/// The HTTP requests the public methods that start a flow send, and what they decode from the responses.
/// Expected values come from oidc.md § Pushed Authorization Request and authentication-flow-api-reference.md.
final class AuthflowPublicAPITests: XCTestCase {
    private var host: String!
    private var authgear: Authgear!

    override func setUp() {
        super.setUp()
        host = "\(UUID().uuidString.lowercased()).authflow.test"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        authgear = Authgear(
            clientId: "client-id",
            endpoint: "https://\(host!)",
            tokenStorage: TransientTokenStorage(),
            uiImplementation: ASWebAuthenticationSessionUIImplementation(),
            urlSession: URLSession(configuration: configuration),
            isSSOEnabled: false,
            preAuthenticatedURLEnabled: false,
            name: "authflow-public-api-test",
            app2AppOptions: App2AppOptions(isEnabled: false, authorizationEndpoint: nil),
            dpopProvider: FakeDPoPProvider()
        )
    }

    override func tearDown() {
        StubURLProtocol.unregister(host: host)
        authgear = nil
        host = nil
        super.tearDown()
    }

    private func stub(par: StubURLProtocol.Response, create: StubURLProtocol.Response? = nil) {
        var responses: [String: StubURLProtocol.Response] = [
            "/.well-known/openid-configuration": .init(status: 200, body: """
            {"authorization_endpoint": "https://\(host!)/oauth2/authorize", "token_endpoint": "https://\(host!)/oauth2/token",
             "userinfo_endpoint": "https://\(host!)/oauth2/userinfo", "revocation_endpoint": "https://\(host!)/oauth2/revoke",
             "end_session_endpoint": "https://\(host!)/oauth2/end_session"}
            """),
            "/oauth2/par": par
        ]
        responses["/api/v1/authentication_flows"] = create
        StubURLProtocol.register(.init(responses: responses), host: host)
    }

    /// The requests sent to the API, without the discovery document the SDK reads first.
    private func apiRequests() -> [StubURLProtocol.Request] {
        StubURLProtocol.requests(host: host).filter { $0.url.path != "/.well-known/openid-configuration" }
    }

    /// A form decoded with Go's url.ParseQuery rules: + is a space.
    private func serverForm(_ data: Data) -> [String: String] {
        var result = [String: String]()
        for pair in String(data: data, encoding: .utf8)!.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1).map {
                String($0).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? String($0)
            }
            XCTAssertNil(result[parts[0]], "\(parts[0]) is sent twice")
            result[parts[0]] = parts.count > 1 ? parts[1] : ""
        }
        return result
    }

    func testLogin() async throws {
        stub(
            par: .init(status: 201, body: #"{"request_uri": "urn:ietf:params:oauth:request_uri:abc", "expires_in": 60}"#),
            create: .init(status: 200, body: """
            {"result": {"state_token": "authflowstate_abc", "type": "login", "name": "default",
             "action": {"type": "identify", "data": {"type": "identification_data", "options": [{"identification": "email"}]}}}}
            """)
        )

        let state = try await authgear.authflow.login(uiLocales: ["zh-HK", "en"])

        let requests = apiRequests()
        XCTAssertEqual(requests.map { "\($0.method) \($0.url.absoluteString)" }, [
            "POST https://\(host!)/oauth2/par",
            "POST https://\(host!)/api/v1/authentication_flows"
        ])
        guard requests.count == 2 else { return }

        let par = requests[0]
        XCTAssertEqual(par.headers["Content-Type"], "application/x-www-form-urlencoded")
        XCTAssertEqual(par.headers["DPoP"], "proof POST https://\(host!)/oauth2/par")
        var form = serverForm(par.body)
        // Random per call: checked for its shape only.
        let codeChallenge = try XCTUnwrap(form.removeValue(forKey: "code_challenge"))
        XCTAssertEqual(codeChallenge.count, 43, "a base64url SHA-256 without padding")
        XCTAssertEqual(form, [
            "client_id": "client-id",
            "response_type": "code",
            "scope": "openid offline_access https://authgear.com/scopes/full-access",
            "code_challenge_method": "S256",
            "x_platform": "ios",
            "ui_locales": "zh-HK en",
            "dpop_jkt": "the-jkt"
        ])

        let create = requests[1]
        XCTAssertEqual(create.headers["Content-Type"], "application/json")
        XCTAssertEqual(create.headers["DPoP"], "proof POST https://\(host!)/api/v1/authentication_flows")
        XCTAssertEqual(try JSONSerialization.jsonObject(with: create.body) as? NSDictionary, [
            "type": "login",
            "name": "default",
            "oauth": ["request_uri": "urn:ietf:params:oauth:request_uri:abc", "client_id": "client-id"]
        ])

        XCTAssertEqual(state.stateToken, "authflowstate_abc")
        XCTAssertEqual(state.type, .login)
        XCTAssertEqual(state.name, "default")
        XCTAssertEqual(state.action.type, .identify)
        guard case let .identificationData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.options.map(\.identification), [.email])
        XCTAssertFalse(state.isFinished)
    }

    func testLoginFailsWithTheOAuthErrorOfThePushedAuthorizationRequest() async throws {
        stub(par: .init(status: 429, body: #"{"error": "x_rate_limited"}"#))

        do {
            _ = try await authgear.authflow.login()
            XCTFail("login succeeded")
        } catch let AuthgearError.oauthError(error) {
            XCTAssertEqual(error.error, "x_rate_limited")
        }

        XCTAssertEqual(apiRequests().map { "\($0.method) \($0.url.absoluteString)" }, ["POST https://\(host!)/oauth2/par"], "no flow is created")
    }
}
