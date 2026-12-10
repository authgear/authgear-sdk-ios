import Foundation

/// The data of the current step, `action.data`, typed by its `type`.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
/// A data type this SDK does not know is `.unknown(type:)`; its fields are in `AuthflowAction.rawData`.
public enum AuthflowData {
    case identificationData(AuthflowIdentificationData)
    case authenticationData(AuthflowAuthenticationData)
    case oauthData(AuthflowOAuthData)
    case accountLinkingIdentificationData(AuthflowAccountLinkingIdentificationData)
    case createAuthenticatorData(AuthflowCreateAuthenticatorData)
    case viewRecoveryCodeData(AuthflowViewRecoveryCodeData)
    case fillFormData(AuthflowFillFormData)
    case selectOOBOTPChannelsData(AuthflowSelectOOBOTPChannelsData)
    case verifyOOBOTPData(AuthflowVerifyOOBOTPData)
    case createPasskeyData(AuthflowCreatePasskeyData)
    case createTOTPData(AuthflowCreateTOTPData)
    case newPasswordData(AuthflowNewPasswordData)
    case accountRecoveryIdentificationData(AuthflowAccountRecoveryIdentificationData)
    case accountRecoverySelectDestinationData(AuthflowAccountRecoverySelectDestinationData)
    case accountRecoveryVerifyCodeData(AuthflowAccountRecoveryVerifyCodeData)
    case finished(AuthflowFinishedData)
    /// The step has no data. `action.identification` or `action.authentication` names the branch.
    case empty
    case unknown(type: String)
}

extension AuthflowData {
    /// `actionType` is needed because the finished data has no `type`.
    static func decode(from container: KeyedDecodingContainer<AuthflowActionResponse.CodingKeys>, actionType: AuthflowActionType) throws -> AuthflowData {
        let key = AuthflowActionResponse.CodingKeys.data
        if actionType == .finished {
            return try .finished(container.decodeIfPresent(AuthflowFinishedData.self, forKey: key) ?? AuthflowFinishedData(code: nil, finishRedirectURI: nil))
        }
        guard try container.contains(key) && !container.decodeNil(forKey: key) else {
            return .empty
        }
        let typeContainer = try container.nestedContainer(keyedBy: DataTypeKey.self, forKey: key)
        guard let dataType = try typeContainer.decodeIfPresent(String.self, forKey: .type) else {
            return .empty
        }
        switch dataType {
        case "identification_data":
            return try .identificationData(container.decode(AuthflowIdentificationData.self, forKey: key))
        case "authentication_data":
            return try .authenticationData(container.decode(AuthflowAuthenticationData.self, forKey: key))
        case "oauth_data":
            return try .oauthData(container.decode(AuthflowOAuthData.self, forKey: key))
        case "account_linking_identification_data":
            return try .accountLinkingIdentificationData(container.decode(AuthflowAccountLinkingIdentificationData.self, forKey: key))
        case "create_authenticator_data":
            return try .createAuthenticatorData(container.decode(AuthflowCreateAuthenticatorData.self, forKey: key))
        case "view_recovery_code_data":
            return try .viewRecoveryCodeData(container.decode(AuthflowViewRecoveryCodeData.self, forKey: key))
        case "fill_form_data":
            return try .fillFormData(container.decode(AuthflowFillFormData.self, forKey: key))
        case "select_oob_otp_channels_data":
            return try .selectOOBOTPChannelsData(container.decode(AuthflowSelectOOBOTPChannelsData.self, forKey: key))
        case "verify_oob_otp_data":
            return try .verifyOOBOTPData(container.decode(AuthflowVerifyOOBOTPData.self, forKey: key))
        case "create_passkey_data":
            return try .createPasskeyData(container.decode(AuthflowCreatePasskeyData.self, forKey: key))
        case "create_totp_data":
            return try .createTOTPData(container.decode(AuthflowCreateTOTPData.self, forKey: key))
        case "new_password_data":
            return try .newPasswordData(container.decode(AuthflowNewPasswordData.self, forKey: key))
        case "account_recovery_identification_data":
            return try .accountRecoveryIdentificationData(container.decode(AuthflowAccountRecoveryIdentificationData.self, forKey: key))
        case "account_recovery_select_destination_data":
            return try .accountRecoverySelectDestinationData(container.decode(AuthflowAccountRecoverySelectDestinationData.self, forKey: key))
        case "account_recovery_verify_code_data":
            return try .accountRecoveryVerifyCodeData(container.decode(AuthflowAccountRecoveryVerifyCodeData.self, forKey: key))
        default:
            return .unknown(type: dataType)
        }
    }

