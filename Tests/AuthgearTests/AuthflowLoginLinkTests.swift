@testable import Authgear
import XCTest

/// Waiting for a login link to be approved, driven by a fake connection and scripted states.
final class AuthflowLoginLinkTests: XCTestCase {
    private let websocketURL = "wss://auth.example.com/api/v1/authentication_flows/ws?channel=abc"
    private let refreshMessage = #"{"kind":"refresh"}"#

    private func makeAuthgear() -> Authgear {
        // Unreachable, so nothing reaches a real server.
        Authgear(clientId: "client", endpoint: "https://authgear.invalid", tokenStorage: TransientTokenStorage(), name: "login-link-tests")
    }

    private func loginLinkState(canCheck: Bool = false, websocketURL: String? = nil) throws -> AuthflowState {
        let body = """
        {"result": {"state_token": "authflowstate_abc", "type": "login", "name": "my_flow", "action": {
          "type": "authenticate", "authentication": "primary_oob_otp_email", "data": {"type": "verify_oob_otp_data",
          "channel": "email", "otp_form": "link", "websocket_url": "\(websocketURL ?? self.websocketURL)",
          "masked_claim_value": "u***@example.com", "can_resend_at": "2023-09-21T00:00:00Z",
          "can_check": \(canCheck), "failed_attempt_rate_limit_exceeded": false, "delivery_status": "sent"}}}}
        """
        let authgear = makeAuthgear()
        let context = AuthflowStateContext(authgear: authgear, containerName: authgear.name, createdFlowType: .login, codeVerifier: CodeVerifier())
        return try AuthflowResponse.decodeState(result: AuthflowResponse.decodeResult(data: Data(body.utf8)), context: context)
    }

    /// The task's result, or nil after 5 seconds, so a regression fails the test instead of hanging the suite.
    private func result(of task: Task<AuthflowState, Error>) async -> Result<AuthflowState, Error>? {
        let box = ResultBox()
        let done = expectation(description: "task completed")
        Task {
            do {
                box.result = try .success(await task.value)
            } catch {
                box.result = .failure(error)
            }
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 5)
        return box.result
    }

    private func assertCancelled(_ result: Result<AuthflowState, Error>?, file: StaticString = #filePath, line: UInt = #line) {
        guard case .failure(AuthgearError.cancel) = result else {
            return XCTFail("\(String(describing: result))", file: file, line: line)
        }
    }

    private func waitingState() throws -> AuthflowLoginLinkState {
        try XCTUnwrap(try loginLinkState() as? AuthflowLoginLinkState)
    }

    private func serverError() throws -> AuthgearError {
        let json = #"{"name": "NotFound", "reason": "AuthenticationFlowNotFound", "message": "flow not found"}"#
        return try AuthgearError.serverError(JSONDecoder().decode(ServerError.self, from: Data(json.utf8)))
    }

    // MARK: - Approval

    func testTheFirstPingIsSent() {
        var tracker = AuthflowPingTracker()
        XCTAssertTrue(tracker.nextPing())
    }

    func testAnAnsweredPingIsFollowedByAnother() {
        var tracker = AuthflowPingTracker()
        XCTAssertTrue(tracker.nextPing())
        tracker.pongReceived()
        XCTAssertTrue(tracker.nextPing())
        tracker.pongReceived()
        XCTAssertTrue(tracker.nextPing())
    }

    func testAPingThatIsNotAnsweredByTheNextOneMeansTheConnectionIsDead() {
        var tracker = AuthflowPingTracker()
        XCTAssertTrue(tracker.nextPing())
        XCTAssertFalse(tracker.nextPing())
    }

    func testThePingsRunEveryTenSecondsAndTheHandshakeIsBounded() {
        XCTAssertEqual(authflowWebSocketPingInterval, 10)
        XCTAssertEqual(authflowWebSocketHandshakeTimeout, 10)
    }

    func testTheDecodedStateIsWaitedOnThroughItsWebsocketURL() async throws {
        let script = try Script(states: [.success(loginLinkState(canCheck: true))])
        _ = try await waitForLoginLinkApproval(state: waitingState(), environment: script.environment)
        XCTAssertEqual(script.connectedURLs, [URL(string: websocketURL)])
    }

