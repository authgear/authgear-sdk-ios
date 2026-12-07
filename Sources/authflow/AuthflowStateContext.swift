import Foundation

struct AuthflowStateContext {
    let authgear: Authgear
    let containerName: String
    /// The flow type the SDK created the flow with. A signup_login flow's `type` changes as it runs; this does not.
    let createdFlowType: AuthflowType
    /// nil for account recovery, which issues no code.
    let codeVerifier: CodeVerifier?
}