    private enum DataTypeKey: String, CodingKey {
        case type
    }
}

// MARK: - Data

public struct AuthflowIdentificationData: Decodable {
    public let options: [AuthflowIdentificationOption]

    enum CodingKeys: String, CodingKey {
        case options
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        options = try c.decodeIfPresent([AuthflowIdentificationOption].self, forKey: .options) ?? []
    }
}

public struct AuthflowAuthenticationData: Decodable {
    public let options: [AuthflowAuthenticationOption]
    public let deviceTokenEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case options
        case deviceTokenEnabled = "device_token_enabled"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // A reauth flow sends null options.
        options = try c.decodeIfPresent([AuthflowAuthenticationOption].self, forKey: .options) ?? []
        deviceTokenEnabled = try c.decodeIfPresent(Bool.self, forKey: .deviceTokenEnabled) ?? false
    }
}

public struct AuthflowOAuthData: Decodable {
    public let oauthProviderAlias: String?
    public let oauthProviderType: String?
    public let oauthAuthorizationURL: String?
    public let wechatAppType: String?
    public let providerStatus: AuthflowOAuthProviderStatus?

    enum CodingKeys: String, CodingKey {
        case oauthProviderAlias = "oauth_provider_alias"
        case alias
        case oauthProviderType = "oauth_provider_type"
        case oauthAuthorizationURL = "oauth_authorization_url"
        case wechatAppType = "wechat_app_type"
        case providerStatus = "provider_status"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        oauthProviderAlias = try c.decodeIfPresent(String.self, forKey: .oauthProviderAlias) ?? c.decodeIfPresent(String.self, forKey: .alias)
        oauthProviderType = try c.decodeIfPresent(String.self, forKey: .oauthProviderType)
        oauthAuthorizationURL = try c.decodeIfPresent(String.self, forKey: .oauthAuthorizationURL)
        wechatAppType = try c.decodeIfPresent(String.self, forKey: .wechatAppType)
        providerStatus = try c.decodeIfPresent(AuthflowOAuthProviderStatus.self, forKey: .providerStatus)
    }
}

public struct AuthflowAccountLinkingIdentificationData: Decodable {
    public let options: [AuthflowAccountLinkingOption]

    enum CodingKeys: String, CodingKey {
        case options
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        options = try c.decodeIfPresent([AuthflowAccountLinkingOption].self, forKey: .options) ?? []
    }
}

public struct AuthflowCreateAuthenticatorData: Decodable {
    public let options: [AuthflowCreateAuthenticatorOption]

    enum CodingKeys: String, CodingKey {
        case options
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        options = try c.decodeIfPresent([AuthflowCreateAuthenticatorOption].self, forKey: .options) ?? []
    }
}

public struct AuthflowViewRecoveryCodeData: Decodable {
    public let recoveryCodes: [String]

    enum CodingKeys: String, CodingKey {
        case recoveryCodes = "recovery_codes"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        recoveryCodes = try c.decodeIfPresent([String].self, forKey: .recoveryCodes) ?? []
    }
}

public struct AuthflowFillFormData: Decodable {
    public let form: AuthflowForm

    enum CodingKeys: String, CodingKey {
        case form
    }
}

public struct AuthflowSelectOOBOTPChannelsData: Decodable {
    public let channels: [AuthflowOOBChannel]
    public let maskedClaimValue: String?

