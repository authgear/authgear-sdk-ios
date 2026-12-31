import Foundation

public extension AuthflowLoginLinkState {
    /// Waits until the user opens the login link, on this or another device, and returns the next state.
    ///
    /// It listens to the server, and reconnects when the connection is lost, such as when the app was in
    /// the background. It fails when the connection cannot be opened, or a request fails, such as when the
    /// device is offline or the flow has expired; call it again to keep waiting.
    ///
    /// Cancel the task to stop waiting; the call then fails with `AuthgearError.cancel`, unless the approval
    /// was already being checked, which returns the next state as usual.
    func waitForLoginLinkApproval() async throws -> AuthflowState {
        let urlSession = context.authgear.urlSession
        let environment = AuthflowLoginLinkEnvironment(
            connect: { URLSessionWebSocketConnection(urlSession: urlSession, url: $0) },
            refresh: { try await $0.refresh() },
            check: { try await $0.input(["check": true]) },
            sleep: { try await Task.sleep(nanoseconds: $0 * 1_000_000_000) }
        )
        return try await awaitLoginLinkApproval(state: self, environment: environment)
    }

    /// Waits until the user opens the login link. Call `cancel()` on the returned value to stop waiting;
    /// `handler` is then called with `AuthgearError.cancel`.
    @discardableResult
    func waitForLoginLinkApproval(handler: @escaping (Result<AuthflowState, Error>) -> Void) -> AuthflowCancellable {
        AuthflowCancellable(task: runWithHandler({ try await self.waitForLoginLinkApproval() }, handler: handler))
    }
}

/// A connection to the `websocket_url` of a login link step.
protocol AuthflowLoginLinkConnection: AnyObject {
    /// Returns once the server answers on the connection. Throws when it cannot be opened, or is closed.
    func open() async throws
    /// The next text message. Throws when the connection is lost or closed.
    func receive() async throws -> String
    func close()
}

/// What the wait does outside itself, so that tests drive it without the network.
struct AuthflowLoginLinkEnvironment {
    let connect: (URL) -> AuthflowLoginLinkConnection
    let refresh: (AuthflowState) async throws -> AuthflowState
    /// Passes `{"check": true}`.
    let check: (AuthflowState) async throws -> AuthflowState
    let sleep: (_ seconds: UInt64) async throws -> Void
}

/// The delay before connecting again, so a server that closes connections at once is not called in a loop.
let authflowLoginLinkReconnectDelay: UInt64 = 1

/// Waits for the link of `state` to be approved, and passes `{"check": true}` to the latest state.
func awaitLoginLinkApproval(state: AuthflowLoginLinkState, environment: AuthflowLoginLinkEnvironment) async throws -> AuthflowState {
    let slot = AuthflowLoginLinkConnectionSlot()
    let approved: AuthflowState
    do {
        approved = try await withTaskCancellationHandler {
            try await waitUntilCheckable(state: state, environment: environment, slot: slot)
        } onCancel: {
            // Closing the connection ends a pending open() or receive().
            slot.cancel()
        }
    } catch {
        if Task.isCancelled || error is CancellationError {
            throw AuthgearError.cancel
        }
        throw wrapError(error: error)
    }
    if Task.isCancelled {
        throw AuthgearError.cancel
    }
    // Not retried: the check may have reached the server before the connection was lost.
    return try await environment.check(approved)
}

private func waitUntilCheckable(state: AuthflowLoginLinkState, environment: AuthflowLoginLinkEnvironment, slot: AuthflowLoginLinkConnectionSlot) async throws -> AuthflowState {
    var current: AuthflowState = state
    while true {
        try Task.checkCancellation()
        let connection = environment.connect(state.websocketURL)
        guard slot.hold(connection) else {
            throw CancellationError()
        }
        let checkable: AuthflowState?
        do {
            checkable = try await listen(on: connection, current: &current, environment: environment)
        } catch {
            slot.release(connection)
            throw error
        }
        slot.release(connection)
        if let checkable = checkable {
            return checkable
        }
        try Task.checkCancellation()
        try await environment.sleep(authflowLoginLinkReconnectDelay)
    }
}

/// Returns the state once it can be checked, or nil when the open connection is lost. The server closes
/// an idle connection after 30 seconds, and the system closes it while the app is in the background.
/// Any other failure, such as a connection that cannot be opened or a request that fails, fails the wait.
private func listen(
    on connection: AuthflowLoginLinkConnection,
    current: inout AuthflowState,
    environment: AuthflowLoginLinkEnvironment
) async throws -> AuthflowState? {
    try await connection.open()
    // Retrieved once the connection is open, so an approval made before is not missed.
    current = try await environment.refresh(current)
    while !authflowCanCheck(current) {
        let message: String
        do {
            message = try await connection.receive()
        } catch {
            return nil
        }
        if isAuthflowRefreshEvent(message) {
            current = try await environment.refresh(current)
        }
    }
    return current
}

/// Whether the link of the state has been approved, so `{"check": true}` can be passed.
func authflowCanCheck(_ state: AuthflowState) -> Bool {
    if case let .verifyOOBOTPData(data) = state.action.data {
        return data.canCheck
    }
    return false
}

