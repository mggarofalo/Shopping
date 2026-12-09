import Foundation

enum WatchServiceChange: Equatable {
    case dataChanged
    case authorityInvalidated
    case syncChanged(WatchSyncStatus)
}

// A receipt acknowledges a local durable write, never CloudKit delivery.
enum WatchShoppingCommit {
    case snapshot(WatchShoppingSnapshot)
    case item(occurrenceID: String, item: WatchShoppingItem?, mayRebase: Bool = true)
}

@MainActor
protocol WatchShoppingService: AnyObject {
    // Invalidate synchronously before an account/authority switch, even during an async command.
    // Ordinary durable imports preserve the current captured checkout.
    var onChange: (@MainActor (WatchServiceChange) -> Void)? { get set }
    func refreshHomeAccess()
    /// Asks iCloud for the account once. Only an explicit retry calls this; the Watch never polls.
    func recheckAccount() async
    func load(storeID: UUID?) async throws -> WatchShoppingSnapshot
    func commit(_ command: WatchShoppingCommand) async throws -> WatchShoppingCommit
    func execute(_ command: WatchShoppingCommand) async throws -> WatchShoppingSnapshot
    func captureCheckout(storeID: UUID) async throws -> WatchCheckoutPreview
    func checkout(token: String) async throws -> WatchActionResult
    func restore(token: String) async throws -> WatchActionResult
}

extension WatchShoppingService {
    func refreshHomeAccess() {}
    func recheckAccount() async {}
    func commit(_ command: WatchShoppingCommand) async throws -> WatchShoppingCommit {
        .snapshot(try await execute(command))
    }
}

// Explicit unavailable/setup presentation, also used for startup failures and previews.
@MainActor
final class UnavailableWatchShoppingService: WatchShoppingService {
    var onChange: (@MainActor (WatchServiceChange) -> Void)?
    private let message: String?

    init(message: String? = nil) { self.message = message }

    func load(storeID: UUID?) async throws -> WatchShoppingSnapshot {
        if let message { return WatchShoppingSnapshot(availability: .unavailable(message)) }
        return WatchShoppingSnapshot(availability: .setupRequired(
            "Your household isn’t available on this watch yet. Set up Shopping on your iPhone."
        ))
    }

    func execute(_ command: WatchShoppingCommand) async throws -> WatchShoppingSnapshot { throw unavailable }
    func captureCheckout(storeID: UUID) async throws -> WatchCheckoutPreview { throw unavailable }
    func checkout(token: String) async throws -> WatchActionResult { throw unavailable }
    func restore(token: String) async throws -> WatchActionResult { throw unavailable }

    private var unavailable: NSError {
        NSError(domain: "ShoppingWatch", code: 1, userInfo: [NSLocalizedDescriptionKey: "Shopping is not set up on this watch."])
    }
}
