import Authgear
import SwiftUI

/// The error shown when the server returns a step the flow's view does not expect,
/// usually because authgear.yaml does not have the flow's config.
struct NativeAuthUnexpectedStep: LocalizedError {
    let message: String

    var errorDescription: String? {
        message
    }
}

/// Checks that the server returned the step the flow's view shows next.
/// `config` is the file whose comment has the flow's config.
func expectStep(_ state: AuthflowState, _ type: AuthflowActionType, config: String) throws {
    guard state.action.type == type else {
        throw NativeAuthUnexpectedStep(
            message: "Expected the step \(type.rawValue), but the server returned \(state.action.type.rawValue). Check that authgear.yaml has the config in \(config)."
        )
    }
}

/// Runs the async calls of a flow's view, and keeps whether one is running and the last error.
@MainActor
final class NativeAuthModel: ObservableObject {
    @Published var isRunning = false
    @Published var errorMessage: String?

    func run(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !isRunning else { return }
        isRunning = true
        Task {
            defer { isRunning = false }
            do {
                try await operation()
            } catch {
                show(error)
            }
        }
    }

    /// Shows the error in an alert, unless the user cancelled.
    func show(_ error: Error) {
        if case AuthgearError.cancel = error {
            return
        }
        if case NativeAuthPasskeyError.cancelled = error {
            return
        }
        errorMessage = Self.describe(error)
    }

    private static func describe(_ error: Error) -> String {
        switch error {
        case let AuthgearError.serverError(serverError):
            return "\(serverError.reason): \(serverError.message)"
        case let AuthgearError.oauthError(oauthError):
            return "\(oauthError.error): \(oauthError.errorDescription ?? "")"
        case let AuthgearError.runtimeError(message):
            return message
        default:
            return error.localizedDescription
        }
    }
}

enum NativeAuthField {
    case email
    case password
    case newPassword
    case phone
    case code
    case link

    var placeholder: String {
        switch self {
        case .email: return "Email"
        case .password: return "Password"
        case .newPassword: return "New password"
        case .phone: return "Phone number, such as +85298765432"
        case .code: return "Code"
        case .link: return "Paste the link from the email"
        }
    }
}

/// One step of a flow: a message, one field, a submit button, and Resend when the step can send again.
/// A step that can also use a passkey has a button for it.
struct NativeAuthStepForm: View {
    let message: String
    let field: NativeAuthField
    let buttonTitle: String
    var onResend: (() -> Void)? = nil
    var onPasskey: (() -> Void)? = nil
    let onSubmit: (String) -> Void

    @State private var text = ""

    var body: some View {
        Form {
            Section(footer: Text(message)) {
                input
            }
            Section {
                Button(buttonTitle) { onSubmit(text) }
                    .disabled(text.isEmpty)
                if let onResend = onResend {
                    Button("Resend", action: onResend)
                }
                if let onPasskey = onPasskey {
                    Button("Use a passkey", action: onPasskey)
                }
            }
        }
    }

    @ViewBuilder private var input: some View {
        switch field {
        case .password, .newPassword:
            SecureField(field.placeholder, text: $text)
                .textContentType(field == .password ? .password : .newPassword)
        case .email:
            TextField(field.placeholder, text: $text)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .autocapitalization(.none)
                .disableAutocorrection(true)
        case .phone:
            TextField(field.placeholder, text: $text)
                .keyboardType(.phonePad)
                .textContentType(.telephoneNumber)
        case .code:
            TextField(field.placeholder, text: $text)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
        case .link:
            TextField(field.placeholder, text: $text)
                .keyboardType(.URL)
                .autocapitalization(.none)
                .disableAutocorrection(true)
        }
    }
}

/// The step that offers to create a passkey, which the user can skip.
struct NativeAuthPasskeyPrompt: View {
    let onCreate: () -> Void
    let onSkip: () -> Void

    var body: some View {
        Form {
            Section(footer: Text("Create a passkey to log in without a password next time.")) {
                Button("Create a passkey", action: onCreate)
                Button("Skip", action: onSkip)
            }
        }
    }
}

/// The frame of a flow's view: its content, a progress indicator while a call runs, and the error alert.
struct NativeAuthScreen<Content: View>: View {
    let title: String
    @ObservedObject var model: NativeAuthModel
    @ViewBuilder let content: () -> Content

    private var hasError: Binding<Bool> {
        Binding(get: { model.errorMessage != nil }, set: {
            if !$0 {
                model.errorMessage = nil
            }
        })
    }

    var body: some View {
        content()
            .disabled(model.isRunning)
            .overlay {
                if model.isRunning {
                    ProgressView()
                }
            }
            .navigationTitle(title)
            .alert(isPresented: hasError) {
                Alert(title: Text("Error"), message: Text(model.errorMessage ?? ""))
            }
    }
}