    enum CodingKeys: String, CodingKey {
        case channels
        case maskedClaimValue = "masked_claim_value"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        channels = try c.decodeIfPresent([AuthflowOOBChannel].self, forKey: .channels) ?? []
        maskedClaimValue = try c.decodeIfPresent(String.self, forKey: .maskedClaimValue)
    }
}

public struct AuthflowVerifyOOBOTPData: Decodable {
    public let channel: AuthflowOOBChannel?
    public let otpForm: AuthflowOTPForm?
    public let websocketURL: URL?
    public let maskedClaimValue: String?
    public let codeLength: Int?
    /// When the code can be sent again. It is in the past when it can be sent now.
    public let canResendAt: Date
    /// For a link, whether the link has been approved, so `{"check": true}` can be passed.
    public let canCheck: Bool
    public let failedAttemptRateLimitExceeded: Bool
    public let deliveryStatus: AuthflowDeliveryStatus?
    public let deliveryError: ServerError?

    enum CodingKeys: String, CodingKey {
        case channel
        case otpForm = "otp_form"
        case websocketURL = "websocket_url"
        case maskedClaimValue = "masked_claim_value"
        case codeLength = "code_length"
        case canResendAt = "can_resend_at"
        case canCheck = "can_check"
        case failedAttemptRateLimitExceeded = "failed_attempt_rate_limit_exceeded"
        case deliveryStatus = "delivery_status"
        case deliveryError = "delivery_error"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        channel = try c.decodeIfPresent(AuthflowOOBChannel.self, forKey: .channel)
        otpForm = try c.decodeIfPresent(AuthflowOTPForm.self, forKey: .otpForm)
        websocketURL = try c.decodeIfPresent(URL.self, forKey: .websocketURL)
        maskedClaimValue = try c.decodeIfPresent(String.self, forKey: .maskedClaimValue)
        codeLength = try c.decodeIfPresent(Int.self, forKey: .codeLength)
        canResendAt = try c.decodeAuthflowDate(forKey: .canResendAt)
        canCheck = try c.decodeIfPresent(Bool.self, forKey: .canCheck) ?? false
        failedAttemptRateLimitExceeded = try c.decodeIfPresent(Bool.self, forKey: .failedAttemptRateLimitExceeded) ?? false
        // The server always sends delivery_status, as "" when there is none.
        let status = try c.decodeIfPresent(String.self, forKey: .deliveryStatus) ?? ""
        deliveryStatus = status.isEmpty ? nil : AuthflowDeliveryStatus(rawValue: status)
        deliveryError = try c.decodeIfPresent(ServerError.self, forKey: .deliveryError)
    }
}

public struct AuthflowCreatePasskeyData: Decodable {
    /// The WebAuthn creation options, as JSON, for the platform passkey API.
    public let creationOptions: [String: Any]?
    public let allowDoNotAskAgain: Bool

    enum CodingKeys: String, CodingKey {
        case creationOptions = "creation_options"
        case allowDoNotAskAgain = "allow_do_not_ask_again"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        creationOptions = try c.decodeJSONObjectIfPresent(forKey: .creationOptions)
        allowDoNotAskAgain = try c.decodeIfPresent(Bool.self, forKey: .allowDoNotAskAgain) ?? false
    }
}

public struct AuthflowCreateTOTPData: Decodable {
    public let secret: String
    public let otpauthURI: String

    enum CodingKeys: String, CodingKey {
        case secret
        case otpauthURI = "otpauth_uri"
    }
}

/// The data of a step that sets a new password: a password reset, or a forced change at login.
public struct AuthflowNewPasswordData: Decodable {
    public let passwordPolicy: AuthflowPasswordPolicy?
    /// Set when resetting a password.
    public let maskedTarget: String?
    /// Set when the user must change their password to log in.
    public let forceChangeReason: AuthflowForceChangePasswordReason?

    enum CodingKeys: String, CodingKey {
        case passwordPolicy = "password_policy"
        case maskedTarget = "masked_target"
        case forceChangeReason = "force_change_reason"
    }
}

