@testable import Authgear
import XCTest

/// Saving and restoring a state, and the checks a finish method makes.
final class AuthflowSerializationTests: XCTestCase {
    /// The endpoint is unreachable, so a request that should not be made fails with a network error, not runtimeError.
    private func makeAuthgear(name: String) -> Authgear {
        Authgear(clientId: "client", endpoint: "https://authgear.invalid", tokenStorage: TransientTokenStorage(), name: name)
    }

    private func state(_ action: String, type: String = "login", flowType: AuthflowType = .login, authgear: Authgear) throws -> AuthflowState {
        let body = """
        {"result": {"state_token": "authflowstate_abc", "type": "\(type)", "name": "my_flow", "action": \(action)}}
        """
        let context = AuthflowStateContext(
            authgear: authgear,
            containerName: authgear.name,
            createdFlowType: flowType,
            codeVerifier: flowType == .accountRecovery ? nil : CodeVerifier()
        )
        return try AuthflowResponse.decodeState(result: AuthflowResponse.decodeResult(data: Data(body.utf8)), context: context)
    }

    private let identifyAction = #"{"type": "identify", "data": {"type": "identification_data", "options": [{"identification": "email"}]}}"#
    private let loginLinkAction = """
    {"type": "authenticate", "authentication": "primary_oob_otp_email", "data": {"type": "verify_oob_otp_data",
      "channel": "email", "otp_form": "link", "websocket_url": "wss://auth.example.com/ws?channel=abc",
      "can_resend_at": "2023-09-21T00:00:00Z", "can_check": false, "failed_attempt_rate_limit_exceeded": false, "delivery_status": "sent"}}
    """
    private let finishedAction = #"{"type": "finished", "data": {"code": "the-code"}}"#

    private func assertRoundTrip(_ original: AuthflowState, file: StaticString = #filePath, line: UInt = #line) throws -> AuthflowState {
        let restored = try makeAuthgear(name: original.context.containerName).authflow.restore(original.serialize())
        XCTAssertTrue(type(of: restored) == type(of: original), "\(type(of: restored))", file: file, line: line)
        XCTAssertEqual(restored.stateToken, original.stateToken, file: file, line: line)
        XCTAssertEqual(restored.type, original.type, file: file, line: line)
        XCTAssertEqual(restored.name, original.name, file: file, line: line)
        XCTAssertEqual(restored.action.type, original.action.type, file: file, line: line)
        XCTAssertEqual(restored.action.identification, original.action.identification, file: file, line: line)
        XCTAssertEqual(restored.action.authentication, original.action.authentication, file: file, line: line)
        XCTAssertEqual(restored.action.rawData as NSDictionary, original.action.rawData as NSDictionary, file: file, line: line)
        XCTAssertEqual(restored.rawResult as NSDictionary, original.rawResult as NSDictionary, file: file, line: line)
        XCTAssertEqual(restored.context.createdFlowType, original.context.createdFlowType, file: file, line: line)
        XCTAssertEqual(restored.context.containerName, original.context.containerName, file: file, line: line)
        XCTAssertEqual(restored.context.codeVerifier?.value, original.context.codeVerifier?.value, file: file, line: line)
        return restored
    }

    // MARK: - Serialize and restore

    func testRoundTripOfAPlainState() throws {
        let original = try state(identifyAction, type: "signup", flowType: .signupLogin, authgear: makeAuthgear(name: "a"))
        _ = try assertRoundTrip(original)
    }

    func testRoundTripOfALoginLinkState() throws {
        let original = try state(loginLinkAction, authgear: makeAuthgear(name: "a"))
        let restored = try XCTUnwrap(try assertRoundTrip(original) as? AuthflowLoginLinkState)
        XCTAssertEqual(restored.websocketURL, URL(string: "wss://auth.example.com/ws?channel=abc"))
    }

    func testRoundTripOfAFinishedState() throws {
        let original = try state(finishedAction, authgear: makeAuthgear(name: "a"))
        let restored = try XCTUnwrap(try assertRoundTrip(original) as? AuthflowFinishedState)
        XCTAssertEqual(restored.code, "the-code")
    }

