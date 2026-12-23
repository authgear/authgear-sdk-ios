@testable import Authgear
import XCTest

/// The application/x-www-form-urlencoded bodies sent to the token, revocation and WeChat callback endpoints, as the server reads them.
final class FormBodyTests: XCTestCase {
    /// The body decoded the way the server decodes it (Go's url.ParseQuery: + is a space, and a pair with an unencoded ; is dropped).
    private func serverForm(_ body: Data) throws -> [String: String] {
        let form = try XCTUnwrap(String(data: body, encoding: .utf8))
        var result = [String: String]()
        for pair in form.split(separator: "&") {
            if pair.contains(";") {
                continue
            }
            let parts = pair.split(separator: "=", maxSplits: 1).map {
                String($0).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? String($0)
            }
            XCTAssertNil(result[parts[0]], "\(parts[0]) is sent twice")
            result[parts[0]] = parts.count > 1 ? parts[1] : ""
        }
        return result
    }

    func testValuesWithSpecialCharactersReachTheServerUnchanged() throws {
        let params = [
            "grant_type": "authorization_code",
            "redirect_uri": "com.example.app+dev://host/path?a=1&b=2",
            "resource": "https://api.example.com/?q=a+b c%d#e;f",
            "scope": "openid offline_access",
            "code": "café 名前"
        ]

        XCTAssertEqual(try serverForm(params.encodeAsFormBody()), params)
    }

    func testEmptyValue() throws {
        XCTAssertEqual(try serverForm(["state": ""].encodeAsFormBody()), ["state": ""])
    }
}
