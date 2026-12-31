import Authgear
import SwiftUI

// Forgot password: reset it with a link or a code sent by email.
// Paste these items under `authentication_flow:` in authgear.yaml, with the
// project config in NativeAuthView.swift:
//
// account_recovery_flows:
// - name: demo_reset_password_link
//   steps:
//   - type: identify
//     one_of:
//     - identification: email
//       on_failure: ignore
//       steps:
//       - type: select_destination
//         allowed_channels:
//         - channel: email
//           otp_form: link
//   - type: verify_account_recovery_code
//   - type: reset_password
// - name: demo_reset_password_code
//   steps:
//   - type: identify
//     one_of:
//     - identification: email
//       on_failure: ignore
//       steps:
//       - type: select_destination
//         allowed_channels:
//         - channel: email
//           otp_form: code
//   - type: verify_account_recovery_code
//   - type: reset_password
//
// The link opens Auth UI's reset page by default, so this example asks the user to
// paste it. To open the app instead, set `ui.custom_ui_endpoints.account_recovery`
// to a universal link of the app (this needs the `custom_ui_enabled` feature), and
// pass the URL the app receives to `authflow.accountRecoveryWithLink(_:)`.

struct NativeAuthResetPasswordFlow: View {
    enum Mode {
        case link
        case code
    }

    private static let config = "NativeAuthResetPasswordFlow.swift"

    private enum Step {
        case starting
        case email
        case link
        case code
        case newPassword
    }

    let mode: Mode

    @EnvironmentObject private var app: App
    @StateObject private var model = NativeAuthModel()
    @State private var step = Step.starting
    @State private var state: AuthflowState?

    var body: some View {
        NativeAuthScreen(title: mode == .link ? "Reset with a link" : "Reset with a code", model: model) {
            content.id(step)
        }
        .onAppear(perform: start)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .starting:
            Color.clear
        case .email:
            NativeAuthStepForm(message: "Enter the email of your account.", field: .email, buttonTitle: "Continue") { email in
                submitEmail(email)
            }
        case .link:
            NativeAuthStepForm(message: "If the account exists, an email with a link was sent. Copy the link from the email, and paste it here.", field: .link, buttonTitle: "Continue", onResend: resend) { link in
                submitLink(link)
            }
        case .code:
            NativeAuthStepForm(message: "If the account exists, an email with a code was sent.", field: .code, buttonTitle: "Continue", onResend: resend) { code in
                submitCode(code)
            }
        case .newPassword:
            NativeAuthStepForm(message: "Set a new password.", field: .newPassword, buttonTitle: "Reset password") { password in
                submitNewPassword(password)
            }
        }
    }

    private func start() {
        guard step == .starting, let authflow = app.container?.authflow else { return }
        model.run {
            let first = try await authflow.accountRecovery(name: mode == .link ? "demo_reset_password_link" : "demo_reset_password_code")
            try expectStep(first, .identify, config: Self.config)
            state = first
            step = .email
        }
    }

    private func submitEmail(_ email: String) {
        guard let state = state else { return }
        model.run {
            let destinations = try await state.input(["identification": "email", "login_id": email])
            try expectStep(destinations, .selectDestination, config: Self.config)
            // The config allows one destination.
            let sent = try await destinations.input(["index": 0])
            try expectStep(sent, .verifyAccountRecoveryCode, config: Self.config)
            self.state = sent
            step = mode == .link ? .link : .code
        }
    }

    private func submitLink(_ text: String) {
        guard let authflow = app.container?.authflow else { return }
        model.run {
            guard let link = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                throw AuthflowError.invalidLink
            }
            // The link finds the flow, so this works even after the app was relaunched.
            let next = try await authflow.accountRecoveryWithLink(link)
            try expectStep(next, .resetPassword, config: Self.config)
            state = next
            step = .newPassword
        }
    }

    private func submitCode(_ code: String) {
        guard let state = state else { return }
        model.run {
            let next = try await state.input(["account_recovery_code": code])
            try expectStep(next, .resetPassword, config: Self.config)
            self.state = next
            step = .newPassword
        }
    }

    private func submitNewPassword(_ password: String) {
        guard let state = state else { return }
        model.run {
            let next = try await state.input(["new_password": password])
            // Account recovery issues no token, so there is no finish method.
            guard next.isFinished else {
                throw NativeAuthUnexpectedStep(message: "Expected the flow to finish. Check that authgear.yaml has the config in \(Self.config).")
            }
            app.finishNativeAuth(message: "Your password is reset. Log in with the new password.")
        }
    }

    private func resend() {
        guard let state = state else { return }
        model.run {
            self.state = try await state.input(["resend": true])
        }
    }
}