    func testTheSavedString() throws {
        let original = try state(identifyAction, authgear: makeAuthgear(name: "a"))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(original.serialize().utf8)) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["version", "container", "created_flow_type", "code_verifier", "result"])
        XCTAssertEqual(object["version"] as? Int, 1)
        XCTAssertEqual(object["container"] as? String, "a")
        XCTAssertEqual(object["created_flow_type"] as? String, "login")
        XCTAssertEqual(object["code_verifier"] as? String, original.context.codeVerifier?.value)
    }

    func testAnAccountRecoveryStateHasNoCodeVerifier() throws {
        let original = try state(
            #"{"type": "identify", "data": {"type": "account_recovery_identification_data", "options": [{"identification": "email"}]}}"#,
            type: "account_recovery",
            flowType: .accountRecovery,
            authgear: makeAuthgear(name: "a")
        )
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(original.serialize().utf8)) as? [String: Any])
        XCTAssertNil(object["code_verifier"])
        let restored = try assertRoundTrip(original)
        XCTAssertNil(restored.context.codeVerifier)
    }

    func testAStringThatCannotBeRestored() {
        let authflow = makeAuthgear(name: "a").authflow
        let result = #"{"state_token": "authflowstate_abc", "type": "login", "name": "default"}"#
        for serialized in [
            "",
            "{}",
            "not json",
            #"{"version": 2, "container": "a", "created_flow_type": "login", "code_verifier": "v", "result": \#(result)}"#,
            #"{"version": 1, "container": "a", "created_flow_type": "login", "code_verifier": "v"}"#,
            #"{"version": 1, "created_flow_type": "login", "code_verifier": "v", "result": \#(result)}"#,
            #"{"version": 1, "container": "a", "created_flow_type": "login", "code_verifier": "v", "result": {"type": "login"}}"#,
            // A flow that issues tokens, without the verifier it must be finished with.
            #"{"version": 1, "container": "a", "created_flow_type": "login", "result": \#(result)}"#,
            // A finished flow without its code.
            #"{"version": 1, "container": "a", "created_flow_type": "login", "code_verifier": "v", "result": {"state_token": "s", "action": {"type": "finished", "data": {}}}}"#
        ] {
            XCTAssertThrowsError(try authflow.restore(serialized), serialized) { error in
                guard case AuthflowError.invalidSerializedState = error else { return XCTFail("\(serialized): \(error)") }
            }
        }
    }

    func testRestoringIntoAnotherContainer() throws {
        let saved = try state(identifyAction, authgear: makeAuthgear(name: "a")).serialize()
        XCTAssertThrowsError(try makeAuthgear(name: "b").authflow.restore(saved)) { error in
            guard case let AuthgearError.runtimeError(message) = error else { return XCTFail("\(error)") }
            XCTAssertEqual(message, #"This state was saved by the Authgear container named "a". Restore it with that container, not "b"."#)
        }
        // A container created again after a relaunch has the same name.
        let restored = try makeAuthgear(name: "a").authflow.restore(saved)
        XCTAssertEqual(restored.stateToken, "authflowstate_abc")
    }

    // MARK: - Finish checks

    func testValidateFinishOfAMatchingState() throws {
        let authgear = makeAuthgear(name: "a")
        let finished = try XCTUnwrap(try state(finishedAction, type: "signup", flowType: .signupLogin, authgear: authgear) as? AuthflowFinishedState)
        let (code, verifier) = try validateFinish(finished, flowType: .signupLogin, containerName: "a")
        XCTAssertEqual(code, "the-code")
        XCTAssertEqual(verifier.value, finished.context.codeVerifier?.value)
    }

    func testValidateFinishWithTheWrongFinishMethod() throws {
        let finished = try XCTUnwrap(try state(finishedAction, type: "login", flowType: .signupLogin, authgear: makeAuthgear(name: "a")) as? AuthflowFinishedState)
        XCTAssertThrowsError(try validateFinish(finished, flowType: .login, containerName: "a")) { error in
            guard case let AuthgearError.runtimeError(message) = error else { return XCTFail("\(error)") }
            XCTAssertEqual(message, "finishLogin() was called with a state from signupLogin(). Use finishSignupLogin() for this state.")
        }
    }

    func testAFinishedAccountRecoveryStateHasNoFinishMethodAndTakesNoInput() async throws {
        let recovery = try XCTUnwrap(try state(
            #"{"type": "finished", "data": {}}"#,
            type: "account_recovery",
            flowType: .accountRecovery,
            authgear: makeAuthgear(name: "a")
        ) as? AuthflowFinishedState)
        XCTAssertNil(recovery.code)
        XCTAssertThrowsError(try validateFinish(recovery, flowType: .login, containerName: "a")) { error in
            guard case let AuthgearError.runtimeError(message) = error else { return XCTFail("\(error)") }
            XCTAssertEqual(message, "finishLogin() was called with a state from accountRecovery(), which has no finish method. The flow is complete when isFinished is true.")
        }
        do {
            _ = try await recovery.input(["a": 1])
            XCTFail("input did not throw")
        } catch let AuthgearError.runtimeError(message) {
            XCTAssertEqual(message, "The flow has finished.")
        }
    }

    func testValidateFinishWithAnotherContainer() throws {
        let finished = try XCTUnwrap(try state(finishedAction, authgear: makeAuthgear(name: "a")) as? AuthflowFinishedState)
        XCTAssertThrowsError(try validateFinish(finished, flowType: .login, containerName: "b")) { error in
            guard case let AuthgearError.runtimeError(message) = error else { return XCTFail("\(error)") }
            XCTAssertEqual(message, #"This state belongs to the Authgear container named "a", but finishLogin() was called on "b". Finish it with the container that created or restored it."#)
        }
    }

    func testAFinishedStateTakesNoInputAndSendsNoRequest() async throws {
        let finished = try state(finishedAction, authgear: makeAuthgear(name: "a"))
        let expected = "The flow has finished. Pass the state to finishLogin()."
        let calls: [(String, () async throws -> AuthflowState)] = [
            ("input", { try await finished.input(["code": "123456"]) }),
            ("batchInput", { try await finished.batchInput([["code": "123456"]]) }),
            ("refresh", { try await finished.refresh() })
        ]
        for (name, call) in calls {
            do {
                _ = try await call()
                XCTFail("\(name) did not throw")
            } catch let AuthgearError.runtimeError(message) {
                XCTAssertEqual(message, expected, name)
            } catch {
                XCTFail("\(name): \(error)")
            }
        }
    }

    func testTheCompletionHandlerIsCalledOnTheMainThreadWithTheError() throws {
        let finished = try state(finishedAction, authgear: makeAuthgear(name: "a"))
        let called = expectation(description: "handler")
        finished.refresh { result in
            XCTAssertTrue(Thread.isMainThread)
            guard case .failure(AuthgearError.runtimeError) = result else { return XCTFail("\(result)") }
            called.fulfill()
        }
        wait(for: [called], timeout: 5)
    }

    func testAnInvalidLinkIsRejectedBeforeAnyRequest() async throws {
        let authflow = makeAuthgear(name: "a").authflow
        let link = try XCTUnwrap(URL(string: "https://auth.example.com/flows/verify_login_link"))
        let calls: [(String, () async throws -> Void)] = [
            ("accountRecoveryWithLink", { _ = try await authflow.accountRecoveryWithLink(link) }),
            ("inspectLoginLink", { try await authflow.inspectLoginLink(link) }),
            ("approveLoginLink", { try await authflow.approveLoginLink(link) })
        ]
        for (name, call) in calls {
            do {
                try await call()
                XCTFail("\(name) did not throw")
            } catch AuthflowError.invalidLink {
                // expected
            } catch {
                XCTFail("\(name): \(error)")
            }
        }
    }
}