public struct AuthflowAccountRecoveryIdentificationData: Decodable {
    public let options: [AuthflowAccountRecoveryIdentificationOption]

    enum CodingKeys: String, CodingKey {
        case options
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        options = try c.decodeIfPresent([AuthflowAccountRecoveryIdentificationOption].self, forKey: .options) ?? []
    }
}

public struct AuthflowAccountRecoverySelectDestinationData: Decodable {
    public let options: [AuthflowAccountRecoveryDestinationOption]

    enum CodingKeys: String, CodingKey {
        case options
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        options = try c.decodeIfPresent([AuthflowAccountRecoveryDestinationOption].self, forKey: .options) ?? []
    }
}

public struct AuthflowAccountRecoveryVerifyCodeData: Decodable {
    public let maskedDisplayName: String
    public let channel: AuthflowOOBChannel
    public let otpForm: AuthflowOTPForm
    public let codeLength: Int?
    /// When the code can be sent again. It is in the past when it can be sent now.
    public let canResendAt: Date
    public let failedAttemptRateLimitExceeded: Bool

    enum CodingKeys: String, CodingKey {
        case maskedDisplayName = "masked_display_name"
        case channel
        case otpForm = "otp_form"
        case codeLength = "code_length"
        case canResendAt = "can_resend_at"
        case failedAttemptRateLimitExceeded = "failed_attempt_rate_limit_exceeded"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        maskedDisplayName = try c.decode(String.self, forKey: .maskedDisplayName)
        channel = try c.decode(AuthflowOOBChannel.self, forKey: .channel)
        otpForm = try c.decode(AuthflowOTPForm.self, forKey: .otpForm)
        codeLength = try c.decodeIfPresent(Int.self, forKey: .codeLength)
        canResendAt = try c.decodeAuthflowDate(forKey: .canResendAt)
        failedAttemptRateLimitExceeded = try c.decodeIfPresent(Bool.self, forKey: .failedAttemptRateLimitExceeded) ?? false
    }
}

/// The data of a finished flow.
public struct AuthflowFinishedData: Decodable {
    let code: String?
    public let finishRedirectURI: String?

    enum CodingKeys: String, CodingKey {
        case code
        case finishRedirectURI = "finish_redirect_uri"
    }
}

// MARK: - Options

public struct AuthflowIdentificationOption: Decodable {
    public let identification: AuthflowIdentification
    public let botProtection: AuthflowBotProtection?
    public let oauthProviderType: String?
    public let oauthProviderAlias: String?
    public let wechatAppType: String?
    public let providerStatus: AuthflowOAuthProviderStatus?
    /// The WebAuthn request options, as JSON, for the platform passkey API.
    public let requestOptions: [String: Any]?
    public let serverName: String?
    public let displayName: String?
    public let userID: String?
    public let form: AuthflowForm?

    enum CodingKeys: String, CodingKey {
        case identification
        case botProtection = "bot_protection"
        case oauthProviderType = "oauth_provider_type"
        case providerType = "provider_type"
        case oauthProviderAlias = "oauth_provider_alias"
        case alias
        case wechatAppType = "wechat_app_type"
        case providerStatus = "provider_status"
        case requestOptions = "request_options"
        case serverName = "server_name"
        case displayName = "display_name"
        case userID = "user_id"
        case form
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        identification = try c.decode(AuthflowIdentification.self, forKey: .identification)
        botProtection = try c.decodeIfPresent(AuthflowBotProtection.self, forKey: .botProtection)
        oauthProviderType = try c.decodeIfPresent(String.self, forKey: .oauthProviderType) ?? c.decodeIfPresent(String.self, forKey: .providerType)
        oauthProviderAlias = try c.decodeIfPresent(String.self, forKey: .oauthProviderAlias) ?? c.decodeIfPresent(String.self, forKey: .alias)
        wechatAppType = try c.decodeIfPresent(String.self, forKey: .wechatAppType)
        providerStatus = try c.decodeIfPresent(AuthflowOAuthProviderStatus.self, forKey: .providerStatus)
        requestOptions = try c.decodeJSONObjectIfPresent(forKey: .requestOptions)
        serverName = try c.decodeIfPresent(String.self, forKey: .serverName)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        userID = try c.decodeIfPresent(String.self, forKey: .userID)
        form = try c.decodeIfPresent(AuthflowForm.self, forKey: .form)
    }
}

