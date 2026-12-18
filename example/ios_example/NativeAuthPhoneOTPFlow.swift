import Authgear
import SwiftUI

// Phone number with a one-time password by SMS, and no password.
// Paste these items under `authentication_flow:` in authgear.yaml, with the
// project config in NativeAuthView.swift:
//
// signup_flows:
// - name: demo_phone_otp
//   steps:
//   - name: identify
//     type: identify
//     one_of:
//     - identification: phone
//       steps:
//       - type: verify
//         target_step: identify
//       # The phone was just verified, so this sends no second code.
//       - type: create_authenticator
//         one_of:
//         - authentication: primary_oob_otp_sms
//           target_step: identify
// login_flows:
// - name: demo_phone_otp
//   steps:
//   - name: identify
//     type: identify
//     one_of:
//     - identification: phone
//   - type: authenticate
//     one_of:
//     - authentication: primary_oob_otp_sms
//       target_step: identify
//   - type: check_account_status

struct NativeAuthPhoneOTPFlow: View {
    enum Mode {
        case login
        case signup
    }

    private static let flowName = "demo_phone_otp"
    private static let config = "NativeAuthPhoneOTPFlow.swift"

    private enum Step {
        case starting
        case phone
        case code
    }

    let mode: Mode

    @EnvironmentObject private var app: App
    @StateObject private var model = NativeAuthModel()
    @State private var step = Step.starting
    @State private var state: AuthflowState?

    var body: some View {
        NativeAuthScreen(title: mode == .login ? "Login" : "Signup", model: model) {
            content.id(step)
        }
        .onAppear(perform: start)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .starting:
            Color.clear
        case .phone:
            NativeAuthStepForm(message: "Enter your phone number.", field: .phone, buttonTitle: "Send code") { phone in
                submitPhone(phone)
            }
        case .code:
            NativeAuthStepForm(message: "Enter the code sent to your phone.", field: .code, buttonTitle: "Verify", onResend: resend) { code in
                submitCode(code)
            }
        }
    }

    private func start() {
        guard step == .starting, let authflow = app.container?.authflow else { return }
        model.run {
            let first: AuthflowState
            if mode == .login {
                first = try await authflow.login(name: Self.flowName)
            } else {
                first = try await authflow.signup(name: Self.flowName)
            }
            try expectStep(first, .identify, config: Self.config)
            state = first
            step = .phone
        }
    }

    private func submitPhone(_ phone: String) {
        guard let state = state else { return }
        model.run {
            let next = try await state.input(["identification": "phone", "login_id": phone])
            switch mode {
            case .signup:
                // Verifying the phone sends the code.
                try expectStep(next, .verify, config: Self.config)
                self.state = next
            case .login:
                // Choosing the SMS option sends the code.
                try expectStep(next, .authenticate, config: Self.config)
                guard case let .authenticationData(data) = next.action.data,
                      let index = data.options.firstIndex(where: { $0.authentication == .primaryOOBOTPSMS })
                else {
                    throw NativeAuthUnexpectedStep(message: "No SMS option. Check that authgear.yaml has the config in \(Self.config).")
                }
                let codeSent = try await next.input(["authentication": AuthflowAuthentication.primaryOOBOTPSMS, "index": index])
                try expectStep(codeSent, .authenticate, config: Self.config)
                self.state = codeSent
            }
            step = .code
        }
    }

    private func submitCode(_ code: String) {
        guard let state = state else { return }
        model.run {
            var next = try await state.input(["code": code])
            if mode == .signup {
                // The phone is verified; create the SMS authenticator for it.
                try expectStep(next, .createAuthenticator, config: Self.config)
                next = try await next.input(["authentication": AuthflowAuthentication.primaryOOBOTPSMS])
            }
            guard let finished = next as? AuthflowFinishedState, let authflow = app.container?.authflow else {
                throw NativeAuthUnexpectedStep(message: "Expected the flow to finish. Check that authgear.yaml has the config in \(Self.config).")
            }
            let userInfo: UserInfo
            if mode == .login {
                userInfo = try await authflow.finishLogin(finished)
            } else {
                userInfo = try await authflow.finishSignup(finished)
            }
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