    func testAlreadyApprovedChecksWithoutReceiving() async throws {
        let script = try Script(states: [.success(loginLinkState(canCheck: true))])
        let next = try await waitForLoginLinkApproval(state: waitingState(), environment: script.environment)
        XCTAssertEqual(next.stateToken, "authflowstate_checked")
        XCTAssertEqual(script.checkedStates.count, 1)
        XCTAssertEqual(script.receiveCount, 0)
        XCTAssertTrue(script.connections.allSatisfy(\.isClosed))
    }

    func testApprovedLater() async throws {
        let script = try Script(
            states: [.success(loginLinkState()), .success(loginLinkState(canCheck: true))],
            messages: [[.success(refreshMessage)]]
        )
        _ = try await waitForLoginLinkApproval(state: waitingState(), environment: script.environment)
        XCTAssertEqual(script.refreshCount, 2)
        XCTAssertEqual(script.checkedStates.count, 1)
        // The latest state is checked.
        XCTAssertTrue(try authflowCanCheck(XCTUnwrap(script.checkedStates.first)))
        XCTAssertEqual(script.connections.count, 1)
        XCTAssertTrue(script.connections.allSatisfy(\.isClosed))
    }

    func testOtherMessagesAreIgnored() async throws {
        let script = try Script(
            states: [.success(loginLinkState()), .success(loginLinkState(canCheck: true))],
            messages: [[.success(#"{"kind":"other"}"#), .success("not json"), .success("[]"), .success(refreshMessage)]]
        )
        _ = try await waitForLoginLinkApproval(state: waitingState(), environment: script.environment)
        XCTAssertEqual(script.refreshCount, 2)
        XCTAssertEqual(script.receiveCount, 4)
    }

    func testARefreshWhileNotApprovedKeepsWaiting() async throws {
        let script = try Script(
            states: [.success(loginLinkState()), .success(loginLinkState()), .success(loginLinkState(canCheck: true))],
            messages: [[.success(refreshMessage), .success(refreshMessage)]]
        )
        _ = try await waitForLoginLinkApproval(state: waitingState(), environment: script.environment)
        XCTAssertEqual(script.refreshCount, 3)
        XCTAssertEqual(script.checkedStates.count, 1)
    }

    // MARK: - Reconnection

    func testAConnectionLostReconnectsAndRetrievesTheStateAgain() async throws {
        let script = try Script(
            states: [.success(loginLinkState()), .success(loginLinkState(canCheck: true))],
            messages: [[.failure(URLError(.networkConnectionLost))], []]
        )
        _ = try await waitForLoginLinkApproval(state: waitingState(), environment: script.environment)
        XCTAssertEqual(script.connections.count, 2)
        XCTAssertEqual(script.refreshCount, 2)
        XCTAssertEqual(script.sleeps, [1])
        XCTAssertTrue(script.connections.allSatisfy(\.isClosed))
    }

    func testEveryLostConnectionReconnectsAfterOneSecond() async throws {
        let script = try Script(
            states: [.success(loginLinkState()), .success(loginLinkState()), .success(loginLinkState(canCheck: true))],
            messages: [[.failure(URLError(.networkConnectionLost))], [.failure(URLError(.networkConnectionLost))], []]
        )
        _ = try await waitForLoginLinkApproval(state: waitingState(), environment: script.environment)
        XCTAssertEqual(script.sleeps, [1, 1])
        XCTAssertEqual(script.connections.count, 3)
        XCTAssertEqual(script.checkedStates.count, 1)
    }

    func testAConnectionThatCannotBeOpenedFailsTheWait() async throws {
        let script = try Script(states: [], opens: [false])
        do {
            _ = try await waitForLoginLinkApproval(state: waitingState(), environment: script.environment)
            XCTFail("did not throw")
        } catch let AuthgearError.error(error as URLError) {
            XCTAssertEqual(error.code, .cannotConnectToHost)
        }
        XCTAssertEqual(script.refreshCount, 0)
        XCTAssertEqual(script.sleeps, [])
        XCTAssertTrue(script.connections.allSatisfy(\.isClosed))
    }

    func testAFailedRefreshFailsTheWait() async throws {
        let script = Script(states: [.failure(AuthgearError.error(URLError(.notConnectedToInternet)))])
        do {
            _ = try await waitForLoginLinkApproval(state: waitingState(), environment: script.environment)
            XCTFail("did not throw")
        } catch let AuthgearError.error(error as URLError) {
            XCTAssertEqual(error.code, .notConnectedToInternet)
        }
        XCTAssertEqual(script.connections.count, 1)
        XCTAssertEqual(script.sleeps, [])
        XCTAssertTrue(script.connections.allSatisfy(\.isClosed))
    }

    func testAFailedCheckIsNotRetried() async throws {
        let script = try Script(states: [.success(loginLinkState(canCheck: true))], checkError: URLError(.networkConnectionLost))
        do {
            _ = try await waitForLoginLinkApproval(state: waitingState(), environment: script.environment)
            XCTFail("did not throw")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .networkConnectionLost)
        }
        XCTAssertEqual(script.checkedStates.count, 1)
        XCTAssertEqual(script.connections.count, 1)
        XCTAssertEqual(script.sleeps, [])
    }

    func testAServerErrorFailsTheWaitWithoutRetrying() async throws {
        let script = try Script(states: [.failure(serverError())])
        do {
            _ = try await waitForLoginLinkApproval(state: waitingState(), environment: script.environment)
            XCTFail("did not throw")
        } catch let AuthgearError.serverError(error) {
            XCTAssertEqual(error.reason, "AuthenticationFlowNotFound")
        }
        XCTAssertEqual(script.connections.count, 1)
        XCTAssertEqual(script.sleeps, [])
        XCTAssertEqual(script.checkedStates.count, 0)
        XCTAssertTrue(script.connections.allSatisfy(\.isClosed))
    }

    // MARK: - Cancellation

    func testCancelWhileWaitingForAMessage() async throws {
        let script = try Script(states: [.success(loginLinkState())], messages: [[]])
        let state = try waitingState()
        let environment = script.environment
        let task = Task { try await waitForLoginLinkApproval(state: state, environment: environment) }
        await fulfillment(of: [script.receiving], timeout: 5)
        task.cancel()
        await assertCancelled(result(of: task))
        XCTAssertEqual(script.checkedStates.count, 0)
        XCTAssertTrue(script.connections.allSatisfy(\.isClosed))
    }

    func testCancelWhileARefreshIsInFlightDoesNotCheck() async throws {
        // The refresh, like a real request, completes after the cancel, and returns an approved state.
        let script = try Script(states: [.success(loginLinkState(canCheck: true))], slowRefresh: true)
        let state = try waitingState()
        let environment = script.environment
        let task = Task { try await waitForLoginLinkApproval(state: state, environment: environment) }
        await fulfillment(of: [script.refreshing], timeout: 5)
        task.cancel()
        await assertCancelled(result(of: task))
        XCTAssertEqual(script.refreshCount, 1)
        XCTAssertEqual(script.checkedStates.count, 0)
        XCTAssertTrue(script.connections.allSatisfy(\.isClosed))
    }

    func testCancelWhileWaitingToReconnect() async throws {
        let script = try Script(states: [.success(loginLinkState())], messages: [[.failure(URLError(.networkConnectionLost))]], realSleep: true)
        let state = try waitingState()
        let environment = script.environment
        let task = Task { try await waitForLoginLinkApproval(state: state, environment: environment) }
        await fulfillment(of: [script.sleeping], timeout: 5)
        task.cancel()
        await assertCancelled(result(of: task))
        XCTAssertEqual(script.connections.count, 1)
        XCTAssertEqual(script.checkedStates.count, 0)
    }

    func testTheHandlerIsCalledOnceOnTheMainThreadWithCancel() throws {
        let state = try XCTUnwrap(try loginLinkState(websocketURL: "wss://authgear.invalid/ws?channel=abc") as? AuthflowLoginLinkState)
        let called = expectation(description: "handler")
        let calledAgain = expectation(description: "handler called again")
        calledAgain.isInverted = true
        var calls = 0
        let cancellable = state.waitForApproval { result in
            XCTAssertTrue(Thread.isMainThread)
            calls += 1
            if calls > 1 {
                return calledAgain.fulfill()
            }
            guard case .failure(AuthgearError.cancel) = result else { return XCTFail("\(result)") }
            called.fulfill()
        }
        // At once: a request would need the keychain, which the test host does not have.
        cancellable.cancel()
        wait(for: [called], timeout: 5)
        wait(for: [calledAgain], timeout: 1)
    }
}

/// Scripted connections and states, which record what the wait does with them.
private final class Script: @unchecked Sendable {
    private let lock = NSLock()
    private var states: [Result<AuthflowState, Error>]
    private var messages: [[Result<String, Error>]]
    private var opens: [Bool]
    private let realSleep: Bool
    private let slowRefresh: Bool
    private let checkError: Error?
    private(set) var connections: [FakeConnection] = []
    private(set) var connectedURLs: [URL] = []
    private(set) var refreshCount = 0
    private(set) var checkedStates: [AuthflowState] = []
    private(set) var sleeps: [UInt64] = []
    let receiving = XCTestExpectation(description: "receiving")
    let sleeping = XCTestExpectation(description: "sleeping")
    let refreshing = XCTestExpectation(description: "refreshing")

    var receiveCount: Int {
        connections.map(\.receiveCount).reduce(0, +)
    }

    /// `messages` has the messages of each connection in turn; once a connection has none left, it waits until closed.
    /// `opens` says whether each connection opens; a connection opens when it is not listed.
    init(
        states: [Result<AuthflowState, Error>],
        messages: [[Result<String, Error>]] = [],
        opens: [Bool] = [],
        realSleep: Bool = false,
        slowRefresh: Bool = false,
        checkError: Error? = nil
    ) {
        self.states = states
        self.messages = messages
        self.opens = opens
        self.realSleep = realSleep
        self.slowRefresh = slowRefresh
        self.checkError = checkError
    }

    var environment: AuthflowLoginLinkEnvironment {
        AuthflowLoginLinkEnvironment(
            connect: { url in self.connect(url) },
            refresh: { _ in try await self.refresh() },
            check: { state in try self.check(state) },
            sleep: { seconds in try await self.sleep(seconds) }
        )
    }

    private func connect(_ url: URL) -> AuthflowLoginLinkConnection {
        lock.lock()
        defer { lock.unlock() }
        let connection = FakeConnection(
            opens: opens.isEmpty ? true : opens.removeFirst(),
            messages: messages.isEmpty ? [] : messages.removeFirst(),
            receiving: receiving
        )
        connections.append(connection)
        connectedURLs.append(url)
        return connection
    }

    private func refresh() async throws -> AuthflowState {
        lock.lock()
        refreshCount += 1
        let next = states.removeFirst()
        lock.unlock()
        if slowRefresh {
            refreshing.fulfill()
            // As a request, which completes whether or not the task is cancelled.
            await withCheckedContinuation { continuation in
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { continuation.resume() }
            }
        }
        return try next.get()
    }

    private func check(_ state: AuthflowState) throws -> AuthflowState {
        lock.lock()
        defer { lock.unlock() }
        checkedStates.append(state)
        if let checkError = checkError {
            throw checkError
        }
        return AuthflowState(stateToken: "authflowstate_checked", type: state.type, name: state.name, action: state.action, rawResult: state.rawResult, context: state.context)
    }

    private func sleep(_ seconds: UInt64) async throws {
        lock.lock()
        sleeps.append(seconds)
        lock.unlock()
        if realSleep {
            sleeping.fulfill()
            try await Task.sleep(nanoseconds: 60 * 1_000_000_000)
        }
    }
}

private final class FakeConnection: AuthflowLoginLinkConnection, @unchecked Sendable {
    private let lock = NSLock()
    private let opens: Bool
    private var messages: [Result<String, Error>]
    private let receiving: XCTestExpectation
    private var pending: CheckedContinuation<String, Error>?
    private(set) var isClosed = false
    private(set) var receiveCount = 0

    init(opens: Bool, messages: [Result<String, Error>], receiving: XCTestExpectation) {
        self.opens = opens
        self.messages = messages
        self.receiving = receiving
    }

    func open() async throws {
        lock.lock()
        defer { lock.unlock() }
        if isClosed || !opens {
            throw URLError(.cannotConnectToHost)
        }
    }

    func receive() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            receiveCount += 1
            if isClosed {
                lock.unlock()
                continuation.resume(throwing: URLError(.cancelled))
            } else if !messages.isEmpty {
                let message = messages.removeFirst()
                lock.unlock()
                continuation.resume(with: message)
            } else {
                pending = continuation
                lock.unlock()
                receiving.fulfill()
            }
        }
    }

    func close() {
        lock.lock()
        isClosed = true
        let pending = self.pending
        self.pending = nil
        lock.unlock()
        pending?.resume(throwing: URLError(.cancelled))
    }
}

private final class ResultBox: @unchecked Sendable {
    var result: Result<AuthflowState, Error>?
}
