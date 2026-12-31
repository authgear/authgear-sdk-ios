@testable import Authgear
import XCTest

/// The requests that create and run a flow, as the server reads them.
/// Expected values come from oidc.md § Pushed Authorization Request and authentication-flow-api-reference.md.
final class AuthflowRequestTests: XCTestCase {
    /// A form or query decoded with Go's url.ParseQuery rules: + is a space.
    private func serverForm(_ string: String) -> [String: String] {
        var result = [String: String]()
        for pair in string.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1).map {
                String($0).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? String($0)
            }
            XCTAssertNil(result[parts[0]], "\(parts[0]) is sent twice")
            result[parts[0]] = parts.count > 1 ? parts[1] : ""
        }
        return result
    }

    private func serverForm(_ body: [String: String]) -> [String: String] {
        serverForm(String(data: body.encodeAsFormBody(), encoding: .utf8)!)
    }

    private func json(_ value: some Encodable) throws -> NSDictionary {
        try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? NSDictionary)
    }

    private func authorizationRequest(
        flowType: AuthflowType = .login,
        preAuthenticatedURLEnabled: Bool = false,
        scopes: [String]? = nil,
        uiLocales: [String]? = nil,
        resource: String? = nil,
        dpopJKT: String? = nil,
        idTokenHint: String? = nil,
        loginHint: String? = nil
    ) -> AuthflowAuthorizationRequest {
        AuthflowAuthorizationRequest(
            clientID: "client-id",
            scope: authflowAuthorizationScopes(flowType: flowType, preAuthenticatedURLEnabled: preAuthenticatedURLEnabled, scopes: scopes),
            codeChallenge: "the-challenge",
            uiLocales: uiLocales,
            resource: resource,
            dpopJKT: dpopJKT,
            idTokenHint: idTokenHint,
            loginHint: loginHint
        )
    }

    // MARK: - Pushed Authorization Request

    func testLoginWithNoOption() {
        XCTAssertEqual(serverForm(authorizationRequest().toFormBody()), [
            "client_id": "client-id",
            "response_type": "code",
            "scope": "openid offline_access https://authgear.com/scopes/full-access",
            "code_challenge": "the-challenge",
            "code_challenge_method": "S256",
            "x_platform": "ios"
        ])
    }

    func testEveryOption() {
        let body = authorizationRequest(
            scopes: ["https://api.example.com/read"],
            uiLocales: ["zh-HK", "en"],
            resource: "https://api.example.com/",
            dpopJKT: "the-jkt"
        ).toFormBody()
        XCTAssertEqual(serverForm(body), [
            "client_id": "client-id",
            "response_type": "code",
            "scope": "openid offline_access https://authgear.com/scopes/full-access https://api.example.com/read",
            "code_challenge": "the-challenge",
            "code_challenge_method": "S256",
            "x_platform": "ios",
            "ui_locales": "zh-HK en",
            "resource": "https://api.example.com/",
            "dpop_jkt": "the-jkt"
        ])
    }

    func testReauth() {
        let body = authorizationRequest(flowType: .reauth, idTokenHint: "the.id.token").toFormBody()
        XCTAssertEqual(serverForm(body), [
            "client_id": "client-id",
            "response_type": "code",
            "scope": "openid https://authgear.com/scopes/full-access",
            "code_challenge": "the-challenge",
            "code_challenge_method": "S256",
            "x_platform": "ios",
            "id_token_hint": "the.id.token"
        ])
    }

    func testReauthWithScopesNeverRequestsOfflineAccess() {
        XCTAssertEqual(
            authflowAuthorizationScopes(flowType: .reauth, preAuthenticatedURLEnabled: true, scopes: ["https://api.example.com/read", "openid"]),
            ["openid", "https://authgear.com/scopes/full-access", "https://api.example.com/read"]
        )
    }

    func testPreAuthenticatedURLScopes() {
        XCTAssertEqual(
            authflowAuthorizationScopes(flowType: .login, preAuthenticatedURLEnabled: true, scopes: nil),
            ["openid", "offline_access", "https://authgear.com/scopes/full-access", "device_sso", "https://authgear.com/scopes/pre-authenticated-url"]
        )
        for flowType in [AuthflowType.signup, .signupLogin, .promote] {
            XCTAssertEqual(
                authflowAuthorizationScopes(flowType: flowType, preAuthenticatedURLEnabled: false, scopes: nil),
                ["openid", "offline_access", "https://authgear.com/scopes/full-access"]
            )
        }
    }

    func testPromoteSendsTheLoginHintAsIs() {
        let loginHint = "https://authgear.com/login_hint?type=anonymous&jwt=eyJhbGciOiJSUzI1NiJ9.eyJhIjoxfQ.c2ln+/="
        let body = serverForm(authorizationRequest(flowType: .promote, loginHint: loginHint).toFormBody())
        XCTAssertEqual(body["login_hint"], loginHint)
        XCTAssertNil(body["id_token_hint"])
    }

    func testValuesFromTheAppReachTheServerUnchanged() {
        let resource = "https://api.example.com/?q=a+b c%d&e=f#g"
        let body = serverForm(authorizationRequest(uiLocales: ["zh-Hant-HK", "名前+&="], resource: resource).toFormBody())
        XCTAssertEqual(body["resource"], resource)
        XCTAssertEqual(body["ui_locales"], "zh-Hant-HK 名前+&=")
    }

    // MARK: - Authentication Flow API bodies

    func testCreateWithAnAuthorizationRequest() throws {
        let request = AuthflowCreateRequest(
            type: AuthflowType.login.rawValue,
            name: "default",
            oauth: .init(requestURI: "urn:ietf:params:oauth:request_uri:abc", clientID: "client id+1"),
            urlQuery: nil
        )
        XCTAssertEqual(try json(request), [
            "type": "login",
            "name": "default",
            "oauth": [
                "request_uri": "urn:ietf:params:oauth:request_uri:abc",
                "client_id": "client id+1"
            ]
        ] as NSDictionary)
    }

    func testCreateAccountRecovery() throws {
        let urlQuery = authflowAccountRecoveryURLQuery(clientID: "client id+1", uiLocales: ["zh-HK"])
        let request = AuthflowCreateRequest(type: AuthflowType.accountRecovery.rawValue, name: "default", oauth: nil, urlQuery: urlQuery)
        let body = try json(request)
        XCTAssertEqual(body["type"] as? String, "account_recovery")
        XCTAssertEqual(body["name"] as? String, "default")
        XCTAssertNil(body["oauth"])
        XCTAssertEqual(body.count, 3)
        XCTAssertEqual(try serverForm(XCTUnwrap(body["url_query"] as? String)), [
            "client_id": "client id+1",
            "ui_locales": "zh-HK"
        ])
    }

    func testAccountRecoveryURLQueryWithoutUILocales() {
        XCTAssertEqual(serverForm(authflowAccountRecoveryURLQuery(clientID: "client-id", uiLocales: nil)), ["client_id": "client-id"])
    }

    func testInput() throws {
        let request = AuthflowInputRequest(stateToken: "authflowstate_abc", input: ["identification": "email", "login_id": "user@example.com"], batchInput: nil)
        XCTAssertEqual(try json(request), [
            "state_token": "authflowstate_abc",
            "input": ["identification": "email", "login_id": "user@example.com"]
        ] as NSDictionary)
    }

    func testBatchInput() throws {
        let request = AuthflowInputRequest(stateToken: "authflowstate_abc", input: nil, batchInput: [["code": "123456"], ["resend": true]])
        XCTAssertEqual(try json(request), [
            "state_token": "authflowstate_abc",
            "batch_input": [["code": "123456"], ["resend": true]]
        ] as NSDictionary)
    }

    func testInputOfALinkHasNoStateToken() throws {
        let request = AuthflowInputRequest(stateToken: nil, input: ["account_recovery_code": "THECODE"], batchInput: nil)
        XCTAssertEqual(try json(request), [
            "input": ["account_recovery_code": "THECODE"]
        ] as NSDictionary)
    }

    func testRetrieve() throws {
        XCTAssertEqual(try json(AuthflowStateTokenRequest(stateToken: "authflowstate_abc")), ["state_token": "authflowstate_abc"] as NSDictionary)
    }

    func testPaths() {
        XCTAssertEqual(AuthflowPath.create, "/api/v1/authentication_flows")
        XCTAssertEqual(AuthflowPath.input, "/api/v1/authentication_flows/states/input")
        XCTAssertEqual(AuthflowPath.retrieve, "/api/v1/authentication_flows/states")
        XCTAssertEqual(AuthflowPath.loginLinkInspect, "/api/v1/login_link/inspect")
        XCTAssertEqual(AuthflowPath.loginLinkApprove, "/api/v1/login_link/approve")
    }

    func testLoginLinkCode() throws {
        XCTAssertEqual(try json(LoginLinkCodeRequest(code: "M6CGA4WV6M9XTXNWFYFHRQDWF6VFR7K4")), ["code": "M6CGA4WV6M9XTXNWFYFHRQDWF6VFR7K4"] as NSDictionary)
    }

    // MARK: - Links

    func testLinkCode() throws {
        XCTAssertEqual(try authflowLinkCode(XCTUnwrap(URL(string: "https://auth.example.com/authflow/v2/reset_password?code=ABC123"))), "ABC123")
        XCTAssertEqual(try authflowLinkCode(XCTUnwrap(URL(string: "https://app.example.com/login-link?tenant=a&code=ABC%2B123&x=1"))), "ABC+123")
        XCTAssertNil(try authflowLinkCode(XCTUnwrap(URL(string: "https://auth.example.com/authflow/v2/reset_password?other=1"))))
        XCTAssertNil(try authflowLinkCode(XCTUnwrap(URL(string: "https://auth.example.com/authflow/v2/reset_password?code="))))
        XCTAssertNil(try authflowLinkCode(XCTUnwrap(URL(string: "https://auth.example.com/authflow/v2/reset_password"))))
    }

    func testLinkCodeOfACustomSchemeLink() throws {
        XCTAssertEqual(try authflowLinkCode(XCTUnwrap(URL(string: "com.example.app://reset-password?code=ABC123"))), "ABC123")
        XCTAssertNil(try authflowLinkCode(XCTUnwrap(URL(string: "com.example.app:reset-password"))))
    }

    func testCodeVerifierFromAValue() {
        let generated = CodeVerifier()
        let restored = CodeVerifier(value: generated.value)
        XCTAssertEqual(restored.value, generated.value)
        XCTAssertEqual(restored.codeChallenge, generated.codeChallenge)
    }
}
