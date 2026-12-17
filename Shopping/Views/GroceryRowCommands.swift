import Foundation
import Observation

/// The row commands Groceries and In cart share: move into or out of the cart, change the
/// quantity, and undo a remove. It owns the two pending sets that disable a row's control
/// while its write runs, so a second tap is ignored.
///
/// The screen checks that the grocery is one of its rows and passes IDs; the commands never
/// hold a managed object or an environment value. A cart or quantity command marks the row
/// pending before it returns, so the next tap in the same update is already ignored, and
/// returns the running write, or nil when one is already running. After a write,
/// `isCurrent` says whether the screen still shows the scope it wrote to; the screen decides
/// the follow-up from the outcome.
@MainActor @Observable
final class GroceryRowCommands {
    enum Outcome {
        /// The write finished and the screen still shows its scope.
        case completed
        /// The write finished, but the screen moved to another scope or retired.
        case leftScope
        case failed(GroceryActionFailure)
    }

    enum UndoOutcome {
        /// The undo needs the household and list it was made in.
        case wrongScope
        /// The list is still loading; Undo can be tried again.
        case listNotReady
        /// The restore stands. `isCurrent` says whether the screen still shows its list.
        case restored(Int, isCurrent: Bool)
        case failed(GroceryActionFailure)

        static let wrongScopeMessage = "Return to the household where you removed the item to undo it."
        static let listNotReadyMessage = "The list isn’t ready yet. Try Undo again in a moment."
    }

    private(set) var pendingCartNeedIDs: Set<UUID> = []
    private(set) var pendingQuantityNeedIDs: Set<UUID> = []

    /// Moves a grocery into or out of the cart: the shopper's personal cart when there is one,
    /// the shared list's cart flag otherwise.
    func setCarted(
        _ needID: UUID,
        carted: Bool,
        householdID: UUID,
        listID: UUID,
        service: NeedService,
        personalCart: PersonalCartPresentation?,
        isCurrent: @escaping @MainActor () -> Bool
    ) -> Task<Outcome, Never>? {
        if personalCart?.isCartTransitionPending(needID) == true || pendingCartNeedIDs.contains(needID) {
            return nil
        }
        pendingCartNeedIDs.insert(needID)
        return Task {
            defer { pendingCartNeedIDs.remove(needID) }
            return await cart(needID, carted: carted, householdID: householdID, listID: listID,
                              service: service, personalCart: personalCart, isCurrent: isCurrent)
        }
    }

    private func cart(
        _ needID: UUID,
        carted: Bool,
        householdID: UUID,
        listID: UUID,
        service: NeedService,
        personalCart: PersonalCartPresentation?,
        isCurrent: () -> Bool
    ) async -> Outcome {
        do {
            if let personalCart {
                if carted { try await personalCart.cart(needID) }
                else if let entry = personalCart.entries.first(where: { $0.needID == needID }) {
                    try await personalCart.uncart(entry).value
                }
            } else {
                try await BlockingWriterWork.run {
                    try service.setNeedCarted(needID: needID, householdID: householdID, listID: listID, carted: carted)
                }
            }
            return isCurrent() ? .completed : .leftScope
        } catch {
            return .failed(GroceryActionFailure(action: carted ? .addToCart : .removeFromCart, error: error))
        }
    }

    func setQuantity(
        _ needID: UUID,
        quantity: Int64?,
        householdID: UUID,
        listID: UUID,
        service: NeedService
    ) -> Task<Outcome, Never>? {
        guard pendingQuantityNeedIDs.insert(needID).inserted else { return nil }
        return Task {
            defer { pendingQuantityNeedIDs.remove(needID) }
            do {
                try await BlockingWriterWork.run {
                    try service.setNeedQuantity(needID: needID, householdID: householdID, listID: listID, quantity: quantity)
                }
                return .completed
            } catch {
                return .failed(GroceryActionFailure(action: .changeQuantity, error: error))
            }
        }
    }

    /// Restores a removed grocery. `selection` is the screen's selection when Undo was tapped;
    /// `isCurrent` is asked again once the restore finishes.
    func undoRemove(
        _ operationID: UUID,
        scope: GroceryAddScope,
        selection: PersistenceSelection,
        listResolved: Bool,
        service: NeedService?,
        isCurrent: () -> Bool
    ) async -> UndoOutcome {
        guard let service, let householdID = scope.householdID, let listID = scope.listID,
              selection.householdID == householdID, selection.listID == listID else { return .wrongScope }
        guard listResolved else { return .listNotReady }
        do {
            // The writer can be held by sync; keep it off the main actor (docs/ui-responsiveness.md).
            let restored = try await BlockingWriterWork.run {
                try service.undoClear(operationID: operationID,
                    expectedHouseholdID: householdID, expectedListID: listID)
            }
            return .restored(restored, isCurrent: isCurrent())
        } catch {
            return .failed(GroceryActionFailure(action: .undoRemove, error: error))
        }
    }
}
