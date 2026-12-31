import Foundation

/// Runs Authentication Flows in the app's own UI, without a browser.
///
/// Start a flow, pass inputs to its states until it finishes, then pass the `AuthflowFinishedState`
/// to the finish method of the flow to sign the user in:
///
/// ```swift
/// var state = try await authgear.authflow.login()
/// state = try await state.input(["identification": "email", "login_id": email])
/// state = try await state.input(["authentication": "primary_password", "password": password])
/// if let finished = state as? AuthflowFinishedState {
///     let userInfo = try await authgear.authflow.finishLogin(finished)
/// }
/// ```
///
/// The client must be a first-party client, and the server must support the Pushed Authorization Request endpoint.
public struct Authflow {
    let authgear: Authgear
}

public extension Authgear {
    /// Runs Authentication Flows in the app's own UI.
    var authflow: Authflow {
        Authflow(authgear: self)
    }
}

public extension Authflow {
    // MARK: - Start

    /// Starts a login flow.
    /// - Parameters:
    ///   - name: The name of the flow in the project's configuration. Defaults to `default`.
    ///   - uiLocales: The languages of the messages the server sends, such as one-time passwords.
    ///   - resource: Resource indicator (RFC 8707). Defaults to the `resource` given to `configure`.
    ///   - scopes: Scopes of the API Resource given in `resource`. Defaults to the `scopes` given to `configure`.
    func login(name: String? = nil, uiLocales: [String]? = nil, resource: String? = nil, scopes: [String]? = nil) async throws -> AuthflowState {
        try await start(flowType: .login, name: name, uiLocales: uiLocales, resource: resource, scopes: scopes)
    }

    func login(name: String? = nil, uiLocales: [String]? = nil, resource: String? = nil, scopes: [String]? = nil, handler: @escaping (Result<AuthflowState, Error>) -> Void) {
        runWithHandler({ try await self.login(name: name, uiLocales: uiLocales, resource: resource, scopes: scopes) }, handler: handler)
    }

    /// Starts a signup flow. See `login(name:uiLocales:resource:scopes:)` for the parameters.
    func signup(name: String? = nil, uiLocales: [String]? = nil, resource: String? = nil, scopes: [String]? = nil) async throws -> AuthflowState {
        try await start(flowType: .signup, name: name, uiLocales: uiLocales, resource: resource, scopes: scopes)
    }

    func signup(name: String? = nil, uiLocales: [String]? = nil, resource: String? = nil, scopes: [String]? = nil, handler: @escaping (Result<AuthflowState, Error>) -> Void) {
        runWithHandler({ try await self.signup(name: name, uiLocales: uiLocales, resource: resource, scopes: scopes) }, handler: handler)
    }

    /// Starts a flow that becomes a login or a signup flow, depending on whether the user exists.
    /// See `login(name:uiLocales:resource:scopes:)` for the parameters.
    func signupLogin(name: String? = nil, uiLocales: [String]? = nil, resource: String? = nil, scopes: [String]? = nil) async throws -> AuthflowState {
        try await start(flowType: .signupLogin, name: name, uiLocales: uiLocales, resource: resource, scopes: scopes)
    }

    func signupLogin(name: String? = nil, uiLocales: [String]? = nil, resource: String? = nil, scopes: [String]? = nil, handler: @escaping (Result<AuthflowState, Error>) -> Void) {
        runWithHandler({ try await self.signupLogin(name: name, uiLocales: uiLocales, resource: resource, scopes: scopes) }, handler: handler)
    }

    /// Starts a flow that authenticates the signed-in user again. Call `refreshIDToken` first.
    /// Fails with `AuthgearError.unauthenticatedUser` when there is no ID token.
    /// See `login(name:uiLocales:resource:scopes:)` for the parameters.
    func reauth(name: String? = nil, uiLocales: [String]? = nil, resource: String? = nil, scopes: [String]? = nil) async throws -> AuthflowState {
        try await start(flowType: .reauth, name: name, uiLocales: uiLocales, resource: resource, scopes: scopes)
    }

    func reauth(name: String? = nil, uiLocales: [String]? = nil, resource: String? = nil, scopes: [String]? = nil, handler: @escaping (Result<AuthflowState, Error>) -> Void) {
        runWithHandler({ try await self.reauth(name: name, uiLocales: uiLocales, resource: resource, scopes: scopes) }, handler: handler)
    }

