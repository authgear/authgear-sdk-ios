@testable import Authgear
import XCTest

/// The form body of the authorization code exchange, as oidc.md describes it.
final class TokenRequestBodyTests: XCTestCase {
    private func authorizationCodeBody(redirectURI: String?, xApp2AppDeviceKeyJwt: String? = nil, deviceInfo: DeviceInfoRoot? = nil) -> [String: String] {
        buildOIDCTokenRequestBody(
            grantType: .authorizationCode,
            clientId: "client-id",
            deviceInfo: deviceInfo,
            redirectURI: redirectURI,
            code: "the-code",
            codeVerifier: "the-verifier",
            codeChallenge: nil,
            codeChallengeMethod: nil,
            refreshToken: nil,
            jwt: nil,
            xApp2AppDeviceKeyJwt: xApp2AppDeviceKeyJwt,
            scope: nil,
            requestedTokenType: nil,
            subjectTokenType: nil,
            subjectToken: nil,
            actorTokenType: nil,
            actorToken: nil,
            audience: nil,
            deviceSecret: nil,
            resource: nil
        )
    }

    func testAuthorizationCodeFromTheBrowser() {
        XCTAssertEqual(authorizationCodeBody(redirectURI: "com.example.app://host/path"), [
            "grant_type": "authorization_code",
            "client_id": "client-id",
            "code": "the-code",
            "redirect_uri": "com.example.app://host/path",
            "code_verifier": "the-verifier"
        ])
    }

    /// oidc.md § Code from an Authentication Flow: no redirect_uri.
    func testAuthorizationCodeFromAnAuthenticationFlow() {
        XCTAssertEqual(authorizationCodeBody(redirectURI: nil), [
            "grant_type": "authorization_code",
            "client_id": "client-id",
            "code": "the-code",
            "code_verifier": "the-verifier"
        ])
    }

    func testWithTheApp2AppDeviceKey() {
        XCTAssertEqual(authorizationCodeBody(redirectURI: nil, xApp2AppDeviceKeyJwt: "device.key.jwt"), [
            "grant_type": "authorization_code",
            "client_id": "client-id",
            "code": "the-code",
            "code_verifier": "the-verifier",
            "x_app2app_device_key_jwt": "device.key.jwt"
        ])
    }

    func testDeviceInfoIsBase64URLJSON() throws {
        let deviceInfo = DeviceInfoRoot(ios: DeviceInfoIOS(
            uname: DeviceInfoUname(machine: "iPhone15,2", nodename: "localhost", release: "23.0.0", sysname: "Darwin", version: "Darwin Kernel"),
            uiDevice: DeviceInfoUIDevice(name: "John’s iPhone ü?>", systemName: "iOS", systemVersion: "17.0", model: "iPhone", userInterfaceIdiom: "phone"),
            nsProcessInfo: DeviceInfoNSProcessInfo(isMacCatalystApp: false, isiOSAppOnMac: false),
            nsBundle: DeviceInfoNSBundle(
                cfBundleIdentifier: "com.example.app",
                cfBundleName: "App",
                cfBundleDisplayName: "App",
                cfBundleExecutable: "App",
                cfBundleShortVersionString: "1.0",
                cfBundleVersion: "1"
            )
        ))
        let body = authorizationCodeBody(redirectURI: nil, deviceInfo: deviceInfo)
        let encoded = try XCTUnwrap(body["x_device_info"])
        XCTAssertFalse(encoded.contains("+") || encoded.contains("/") || encoded.contains("="), encoded)
        let decoded = try XCTUnwrap(Data(base64Encoded: base64urlToBase64(base64url: encoded)))
        XCTAssertEqual(try JSONSerialization.jsonObject(with: decoded) as? NSDictionary, [
            "ios": [
                "uname": ["machine": "iPhone15,2", "nodename": "localhost", "release": "23.0.0", "sysname": "Darwin", "version": "Darwin Kernel"],
                "UIDevice": ["name": "John’s iPhone ü?>", "systemName": "iOS", "systemVersion": "17.0", "model": "iPhone", "userInterfaceIdiom": "phone"],
                "NSProcessInfo": ["isMacCatalystApp": false, "isiOSAppOnMac": false],
                "NSBundle": [
                    "CFBundleIdentifier": "com.example.app",
                    "CFBundleName": "App",
                    "CFBundleDisplayName": "App",
                    "CFBundleExecutable": "App",
                    "CFBundleShortVersionString": "1.0",
                    "CFBundleVersion": "1"
                ]
            ]
        ] as NSDictionary)
    }
}
