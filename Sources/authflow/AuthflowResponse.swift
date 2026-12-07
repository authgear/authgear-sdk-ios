import Foundation

enum AuthflowResponse {
    /// The `result` of a response body of the Authentication Flow API.
    static func decodeResult(data: Data) throws -> [String: Any] {
        guard let body = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = body["result"] as? [String: Any]
        else {
            throw AuthgearError.runtimeError("invalid authentication flow response")
        }
        return result
    }

    /// Both a response and a restored state are decoded here, so they become the same class of state.
    static func decodeState(result: [String: Any], context: AuthflowStateContext) throws -> AuthflowState {
        let data = try JSONSerialization.data(withJSONObject: result)
        // The default key strategy keeps the keys inside raw WebAuthn JSON as sent.
        let response = try JSONDecoder().decode(AuthflowStateResponse.self, from: data)
        let rawData = (result["action"] as? [String: Any])?["data"] as? [String: Any] ?? [:]
        let action = AuthflowAction(
            type: response.action?.type ?? .unknown(""),
            identification: response.action?.identification,
            authentication: response.action?.authentication,
            data: response.action?.data ?? .empty,
            rawData: rawData
        )

        // Account recovery issues no code, so a finished account recovery flow stays a plain state.
        if case let .finished(finished) = action.data, context.createdFlowType != .accountRecovery {
            guard let code = finished.code else {
                throw AuthgearError.runtimeError("unexpected response from the server: a finished flow has no code. Contact Authgear support.")
            }
            return AuthflowFinishedState(
                stateToken: response.stateToken,
                type: response.type,
                name: response.name,
                action: action,
                rawResult: result,
                context: context,
                code: code
            )
        }
        if case let .verifyOOBOTPData(verify) = action.data, verify.otpForm == .link, let websocketURL = verify.websocketURL {
            return AuthflowLoginLinkState(
                stateToken: response.stateToken,
                type: response.type,
                name: response.name,
                action: action,
                rawResult: result,
                context: context,
                data: verify,
                websocketURL: websocketURL
            )
        }
        return AuthflowState(
            stateToken: response.stateToken,
            type: response.type,
            name: response.name,
            action: action,
            rawResult: result,
            context: context
        )
    }
}

struct AuthflowStateResponse: Decodable {
    let stateToken: String
    let type: AuthflowType
    let name: String
    /// Absent when the server's input pointer is the flow root.
    let action: AuthflowActionResponse?

    enum CodingKeys: String, CodingKey {
        case stateToken = "state_token"
        case type
        case name
        case action
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stateToken = try c.decode(String.self, forKey: .stateToken)
        type = try c.decodeIfPresent(AuthflowType.self, forKey: .type) ?? .unknown("")
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        action = try c.decodeIfPresent(AuthflowActionResponse.self, forKey: .action)
    }
}

struct AuthflowActionResponse: Decodable {
    let type: AuthflowActionType
    let identification: AuthflowIdentification?
    let authentication: AuthflowAuthentication?
    let data: AuthflowData

    enum CodingKeys: String, CodingKey {
        case type
        case identification
        case authentication
        case data
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(AuthflowActionType.self, forKey: .type)
        identification = try c.decodeIfPresent(AuthflowIdentification.self, forKey: .identification)
        authentication = try c.decodeIfPresent(AuthflowAuthentication.self, forKey: .authentication)
        data = try AuthflowData.decode(from: c, actionType: type)
    }
}
