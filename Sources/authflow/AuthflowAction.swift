import Foundation

/// The current step of a flow.
public struct AuthflowAction {
    public let type: AuthflowActionType
    /// The identification branch taken, if any.
    public let identification: AuthflowIdentification?
    /// The authentication branch taken, if any.
    public let authentication: AuthflowAuthentication?
    public let data: AuthflowData
    /// `action.data` as JSON, with every field the server sent, including those `data` does not type.
    public let rawData: [String: Any]
}
