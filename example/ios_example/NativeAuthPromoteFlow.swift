import Authgear
import SwiftUI

// Promote the anonymous user of this device to an email + password user.
// Paste this item under `authentication_flow:` in authgear.yaml, with the
// project config in NativeAuthView.swift:
//
// promote_flows:
// - name: demo_promote_email_password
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

struct NativeAuthPromoteFlow: View {
    private static let flowName = "demo_promote_email_password"
    private static let config = "NativeAuthPromoteFlow.swift"

    private enum Step {
        case starting
        case email
        case verifyEmail
        case newPassword
    }

    @EnvironmentObject private var app: App
    @StateObject private var model = NativeAuthModel()
    @State private var step = Step.starting
    @State private var state: AuthflowState?

    var body: some View {
        NativeAuthScreen(title: "Promote", model: model) {
            content.id(step)
        }
        .onAppear(perform: start)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .starting:
            Color.clear
        case .email:
            NativeAuthStepForm(message: "Enter an email to keep your account.", field: .email, buttonTitle: "Continue") { email in
                submit(["identification": "email", "login_id": email], next: .verify, then: .verifyEmail)
            }
        case .verifyEmail:
            NativeAuthStepForm(message: "Enter the code sent to your email.", field: .code, buttonTitle: "Verify", onResend: resend) { code in
                submit(["code": code], next: .createAuthenticator, then: .newPassword)
            }
        case .newPassword:
            NativeAuthStepForm(message: "Set a password.", field: .newPassword, buttonTitle: "Save") { password in
                submitPassword(password)
            }
        }
    }

    private func start() {
        guard step == .starting, let authflow = app.container?.authflow else { return }
        model.run {
            // Fails with AuthgearError.anonymousUserNotFound when this device has no anonymous user.
            let first = try await authflow.promote(name: Self.flowName)
            try expectStep(first, .identify, config: Self.config)
            state = first
            step = .email
        }
    }

    private func submit(_ input: AuthflowInput, next expected: AuthflowActionType, then nextStep: Step) {
        guard let state = state else { return }
        model.run {
            let next = try await state.input(input)
            try expectStep(next, expected, config: Self.config)
            self.state = next
            step = nextStep
        }
    }

    private func submitPassword(_ password: String) {
        guard let state = state, let authflow = app.container?.authflow else { return }
        model.run {
            let next = try await state.input(["authentication": "primary_password", "new_password": password])
            guard let finished = next as? AuthflowFinishedState else {
                throw NativeAuthUnexpectedStep(message: "Expected the flow to finish. Check that authgear.yaml has the config in \(Self.config).")
            }
            let userInfo = try await authflow.finishPromote(finished)
            app.finishNativeAuth(.success(userInfo))
        }
    }

    private func resend() {
        guard let state = state else { return }
        model.run {
            self.state = try await state.input(["resend": true])
        }
    }
}
