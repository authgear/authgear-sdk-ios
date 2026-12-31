import Authgear
import SwiftUI

// Authenticate in the app's own UI with the Authflow API, without a browser.
//
// Each flow file starts with the authgear.yaml config it needs. Paste the items of each
// file under the matching list of one `authentication_flow:` key, and add the project
// config below, which every flow needs:
//
// identity:
//   login_id:
//     keys:
//     - type: email
//     - type: phone
// authentication:
//   identities: [login_id, anonymous]
//   primary_authenticators: [password, oob_otp_email, oob_otp_sms]
//   secondary_authenticators: [oob_otp_sms]
//   secondary_authentication_mode: if_exists
// authenticator:
//   oob_otp:
//     email:
//       # Email OTP becomes a login link. This also affects Auth UI.
//       email_otp_mode: login_link
//     sms:
//       # Without this, SMS steps first ask to choose between WhatsApp and SMS.
//       phone_otp_mode: sms
//
// The client must be a first-party client. If it has x_authentication_flow_allowlist,
// list these flow names in it.
//
// The passkey steps of the email + password flow need more config: see NativeAuthPasskey.swift.

struct NativeAuthView: View {
    @EnvironmentObject private var app: App

    private var loggedIn: Bool {
        app.sessionState == .authenticated
    }

    private var isAnonymous: Bool {
        app.user?.isAnonymous == true
    }

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Email + password + SMS 2FA")) {
                    link("Login") { NativeAuthEmailPasswordFlow(mode: .login) }
                        .disabled(loggedIn)
                    link("Signup") { NativeAuthEmailPasswordFlow(mode: .signup) }
                        .disabled(loggedIn)
                    link("Signup or Login") { NativeAuthEmailPasswordFlow(mode: .signupLogin) }
                        .disabled(loggedIn)
                }
                Section(header: Text("Phone OTP")) {
                    link("Login") { NativeAuthPhoneOTPFlow(mode: .login) }
                        .disabled(loggedIn)
                    link("Signup") { NativeAuthPhoneOTPFlow(mode: .signup) }
                        .disabled(loggedIn)
                }
                Section(header: Text("Email link")) {
                    link("Login") { NativeAuthEmailLinkFlow() }
                        .disabled(loggedIn)
                }
                Section(header: Text("Forgot password")) {
                    link("Reset with an email link") { NativeAuthResetPasswordFlow(mode: .link) }
                    link("Reset with an email code") { NativeAuthResetPasswordFlow(mode: .code) }
                }
                Section(header: Text("Signed-in user")) {
                    link("Promote anonymous user") { NativeAuthPromoteFlow() }
                        .disabled(!(loggedIn && isAnonymous))
                    link("Reauthenticate with password") { NativeAuthReauthFlow() }
                        .disabled(!loggedIn || isAnonymous)
                }
            }
            .navigationTitle("Authenticate Natively")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { app.isNativeAuthPresented = false }
                }
            }
        }
    }

    private func link<Destination: View>(_ title: String, destination: @escaping () -> Destination) -> some View {
        NavigationLink(title) { destination().environmentObject(app) }
    }
}