func isAuthflowRefreshEvent(_ message: String) -> Bool {
    guard let object = (try? JSONSerialization.jsonObject(with: Data(message.utf8))) as? [String: Any] else {
        return false
    }
    return object["kind"] as? String == "refresh"
}

/// The connection that a cancellation closes. A connection opened after the cancellation is closed at once.
final class AuthflowLoginLinkConnectionSlot: @unchecked Sendable {
    private let lock = NSLock()
    private var connection: AuthflowLoginLinkConnection?
    private var isCancelled = false

    /// Returns false, and closes the connection, when the wait has been cancelled.
    func hold(_ connection: AuthflowLoginLinkConnection) -> Bool {
        lock.lock()
        let cancelled = isCancelled
        if !cancelled {
            self.connection = connection
        }
        lock.unlock()
        if cancelled {
            connection.close()
        }
        return !cancelled
    }

    func release(_ connection: AuthflowLoginLinkConnection) {
        lock.lock()
        if self.connection === connection {
            self.connection = nil
        }
        lock.unlock()
        connection.close()
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        let connection = self.connection
        self.connection = nil
        lock.unlock()
        connection?.close()
    }
}

/// How often the websocket pings the server, which answers with a pong.
let authflowWebSocketPingInterval: UInt64 = 10

/// How long the handshake of the websocket may take before the wait fails.
let authflowWebSocketHandshakeTimeout: UInt64 = 10

/// Tells whether the server answered the last ping. A connection can die without either side being told, such as
/// when the device switches networks, and then no message ever arrives. A ping that is still unanswered when the next
/// one is due means the connection is dead.
struct AuthflowPingTracker {
    private var isAwaitingPong = false

    /// Called when a ping is due. Returns true to send one, and false when the last one was never answered.
    mutating func nextPing() -> Bool {
        if isAwaitingPong {
            return false
        }
        isAwaitingPong = true
        return true
    }

    mutating func pongReceived() {
        isAwaitingPong = false
    }
}

/// The websocket of a login link, on the `URLSession` the app passed to `Authgear.init`.
/// Its mutable state is guarded by `lock`, and `URLSessionWebSocketTask` is thread-safe.
final class URLSessionWebSocketConnection: AuthflowLoginLinkConnection, @unchecked Sendable {
    private let task: URLSessionWebSocketTask

    init(urlSession: URLSession, url: URL) {
        task = urlSession.webSocketTask(with: url)
        task.resume()
    }

    private let lock = NSLock()
    private var isClosed = false
    private var pendingOpen: CheckedContinuation<Void, Error>?
    private var pingTracker = AuthflowPingTracker()
    private var timeoutTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?

    /// A ping's pong is the first sign that the handshake has completed. A handshake that takes longer than
    /// `authflowWebSocketHandshakeTimeout` fails with `URLError(.timedOut)`, and the pings start once it completes.
    func open() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            lock.lock()
            if isClosed {
                lock.unlock()
                continuation.resume(throwing: URLError(.cancelled))
                return
            }
            pendingOpen = continuation
            timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: authflowWebSocketHandshakeTimeout * 1_000_000_000)
                guard !Task.isCancelled else { return }
                self?.handshakeTimedOut()
            }
            lock.unlock()
            task.sendPing { [weak self] error in
                self?.opened(error)
            }
        }
    }

    private func opened(_ error: Error?) {
        lock.lock()
        timeoutTask?.cancel()
        timeoutTask = nil
        lock.unlock()
        resumeOpen(error)
        if error == nil {
            startPinging()
        }
    }

    private func handshakeTimedOut() {
        resumeOpen(URLError(.timedOut))
        task.cancel(with: .goingAway, reason: nil)
    }

    private func startPinging() {
        lock.lock()
        defer { lock.unlock() }
        if isClosed {
            return
        }
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: authflowWebSocketPingInterval * 1_000_000_000)
                guard !Task.isCancelled, let self = self else { return }
                self.ping()
            }
        }
    }

    /// Sends a ping, or closes the task when the last one was not answered, so `receive()` fails.
    private func ping() {
        lock.lock()
        let shouldSend = pingTracker.nextPing()
        lock.unlock()
        guard shouldSend else {
            task.cancel(with: .goingAway, reason: nil)
            return
        }
        task.sendPing { [weak self] error in
            guard let self = self else { return }
            if error != nil {
                self.task.cancel(with: .goingAway, reason: nil)
                return
            }
            self.lock.lock()
            self.pingTracker.pongReceived()
            self.lock.unlock()
        }
    }

    /// Resumes a pending open() once; the pong and close() may both try.
    private func resumeOpen(_ error: Error?) {
        lock.lock()
        let continuation = pendingOpen
        pendingOpen = nil
        lock.unlock()
        if let error = error {
            continuation?.resume(throwing: error)
        } else {
            continuation?.resume()
        }
    }

    func receive() async throws -> String {
        switch try await task.receive() {
        case let .string(string):
            return string
        case let .data(data):
            return String(decoding: data, as: UTF8.self)
        @unknown default:
            return ""
        }
    }

    func close() {
        lock.lock()
        isClosed = true
        timeoutTask?.cancel()
        timeoutTask = nil
        pingTask?.cancel()
        pingTask = nil
        lock.unlock()
        resumeOpen(URLError(.cancelled))
        task.cancel(with: .goingAway, reason: nil)
    }
}
