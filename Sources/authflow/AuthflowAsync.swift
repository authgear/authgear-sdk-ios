import Foundation

/// Runs an async operation for a completion-handler overload, and calls `handler` once, on the main queue.
@discardableResult
func runWithHandler<T>(
    _ operation: @escaping () async throws -> T,
    handler: @escaping (Result<T, Error>) -> Void
) -> Task<Void, Never> {
    Task {
        let result: Result<T, Error>
        do {
            result = try .success(await operation())
        } catch {
            result = .failure(wrapError(error: error))
        }
        DispatchQueue.main.async {
            handler(result)
        }
    }
}

/// Runs `operation`, and rethrows its error as `wrapError` maps it, so an async method fails with the
/// same error as its completion-handler overload.
func wrappingErrors<T>(_ operation: () async throws -> T) async throws -> T {
    do {
        return try await operation()
    } catch {
        throw wrapError(error: error)
    }
}