public struct AuthflowAuthenticationOption: Decodable {
    public let authentication: AuthflowAuthentication
    public let botProtection: AuthflowBotProtection?
    public let otpForm: AuthflowOTPForm?
    public let maskedDisplayName: String?
    public let channels: [AuthflowOOBChannel]
    /// The WebAuthn request options, as JSON, for the platform passkey API.
    public let requestOptions: [String: Any]?

    enum CodingKeys: String, CodingKey {
        case authentication
        case botProtection = "bot_protection"
        case otpForm = "otp_form"
        case maskedDisplayName = "masked_display_name"
        case channels
        case requestOptions = "request_options"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        authentication = try c.decode(AuthflowAuthentication.self, forKey: .authentication)
        botProtection = try c.decodeIfPresent(AuthflowBotProtection.self, forKey: .botProtection)
        otpForm = try c.decodeIfPresent(AuthflowOTPForm.self, forKey: .otpForm)
        maskedDisplayName = try c.decodeIfPresent(String.self, forKey: .maskedDisplayName)
        channels = try c.decodeIfPresent([AuthflowOOBChannel].self, forKey: .channels) ?? []
        requestOptions = try c.decodeJSONObjectIfPresent(forKey: .requestOptions)
    }
}

public struct AuthflowCreateAuthenticatorOption: Decodable {
    public let authentication: AuthflowAuthentication
    public let botProtection: AuthflowBotProtection?
    public let otpForm: AuthflowOTPForm?
    public let channels: [AuthflowOOBChannel]
    public let passwordPolicy: AuthflowPasswordPolicy?
    /// Set when the authenticator is created for a claim entered in an earlier step.
    public let target: AuthflowCreateAuthenticatorTarget?

    enum CodingKeys: String, CodingKey {
        case authentication
        case botProtection = "bot_protection"
        case otpForm = "otp_form"
        case channels
        case passwordPolicy = "password_policy"
        case target
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        authentication = try c.decode(AuthflowAuthentication.self, forKey: .authentication)
        botProtection = try c.decodeIfPresent(AuthflowBotProtection.self, forKey: .botProtection)
        otpForm = try c.decodeIfPresent(AuthflowOTPForm.self, forKey: .otpForm)
        channels = try c.decodeIfPresent([AuthflowOOBChannel].self, forKey: .channels) ?? []
        passwordPolicy = try c.decodeIfPresent(AuthflowPasswordPolicy.self, forKey: .passwordPolicy)
        target = try c.decodeIfPresent(AuthflowCreateAuthenticatorTarget.self, forKey: .target)
    }
}

public struct AuthflowCreateAuthenticatorTarget: Decodable {
    public let maskedDisplayName: String
    public let verificationRequired: Bool

    enum CodingKeys: String, CodingKey {
        case maskedDisplayName = "masked_display_name"
        case verificationRequired = "verification_required"
    }
}

public struct AuthflowAccountLinkingOption: Decodable {
    public let identification: AuthflowIdentification
    public let maskedDisplayName: String?
    public let action: AuthflowAccountLinkingAction
    public let botProtection: AuthflowBotProtection?
    public let oauthProviderType: String?
    public let oauthProviderAlias: String?
    public let providerStatus: AuthflowOAuthProviderStatus?

