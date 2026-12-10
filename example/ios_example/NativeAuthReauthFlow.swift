import Authgear
import SwiftUI

// Authenticate the signed-in user again with their password.
// Paste this item under `authentication_flow:` in authgear.yaml, with the
// project config in NativeAuthView.swift:
//
// reauth_flows:
// - name: demo_reauth_password
//   steps:
//   # The server identifies the user from the ID token, so the app never sees this step.
//   - type: identify
//     one_of:
//     - identification: id_token
//   - type: authenticate
//     one_of:
//     - authentication: primary_password

struct NativeAuthReauthFlow: View {
    private static let flowName = "demo_reauth_password"
    private static let config = "NativeAuthReauthFlow.swift"

    private enum Step {
        case starting
        case password
    }

    @EnvironmentObject private var app: App
    @StateObject private var model = NativeAuthModel()
    @State private var step = Step.starting
    @State private var state: AuthflowState?

    var body: some View {
        NativeAuthScreen(title: "Reauthenticate", model: model) {
            content.id(step)
        }
        .onAppear(perform: start)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .starting:
            Color.clear
        case .password:
            NativeAuthStepForm(message: "Enter your password to continue.", field: .password, buttonTitle: "Continue") { password in
                submitPassword(password)
            }
        }
    }

    private func start() {
        guard step == .starting, let container = app.container else { return }
        model.run {
            // As the browser reauthentication: refresh the ID token first.
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                container.refreshIDToken { continuation.resume(with: $0) }
            }
            let first = try await container.authflow.reauth(name: Self.flowName)
            try expectStep(first, .authenticate, config: Self.config)
            state = first
            step = .password
        }
    }

    private func submitPassword(_ password: String) {
        guard let state = state, let container = app.container else { return }
        model.run {
            let next = try await state.input(["authentication": "primary_password", "password": password])
            guard let finished = next as? AuthflowFinishedState else {
                throw NativeAuthUnexpectedStep(message: "Expected the flow to finish. Check that authgear.yaml has the config in \(Self.config).")
            }
            _ = try await container.authflow.finishReauth(finished)
            let authTime = container.authTime.map { "\($0)" } ?? "unknown"
            app.finishNativeAuth(message: "Reauthenticated. auth_time: \(authTime)")
        }
    }
}
