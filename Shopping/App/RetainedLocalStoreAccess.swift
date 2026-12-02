import Foundation

/// Reserves the unmounted local source synchronously on the UI owner before
/// starting background persistence work. Store transitions drain this reservation
/// before mounting that source in a new presentation.
@MainActor
final class RetainedLocalStoreAccess {
    private struct Reservation {
        let id: UUID
        let completion: Task<Void, Never>
    }
    private var pending: Reservation?

    func perform<Value: Sendable>(_ operation: @escaping @Sendable () async throws -> Value) async throws -> Value {
        guard pending == nil else { throw HomeReplacementError.operationInProgress }
        let task = Task.detached(priority: .userInitiated, operation: operation)
        let id = UUID()
        pending = Reservation(id: id, completion: Task { _ = await task.result })
        defer { if pending?.id == id { pending = nil } }
        return try await task.value
    }

    /// Operations waiting in `performAfterCurrent` for the current reservation.
    private(set) var waitingOperations = 0

    /// Waits for the current reservation, such as a startup status read, to
    /// finish, rechecks `admit` against the state the wait may have changed,
    /// then reserves the source. The wait, `admit` and the reservation run with
    /// no suspension in between, so nothing can take the source after `admit`.
    func performAfterCurrent<Value: Sendable>(admit: () throws -> Void,
        _ operation: @escaping @Sendable () async throws -> Value) async throws -> Value {
        waitingOperations += 1
        await drain()
        waitingOperations -= 1
        try admit()
        return try await perform(operation)
    }

    func drain() async {
        while let reservation = pending {
            await reservation.completion.value
            if pending?.id == reservation.id { pending = nil }
        }
    }
}
