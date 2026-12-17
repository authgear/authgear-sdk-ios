@testable import Authgear
import XCTest

/// The authorization URL the SDK opens for each set of options, as the server reads it.
final class AuthorizationURLTests: XCTestCase {
    private let authorizationEndpoint = URL(string: "https://auth.example.com/oauth2/authorize")!
    private let fullAccessScopes = "openid offline_access https://authgear.com/scopes/full-access"

    /// The query decoded the way the server decodes it (Go's url.ParseQuery: + is a space, and a pair with an unencoded ; is dropped).
    private func serverQuery(_ url: URL) throws -> [String: String] {
        let query = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedQuery)
        var result = [String: String]()
        for pair in query.split(separator: "&") {
            if pair.contains(";") {
                continue
            }
            let parts = pair.split(separator: "=", maxSplits: 1).map {
                String($0).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? String($0)
            }
            XCTAssertNil(result[parts[0]], "\(parts[0]) is sent twice")
            result[parts[0]] = parts.count > 1 ? parts[1] : ""
        }
        return result
    }

    private func authenticateOptions(
        redirectURI: String = "com.example.app://host/path",
        isSSOEnabled: Bool = false,
        preAuthenticatedURLEnabled: Bool = false,
        state: String? = nil,
        xState: String? = nil,
        prompt: [PromptOption]? = nil,
        loginHint: String? = nil,
        uiLocales: [String]? = nil,
        colorScheme: ColorScheme? = nil,
        wechatRedirectURI: String? = nil,
        page: AuthenticationPage? = nil,
        authenticationFlowGroup: String? = nil,
        oauthProviderAlias: String? = nil,
        resource: String? = nil,
        scopes: [String]? = nil
    ) -> AuthenticateOptions {
        AuthenticateOptions(
            redirectURI: redirectURI,
            isSSOEnabled: isSSOEnabled,
            preAuthenticatedURLEnabled: preAuthenticatedURLEnabled,
            state: state,
            xState: xState,
            prompt: prompt,
            loginHint: loginHint,
            uiLocales: uiLocales,
            colorScheme: colorScheme,
            wechatRedirectURI: wechatRedirectURI,
            page: page,
            authenticationFlowGroup: authenticationFlowGroup,
            oauthProviderAlias: oauthProviderAlias,
            resource: resource,
            scopes: scopes
        )
    }

    private func authenticateURL(
        _ options: AuthenticateOptions,
        verifier: CodeVerifier,
        dpopJKT: String? = nil,
        defaultResource: String? = nil,
        defaultScopes: [String]? = nil
    ) -> URL {
        var request = options.toRequest(defaultResource: defaultResource, defaultScopes: defaultScopes)
        request.dpopJKT = dpopJKT
        return request.toURL(authorizationEndpoint: authorizationEndpoint, clientID: "client-id", verifier: verifier)
    }

    func testAuthenticateWithDefaults() throws {
        let verifier = CodeVerifier()
        let url = authenticateURL(authenticateOptions(), verifier: verifier)

        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.host, "auth.example.com")
        XCTAssertEqual(url.path, "/oauth2/authorize")
        XCTAssertEqual(try serverQuery(url), [
            "response_type": "code",
            "client_id": "client-id",
            "redirect_uri": "com.example.app://host/path",
            "x_platform": "ios",
            "scope": fullAccessScopes,
            "code_challenge_method": "S256",
            "code_challenge": verifier.codeChallenge,
            "x_sso_enabled": "false",
            "x_suppress_idp_session_cookie": "true"
        ])
    }

    func testAuthenticateWithEveryOption() throws {
        let verifier = CodeVerifier()
        let url = authenticateURL(
            authenticateOptions(
                isSSOEnabled: true,
                state: "state",
                xState: "x-state",
                prompt: [.login, .selectAccount],
                loginHint: "login-hint",
                uiLocales: ["en", "zh-HK"],
                colorScheme: .dark,
                wechatRedirectURI: "com.example.app://wechat",
                page: .signup,
                authenticationFlowGroup: "flow-group",
                oauthProviderAlias: "google",
                resource: "https://api.example.com",
                scopes: ["api:read", "api:write"]
            ),
            verifier: verifier,
            dpopJKT: "jkt"
        )

        XCTAssertEqual(try serverQuery(url), [
            "response_type": "code",
            "client_id": "client-id",
            "redirect_uri": "com.example.app://host/path",
            "x_platform": "ios",
            "scope": "\(fullAccessScopes) api:read api:write",
            "code_challenge_method": "S256",
            "code_challenge": verifier.codeChallenge,
            "state": "state",
            "x_state": "x-state",
            "prompt": "login select_account",
            "login_hint": "login-hint",
            "ui_locales": "en zh-HK",
            "x_color_scheme": "dark",
            "x_wechat_redirect_uri": "com.example.app://wechat",
            "x_page": "signup",
            // SSO enabled: x_suppress_idp_session_cookie is not sent.
            "x_sso_enabled": "true",
            "x_authentication_flow_group": "flow-group",
            "dpop_jkt": "jkt",
            "x_oauth_provider_alias": "google",
            "resource": "https://api.example.com"
        ])
    }

    func testAuthenticateWithPreAuthenticatedURLEnabled() throws {
        let url = authenticateURL(authenticateOptions(preAuthenticatedURLEnabled: true), verifier: CodeVerifier())

        XCTAssertEqual(
            try serverQuery(url)["scope"],
            "\(fullAccessScopes) device_sso https://authgear.com/scopes/pre-authenticated-url"
        )
    }

    func testAuthenticateWithConfiguredDefaults() throws {
        // configure(resource:scopes:) gives the defaults; the call's own values replace them.
        let withDefaults = try serverQuery(authenticateURL(
            authenticateOptions(),
            verifier: CodeVerifier(),
            defaultResource: "https://default.example.com",
            defaultScopes: ["default:read"]
        ))
        XCTAssertEqual(withDefaults["resource"], "https://default.example.com")
        XCTAssertEqual(withDefaults["scope"], "\(fullAccessScopes) default:read")

        let overridden = try serverQuery(authenticateURL(
            authenticateOptions(resource: "https://call.example.com", scopes: ["call:read"]),
            verifier: CodeVerifier(),
            defaultResource: "https://default.example.com",
            defaultScopes: ["default:read"]
        ))
        XCTAssertEqual(overridden["resource"], "https://call.example.com")
        XCTAssertEqual(overridden["scope"], "\(fullAccessScopes) call:read")
    }

    func testAuthenticateSendsTheChallengeButNotTheVerifier() throws {
        let verifier = CodeVerifier()
        let url = authenticateURL(authenticateOptions(), verifier: verifier)

        XCTAssertEqual(try serverQuery(url)["code_challenge"], CodeVerifier.computeCodeChallenge(verifier.value))
        XCTAssertFalse(url.absoluteString.contains(verifier.value))
    }

    func testValuesReachTheServerUnchanged() throws {
        let url = authenticateURL(
            authenticateOptions(
                redirectURI: "https://example.com/callback?from=app&lang=en",
                xState: "a+b c&d=e%f#g;h",
                loginHint: "user+tag@example.com"
            ),
            verifier: CodeVerifier()
        )

        let query = try serverQuery(url)
        XCTAssertEqual(query["redirect_uri"], "https://example.com/callback?from=app&lang=en")
        XCTAssertEqual(query["x_state"], "a+b c&d=e%f#g;h")
        XCTAssertEqual(query["login_hint"], "user+tag@example.com")
    }

    func testReauthenticate() throws {
        let verifier = CodeVerifier()
        let options = ReauthenticateOptions(
            redirectURI: "com.example.app://host/path",
            isSSOEnabled: false,
            state: nil,
            xState: "x-state",
            uiLocales: ["ja"],
            colorScheme: .light,
            wechatRedirectURI: nil,
            maxAge: nil,
            authenticationFlowGroup: nil,
            oauthProviderAlias: "apple"
        )
        let url = options.toRequest(idTokenHint: "id-token")
            .toURL(authorizationEndpoint: authorizationEndpoint, clientID: "client-id", verifier: verifier)

        XCTAssertEqual(try serverQuery(url), [
            "response_type": "code",
            "client_id": "client-id",
            "redirect_uri": "com.example.app://host/path",
            "x_platform": "ios",
            // No offline_access: reauthentication must not create a new refresh token.
            "scope": "openid https://authgear.com/scopes/full-access",
            "code_challenge_method": "S256",
            "code_challenge": verifier.codeChallenge,
            "x_state": "x-state",
            "id_token_hint": "id-token",
            "ui_locales": "ja",
            "x_color_scheme": "light",
            // Without maxAge, 0 forces the user to authenticate again.
            "max_age": "0",
            "x_sso_enabled": "false",
            "x_suppress_idp_session_cookie": "true",
            "x_oauth_provider_alias": "apple"
        ])
    }

    func testReauthenticateWithMaxAge() throws {
        let options = ReauthenticateOptions(
            redirectURI: "com.example.app://host/path",
            isSSOEnabled: true,
            state: nil,
            xState: nil,
            uiLocales: nil,
            colorScheme: nil,
            wechatRedirectURI: nil,
            maxAge: 300,
            authenticationFlowGroup: nil,
            oauthProviderAlias: nil
        )
        let url = options.toRequest(idTokenHint: "id-token")
            .toURL(authorizationEndpoint: authorizationEndpoint, clientID: "client-id", verifier: CodeVerifier())

        XCTAssertEqual(try serverQuery(url)["max_age"], "300")
    }

    func testSettingsPagePasskey() {
        XCTAssertEqual(SettingsPage.passkey.rawValue, "/settings/passkey")
    }
}
