import Foundation

public extension AuthflowState {
    /// Passes an input to this state, and returns the next state. This state does not change, so it can
    /// be used again to take another branch.
    func input(_ input: AuthflowInput) async throws -> AuthflowState {
        try rejectIfFinished()
        return try await send(path: AuthflowPath.input, body: AuthflowInputRequest(stateToken: stateToken, input: input, batchInput: nil))
    }

    func input(_ input: AuthflowInput, handler: @escaping (Result<AuthflowState, Error>) -> Void) {
        runWithHandler({ try await self.input(input) }, handler: handler)
    }

    /// Passes several inputs in one request, and returns the state after the last one.
    func batchInput(_ inputs: [AuthflowInput]) async throws -> AuthflowState {
        try rejectIfFinished()
        return try await send(path: AuthflowPath.input, body: AuthflowInputRequest(stateToken: stateToken, input: nil, batchInput: inputs))
    }

    func batchInput(_ inputs: [AuthflowInput], handler: @escaping (Result<AuthflowState, Error>) -> Void) {
        runWithHandler({ try await self.batchInput(inputs) }, handler: handler)
    }

    /// Retrieves this state again, for data that changes on the server, such as whether a login link was approved.
    func refresh() async throws -> AuthflowState {
        try rejectIfFinished()
        return try await send(path: AuthflowPath.retrieve, body: AuthflowStateTokenRequest(stateToken: stateToken))
    }

    func refresh(handler: @escaping (Result<AuthflowState, Error>) -> Void) {
        runWithHandler({ try await self.refresh() }, handler: handler)
    }

    /// The state as a string, to continue the flow with `Authflow.restore(_:)` after the app is relaunched.
    ///
    /// The string holds the PKCE code verifier of the flow. Keep it on the device, and never log or send it.
    func serialize() -> String {
        var object: [String: Any] = [
            "version": 1,
            "container": context.containerName,
            "created_flow_type": context.createdFlowType.rawValue,
            "result": rawResult
        ]
        if let codeVerifier = context.codeVerifier {
            object["code_verifier"] = codeVerifier.value
        }
        // rawResult was parsed from JSON, so it serializes again.
        let data = try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return String(data: data, encoding: .utf8)!
    }
}

extension AuthflowState {
    /// The server deletes a flow once it finishes, so a finished state takes no input.
    private func rejectIfFinished() throws {
        guard self is AuthflowFinishedState else { return }
        if let finish = authflowMethodNames(context.createdFlowType).finish {
            throw AuthgearError.runtimeError("The flow has finished. Pass the state to \(finish).")
        }
        throw AuthgearError.runtimeError("The flow has finished.")
    }

    /// Sends a request about this flow, and returns the state in the response with this state's context.
    func send(path: String, body: some Encodable) async throws -> AuthflowState {
        let context = self.context
        return try await wrappingErrors {
            let data = try await context.authgear.apiClient.requestAuthflow(path: path, body: JSONEncoder().encode(body))
            return try AuthflowResponse.decodeState(result: AuthflowResponse.decodeResult(data: data), context: context)
        }
    }
}