    enum CodingKeys: String, CodingKey {
        case identification
        case maskedDisplayName = "masked_display_name"
        case action
        case botProtection = "bot_protection"
        case oauthProviderType = "oauth_provider_type"
        case providerType = "provider_type"
        case oauthProviderAlias = "oauth_provider_alias"
        case alias
        case providerStatus = "provider_status"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        identification = try c.decode(AuthflowIdentification.self, forKey: .identification)
        maskedDisplayName = try c.decodeIfPresent(String.self, forKey: .maskedDisplayName)
        action = try c.decode(AuthflowAccountLinkingAction.self, forKey: .action)
        botProtection = try c.decodeIfPresent(AuthflowBotProtection.self, forKey: .botProtection)
        // The server sends only the legacy keys here.
        oauthProviderType = try c.decodeIfPresent(String.self, forKey: .oauthProviderType) ?? c.decodeIfPresent(String.self, forKey: .providerType)
        oauthProviderAlias = try c.decodeIfPresent(String.self, forKey: .oauthProviderAlias) ?? c.decodeIfPresent(String.self, forKey: .alias)
        providerStatus = try c.decodeIfPresent(AuthflowOAuthProviderStatus.self, forKey: .providerStatus)
    }
}

public struct AuthflowAccountRecoveryIdentificationOption: Decodable {
    public let identification: AuthflowIdentification
    public let botProtection: AuthflowBotProtection?

    enum CodingKeys: String, CodingKey {
        case identification
        case botProtection = "bot_protection"
    }
}

public struct AuthflowAccountRecoveryDestinationOption: Decodable {
    public let maskedDisplayName: String
    public let channel: AuthflowOOBChannel
    public let otpForm: AuthflowOTPForm

    enum CodingKeys: String, CodingKey {
        case maskedDisplayName = "masked_display_name"
        case channel
        case otpForm = "otp_form"
    }
}

public struct AuthflowBotProtection: Decodable {
    public let enabled: Bool
    public let providerType: AuthflowBotProtectionProviderType?

    enum CodingKeys: String, CodingKey {
        case enabled
        case provider
    }

    private enum ProviderKeys: String, CodingKey {
        case type
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        if try c.contains(.provider) && !c.decodeNil(forKey: .provider) {
            let provider = try c.nestedContainer(keyedBy: ProviderKeys.self, forKey: .provider)
            providerType = try provider.decodeIfPresent(AuthflowBotProtectionProviderType.self, forKey: .type)
        } else {
            providerType = nil
        }
    }
}

public struct AuthflowPasswordPolicy: Decodable {
    public let minimumLength: Int?
    public let uppercaseRequired: Bool
    public let lowercaseRequired: Bool
    public let alphabetRequired: Bool
    public let digitRequired: Bool
    public let symbolRequired: Bool
    public let minimumZxcvbnScore: Int?
    public let history: AuthflowPasswordHistory?
    public let excludedKeywords: [String]

    enum CodingKeys: String, CodingKey {
        case minimumLength = "minimum_length"
        case uppercaseRequired = "uppercase_required"
        case lowercaseRequired = "lowercase_required"
        case alphabetRequired = "alphabet_required"
        case digitRequired = "digit_required"
        case symbolRequired = "symbol_required"
        case minimumZxcvbnScore = "minimum_zxcvbn_score"
        case history
        case excludedKeywords = "excluded_keywords"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        minimumLength = try c.decodeIfPresent(Int.self, forKey: .minimumLength)
        uppercaseRequired = try c.decodeIfPresent(Bool.self, forKey: .uppercaseRequired) ?? false
        lowercaseRequired = try c.decodeIfPresent(Bool.self, forKey: .lowercaseRequired) ?? false
        alphabetRequired = try c.decodeIfPresent(Bool.self, forKey: .alphabetRequired) ?? false
        digitRequired = try c.decodeIfPresent(Bool.self, forKey: .digitRequired) ?? false
        symbolRequired = try c.decodeIfPresent(Bool.self, forKey: .symbolRequired) ?? false
        minimumZxcvbnScore = try c.decodeIfPresent(Int.self, forKey: .minimumZxcvbnScore)
        history = try c.decodeIfPresent(AuthflowPasswordHistory.self, forKey: .history)
        excludedKeywords = try c.decodeIfPresent([String].self, forKey: .excludedKeywords) ?? []
    }
}

public struct AuthflowPasswordHistory: Decodable {
    public let enabled: Bool
    public let size: Int?
    public let days: Int?

