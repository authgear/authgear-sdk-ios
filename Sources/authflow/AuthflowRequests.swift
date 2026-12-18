import Foundation

/// The Pushed Authorization Request that a flow is created with.
struct AuthflowAuthorizationRequest {
    let clientID: String
    let scope: [String]
    let codeChallenge: String
    let uiLocales: [String]?
    let resource: String?
    let dpopJKT: String?
    /// reauth only.
    let idTokenHint: String?
    /// promote only.
    let loginHint: String?

    /// No redirect_uri, response_mode or prompt: the server rejects the first two and prompt=none for a flow,
    /// which redirects nowhere and creates no IdP session.
    func toFormBody() -> [String: String] {
        var body = [
            "client_id": clientID,
            "response_type": ResponseType.code.rawValue,
            "scope": scope.joined(separator: " "),
            "code_challenge": codeChallenge,
            "code_challenge_method": Authgear.CodeChallengeMethod,
            "x_platform": "ios"
        ]
        if let uiLocales = uiLocales {
            body["ui_locales"] = UILocales.stringify(uiLocales: uiLocales)
        }
        if let resource = resource {
            body["resource"] = resource
        }
        if let dpopJKT = dpopJKT {
            body["dpop_jkt"] = dpopJKT
        }
        if let idTokenHint = idTokenHint {
            body["id_token_hint"] = idTokenHint
        }
        if let loginHint = loginHint {
            body["login_hint"] = loginHint
        }
        return body
    }
}

func authflowAuthorizationScopes(flowType: AuthflowType, preAuthenticatedURLEnabled: Bool, scopes: [String]?) -> [String] {
    guard flowType == .reauth else {
        return getAuthenticationScopes(preAuthenticatedURLEnabled: preAuthenticatedURLEnabled, additionalScopes: scopes)
    }
    // As reauthenticate(): no offline_access, so the exchange creates no refresh token that would be discarded.
    var result = ["openid", "https://authgear.com/scopes/full-access"]
    for scope in scopes ?? [] where !result.contains(scope) {
        result.append(scope)
    }
    return result
}

struct AuthflowCreateRequest: Encodable {
    struct OAuth: Encodable {
        let requestURI: String
        /// The server rejects a request_uri pushed by another client.
        let clientID: String

        enum CodingKeys: String, CodingKey {
            case requestURI = "request_uri"
            case clientID = "client_id"
        }
    }

    let type: String
    let name: String
    let oauth: OAuth?
    let urlQuery: String?

    enum CodingKeys: String, CodingKey {
        case type
        case name
        case oauth
        case urlQuery = "url_query"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(type, forKey: .type)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(oauth, forKey: .oauth)
        try c.encodeIfPresent(urlQuery, forKey: .urlQuery)
    }
}

/// The url_query an account recovery flow is created with. It names the client, whose allowed flows apply.
func authflowAccountRecoveryURLQuery(clientID: String, uiLocales: [String]?) -> String {
    var query = ["client_id": clientID]
    if let uiLocales = uiLocales {
        query["ui_locales"] = UILocales.stringify(uiLocales: uiLocales)
    }
    return query.encodeAsQuery()
}

struct AuthflowInputRequest: Encodable {
    /// nil for a link, whose code finds the flow.
    let stateToken: String?
    let input: AuthflowInput?
    let batchInput: [AuthflowInput]?

    enum CodingKeys: String, CodingKey {
        case stateToken = "state_token"
        case input
        case batchInput = "batch_input"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(stateToken, forKey: .stateToken)
        try c.encodeIfPresent(input, forKey: .input)
        try c.encodeIfPresent(batchInput, forKey: .batchInput)
    }
}

struct AuthflowStateTokenRequest: Encodable {
    let stateToken: String

    enum CodingKeys: String, CodingKey {
        case stateToken = "state_token"
    }
}

/// The body of the requests that inspect and approve a login link.
struct LoginLinkCodeRequest: Encodable {
    let code: String
}

enum AuthflowPath {
    static let create = "/api/v1/authentication_flows"
    static let input = "/api/v1/authentication_flows/states/input"
    static let retrieve = "/api/v1/authentication_flows/states"
    static let loginLinkInspect = "/api/v1/login_link/inspect"
    static let loginLinkApprove = "/api/v1/login_link/approve"
}