    /// Starts a flow that promotes the anonymous user of this device to a normal user.
    /// Fails with `AuthgearError.anonymousUserNotFound` when this device has no anonymous user.
    /// See `login(name:uiLocales:resource:scopes:)` for the parameters.
    func promote(name: String? = nil, uiLocales: [String]? = nil, resource: String? = nil, scopes: [String]? = nil) async throws -> AuthflowState {
        try await start(flowType: .promote, name: name, uiLocales: uiLocales, resource: resource, scopes: scopes)
    }

    func promote(name: String? = nil, uiLocales: [String]? = nil, resource: String? = nil, scopes: [String]? = nil, handler: @escaping (Result<AuthflowState, Error>) -> Void) {
        runWithHandler({ try await self.promote(name: name, uiLocales: uiLocales, resource: resource, scopes: scopes) }, handler: handler)
    }

    /// Starts a flow that resets a forgotten password. It issues no token: the flow is complete when
    /// `isFinished` is true, and has no finish method.
    func accountRecovery(name: String? = nil, uiLocales: [String]? = nil) async throws -> AuthflowState {
        let request = AuthflowCreateRequest(
            type: AuthflowType.accountRecovery.rawValue,
            name: name ?? "default",
            oauth: nil,
            urlQuery: authflowAccountRecoveryURLQuery(clientID: authgear.clientId, uiLocales: uiLocales)
        )
        return try await send(path: AuthflowPath.create, body: request, context: accountRecoveryContext)
    }

    func accountRecovery(name: String? = nil, uiLocales: [String]? = nil, handler: @escaping (Result<AuthflowState, Error>) -> Void) {
        runWithHandler({ try await self.accountRecovery(name: name, uiLocales: uiLocales) }, handler: handler)
    }

    /// Continues an account recovery flow from the link the user received, and returns the state that
    /// sets the new password. The flow is found from the link, so no earlier state is needed.
    /// Fails with `AuthflowError.invalidLink` when the link has no code.
    func accountRecoveryWithLink(_ link: URL) async throws -> AuthflowState {
        guard let code = authflowLinkCode(link) else {
            throw AuthflowError.invalidLink
        }
        let request = AuthflowInputRequest(stateToken: nil, input: ["account_recovery_code": code], batchInput: nil)
        return try await send(path: AuthflowPath.input, body: request, context: accountRecoveryContext)
    }

    func accountRecoveryWithLink(_ link: URL, handler: @escaping (Result<AuthflowState, Error>) -> Void) {
        runWithHandler({ try await self.accountRecoveryWithLink(link) }, handler: handler)
    }

    // MARK: - Login link

    /// Checks that a login link can be approved, before asking the user to approve it.
    /// The link is the one the user opened, on any device; no flow on this device is needed.
    /// Fails with `AuthflowError.invalidLink` when the link has no code, and with the server's error,
    /// such as `InvalidOTPCode`, when the link is invalid or has expired.
    func inspectLoginLink(_ link: URL) async throws {
        try await sendLoginLink(link, path: AuthflowPath.loginLinkInspect)
    }

    func inspectLoginLink(_ link: URL, handler: @escaping (Result<Void, Error>) -> Void) {
        runWithHandler({ try await self.inspectLoginLink(link) }, handler: handler)
    }

    /// Approves a login link. The flow that sent it, on this or another device, can then continue:
    /// `AuthflowLoginLinkState.waitForLoginLinkApproval()` returns. See `inspectLoginLink(_:)` for the errors.
    func approveLoginLink(_ link: URL) async throws {
        try await sendLoginLink(link, path: AuthflowPath.loginLinkApprove)
    }

    func approveLoginLink(_ link: URL, handler: @escaping (Result<Void, Error>) -> Void) {
        runWithHandler({ try await self.approveLoginLink(link) }, handler: handler)
    }

    // MARK: - Finish

    /// Signs the user in with a finished login flow.
    func finishLogin(_ state: AuthflowFinishedState) async throws -> UserInfo {
        try await finish(state, flowType: .login)
    }

    func finishLogin(_ state: AuthflowFinishedState, handler: @escaping (Result<UserInfo, Error>) -> Void) {
        runWithHandler({ try await self.finishLogin(state) }, handler: handler)
    }

    /// Signs the user in with a finished signup flow.
    func finishSignup(_ state: AuthflowFinishedState) async throws -> UserInfo {
        try await finish(state, flowType: .signup)
    }

    func finishSignup(_ state: AuthflowFinishedState, handler: @escaping (Result<UserInfo, Error>) -> Void) {
        runWithHandler({ try await self.finishSignup(state) }, handler: handler)
    }

