@testable import Authgear
import XCTest

/// The HTTP requests the public methods that start a flow send, and what they decode from the responses.
/// Expected values come from oidc.md § Pushed Authorization Request and authentication-flow-api-reference.md.
final class AuthflowPublicAPITests: XCTestCase {
    private var host: String!
    private var authgear: Authgear!
    private var server: StubServer!

    override func setUp() {
        super.setUp()
        let test = makeTestAuthgear(clientId: "client-id")
        authgear = test.authgear
        server = test.server
        host = test.server.host
    }

    override func tearDown() {
        server.close()
        server = nil
        authgear = nil
        host = nil
        super.tearDown()
    }

    private func stub(par: StubServer.Response, create: StubServer.Response? = nil) {
        server.respondWithOpenIDConfiguration()
        server.respond(to: "POST", "/oauth2/par", with: par)
        if let create = create {
            server.respond(to: "POST", "/api/v1/authentication_flows", with: create)
        }
    }

    /// The requests sent to the API, without the discovery document the SDK reads first.
    private func apiRequests() -> [StubServer.Request] {
        server.requests.filter { $0.url.path != "/.well-known/openid-configuration" }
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
