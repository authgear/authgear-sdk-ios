import Authgear
import SwiftUI

// Email + password, with SMS as the second factor.
// Paste these items under `authentication_flow:` in authgear.yaml, with the
// project config in NativeAuthView.swift:
//
// signup_flows:
// - name: demo_email_password_sms_2fa
//   steps:
//   - name: identify
//     type: identify
//     one_of:
//     - identification: email
//       steps:
//       - type: verify
//         target_step: identify
//       - type: create_authenticator
//         one_of:
//         - authentication: primary_password
//       - type: create_authenticator
//         one_of:
//         - authentication: secondary_oob_otp_sms
//   # Offers to create a passkey, which the user can skip. It needs the passkey config in
//   # NativeAuthPasskey.swift.
//   - type: prompt_create_passkey
// login_flows:
// - name: demo_email_password_sms_2fa
//   steps:
//   - type: identify
//     one_of:
//     - identification: email
//   - type: authenticate
//     one_of:
//     - authentication: primary_password
//       steps:
//       # Optional, so a user without SMS 2FA, such as a promoted user, can log in.
//       - type: authenticate
//         optional: true
//         one_of:
//         - authentication: secondary_oob_otp_sms
//     # Offered next to the password, for a user who has a passkey. It finishes the login
//     # alone, because the second factor is a step of the password only.
//     - authentication: primary_passkey
//   - type: check_account_status
// signup_login_flows:
// - name: demo_email_password_sms_2fa
//   steps:
//   - type: identify
//     one_of:
//     - identification: email
//       signup_flow: demo_email_password_sms_2fa
//       login_flow: demo_email_password_sms_2fa

struct NativeAuthEmailPasswordFlow: View {
    enum Mode {
        case login
        case signup
        case signupLogin
    }

    private static let flowName = "demo_email_password_sms_2fa"
    private static let config = "NativeAuthEmailPasswordFlow.swift"

    private enum Step {
        case starting
        case email
        // Signup
        case verifyEmail
        case newPassword
        case phoneFor2FA
        case verifyPhoneFor2FA
        case createPasskey
        // Login
        case password
        case smsCode
    }

    let mode: Mode

    @EnvironmentObject private var app: App
    @StateObject private var model = NativeAuthModel()
    @State private var step = Step.starting
    @State private var state: AuthflowState?
    // The WebAuthn options of the passkey the login step offers, and of the one the signup step creates.
    @State private var passkeyRequestOptions: [String: Any]?
    @State private var passkeyCreationOptions: [String: Any]?

    private var title: String {
        switch mode {
        case .login: return "Login"
        case .signup: return "Signup"
        case .signupLogin: return "Signup or Login"
        }
    }

