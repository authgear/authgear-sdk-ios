@testable import Authgear
import XCTest

final class RefreshAccessTokenIfNeededTests: XCTestCase {
    func testHandlerIsCalledOnTheMainQueueWhenNoRefreshIsNeeded() {
        // With no refresh token, no refresh is needed, and nothing is sent.
        let authgear = Authgear(
            clientId: "client-id",
            endpoint: "https://auth.example.com",
            tokenStorage: TransientTokenStorage()
        )
        let done = expectation(description: "handler")
        authgear.refreshAccessTokenIfNeeded { _ in
            XCTAssertTrue(Thread.isMainThread)
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
    }
}