    /// Signs the user in with a finished flow started with `signupLogin`, whether it became a login or a signup.
    func finishSignupLogin(_ state: AuthflowFinishedState) async throws -> UserInfo {
        try await finish(state, flowType: .signupLogin)
    }

    func finishSignupLogin(_ state: AuthflowFinishedState, handler: @escaping (Result<UserInfo, Error>) -> Void) {
        runWithHandler({ try await self.finishSignupLogin(state) }, handler: handler)
    }

    /// Completes reauthentication with a finished reauth flow. The session is kept; only the ID token is replaced.
    func finishReauth(_ state: AuthflowFinishedState) async throws -> UserInfo {
        try await finish(state, flowType: .reauth)
    }

    func finishReauth(_ state: AuthflowFinishedState, handler: @escaping (Result<UserInfo, Error>) -> Void) {
        runWithHandler({ try await self.finishReauth(state) }, handler: handler)
    }

    /// Signs the promoted user in with a finished promote flow.
    func finishPromote(_ state: AuthflowFinishedState) async throws -> UserInfo {
        try await finish(state, flowType: .promote)
    }

    func finishPromote(_ state: AuthflowFinishedState, handler: @escaping (Result<UserInfo, Error>) -> Void) {
        runWithHandler({ try await self.finishPromote(state) }, handler: handler)
    }

    // MARK: - Restore

    /// Restores a state saved with `AuthflowState.serialize()`, such as after the app is relaunched.
    /// Fails with `AuthflowError.invalidSerializedState` when the string cannot be read, such as one saved
    /// by an older SDK. Start a new flow then.
    func restore(_ serialized: String) throws -> AuthflowState {
        guard let object = (try? JSONSerialization.jsonObject(with: Data(serialized.utf8))) as? [String: Any],
              object["version"] as? Int == 1,
              let container = object["container"] as? String,
              let createdFlowType = object["created_flow_type"] as? String,
              let result = object["result"] as? [String: Any]
        else {
            throw AuthflowError.invalidSerializedState
        }
        guard container == authgear.name else {
            throw AuthgearError.runtimeError("This state was saved by the Authgear container named \"\(container)\". Restore it with that container, not \"\(authgear.name)\".")
        }
        let flowType = AuthflowType(rawValue: createdFlowType)
        let codeVerifier = (object["code_verifier"] as? String).map(CodeVerifier.init(value:))
        // A flow that issues tokens cannot be finished without its verifier.
        if flowType != .accountRecovery, codeVerifier == nil {
            throw AuthflowError.invalidSerializedState
        }
        let context = AuthflowStateContext(authgear: authgear, containerName: authgear.name, createdFlowType: flowType, codeVerifier: codeVerifier)
        do {
            return try AuthflowResponse.decodeState(result: result, context: context)
        } catch {
            // The result was saved from a response, so failing to decode it means the string was damaged.
            throw AuthflowError.invalidSerializedState
        }
    }
}

// MARK: - Internal

extension Authflow {
    private var accountRecoveryContext: AuthflowStateContext {
        AuthflowStateContext(authgear: authgear, containerName: authgear.name, createdFlowType: .accountRecovery, codeVerifier: nil)
    }

    func start(flowType: AuthflowType, name: String?, uiLocales: [String]?, resource: String?, scopes: [String]?) async throws -> AuthflowState {
        let authgear = self.authgear
        let isReauth = flowType == .reauth
        let isPromote = flowType == .promote
        // The container's state is written on the main queue, so it is read there.
        let (idTokenHint, defaultScopes, defaultResource) = await MainActor.run {
            (isReauth ? authgear.idTokenHint : nil, authgear.defaultScopes, authgear.defaultResource)
        }
        if isReauth, idTokenHint == nil {
            throw AuthgearError.unauthenticatedUser
        }
        // The keychain blocks, so it is read on the worker queue.
        let (loginHint, dpopJKT) = try await wrappingErrors {
            try await authgear.onWorkerQueue { () -> (String?, String?) in
                let loginHint = isPromote ? try authgear.makeAnonymousPromotionLoginHint() : nil
                // As the browser flow: the flow works without DPoP.
                let dpopJKT = (try? authgear.dpopProvider.computeJKT()) ?? nil
                return (loginHint, dpopJKT)
            }
        }

        let verifier = CodeVerifier()
        let authorizationRequest = AuthflowAuthorizationRequest(
            clientID: authgear.clientId,
            scope: authflowAuthorizationScopes(
                flowType: flowType,
                preAuthenticatedURLEnabled: authgear.preAuthenticatedURLEnabled,
                scopes: scopes ?? defaultScopes
            ),
            codeChallenge: verifier.codeChallenge,
            uiLocales: uiLocales,
            resource: resource ?? defaultResource,
            dpopJKT: dpopJKT,
            idTokenHint: idTokenHint,
            loginHint: loginHint
        )
        let par = try await wrappingErrors {
            try await authgear.apiClient.requestPushedAuthorization(body: authorizationRequest.toFormBody())
        }

        let createRequest = AuthflowCreateRequest(
            type: flowType.rawValue,
            name: name ?? "default",
            oauth: .init(requestURI: par.requestUri, clientID: authorizationRequest.clientID),
            urlQuery: nil
        )
        let context = AuthflowStateContext(authgear: authgear, containerName: authgear.name, createdFlowType: flowType, codeVerifier: verifier)
        return try await send(path: AuthflowPath.create, body: createRequest, context: context)
    }

