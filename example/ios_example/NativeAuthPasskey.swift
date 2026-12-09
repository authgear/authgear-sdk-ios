import AuthenticationServices
import SwiftUI

// Passkeys for the Authflow steps `primary_passkey` and `prompt_create_passkey`.
//
// The SDK gives the WebAuthn options of the step as JSON, and takes the credential as the
// input of the step. The app runs the system passkey sheet in between.
//
// The sheet works only when:
// - `http.public_origin` is on a custom domain, not a default domain of Authgear, and
// - the app is listed in `x_native_apps` of the client, so that the server serves the
//   association file, and
// - the app has the associated domain `webcredentials:<host of public_origin>` in its
//   entitlements (ios_example.entitlements).
// See "Passkey in a WebView" in docs/specs/passkey-webview.md of authgear-server.
//
// Without the config below, and the passkey steps in NativeAuthEmailPasswordFlow.swift,
// the flow has no passkey step and the app does not show one.
//
// Add this to the project config of NativeAuthView.swift, and to the client:
//
// authentication:
//   # Both lists need passkey, and it comes last so that no flow asks for one first.
//   identities: [login_id, anonymous, passkey]
//   primary_authenticators: [password, oob_otp_email, oob_otp_sms, passkey]
// oauth:
//   clients:
//   - client_id: <the client of this app>
//     x_native_apps:
//     - platform: ios
//       team_id: <your Apple team ID>
//       bundle_id: com.authgear.sdk.exampleapp.ios

/// The credential of a passkey sign-in, as the AuthenticationResponseJSON of WebAuthn.
struct NativeAuthPasskeyAssertion: Encodable {
    struct Response: Encodable {
        let authenticatorData: String
        let clientDataJSON: String
        let signature: String
        let userHandle: String?
    }

    let id: String
    let rawId: String
    let type = "public-key"
    let response: Response
    let clientExtensionResults: [String: String] = [:]
}

/// The credential of a new passkey, as the RegistrationResponseJSON of WebAuthn.
struct NativeAuthPasskeyCreation: Encodable {
    struct Response: Encodable {
        let attestationObject: String
        let clientDataJSON: String
        let transports: [String]
    }

    let id: String
    let rawId: String
    let type = "public-key"
    let response: Response
    let clientExtensionResults: [String: String] = [:]
}

/// The errors of the passkey sheet. The example does not throw the SDK's errors.
enum NativeAuthPasskeyError: LocalizedError {
    /// The user closed the sheet.
    case cancelled
    /// The options of the step, or the credential the system returned, cannot be used.
    case invalid(String)

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "The passkey sheet was closed"
        case let .invalid(message):
            return message
        }
    }
}

/// Shows the system passkey sheet for the WebAuthn options of a step.
@MainActor
final class NativeAuthPasskey: NSObject {
    private var continuation: CheckedContinuation<ASAuthorization, Error>?
    /// The controller is kept alive until the sheet is done.
    private var controller: ASAuthorizationController?

