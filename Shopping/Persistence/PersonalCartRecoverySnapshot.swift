import CoreData

/// Discovery for contextual links, separate from the authoritative cart snapshot.
struct PersonalCartRecoverySnapshot: Equatable, Sendable {
    let pendingLegacyReview: [LegacyCartReviewSnapshot]
    let legacyReviewError: String?
    let otherSavedScopes: [PersonalCartScopeSnapshot]
    let hasEarlierClearedGroceries: Bool
}

/// One read of everything the cart screens show for a list.
struct PersonalCartSnapshot: Equatable, Sendable {
    let entries: [PersonalCartEntrySnapshot]
    let history: [PersonalCheckoutHistoryEntry]
    /// Nil when discovery failed.
    let recovery: PersonalCartRecoverySnapshot?
    let outstandingNeedIDs: Set<UUID>
    let presence: [PersonalCartPresenceSnapshot]
    /// Why the household projections are missing; nil when they were read.
    let householdError: String?
}

extension PersonalCartService {
    /// Everything the cart screens show for one list, from one writer transaction.
    /// A private failure fails the read; a household failure leaves the private cart
    /// with `householdError`; a recovery failure leaves `recovery` nil.
    func cartSnapshot(householdID: UUID, listID: UUID) throws -> PersonalCartSnapshot {
        try transact(save: false) { repository in
            // A complete household read holds no record still importing, so it is also
            // what the cart reads; the cart reads for itself only when it fails.
            let ledger = Result { try HouseholdDemandLedger(householdID: householdID, in: repository.context) }
            let entries = try self.displayEntries(householdID: householdID, listID: listID, repository: repository,
                                                  ledger: try? ledger.get())
            let history = try self.history(householdID: householdID, listID: listID, repository: repository)
            // Discovery failures cannot disable checkout or erase household projections.
            let recovery = try? self.recoverySnapshot(householdID: householdID, listID: listID, repository: repository,
                                                      listIsRead: true)
            do {
                let outstanding = try self.outstandingNeedIDs(householdID: householdID, listID: listID,
                    repository: repository, ledger: try ledger.get())
                return PersonalCartSnapshot(entries: entries, history: history, recovery: recovery,
                    outstandingNeedIDs: outstanding,
                    presence: try self.presence(householdID: householdID, listID: listID, repository: repository),
                    householdError: nil)
            } catch {
                // Incomplete household imports cannot hide private removal or purchase history.
                return PersonalCartSnapshot(entries: entries, history: history, recovery: recovery,
                    outstandingNeedIDs: [], presence: [], householdError: error.localizedDescription)
            }
        }
    }

    func recoverySnapshot(householdID: UUID, listID: UUID) throws -> PersonalCartRecoverySnapshot {
        try transact(save: false) { try self.recoverySnapshot(householdID: householdID, listID: listID, repository: $0) }
    }

    /// `listIsRead` says this transaction already read the list's cart and history, so
    /// asking whether it is a saved cart, which is never listed for itself, cannot fail.
    func recoverySnapshot(householdID: UUID, listID: UUID, repository: PersonalCartRepository,
                          listIsRead: Bool = false) throws -> PersonalCartRecoverySnapshot {
        let pending: [LegacyCartReviewSnapshot]
        let legacyError: String?
        do {
            pending = try pendingLegacyReview(householdID: householdID, listID: listID, repository: repository)
            legacyError = nil
        } catch {
            pending = []
            legacyError = error.localizedDescription
        }
        let current = PersonalCartScopeSnapshot(householdID: householdID, listID: listID)
        let otherScopes = try savedCartScopes(repository: repository, except: listIsRead ? current : nil)
            .filter { $0 != current }
        let operations = try repository.context.fetch(ClearOperation.fetchRequest())
        let lists = GroceryList.fetchRequest()
        lists.predicate = NSPredicate(format: "id == %@ AND household.id == %@",
            listID as CVarArg, householdID as CVarArg)
        let candidates = try repository.context.fetch(lists)
        let earlierHistory = candidates.count == 1
            && !ClearOperationSelection.valid(operations, list: candidates[0]).isEmpty
        return PersonalCartRecoverySnapshot(pendingLegacyReview: pending, legacyReviewError: legacyError,
            otherSavedScopes: otherScopes, hasEarlierClearedGroceries: earlierHistory)
    }
}