    private func send(path: String, body: some Encodable, context: AuthflowStateContext) async throws -> AuthflowState {
        let apiClient = authgear.apiClient
        return try await wrappingErrors {
            let data = try await apiClient.requestAuthflow(path: path, body: JSONEncoder().encode(body))
            return try AuthflowResponse.decodeState(result: AuthflowResponse.decodeResult(data: data), context: context)
        }
    }

    private func sendLoginLink(_ link: URL, path: String) async throws {
        guard let code = authflowLinkCode(link) else {
            throw AuthflowError.invalidLink
        }
        let apiClient = authgear.apiClient
        try await wrappingErrors {
            let data = try await apiClient.requestAuthflow(path: path, body: JSONEncoder().encode(LoginLinkCodeRequest(code: code)))
            // The result is empty; reading it checks that the response is one of the API.
            _ = try AuthflowResponse.decodeResult(data: data)
        }
    }

    func finish(_ state: AuthflowFinishedState, flowType: AuthflowType) async throws -> UserInfo {
        let (code, verifier) = try validateFinish(state, flowType: flowType, containerName: authgear.name)
        let authgear = self.authgear
        let isReauth = flowType == .reauth
        let userInfo: UserInfo = try await withCheckedThrowingContinuation { continuation in
            authgear.exchangeFlowCode(code, verifier: verifier, isReauth: isReauth) { continuation.resume(with: $0) }
        }
        if flowType == .promote {
            try await wrappingErrors {
                try await authgear.onWorkerQueue { try authgear.storage.delAnonymousKeyId(namespace: authgear.name) }
            }
        }
        return userInfo
    }
}

/// The start and finish method of each flow type, for messages that tell the developer which to use.
func authflowMethodNames(_ flowType: AuthflowType) -> (start: String, finish: String?) {
    switch flowType {
    case .login: return ("login()", "finishLogin()")
    case .signup: return ("signup()", "finishSignup()")
    case .signupLogin: return ("signupLogin()", "finishSignupLogin()")
    case .reauth: return ("reauth()", "finishReauth()")
    case .promote: return ("promote()", "finishPromote()")
    case .accountRecovery: return ("accountRecovery()", nil)
    case let .unknown(raw): return ("\(raw)()", nil)
    }
}

/// Checks that a finished state is finished with the right method and container, and returns its code and verifier.
func validateFinish(_ state: AuthflowFinishedState, flowType: AuthflowType, containerName: String) throws -> (code: String, verifier: CodeVerifier) {
    let calledMethod = authflowMethodNames(flowType).finish ?? "\(flowType.rawValue)()"
    let created = authflowMethodNames(state.context.createdFlowType)
    guard state.context.createdFlowType == flowType else {
        if let finish = created.finish {
            throw AuthgearError.runtimeError("\(calledMethod) was called with a state from \(created.start). Use \(finish) for this state.")
        }
        throw AuthgearError.runtimeError("\(calledMethod) was called with a state from \(created.start), which has no finish method. The flow is complete when isFinished is true.")
    }
    guard state.context.containerName == containerName else {
        throw AuthgearError.runtimeError("This state belongs to the Authgear container named \"\(state.context.containerName)\", but \(calledMethod) was called on \"\(containerName)\". Finish it with the container that created or restored it.")
    }
    guard let verifier = state.context.codeVerifier else {
        throw AuthgearError.runtimeError("unexpected state: a finished flow has no code verifier. Contact Authgear support.")
    }
    guard let code = state.code else {
        throw AuthgearError.runtimeError("unexpected state: a finished flow has no code. Contact Authgear support.")
    }
    return (code, verifier)
}