    /// Signs in with a passkey. `requestOptions` is `request_options` of the `primary_passkey` option.
    func assertion(requestOptions: [String: Any]) async throws -> NativeAuthPasskeyAssertion {
        let options = try Self.publicKeyOptions(requestOptions)
        guard let rpID = options["rpId"] as? String else {
            throw NativeAuthPasskeyError.invalid("request_options has no rpId")
        }
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: rpID)
        let request = try provider.createCredentialAssertionRequest(challenge: Self.data(options, "challenge"))
        if let allowed = options["allowCredentials"] as? [[String: Any]] {
            request.allowedCredentials = try allowed.map {
                try ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: Self.data($0, "id"))
            }
        }
        if let preference = options["userVerification"] as? String {
            request.userVerificationPreference = ASAuthorizationPublicKeyCredentialUserVerificationPreference(rawValue: preference)
        }
        guard let credential = try await authorize(request).credential as? ASAuthorizationPlatformPublicKeyCredentialAssertion else {
            throw NativeAuthPasskeyError.invalid("The system returned an unexpected credential")
        }
        let id = Self.base64URL(credential.credentialID)
        return NativeAuthPasskeyAssertion(
            id: id,
            rawId: id,
            response: .init(
                authenticatorData: Self.base64URL(credential.rawAuthenticatorData),
                clientDataJSON: Self.base64URL(credential.rawClientDataJSON),
                signature: Self.base64URL(credential.signature),
                // userID is imported as Data!, so read it as an optional.
                userHandle: (credential.userID as Data?).map(Self.base64URL)
            )
        )
    }

    /// Creates a passkey. `creationOptions` is `creation_options` of the `prompt_create_passkey` step.
    func creation(creationOptions: [String: Any]) async throws -> NativeAuthPasskeyCreation {
        let options = try Self.publicKeyOptions(creationOptions)
        guard let rp = options["rp"] as? [String: Any], let rpID = rp["id"] as? String,
              let user = options["user"] as? [String: Any], let name = user["name"] as? String
        else {
            throw NativeAuthPasskeyError.invalid("creation_options has no rp.id or user.name")
        }
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: rpID)
        let request = try provider.createCredentialRegistrationRequest(
            challenge: Self.data(options, "challenge"),
            name: name,
            userID: Self.data(user, "id")
        )
        // The server asks for attestation, but a platform passkey has none, and the API throws for any
        // attestationPreference, so the preference is not set.
        if let selection = options["authenticatorSelection"] as? [String: Any],
           let preference = selection["userVerification"] as? String {
            request.userVerificationPreference = ASAuthorizationPublicKeyCredentialUserVerificationPreference(rawValue: preference)
        }
        guard let credential = try await authorize(request).credential as? ASAuthorizationPlatformPublicKeyCredentialRegistration,
              let attestationObject = credential.rawAttestationObject
        else {
            throw NativeAuthPasskeyError.invalid("The system returned an unexpected credential")
        }
        let id = Self.base64URL(credential.credentialID)
        return NativeAuthPasskeyCreation(
            id: id,
            rawId: id,
            response: .init(
                attestationObject: Self.base64URL(attestationObject),
                clientDataJSON: Self.base64URL(credential.rawClientDataJSON),
                transports: ["internal"]
            )
        )
    }

    private func authorize(_ request: ASAuthorizationRequest) async throws -> ASAuthorization {
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        self.controller = controller
        defer { self.controller = nil }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            controller.performRequests()
        }
    }

    /// The `publicKey` of the options a step gives.
    private static func publicKeyOptions(_ options: [String: Any]) throws -> [String: Any] {
        guard let publicKey = options["publicKey"] as? [String: Any] else {
            throw NativeAuthPasskeyError.invalid("The options have no publicKey")
        }
        return publicKey
    }

    private static func data(_ object: [String: Any], _ key: String) throws -> Data {
        guard let string = object[key] as? String, let data = Data(base64URL: string) else {
            throw NativeAuthPasskeyError.invalid("\(key) is not base64url")
        }
        return data
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

private extension Data {
    init?(base64URL string: String) {
        var base64 = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        self.init(base64Encoded: base64)
    }
}

extension NativeAuthPasskey: ASAuthorizationControllerDelegate {
    func authorizationController(controller _: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        continuation?.resume(returning: authorization)
        continuation = nil
    }

    func authorizationController(controller _: ASAuthorizationController, didCompleteWithError error: Error) {
        // Closing the sheet is not an error of the flow.
        if (error as NSError).domain == ASAuthorizationError.errorDomain,
           (error as NSError).code == ASAuthorizationError.canceled.rawValue {
            continuation?.resume(throwing: NativeAuthPasskeyError.cancelled)
        } else {
            continuation?.resume(throwing: error)
        }
        continuation = nil
    }
}

extension NativeAuthPasskey: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for _: ASAuthorizationController) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first ?? ASPresentationAnchor()
    }
}
