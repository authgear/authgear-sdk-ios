import Authgear
import SwiftUI

// Log in with a link sent by email. Any user with an email login ID can use it: the server
// sets up the email authenticator the first time.
// Paste this item under `authentication_flow:` in authgear.yaml, with the
// project config in NativeAuthView.swift, which turns email OTP into a login link:
//
// login_flows:
// - name: demo_email_link
//   steps:
//   - name: identify
//     type: identify
//     one_of:
//     - identification: email
//   - type: authenticate
//     one_of:
//     - authentication: primary_oob_otp_email
//       target_step: identify
//   - type: check_account_status
//
// The link opens Auth UI's approval page by default, on any device. To open the app instead,
// set `ui.custom_ui_endpoints.login_link` to a universal link of the app (this needs the
// `custom_ui_enabled` feature), and pass the URL the app receives to
// `authflow.approveLoginLink(_:)`. This example approves a pasted link the same way.

struct NativeAuthEmailLinkFlow: View {
    private static let flowName = "demo_email_link"
    private static let config = "NativeAuthEmailLinkFlow.swift"

    private enum Step {
        case starting
        case email
        case waiting
    }

    @EnvironmentObject private var app: App
    @StateObject private var model = NativeAuthModel()
    @State private var step = Step.starting
    @State private var state: AuthflowState?
    @State private var linkState: AuthflowLoginLinkState?
    @State private var waitTask: Task<Void, Never>?
    /// Which wait is the current one, so a wait that was replaced by Resend leaves the screen alone.
    @State private var waitID = 0
    /// A response that arrives after the user left the screen starts no wait.
    @State private var isVisible = false
    @State private var pastedLink = ""

    var body: some View {
        NativeAuthScreen(title: "Email link: Login", model: model) {
            content.id(step)
        }
        .onAppear {
            isVisible = true
            start()
        }
        // Stop waiting when the user leaves the screen.
        .onDisappear {
            isVisible = false
            stopWaiting()
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .starting:
            Color.clear
        case .email:
            NativeAuthStepForm(message: "Enter your email.", field: .email, buttonTitle: "Send link") { email in
                submitEmail(email)
            }
        case .waiting:
            waiting
        }
    }

    private var waiting: some View {
        Form {
            Section(footer: Text("Open the link sent to \(linkState?.data.maskedClaimValue ?? "your email"), on this or another device.")) {
                if waitTask != nil {
                    HStack {
                        ProgressView()
                        Text("Waiting for the link to be opened")
                            .padding(.leading, 8)
                    }
                    Button("Stop waiting", action: stopWaiting)
                } else {
                    Button("Wait again") {
                        if let linkState = linkState {
                            wait(for: linkState)
                        }
                    }
                }
                Button("Resend", action: resend)
            }
            Section(header: Text("Or approve it in this app"), footer: Text("Copy the link from the email, and paste it here.")) {
                TextField(NativeAuthField.link.placeholder, text: $pastedLink)
                    .keyboardType(.URL)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                Button("Approve", action: approvePastedLink)
                    .disabled(pastedLink.isEmpty)
            }
        }
    }

    private func start() {
        guard step == .starting, let authflow = app.container?.authflow else { return }
        model.run {
            let first = try await authflow.login(name: Self.flowName)
            try expectStep(first, .identify, config: Self.config)
            state = first
            step = .email
        }
    }

    private func submitEmail(_ email: String) {
        guard let state = state else { return }
        model.run {
            let authenticate = try await state.input(["identification": "email", "login_id": email])
            try expectStep(authenticate, .authenticate, config: Self.config)
            guard case let .authenticationData(data) = authenticate.action.data,
                  let index = data.options.firstIndex(where: { $0.authentication == .primaryOOBOTPEmail })
            else {
                throw NativeAuthUnexpectedStep(message: "Expected the option primary_oob_otp_email. Check that authgear.yaml has the config in \(Self.config).")
            }
            let sent = try await authenticate.input(["authentication": AuthflowAuthentication.primaryOOBOTPEmail, "index": index])
            guard let sent = sent as? AuthflowLoginLinkState else {
                throw NativeAuthUnexpectedStep(message: "Expected a login link. Check that authgear.yaml has email_otp_mode: login_link, as in NativeAuthView.swift.")
            }
            step = .waiting
            wait(for: sent)
        }
    }

    /// Waits in a task of its own, so the screen stays usable to resend or approve a pasted link.
    private func wait(for sent: AuthflowLoginLinkState) {
        guard isVisible else { return }
        waitTask?.cancel()
        linkState = sent
        waitID += 1
        let id = waitID
        waitTask = Task { @MainActor in
            do {
                let next = try await sent.waitForLoginLinkApproval()
                // A replaced wait can still complete, when its link was approved just before Resend.
                // The flow has moved on, so this wait becomes the current one: finish it, and stop the other.
                if id != waitID {
                    waitTask?.cancel()
                    waitID = id
                }
                waitTask = nil
                guard let finished = next as? AuthflowFinishedState else {
                    throw NativeAuthUnexpectedStep(message: "Expected the flow to finish. Check that authgear.yaml has the config in \(Self.config).")
                }
                guard let authflow = app.container?.authflow else { return }
                let userInfo = try await authflow.finishLogin(finished)
                app.finishNativeAuth(.success(userInfo))
            } catch AuthgearError.cancel {
                // Stopped by the user, or replaced by the wait for a resent link; the one that cancelled updates the screen.
            } catch {
                guard id == waitID else { return }
                waitTask = nil
                model.show(error)
            }
        }
    }

    private func stopWaiting() {
        waitTask?.cancel()
        waitTask = nil
    }

    private func resend() {
        guard let linkState = linkState else { return }
        model.run {
            let resent = try await linkState.input(["resend": true])
            guard let resent = resent as? AuthflowLoginLinkState else {
                throw NativeAuthUnexpectedStep(message: "Expected a login link after resending.")
            }
            wait(for: resent)
        }
    }

    private func approvePastedLink() {
        guard let authflow = app.container?.authflow else { return }
        let text = pastedLink
        model.run {
            guard let link = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                throw AuthflowError.invalidLink
            }
            // Inspect first, as an approval page does, so an invalid link fails before anything is approved.
            try await authflow.inspectLoginLink(link)
            try await authflow.approveLoginLink(link)
            // The pending wait continues on its own.
            pastedLink = ""
        }
    }
}
