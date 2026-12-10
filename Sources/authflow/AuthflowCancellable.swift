import Foundation

/// A call that can be stopped, such as waiting for a login link to be approved.
public final class AuthflowCancellable {
    let task: Task<Void, Never>

    init(task: Task<Void, Never>) {
        self.task = task
    }

    /// Stops the call, and its handler is called with `AuthgearError.cancel`. A call that has already sent its
    /// request completes as usual: once a login link is checked, the flow has moved on, so the next state is returned.
    public func cancel() {
        task.cancel()
    }
}