    var body: some View {
        NativeAuthScreen(title: title, model: model) {
            content.id(step)
        }
        .onAppear(perform: start)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .starting:
            Color.clear
        case .email:
            NativeAuthStepForm(message: "Enter your email.", field: .email, buttonTitle: "Continue") { email in
                submit(["identification": "email", "login_id": email])
            }
        case .verifyEmail:
            NativeAuthStepForm(message: "Enter the code sent to your email.", field: .code, buttonTitle: "Verify", onResend: resend) { code in
                submit(["code": code])
            }
        case .newPassword:
            NativeAuthStepForm(message: "Set a password.", field: .newPassword, buttonTitle: "Continue") { password in
                submit(["authentication": "primary_password", "new_password": password])
            }
        case .phoneFor2FA:
            NativeAuthStepForm(message: "Enter the phone number that receives your two-factor codes.", field: .phone, buttonTitle: "Send code") { phone in
                submit(["authentication": "secondary_oob_otp_sms", "target": phone])
            }
        case .verifyPhoneFor2FA, .smsCode:
            NativeAuthStepForm(message: "Enter the code sent to your phone.", field: .code, buttonTitle: "Verify", onResend: resend) { code in
                submit(["code": code])
            }
        case .createPasskey:
            NativeAuthPasskeyPrompt(onCreate: createPasskey, onSkip: skipPasskey)
        case .password:
            NativeAuthStepForm(
                message: "Enter your password.",
                field: .password,
                buttonTitle: "Log in",
                onPasskey: passkeyRequestOptions == nil ? nil : signInWithPasskey
            ) { password in
                submit(["authentication": "primary_password", "password": password])
            }
        }
    }

    private func start() {
        guard step == .starting, let authflow = app.container?.authflow else { return }
        model.run {
            let first: AuthflowState
            switch mode {
            case .login: first = try await authflow.login(name: Self.flowName)
            case .signup: first = try await authflow.signup(name: Self.flowName)
            case .signupLogin: first = try await authflow.signupLogin(name: Self.flowName)
            }
            try expectStep(first, .identify, config: Self.config)
            state = first
            step = .email
        }
    }

    private func submit(_ input: AuthflowInput) {
        guard let state = state else { return }
        model.run {
            try await advance(to: state.input(input))
        }
    }

    private func resend() {
        guard let state = state else { return }
        model.run {
            self.state = try await state.input(["resend": true])
        }
    }

    private func signInWithPasskey() {
        guard let state = state, let options = passkeyRequestOptions else { return }
        model.run {
            let assertion = try await NativeAuthPasskey().assertion(requestOptions: options)
            try await advance(to: state.input([
                "authentication": AuthflowAuthentication.primaryPasskey,
                "assertion_response": assertion
            ]))
        }
    }

    private func createPasskey() {
        guard let state = state, let options = passkeyCreationOptions else { return }
        model.run {
            let creation = try await NativeAuthPasskey().creation(creationOptions: options)
            try await advance(to: state.input(["creation_response": creation]))
        }
    }

    private func skipPasskey() {
        submit(["skip": true])
    }

    /// Shows the screen for the state the server returned. The order is the one of the config above.
    private func advance(to next: AuthflowState) async throws {
        if let finished = next as? AuthflowFinishedState {
            return try await finish(finished)
        }
        switch step {
        case .email:
            // A signupLogin flow becomes a login or a signup flow once the email is entered.
            if next.type == .login {
                try expectStep(next, .authenticate, config: Self.config)
                if case let .authenticationData(data) = next.action.data {
                    passkeyRequestOptions = data.options.first { $0.authentication == .primaryPasskey }?.requestOptions
                }
                step = .password
            } else {
                try expectStep(next, .verify, config: Self.config)
                step = .verifyEmail
            }
        case .verifyEmail:
            try expectStep(next, .createAuthenticator, config: Self.config)
            step = .newPassword
        case .newPassword:
            try expectStep(next, .createAuthenticator, config: Self.config)
            step = .phoneFor2FA
        case .phoneFor2FA:
            try expectStep(next, .createAuthenticator, config: Self.config)
            step = .verifyPhoneFor2FA
        case .password:
            // The second factor: pick the SMS option, which sends the code.
            try expectStep(next, .authenticate, config: Self.config)
            guard case let .authenticationData(data) = next.action.data,
                  let index = data.options.firstIndex(where: { $0.authentication == .secondaryOOBOTPSMS })
            else {
                throw NativeAuthUnexpectedStep(message: "The user has no SMS second factor. Check that authgear.yaml has the config in \(Self.config).")
            }
            let codeSent = try await next.input(["authentication": AuthflowAuthentication.secondaryOOBOTPSMS, "index": index])
            try expectStep(codeSent, .authenticate, config: Self.config)
            state = codeSent
            step = .smsCode
            return
        case .verifyPhoneFor2FA:
            // The last step of the signup flow offers a passkey, when the config has it.
            guard next.action.type == .promptCreatePasskey,
                  case let .createPasskeyData(data) = next.action.data,
                  let creationOptions = data.creationOptions
            else {
                throw NativeAuthUnexpectedStep(message: "Expected the flow to finish. Check that authgear.yaml has the config in \(Self.config).")
            }
            passkeyCreationOptions = creationOptions
            step = .createPasskey
        case .starting, .createPasskey, .smsCode:
            throw NativeAuthUnexpectedStep(message: "Expected the flow to finish. Check that authgear.yaml has the config in \(Self.config).")
        }
        state = next
    }

    private func finish(_ finished: AuthflowFinishedState) async throws {
        guard let authflow = app.container?.authflow else { return }
        let userInfo: UserInfo
        switch mode {
        case .login: userInfo = try await authflow.finishLogin(finished)
        case .signup: userInfo = try await authflow.finishSignup(finished)
        case .signupLogin: userInfo = try await authflow.finishSignupLogin(finished)
        }
        app.finishNativeAuth(.success(userInfo))
    }
}
