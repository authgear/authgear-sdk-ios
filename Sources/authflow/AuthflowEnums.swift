import Foundation

// The enums below are open: a later SDK may add cases in a minor release,
// so a value an older SDK decodes as `.unknown(raw)` may become a named case.
// Each keeps the raw value of an unknown case, and decoding never fails on one.

/// The type of an Authentication Flow.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
public enum AuthflowType: Equatable, Codable {
    case signup
    case promote
    case login
    case signupLogin
    case reauth
    case accountRecovery
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .signup: return "signup"
        case .promote: return "promote"
        case .login: return "login"
        case .signupLogin: return "signup_login"
        case .reauth: return "reauth"
        case .accountRecovery: return "account_recovery"
        case let .unknown(raw): return raw
        }
    }

    init(rawValue: String) {
        switch rawValue {
        case "signup": self = .signup
        case "promote": self = .promote
        case "login": self = .login
        case "signup_login": self = .signupLogin
        case "reauth": self = .reauth
        case "account_recovery": self = .accountRecovery
        default: self = .unknown(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes `rawValue`, so the value can be passed in an `AuthflowInput`.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// The type of the current step of a flow, `action.type`.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
public enum AuthflowActionType: Equatable, Codable {
    case finished
    case identify
    case authenticate
    case createAuthenticator
    case verify
    case fillInUserProfile
    case fillForm
    case viewRecoveryCode
    case promptCreatePasskey
    case terminateOtherSessions
    case checkAccountStatus
    case changePassword
    case selectDestination
    case verifyAccountRecoveryCode
    case resetPassword
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .finished: return "finished"
        case .identify: return "identify"
        case .authenticate: return "authenticate"
        case .createAuthenticator: return "create_authenticator"
        case .verify: return "verify"
        case .fillInUserProfile: return "fill_in_user_profile"
        case .fillForm: return "fill_form"
        case .viewRecoveryCode: return "view_recovery_code"
        case .promptCreatePasskey: return "prompt_create_passkey"
        case .terminateOtherSessions: return "terminate_other_sessions"
        case .checkAccountStatus: return "check_account_status"
        case .changePassword: return "change_password"
        case .selectDestination: return "select_destination"
        case .verifyAccountRecoveryCode: return "verify_account_recovery_code"
        case .resetPassword: return "reset_password"
        case let .unknown(raw): return raw
        }
    }

    init(rawValue: String) {
        switch rawValue {
        case "finished": self = .finished
        case "identify": self = .identify
        case "authenticate": self = .authenticate
        case "create_authenticator": self = .createAuthenticator
        case "verify": self = .verify
        case "fill_in_user_profile": self = .fillInUserProfile
        case "fill_form": self = .fillForm
        case "view_recovery_code": self = .viewRecoveryCode
        case "prompt_create_passkey": self = .promptCreatePasskey
        case "terminate_other_sessions": self = .terminateOtherSessions
        case "check_account_status": self = .checkAccountStatus
        case "change_password": self = .changePassword
        case "select_destination": self = .selectDestination
        case "verify_account_recovery_code": self = .verifyAccountRecoveryCode
        case "reset_password": self = .resetPassword
        default: self = .unknown(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes `rawValue`, so the value can be passed in an `AuthflowInput`.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// An identification method, as in `action.identification` and the identification options.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
public enum AuthflowIdentification: Equatable, Codable {
    case email
    case phone
    case username
    case oauth
    case passkey
    case idToken
    case ldap
    case selectAccount
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .email: return "email"
        case .phone: return "phone"
        case .username: return "username"
        case .oauth: return "oauth"
        case .passkey: return "passkey"
        case .idToken: return "id_token"
        case .ldap: return "ldap"
        case .selectAccount: return "select_account"
        case let .unknown(raw): return raw
        }
    }

    init(rawValue: String) {
        switch rawValue {
        case "email": self = .email
        case "phone": self = .phone
        case "username": self = .username
        case "oauth": self = .oauth
        case "passkey": self = .passkey
        case "id_token": self = .idToken
        case "ldap": self = .ldap
        case "select_account": self = .selectAccount
        default: self = .unknown(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes `rawValue`, so the value can be passed in an `AuthflowInput`.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// An authentication method, as in `action.authentication` and the authentication options.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
public enum AuthflowAuthentication: Equatable, Codable {
    case primaryPassword
    case primaryPasskey
    case primaryOOBOTPEmail
    case primaryOOBOTPSMS
    case secondaryPassword
    case secondaryTOTP
    case secondaryOOBOTPEmail
    case secondaryOOBOTPSMS
    case recoveryCode
    case deviceToken
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .primaryPassword: return "primary_password"
        case .primaryPasskey: return "primary_passkey"
        case .primaryOOBOTPEmail: return "primary_oob_otp_email"
        case .primaryOOBOTPSMS: return "primary_oob_otp_sms"
        case .secondaryPassword: return "secondary_password"
        case .secondaryTOTP: return "secondary_totp"
        case .secondaryOOBOTPEmail: return "secondary_oob_otp_email"
        case .secondaryOOBOTPSMS: return "secondary_oob_otp_sms"
        case .recoveryCode: return "recovery_code"
        case .deviceToken: return "device_token"
        case let .unknown(raw): return raw
        }
    }

    init(rawValue: String) {
        switch rawValue {
        case "primary_password": self = .primaryPassword
        case "primary_passkey": self = .primaryPasskey
        case "primary_oob_otp_email": self = .primaryOOBOTPEmail
        case "primary_oob_otp_sms": self = .primaryOOBOTPSMS
        case "secondary_password": self = .secondaryPassword
        case "secondary_totp": self = .secondaryTOTP
        case "secondary_oob_otp_email": self = .secondaryOOBOTPEmail
        case "secondary_oob_otp_sms": self = .secondaryOOBOTPSMS
        case "recovery_code": self = .recoveryCode
        case "device_token": self = .deviceToken
        default: self = .unknown(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes `rawValue`, so the value can be passed in an `AuthflowInput`.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Whether a one-time password is a code the user enters, or a link the user opens.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
public enum AuthflowOTPForm: Equatable, Codable {
    case code
    case link
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .code: return "code"
        case .link: return "link"
        case let .unknown(raw): return raw
        }
    }

    init(rawValue: String) {
        switch rawValue {
        case "code": self = .code
        case "link": self = .link
        default: self = .unknown(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes `rawValue`, so the value can be passed in an `AuthflowInput`.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// The channel a one-time password is sent through.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
public enum AuthflowOOBChannel: Equatable, Codable {
    case sms
    case email
    case whatsapp
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .sms: return "sms"
        case .email: return "email"
        case .whatsapp: return "whatsapp"
        case let .unknown(raw): return raw
        }
    }

    init(rawValue: String) {
        switch rawValue {
        case "sms": self = .sms
        case "email": self = .email
        case "whatsapp": self = .whatsapp
        default: self = .unknown(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes `rawValue`, so the value can be passed in an `AuthflowInput`.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Whether a one-time password message has been delivered.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
public enum AuthflowDeliveryStatus: Equatable, Codable {
    case sending
    case failed
    case sent
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .sending: return "sending"
        case .failed: return "failed"
        case .sent: return "sent"
        case let .unknown(raw): return raw
        }
    }

    init(rawValue: String) {
        switch rawValue {
        case "sending": self = .sending
        case "failed": self = .failed
        case "sent": self = .sent
        default: self = .unknown(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes `rawValue`, so the value can be passed in an `AuthflowInput`.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Whether an OAuth provider can be used.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
public enum AuthflowOAuthProviderStatus: Equatable, Codable {
    case active
    case missingCredentials
    case usingDemoCredentials
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .active: return "active"
        case .missingCredentials: return "missing_credentials"
        case .usingDemoCredentials: return "using_demo_credentials"
        case let .unknown(raw): return raw
        }
    }

    init(rawValue: String) {
        switch rawValue {
        case "active": self = .active
        case "missing_credentials": self = .missingCredentials
        case "using_demo_credentials": self = .usingDemoCredentials
        default: self = .unknown(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes `rawValue`, so the value can be passed in an `AuthflowInput`.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// The bot protection provider of an option.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
public enum AuthflowBotProtectionProviderType: Equatable, Codable {
    case cloudflare
    case recaptchav2
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .cloudflare: return "cloudflare"
        case .recaptchav2: return "recaptchav2"
        case let .unknown(raw): return raw
        }
    }

    init(rawValue: String) {
        switch rawValue {
        case "cloudflare": self = .cloudflare
        case "recaptchav2": self = .recaptchav2
        default: self = .unknown(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes `rawValue`, so the value can be passed in an `AuthflowInput`.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// What account linking does with an identity that already exists.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
public enum AuthflowAccountLinkingAction: Equatable, Codable {
    case loginAndLink
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .loginAndLink: return "login_and_link"
        case let .unknown(raw): return raw
        }
    }

    init(rawValue: String) {
        switch rawValue {
        case "login_and_link": self = .loginAndLink
        default: self = .unknown(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes `rawValue`, so the value can be passed in an `AuthflowInput`.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Why the user must change their password.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
public enum AuthflowForceChangePasswordReason: Equatable, Codable {
    case policy
    case expiry
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .policy: return "policy"
        case .expiry: return "expiry"
        case let .unknown(raw): return raw
        }
    }

    init(rawValue: String) {
        switch rawValue {
        case "policy": self = .policy
        case "expiry": self = .expiry
        default: self = .unknown(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes `rawValue`, so the value can be passed in an `AuthflowInput`.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// The type of a field of a form.
///
/// Open: a later SDK may add cases in a minor release. Keep a `default` branch when switching over it.
public enum AuthflowFormFieldType: Equatable, Codable {
    case string
    case integer
    case number
    case boolean
    case `enum`
    case date
    case email
    case phoneNumber
    case url
    case countryCode
    case timezone
    case address
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .string: return "string"
        case .integer: return "integer"
        case .number: return "number"
        case .boolean: return "boolean"
        case .enum: return "enum"
        case .date: return "date"
        case .email: return "email"
        case .phoneNumber: return "phone_number"
        case .url: return "url"
        case .countryCode: return "country_code"
        case .timezone: return "timezone"
        case .address: return "address"
        case let .unknown(raw): return raw
        }
    }

    init(rawValue: String) {
        switch rawValue {
        case "string": self = .string
        case "integer": self = .integer
        case "number": self = .number
        case "boolean": self = .boolean
        case "enum": self = .enum
        case "date": self = .date
        case "email": self = .email
        case "phone_number": self = .phoneNumber
        case "url": self = .url
        case "country_code": self = .countryCode
        case "timezone": self = .timezone
        case "address": self = .address
        default: self = .unknown(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes `rawValue`, so the value can be passed in an `AuthflowInput`.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
