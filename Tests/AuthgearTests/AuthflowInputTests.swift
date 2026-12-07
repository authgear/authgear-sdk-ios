@testable import Authgear
import XCTest

/// The `input` member of the request, as the server reads it.
/// Inputs are the use cases of sdk-authflow.md and authentication-flow-api-reference.md.
final class AuthflowInputTests: XCTestCase {
    private func json(_ input: AuthflowInput) throws -> NSDictionary {
        let data = try JSONEncoder().encode(input)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    func testIdentification() throws {
        let email = "user@example.com"
        XCTAssertEqual(try json(["identification": "email", "login_id": email]), [
            "identification": "email",
            "login_id": "user@example.com"
        ] as NSDictionary)
    }

    func testPassword() throws {
        XCTAssertEqual(try json(["authentication": "primary_password", "password": "secret"]), [
            "authentication": "primary_password",
            "password": "secret"
        ] as NSDictionary)
    }

    func testOOBOTPWithIndex() throws {
        XCTAssertEqual(try json(["authentication": "primary_oob_otp_email", "index": 0]), [
            "authentication": "primary_oob_otp_email",
            "index": 0
        ] as NSDictionary)
    }

    func testCodeResendAndCheck() throws {
        XCTAssertEqual(try json(["code": "123456"]), ["code": "123456"] as NSDictionary)
        XCTAssertEqual(try json(["resend": true]), ["resend": true] as NSDictionary)
        XCTAssertEqual(try json(["check": true]), ["check": true] as NSDictionary)
        // A Bool is sent as a JSON boolean, not a number.
        let data = try JSONEncoder().encode(["check": true] as AuthflowInput)
        XCTAssertEqual(String(data: data, encoding: .utf8), #"{"check":true}"#)
    }

    func testNestedEncodableAndNestedInput() throws {
        struct Assertion: Encodable {
            let id: String
            let type: String
        }
        let input: AuthflowInput = [
            "authentication": "primary_passkey",
            "assertion_response": Assertion(id: "cred", type: "public-key"),
            "extra": ["x": 1, "y": "z"] as AuthflowInput
        ]
        XCTAssertEqual(try json(input), [
            "authentication": "primary_passkey",
            "assertion_response": ["id": "cred", "type": "public-key"],
            "extra": ["x": 1, "y": "z"]
        ] as NSDictionary)
    }

    /// URL and Data are encoded as JSONEncoder encodes them at the top level: a string, and base64.
    func testURLAndDataValues() throws {
        let input: AuthflowInput = try [
            "redirect_uri": XCTUnwrap(URL(string: "https://example.com/cb?a=1")),
            "blob": Data([1, 2])
        ]
        XCTAssertEqual(try json(input), [
            "redirect_uri": "https://example.com/cb?a=1",
            "blob": "AQI="
        ] as NSDictionary)
    }

    /// An option's enum value can be passed back as is.
    func testEnumValues() throws {
        let input: AuthflowInput = [
            "identification": AuthflowIdentification.email,
            "authentication": AuthflowAuthentication.primaryOOBOTPSMS,
            "channel": AuthflowOOBChannel.whatsapp,
            "other": AuthflowIdentification.unknown("new_id")
        ]
        XCTAssertEqual(try json(input), [
            "identification": "email",
            "authentication": "primary_oob_otp_sms",
            "channel": "whatsapp",
            "other": "new_id"
        ] as NSDictionary)
    }

    func testValuesAreSentAsIs() throws {
        let value = #"a+b&c=d%e f "q" 名前 café"#
        XCTAssertEqual(try json(["new_password": value]), ["new_password": value] as NSDictionary)
    }

    func testARepeatedKeySendsTheLastValue() throws {
        XCTAssertEqual(try json(["code": "111111", "code": "222222"]), ["code": "222222"] as NSDictionary)
    }

    func testFieldsKnownAtRuntimeEncodeAsALiteralDoes() throws {
        var fields: [String: any Encodable] = [:]
        for (key, value) in [("given_name", "John"), ("family_name", "Doe")] {
            fields[key] = value
        }
        fields["age"] = 30
        XCTAssertEqual(
            try json(AuthflowInput(fields)),
            try json(["given_name": "John", "family_name": "Doe", "age": 30])
        )
    }
}
