import Foundation

/// An error of the Authflow API that the app can handle at runtime.
public enum AuthflowError: CustomNSError, LocalizedError {
    /// The link cannot be parsed, or has no `code`. Tell the user the link is invalid.
    case invalidLink
    /// `restore` cannot read the string, for example one saved by an older SDK. Start a new flow.
    case invalidSerializedState

    /// Implements CustomNSError
    public static var errorDomain: String {
        "AuthflowError"
    }

    public var errorCode: Int {
        switch self {
        case .invalidLink:
            return 0
        case .invalidSerializedState:
            return 1
        }
    }

    /// Implements LocalizedError
    public var errorDescription: String? {
        switch self {
        case .invalidLink:
            return "The link is invalid"
        case .invalidSerializedState:
            return "The saved state cannot be restored"
        }
    }
}
