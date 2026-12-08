@testable import Authgear
import XCTest

/// Responses of the Authentication Flow API, as the server sends them.
/// Fixtures follow authentication-flow-api-reference.md and the server's data structs.
final class AuthflowDecodingTests: XCTestCase {
    private let authgear = Authgear(clientId: "client", endpoint: "https://auth.example.com", tokenStorage: TransientTokenStorage(), name: "authflow-test")

    private func context(_ flowType: AuthflowType = .login) -> AuthflowStateContext {
        AuthflowStateContext(authgear: authgear, containerName: "authflow-test", createdFlowType: flowType, codeVerifier: flowType == .accountRecovery ? nil : CodeVerifier())
    }

    private func decode(_ body: String, flowType: AuthflowType = .login) throws -> AuthflowState {
        let result = try AuthflowResponse.decodeResult(data: Data(body.utf8))
        return try AuthflowResponse.decodeState(result: result, context: context(flowType))
    }

    /// A response whose action is `action`.
    private func decode(action: String, type: String = "login", flowType: AuthflowType = .login) throws -> AuthflowState {
        try decode("""
        {"result": {"state_token": "authflowstate_abc", "type": "\(type)", "name": "default", "action": \(action)}}
        """, flowType: flowType)
    }

    private func date(_ string: String) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: string)!
    }

    private let passwordPolicyJSON = """
    {"minimum_length": 8, "uppercase_required": true, "lowercase_required": true, "alphabet_required": true,
     "digit_required": true, "symbol_required": true, "minimum_zxcvbn_score": 3,
     "history": {"enabled": true, "size": 3, "days": 90}, "excluded_keywords": ["authgear"]}
    """

    private func assertFullPasswordPolicy(_ policy: AuthflowPasswordPolicy?, file: StaticString = #filePath, line: UInt = #line) throws {
        let policy = try XCTUnwrap(policy, file: file, line: line)
        XCTAssertEqual(policy.minimumLength, 8, file: file, line: line)
        XCTAssertTrue(policy.uppercaseRequired, file: file, line: line)
        XCTAssertTrue(policy.lowercaseRequired, file: file, line: line)
        XCTAssertTrue(policy.alphabetRequired, file: file, line: line)
        XCTAssertTrue(policy.digitRequired, file: file, line: line)
        XCTAssertTrue(policy.symbolRequired, file: file, line: line)
        XCTAssertEqual(policy.minimumZxcvbnScore, 3, file: file, line: line)
        XCTAssertEqual(policy.history?.enabled, true, file: file, line: line)
        XCTAssertEqual(policy.history?.size, 3, file: file, line: line)
        XCTAssertEqual(policy.history?.days, 90, file: file, line: line)
        XCTAssertEqual(policy.excludedKeywords, ["authgear"], file: file, line: line)
    }

    // MARK: - The response

    func testSuccessfulResponseOfTheAPIReference() throws {
        let state = try decode("""
        {
          "result": {
            "state_token": "authflowstate_blahblahblah",
            "type": "login",
            "name": "default",
            "action": {
              "type": "authenticate",
              "authentication": "primary_oob_otp_email",
              "data": {}
            }
          }
        }
        """)
        XCTAssertEqual(state.stateToken, "authflowstate_blahblahblah")
        XCTAssertEqual(state.type, .login)
        XCTAssertEqual(state.name, "default")
        XCTAssertEqual(state.action.type, .authenticate)
        XCTAssertEqual(state.action.authentication, .primaryOOBOTPEmail)
        XCTAssertNil(state.action.identification)
        guard case .empty = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertTrue(state.action.rawData.isEmpty)
        XCTAssertFalse(state.isFinished)
        XCTAssertTrue(type(of: state) == AuthflowState.self)
    }

    func testAbsentAction() throws {
        let state = try decode("""
        {"result": {"state_token": "authflowstate_abc", "type": "signup", "name": "default"}}
        """)
        XCTAssertEqual(state.action.type, .unknown(""))
        guard case .empty = state.action.data else { return XCTFail("\(state.action.data)") }
    }

    func testABodyWithoutResultIsRejected() {
        XCTAssertThrowsError(try AuthflowResponse.decodeResult(data: Data(#"{"error": {"reason": "InvalidCredentials"}}"#.utf8))) { error in
            guard case AuthgearError.runtimeError = error else { return XCTFail("\(error)") }
        }
    }

    // MARK: - Data types

    func testIdentificationData() throws {
        let state = try decode(action: """
        {"type": "identify", "data": {"type": "identification_data", "options": [
          {"identification": "email", "bot_protection": {"enabled": true, "provider": {"type": "cloudflare"}}},
          {"identification": "oauth", "oauth_provider_type": "google", "provider_type": "google",
           "oauth_provider_alias": "google", "alias": "google", "wechat_app_type": "mobile", "provider_status": "active"},
          {"identification": "passkey", "request_options": {"publicKey": {"challenge": "abc", "allowCredentials": [], "userVerification": "preferred", "timeout": 300000}, "mediation": "conditional"}},
          {"identification": "ldap", "server_name": "corp"},
          {"identification": "select_account", "display_name": "John", "user_id": "user-1"},
          {"identification": "phone", "form": {"name": "profile", "fields": [{"key": "name", "type": "string", "required": true}]}}
        ]}}
        """)
        guard case let .identificationData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.options.count, 6)

        let email = data.options[0]
        XCTAssertEqual(email.identification, .email)
        XCTAssertEqual(email.botProtection?.enabled, true)
        XCTAssertEqual(email.botProtection?.providerType, .cloudflare)
        XCTAssertNil(email.oauthProviderType)
        XCTAssertNil(email.oauthProviderAlias)
        XCTAssertNil(email.wechatAppType)
        XCTAssertNil(email.providerStatus)
        XCTAssertNil(email.requestOptions)
        XCTAssertNil(email.serverName)
        XCTAssertNil(email.displayName)
        XCTAssertNil(email.userID)
        XCTAssertNil(email.form)

        let oauth = data.options[1]
        XCTAssertEqual(oauth.identification, .oauth)
        XCTAssertEqual(oauth.oauthProviderType, "google")
        XCTAssertEqual(oauth.oauthProviderAlias, "google")
        XCTAssertEqual(oauth.wechatAppType, "mobile")
        XCTAssertEqual(oauth.providerStatus, .active)
        XCTAssertNil(oauth.botProtection)

        let passkey = data.options[2]
        XCTAssertEqual(passkey.identification, .passkey)
        let requestOptions = try XCTUnwrap(passkey.requestOptions)
        XCTAssertEqual(requestOptions as NSDictionary, [
            "publicKey": ["challenge": "abc", "allowCredentials": [], "userVerification": "preferred", "timeout": 300_000],
            "mediation": "conditional"
        ] as NSDictionary)

        XCTAssertEqual(data.options[3].identification, .ldap)
        XCTAssertEqual(data.options[3].serverName, "corp")
        XCTAssertEqual(data.options[4].identification, .selectAccount)
        XCTAssertEqual(data.options[4].displayName, "John")
        XCTAssertEqual(data.options[4].userID, "user-1")
        XCTAssertEqual(data.options[5].identification, .phone)
        XCTAssertEqual(data.options[5].form?.name, "profile")
        XCTAssertEqual(data.options[5].form?.fields.map(\.key), ["name"])
    }

    func testIdentificationDataWithNullOptions() throws {
        let state = try decode(action: #"{"type": "identify", "data": {"type": "identification_data", "options": null}}"#)
        guard case let .identificationData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertTrue(data.options.isEmpty)
    }

    func testLegacyOAuthKeys() throws {
        let state = try decode(action: """
        {"type": "identify", "data": {"type": "identification_data", "options": [
          {"identification": "oauth", "provider_type": "github", "alias": "gh"},
          {"identification": "oauth", "oauth_provider_type": "google", "provider_type": "legacy_type", "oauth_provider_alias": "google", "alias": "legacy_alias"}
        ]}}
        """)
        guard case let .identificationData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.options[0].oauthProviderType, "github")
        XCTAssertEqual(data.options[0].oauthProviderAlias, "gh")
        XCTAssertEqual(data.options[1].oauthProviderType, "google")
        XCTAssertEqual(data.options[1].oauthProviderAlias, "google")
    }

    func testAuthenticationData() throws {
        let state = try decode(action: """
        {"type": "authenticate", "data": {"type": "authentication_data", "device_token_enabled": true, "options": [
          {"authentication": "primary_password"},
          {"authentication": "primary_oob_otp_email", "otp_form": "link", "masked_display_name": "j***@example.com", "channels": ["email"],
           "bot_protection": {"enabled": true, "provider": {"type": "recaptchav2"}}},
          {"authentication": "primary_passkey", "request_options": {"publicKey": {"challenge": "xyz", "allowCredentials": [{"type": "public-key", "id": "cred"}]}}},
          {"authentication": "secondary_totp"}
        ]}}
        """)
        guard case let .authenticationData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertTrue(data.deviceTokenEnabled)
        XCTAssertEqual(data.options.map(\.authentication), [.primaryPassword, .primaryOOBOTPEmail, .primaryPasskey, .secondaryTOTP])

        let password = data.options[0]
        XCTAssertNil(password.botProtection)
        XCTAssertNil(password.otpForm)
        XCTAssertNil(password.maskedDisplayName)
        XCTAssertEqual(password.channels, [])
        XCTAssertNil(password.requestOptions)

        let email = data.options[1]
        XCTAssertEqual(email.otpForm, .link)
        XCTAssertEqual(email.maskedDisplayName, "j***@example.com")
        XCTAssertEqual(email.channels, [.email])
        XCTAssertEqual(email.botProtection?.providerType, .recaptchav2)

        let requestOptions = try XCTUnwrap(data.options[2].requestOptions)
        XCTAssertEqual(requestOptions as NSDictionary, [
            "publicKey": ["challenge": "xyz", "allowCredentials": [["type": "public-key", "id": "cred"]]]
        ] as NSDictionary)
    }

    func testAuthenticationDataOfReauthWithNullOptions() throws {
        let state = try decode(action: #"{"type": "authenticate", "data": {"type": "authentication_data", "options": null, "device_token_enabled": false}}"#, type: "reauth", flowType: .reauth)
        guard case let .authenticationData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertTrue(data.options.isEmpty)
        XCTAssertFalse(data.deviceTokenEnabled)
    }

    func testOAuthData() throws {
        let state = try decode(action: """
        {"type": "identify", "identification": "oauth", "data": {"type": "oauth_data",
          "oauth_provider_alias": "google", "alias": "google", "oauth_provider_type": "google",
          "oauth_authorization_url": "https://accounts.google.com/o/oauth2/v2/auth?client_id=a&state=b",
          "wechat_app_type": "web", "provider_status": "using_demo_credentials"}}
        """)
        XCTAssertEqual(state.action.identification, .oauth)
        guard case let .oauthData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.oauthProviderAlias, "google")
        XCTAssertEqual(data.oauthProviderType, "google")
        XCTAssertEqual(data.oauthAuthorizationURL, "https://accounts.google.com/o/oauth2/v2/auth?client_id=a&state=b")
        XCTAssertEqual(data.wechatAppType, "web")
        XCTAssertEqual(data.providerStatus, .usingDemoCredentials)
    }

    func testOAuthDataWithLegacyAliasOnly() throws {
        let state = try decode(action: #"{"type": "identify", "data": {"type": "oauth_data", "alias": "google"}}"#)
        guard case let .oauthData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.oauthProviderAlias, "google")
        XCTAssertNil(data.oauthProviderType)
        XCTAssertNil(data.oauthAuthorizationURL)
        XCTAssertNil(data.wechatAppType)
        XCTAssertNil(data.providerStatus)
    }

    func testAccountLinkingIdentificationData() throws {
        let state = try decode(action: """
        {"type": "identify", "data": {"type": "account_linking_identification_data", "options": [
          {"identification": "oauth", "masked_display_name": "j***@example.com", "action": "login_and_link",
           "provider_type": "google", "alias": "google", "provider_status": "missing_credentials",
           "bot_protection": {"enabled": false}},
          {"identification": "email", "action": "login_and_link"}
        ]}}
        """, type: "signup", flowType: .signup)
        guard case let .accountLinkingIdentificationData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        let oauth = data.options[0]
        XCTAssertEqual(oauth.identification, .oauth)
        XCTAssertEqual(oauth.maskedDisplayName, "j***@example.com")
        XCTAssertEqual(oauth.action, .loginAndLink)
        XCTAssertEqual(oauth.oauthProviderType, "google")
        XCTAssertEqual(oauth.oauthProviderAlias, "google")
        XCTAssertEqual(oauth.providerStatus, .missingCredentials)
        XCTAssertEqual(oauth.botProtection?.enabled, false)
        XCTAssertNil(oauth.botProtection?.providerType)
        let email = data.options[1]
        XCTAssertNil(email.maskedDisplayName)
        XCTAssertNil(email.oauthProviderType)
        XCTAssertNil(email.oauthProviderAlias)
        XCTAssertNil(email.providerStatus)
        XCTAssertNil(email.botProtection)
    }

    func testCreateAuthenticatorData() throws {
        let state = try decode(action: """
        {"type": "create_authenticator", "data": {"type": "create_authenticator_data", "options": [
          {"authentication": "primary_password", "password_policy": \(passwordPolicyJSON)},
          {"authentication": "primary_oob_otp_sms", "otp_form": "code", "channels": ["sms", "whatsapp"],
           "target": {"masked_display_name": "+8529876****", "verification_required": false},
           "bot_protection": {"enabled": true}},
          {"authentication": "secondary_totp"}
        ]}}
        """, type: "signup", flowType: .signup)
        guard case let .createAuthenticatorData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        try assertFullPasswordPolicy(data.options[0].passwordPolicy)
        XCTAssertNil(data.options[0].target)

        let sms = data.options[1]
        XCTAssertEqual(sms.authentication, .primaryOOBOTPSMS)
        XCTAssertEqual(sms.otpForm, .code)
        XCTAssertEqual(sms.channels, [.sms, .whatsapp])
        XCTAssertEqual(sms.target?.maskedDisplayName, "+8529876****")
        XCTAssertEqual(sms.target?.verificationRequired, false)
        XCTAssertEqual(sms.botProtection?.enabled, true)
        XCTAssertNil(sms.passwordPolicy)

        let totp = data.options[2]
        XCTAssertNil(totp.otpForm)
        XCTAssertEqual(totp.channels, [])
        XCTAssertNil(totp.botProtection)
    }

    func testCreateAuthenticatorDataUnderAuthenticateFollowsTheDataType() throws {
        let state = try decode(action: """
        {"type": "authenticate", "data": {"type": "create_authenticator_data", "options": [{"authentication": "secondary_totp"}]}}
        """)
        XCTAssertEqual(state.action.type, .authenticate)
        guard case let .createAuthenticatorData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.options.map(\.authentication), [.secondaryTOTP])
    }

    func testCreateAuthenticatorDataWithoutOptions() throws {
        let state = try decode(action: #"{"type": "create_authenticator", "data": {"type": "create_authenticator_data"}}"#)
        guard case let .createAuthenticatorData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertTrue(data.options.isEmpty)
    }

    func testViewRecoveryCodeData() throws {
        let state = try decode(action: #"{"type": "view_recovery_code", "data": {"type": "view_recovery_code_data", "recovery_codes": ["AAAA-BBBB", "CCCC-DDDD"]}}"#, type: "signup", flowType: .signup)
        guard case let .viewRecoveryCodeData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.recoveryCodes, ["AAAA-BBBB", "CCCC-DDDD"])
    }

    func testFillFormData() throws {
        let state = try decode(action: """
        {"type": "fill_form", "data": {"type": "fill_form_data", "form": {"name": "profile", "fields": [
          {"key": "given_name", "type": "string", "required": true, "value": "John", "suggestions": ["Johnny"],
           "constraints": {"min_length": 1, "max_length": 10, "allowed_characters": ["a-z"], "pattern": "^[a-z]+$"}},
          {"key": "age", "type": "integer", "required": false, "value": 30, "constraints": {"minimum": 0, "maximum": 150.5}},
          {"key": "plan", "type": "enum", "required": true, "options": [{"value": "free"}, {"value": "pro"}]},
          {"key": "subscribed", "type": "boolean", "required": false, "value": true},
          {"key": "address", "type": "address", "required": false, "value": {"street_address": "1 Main St"}},
          {"key": "nickname", "type": "new_field_type", "required": false}
        ]}}}
        """, type: "signup", flowType: .signup)
        guard case let .fillFormData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.form.name, "profile")
        let fields = data.form.fields
        XCTAssertEqual(fields.map(\.key), ["given_name", "age", "plan", "subscribed", "address", "nickname"])

        XCTAssertEqual(fields[0].type, .string)
        XCTAssertTrue(fields[0].required)
        XCTAssertEqual(fields[0].value as? String, "John")
        XCTAssertEqual(fields[0].suggestions, ["Johnny"])
        XCTAssertEqual(fields[0].options, [])
        XCTAssertEqual(fields[0].constraints?.minLength, 1)
        XCTAssertEqual(fields[0].constraints?.maxLength, 10)
        XCTAssertEqual(fields[0].constraints?.allowedCharacters, ["a-z"])
        XCTAssertEqual(fields[0].constraints?.pattern, "^[a-z]+$")
        XCTAssertNil(fields[0].constraints?.minimum)

        XCTAssertEqual(fields[1].type, .integer)
        XCTAssertEqual(fields[1].value as? Int, 30)
        XCTAssertEqual(fields[1].constraints?.minimum, 0)
        XCTAssertEqual(fields[1].constraints?.maximum, 150.5)

        XCTAssertEqual(fields[2].type, .enum)
        XCTAssertEqual(fields[2].options, ["free", "pro"])
        XCTAssertNil(fields[2].value)
        XCTAssertEqual(fields[2].suggestions, [])
        XCTAssertNil(fields[2].constraints)

        XCTAssertEqual(fields[3].value as? Bool, true)
        XCTAssertEqual(fields[4].value as? NSDictionary, ["street_address": "1 Main St"] as NSDictionary)
        XCTAssertEqual(fields[5].type, .unknown("new_field_type"))
    }

    func testTheValueOfANumberFieldIsADouble() throws {
        let state = try decode(action: """
        {"type": "fill_form", "data": {"type": "fill_form_data", "form": {"fields": [
          {"key": "height", "type": "number", "required": false, "value": 3},
          {"key": "weight", "type": "number", "required": false, "value": 3.5}
        ]}}}
        """)
        guard case let .fillFormData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.form.fields[0].value as? Double, 3)
        XCTAssertEqual(data.form.fields[1].value as? Double, 3.5)
        XCTAssertNil(data.form.name)
    }

    func testSelectOOBOTPChannelsData() throws {
        let state = try decode(action: #"{"type": "verify", "data": {"type": "select_oob_otp_channels_data", "channels": ["sms", "whatsapp"], "masked_claim_value": "+8529876****"}}"#, type: "signup", flowType: .signup)
        guard case let .selectOOBOTPChannelsData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.channels, [.sms, .whatsapp])
        XCTAssertEqual(data.maskedClaimValue, "+8529876****")
    }

    func testVerifyOOBOTPDataWithEveryField() throws {
        let state = try decode(action: """
        {"type": "authenticate", "authentication": "primary_oob_otp_sms", "data": {"type": "verify_oob_otp_data",
          "channel": "sms", "otp_form": "code", "masked_claim_value": "+8529876****", "code_length": 6,
          "can_resend_at": "2023-09-21T00:00:00+08:00", "can_check": false, "failed_attempt_rate_limit_exceeded": true,
          "delivery_status": "failed",
          "delivery_error": {"name": "ServiceUnavailable", "reason": "SMSGatewayError", "message": "gateway error", "code": 503, "info": {"provider": "twilio"}}}}
        """)
        guard case let .verifyOOBOTPData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.channel, .sms)
        XCTAssertEqual(data.otpForm, .code)
        XCTAssertNil(data.websocketURL)
        XCTAssertEqual(data.maskedClaimValue, "+8529876****")
        XCTAssertEqual(data.codeLength, 6)
        XCTAssertEqual(data.canResendAt, date("2023-09-20T16:00:00Z"))
        XCTAssertFalse(data.canCheck)
        XCTAssertTrue(data.failedAttemptRateLimitExceeded)
        XCTAssertEqual(data.deliveryStatus, .failed)
        XCTAssertEqual(data.deliveryError?.reason, "SMSGatewayError")
        XCTAssertEqual(data.deliveryError?.info?["provider"] as? String, "twilio")
        // A code step is not a login link step.
        XCTAssertTrue(type(of: state) == AuthflowState.self)
    }

    func testVerifyOOBOTPDataWithOnlyTheFieldsAlwaysSent() throws {
        let state = try decode(action: """
        {"type": "verify", "data": {"type": "verify_oob_otp_data", "can_resend_at": "0001-01-01T00:00:00Z",
          "can_check": false, "failed_attempt_rate_limit_exceeded": false, "delivery_status": ""}}
        """, type: "signup", flowType: .signup)
        guard case let .verifyOOBOTPData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertNil(data.channel)
        XCTAssertNil(data.otpForm)
        XCTAssertNil(data.websocketURL)
        XCTAssertNil(data.maskedClaimValue)
        XCTAssertNil(data.codeLength)
        // Go's zero time: the code can be sent again now.
        XCTAssertLessThan(data.canResendAt, Date())
        XCTAssertFalse(data.canCheck)
        XCTAssertFalse(data.failedAttemptRateLimitExceeded)
        XCTAssertNil(data.deliveryStatus)
        XCTAssertNil(data.deliveryError)
    }

    func testCanResendAtWithFractionalSeconds() throws {
        let state = try decode(action: """
        {"type": "verify", "data": {"type": "verify_oob_otp_data", "can_resend_at": "2023-09-21T00:00:00.123456789Z",
          "can_check": false, "failed_attempt_rate_limit_exceeded": false, "delivery_status": "sending"}}
        """, type: "signup", flowType: .signup)
        guard case let .verifyOOBOTPData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.canResendAt.timeIntervalSince(date("2023-09-21T00:00:00Z")), 0.123, accuracy: 0.001)
        XCTAssertEqual(data.deliveryStatus, .sending)
    }

    func testCreatePasskeyData() throws {
        let state = try decode(action: """
        {"type": "prompt_create_passkey", "data": {"type": "create_passkey_data", "allow_do_not_ask_again": true,
          "creation_options": {"publicKey": {"challenge": "abc", "rp": {"id": "example.com", "name": "Example"},
            "user": {"id": "dXNlcg", "name": "user", "displayName": "User"},
            "pubKeyCredParams": [{"type": "public-key", "alg": -7}],
            "authenticatorSelection": {"residentKey": "required", "userVerification": "preferred"}}}}}
        """)
        guard case let .createPasskeyData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertTrue(data.allowDoNotAskAgain)
        let options = try XCTUnwrap(data.creationOptions)
        XCTAssertEqual(options as NSDictionary, [
            "publicKey": [
                "challenge": "abc",
                "rp": ["id": "example.com", "name": "Example"],
                "user": ["id": "dXNlcg", "name": "user", "displayName": "User"],
                "pubKeyCredParams": [["type": "public-key", "alg": -7]],
                "authenticatorSelection": ["residentKey": "required", "userVerification": "preferred"]
            ]
        ] as NSDictionary)
    }

    func testCreatePasskeyDataWithoutOptionalFields() throws {
        let state = try decode(action: #"{"type": "prompt_create_passkey", "data": {"type": "create_passkey_data"}}"#)
        guard case let .createPasskeyData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertNil(data.creationOptions)
        XCTAssertFalse(data.allowDoNotAskAgain)
    }

    func testCreateTOTPData() throws {
        let state = try decode(action: """
        {"type": "create_authenticator", "authentication": "secondary_totp", "data": {"type": "create_totp_data",
          "secret": "JBSWY3DPEHPK3PXP", "otpauth_uri": "otpauth://totp/Example:user?secret=JBSWY3DPEHPK3PXP&issuer=Example"}}
        """, type: "signup", flowType: .signup)
        guard case let .createTOTPData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.secret, "JBSWY3DPEHPK3PXP")
        XCTAssertEqual(data.otpauthURI, "otpauth://totp/Example:user?secret=JBSWY3DPEHPK3PXP&issuer=Example")
    }

    func testNewPasswordDataOfAPasswordReset() throws {
        let state = try decode(action: """
        {"type": "reset_password", "data": {"type": "new_password_data", "password_policy": \(passwordPolicyJSON), "masked_target": "j***@example.com"}}
        """, type: "account_recovery", flowType: .accountRecovery)
        guard case let .newPasswordData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        try assertFullPasswordPolicy(data.passwordPolicy)
        XCTAssertEqual(data.maskedTarget, "j***@example.com")
        XCTAssertNil(data.forceChangeReason)
    }

    func testNewPasswordDataOfAForcedChange() throws {
        let state = try decode(action: """
        {"type": "change_password", "data": {"type": "new_password_data", "password_policy": {}, "force_change_reason": "expiry"}}
        """)
        guard case let .newPasswordData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.forceChangeReason, .expiry)
        XCTAssertNil(data.maskedTarget)
        let policy = try XCTUnwrap(data.passwordPolicy)
        XCTAssertNil(policy.minimumLength)
        XCTAssertFalse(policy.uppercaseRequired)
        XCTAssertFalse(policy.lowercaseRequired)
        XCTAssertFalse(policy.alphabetRequired)
        XCTAssertFalse(policy.digitRequired)
        XCTAssertFalse(policy.symbolRequired)
        XCTAssertNil(policy.minimumZxcvbnScore)
        XCTAssertNil(policy.history)
        XCTAssertEqual(policy.excludedKeywords, [])
    }

    func testAccountRecoveryIdentificationData() throws {
        let state = try decode(action: """
        {"type": "identify", "data": {"type": "account_recovery_identification_data", "options": [
          {"identification": "email"},
          {"identification": "phone", "bot_protection": {"enabled": true, "provider": {"type": "recaptchav2"}}}
        ]}}
        """, type: "account_recovery", flowType: .accountRecovery)
        guard case let .accountRecoveryIdentificationData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.options.map(\.identification), [.email, .phone])
        XCTAssertNil(data.options[0].botProtection)
        XCTAssertEqual(data.options[1].botProtection?.providerType, .recaptchav2)
    }

    func testAccountRecoveryIdentificationDataWithNullOptions() throws {
        let state = try decode(action: #"{"type": "identify", "data": {"type": "account_recovery_identification_data", "options": null}}"#, type: "account_recovery", flowType: .accountRecovery)
        guard case let .accountRecoveryIdentificationData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertTrue(data.options.isEmpty)
    }

    func testAccountRecoverySelectDestinationData() throws {
        let state = try decode(action: """
        {"type": "select_destination", "data": {"type": "account_recovery_select_destination_data", "options": [
          {"masked_display_name": "j***@example.com", "channel": "email", "otp_form": "link"},
          {"masked_display_name": "+8529876****", "channel": "sms", "otp_form": "code"}
        ]}}
        """, type: "account_recovery", flowType: .accountRecovery)
        guard case let .accountRecoverySelectDestinationData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.options.map(\.maskedDisplayName), ["j***@example.com", "+8529876****"])
        XCTAssertEqual(data.options.map(\.channel), [.email, .sms])
        XCTAssertEqual(data.options.map(\.otpForm), [.link, .code])
    }

    func testAccountRecoveryVerifyCodeData() throws {
        let state = try decode(action: """
        {"type": "verify_account_recovery_code", "data": {"type": "account_recovery_verify_code_data",
          "masked_display_name": "j***@example.com", "channel": "email", "otp_form": "code", "code_length": 6,
          "can_resend_at": "2023-09-21T00:00:00+08:00", "failed_attempt_rate_limit_exceeded": true}}
        """, type: "account_recovery", flowType: .accountRecovery)
        guard case let .accountRecoveryVerifyCodeData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.maskedDisplayName, "j***@example.com")
        XCTAssertEqual(data.channel, .email)
        XCTAssertEqual(data.otpForm, .code)
        XCTAssertEqual(data.codeLength, 6)
        XCTAssertEqual(data.canResendAt, date("2023-09-20T16:00:00Z"))
        XCTAssertTrue(data.failedAttemptRateLimitExceeded)
    }

    func testAccountRecoveryVerifyCodeDataOfALink() throws {
        let state = try decode(action: """
        {"type": "verify_account_recovery_code", "data": {"type": "account_recovery_verify_code_data",
          "masked_display_name": "j***@example.com", "channel": "email", "otp_form": "link",
          "can_resend_at": "0001-01-01T00:00:00Z", "failed_attempt_rate_limit_exceeded": false}}
        """, type: "account_recovery", flowType: .accountRecovery)
        guard case let .accountRecoveryVerifyCodeData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.otpForm, .link)
        XCTAssertNil(data.codeLength)
        XCTAssertFalse(data.failedAttemptRateLimitExceeded)
    }

    // MARK: - The class of a state

    func testAFinishedFlowWithACodeIsAFinishedState() throws {
        let state = try decode(action: #"{"type": "finished", "data": {"code": "authorization-code"}}"#)
        let finished = try XCTUnwrap(state as? AuthflowFinishedState)
        XCTAssertEqual(finished.code, "authorization-code")
        XCTAssertTrue(finished.isFinished)
        guard case let .finished(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertNil(data.finishRedirectURI)
    }

    func testAFinishedSignupLoginFlowIsAFinishedState() throws {
        let state = try decode(action: #"{"type": "finished", "data": {"code": "authorization-code"}}"#, type: "signup", flowType: .signupLogin)
        XCTAssertTrue(state is AuthflowFinishedState)
        XCTAssertEqual(state.type, .signup)
        XCTAssertEqual(state.context.createdFlowType, .signupLogin)
    }

    func testAFinishedAccountRecoveryFlowIsAFinishedStateWithNoCode() throws {
        let state = try decode(action: #"{"type": "finished", "data": {"finish_redirect_uri": "https://auth.example.com/flows/reset_password_success"}}"#, type: "account_recovery", flowType: .accountRecovery)
        XCTAssertTrue(state is AuthflowFinishedState)
        XCTAssertTrue(state.isFinished)
        XCTAssertNil((state as? AuthflowFinishedState)?.code)
        guard case let .finished(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.finishRedirectURI, "https://auth.example.com/flows/reset_password_success")
    }

    func testAFinishedTokenFlowWithoutACodeIsRejected() {
        XCTAssertThrowsError(try decode(action: #"{"type": "finished", "data": {"finish_redirect_uri": "https://auth.example.com/"}}"#)) { error in
            guard case let AuthgearError.runtimeError(message) = error else { return XCTFail("\(error)") }
            XCTAssertTrue(message.contains("Contact Authgear support"), message)
        }
    }

    func testALoginLinkStepIsALoginLinkState() throws {
        let state = try decode(action: """
        {"type": "authenticate", "authentication": "primary_oob_otp_email", "data": {"type": "verify_oob_otp_data",
          "channel": "email", "otp_form": "link", "websocket_url": "wss://auth.example.com/api/v1/authentication_flows/ws?channel=abc",
          "masked_claim_value": "j***@example.com", "code_length": 32, "can_resend_at": "2023-09-21T00:00:00Z",
          "can_check": false, "failed_attempt_rate_limit_exceeded": false, "delivery_status": "sent"}}
        """)
        let loginLink = try XCTUnwrap(state as? AuthflowLoginLinkState)
        XCTAssertEqual(loginLink.websocketURL, URL(string: "wss://auth.example.com/api/v1/authentication_flows/ws?channel=abc"))
        XCTAssertEqual(loginLink.data.otpForm, .link)
        XCTAssertEqual(loginLink.data.codeLength, 32)
        XCTAssertEqual(loginLink.data.deliveryStatus, .sent)
    }

    // MARK: - Unknown values

    func testUnknownValuesDecodeToUnknown() throws {
        let state = try decode(action: """
        {"type": "new_step", "identification": "new_id", "authentication": "new_authn",
         "data": {"type": "new_data", "some_field": "value", "nested": {"a": [1, 2]}}}
        """, type: "new_flow")
        XCTAssertEqual(state.type, .unknown("new_flow"))
        XCTAssertEqual(state.action.type, .unknown("new_step"))
        XCTAssertEqual(state.action.identification, .unknown("new_id"))
        XCTAssertEqual(state.action.authentication, .unknown("new_authn"))
        guard case let .unknown(dataType) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(dataType, "new_data")
        XCTAssertEqual(state.action.rawData as NSDictionary, [
            "type": "new_data", "some_field": "value", "nested": ["a": [1, 2]]
        ] as NSDictionary)
    }

    func testAnUnknownOTPFormDecodesToUnknown() throws {
        let state = try decode(action: """
        {"type": "authenticate", "data": {"type": "verify_oob_otp_data", "otp_form": "new_form", "websocket_url": "wss://auth.example.com/ws",
          "can_resend_at": "0001-01-01T00:00:00Z", "can_check": false, "failed_attempt_rate_limit_exceeded": false, "delivery_status": "new_status"}}
        """)
        guard case let .verifyOOBOTPData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.otpForm, .unknown("new_form"))
        XCTAssertEqual(data.deliveryStatus, .unknown("new_status"))
        XCTAssertTrue(type(of: state) == AuthflowState.self)
    }

    func testAnUnknownFieldIsKeptInRawData() throws {
        let state = try decode(action: """
        {"type": "view_recovery_code", "data": {"type": "view_recovery_code_data", "recovery_codes": ["A"], "new_field": {"x": true}}}
        """)
        guard case let .viewRecoveryCodeData(data) = state.action.data else { return XCTFail("\(state.action.data)") }
        XCTAssertEqual(data.recoveryCodes, ["A"])
        XCTAssertEqual(state.action.rawData as NSDictionary, [
            "type": "view_recovery_code_data", "recovery_codes": ["A"], "new_field": ["x": true]
        ] as NSDictionary)
    }

    func testTheResultIsKeptAsSent() throws {
        let body = """
        {"result": {"state_token": "authflowstate_abc", "type": "login", "name": "default", "id": "flow-id",
          "action": {"type": "identify", "data": {"type": "identification_data", "options": [{"identification": "email"}]}}}}
        """
        let state = try decode(body)
        let expected = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any])["result"]
        XCTAssertEqual(state.rawResult as NSDictionary, expected as? NSDictionary)
    }
}
