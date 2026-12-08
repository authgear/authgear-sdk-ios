import Foundation

/// A state of an Authentication Flow. A state does not change: passing an input returns a new state,
/// and an earlier state can be used again to take another branch.
public class AuthflowState {
    public let stateToken: String
    /// The type of the flow. A `signupLogin` flow becomes `login` or `signup` once the user is identified.
    public let type: AuthflowType
    public let name: String
    public let action: AuthflowAction
    public var isFinished: Bool {
        action.type == .finished
    }

    /// The server's `result`, kept for `serialize()`.
    let rawResult: [String: Any]
    let context: AuthflowStateContext

    init(
        stateToken: String,
        type: AuthflowType,
        name: String,
        action: AuthflowAction,
        rawResult: [String: Any],
        context: AuthflowStateContext
    ) {
        self.stateToken = stateToken
        self.type = type
        self.name = name
        self.action = action
        self.rawResult = rawResult
        self.context = context
    }
}

/// A step waiting for the user to open a login link sent to them.
public final class AuthflowLoginLinkState: AuthflowState {
    public let data: AuthflowVerifyOOBOTPData
    let websocketURL: URL

    init(
        stateToken: String,
        type: AuthflowType,
        name: String,
        action: AuthflowAction,
        rawResult: [String: Any],
        context: AuthflowStateContext,
        data: AuthflowVerifyOOBOTPData,
        websocketURL: URL
    ) {
        self.data = data
        self.websocketURL = websocketURL
        super.init(stateToken: stateToken, type: type, name: name, action: action, rawResult: rawResult, context: context)
    }
}

/// A flow that has finished. It accepts no further input. Pass it to the finish method of the flow to get the user signed
/// in, if the flow has one: an account recovery flow issues no code, so it has none.
public final class AuthflowFinishedState: AuthflowState {
    /// nil for an account recovery flow.
    let code: String?

    init(
        stateToken: String,
        type: AuthflowType,
        name: String,
        action: AuthflowAction,
        rawResult: [String: Any],
        context: AuthflowStateContext,
        code: String?
    ) {
        self.code = code
        super.init(stateToken: stateToken, type: type, name: name, action: action, rawResult: rawResult, context: context)
    }
}