    enum CodingKeys: String, CodingKey {
        case enabled
        case size
        case days
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        size = try c.decodeIfPresent(Int.self, forKey: .size)
        days = try c.decodeIfPresent(Int.self, forKey: .days)
    }
}

public struct AuthflowForm: Decodable {
    public let name: String?
    public let fields: [AuthflowFormField]

    enum CodingKeys: String, CodingKey {
        case name
        case fields
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        fields = try c.decodeIfPresent([AuthflowFormField].self, forKey: .fields) ?? []
    }
}

public struct AuthflowFormField: Decodable {
    public let key: String
    public let type: AuthflowFormFieldType
    public let required: Bool
    /// The current value, as JSON. Its type depends on `type`.
    public let value: Any?
    /// The values allowed for an `enum` field.
    public let options: [String]
    public let suggestions: [String]
    public let constraints: AuthflowFormFieldConstraints?

    enum CodingKeys: String, CodingKey {
        case key
        case type
        case required
        case value
        case options
        case suggestions
        case constraints
    }

    private struct Option: Decodable {
        let value: String
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        type = try c.decode(AuthflowFormFieldType.self, forKey: .type)
        required = try c.decodeIfPresent(Bool.self, forKey: .required) ?? false
        let value = try c.decodeJSONValueIfPresent(forKey: .value)
        // Go sends a whole number without a fraction, but the value of a number field is a Double.
        if type == .number, let int = value as? Int {
            self.value = Double(int)
        } else {
            self.value = value
        }
        options = try (c.decodeIfPresent([Option].self, forKey: .options) ?? []).map(\.value)
        suggestions = try c.decodeIfPresent([String].self, forKey: .suggestions) ?? []
        constraints = try c.decodeIfPresent(AuthflowFormFieldConstraints.self, forKey: .constraints)
    }
}

public struct AuthflowFormFieldConstraints: Decodable {
    public let minLength: Int?
    public let maxLength: Int?
    public let allowedCharacters: [String]?
    public let pattern: String?
    public let minimum: Double?
    public let maximum: Double?

    enum CodingKeys: String, CodingKey {
        case minLength = "min_length"
        case maxLength = "max_length"
        case allowedCharacters = "allowed_characters"
        case pattern
        case minimum
        case maximum
    }
}

// MARK: - Decoding helpers

/// Go sends fractional seconds only when they are not zero, which `JSONDecoder`'s `.iso8601` rejects.
func authflowDecodeDate(_ string: String) throws -> Date {
    let withFraction = ISO8601DateFormatter()
    withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = withFraction.date(from: string) {
        return date
    }
    let withoutFraction = ISO8601DateFormatter()
    withoutFraction.formatOptions = [.withInternetDateTime]
    if let date = withoutFraction.date(from: string) {
        return date
    }
    throw AuthgearError.runtimeError("invalid date in authentication flow response: \(string)")
}

extension KeyedDecodingContainer {
    /// An absent time means "no time set", so it is the distant past.
    func decodeAuthflowDate(forKey key: Key) throws -> Date {
        guard let string = try decodeIfPresent(String.self, forKey: key) else {
            return .distantPast
        }
        return try authflowDecodeDate(string)
    }

    func decodeJSONObjectIfPresent(forKey key: Key) throws -> [String: Any]? {
        guard try contains(key) && !decodeNil(forKey: key) else {
            return nil
        }
        return try decode([String: Any].self, forKey: key)
    }

    func decodeJSONValueIfPresent(forKey key: Key) throws -> Any? {
        guard try contains(key) && !decodeNil(forKey: key) else {
            return nil
        }
        if let value = try? decode(Bool.self, forKey: key) {
            return value
        }
        if let value = try? decode(Int.self, forKey: key) {
            return value
        }
        if let value = try? decode(Double.self, forKey: key) {
            return value
        }
        if let value = try? decode(String.self, forKey: key) {
            return value
        }
        if let value = try? decode([String: Any].self, forKey: key) {
            return value
        }
        return try decode([Any].self, forKey: key)
    }
}
