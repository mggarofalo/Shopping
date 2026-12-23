import CoreData
@testable import Shopping

/// The fulfilled-needs rules as they stood before Phase 51 (main a9c4777), frozen so
/// each later rewrite can be compared with them. The bodies are copies of
/// `HouseholdDemandProjection`, `PersonalDemandProjection` and the home-effect checks
/// those rules reach in `HomeEffectLedger`; only the receivers changed, because the
/// originals were static members and `PersonalCartRepository` methods. It still calls
/// the shared primitives: record fetch and decode, the home leave and deletion
/// ledgers, native verification, and the `HomeEffectAccess` and rule-evidence values.
/// Never edit a body to follow production.
enum LegacyFulfilledNeedsOracle {
    // MARK: - HouseholdDemandProjection

    static func evidence(needID: UUID, householdID: UUID, reading: HouseholdImportReading = .complete,
                         in context: NSManagedObjectContext) throws -> Set<UUID> {
        let events = try PersonalCartRepository.sharedValues(HouseholdDemandEvent.self, kind: "demand", householdID: householdID,
                                                             reading: reading, in: context)
        return Set(events.values.filter { $0.needID == needID }.map(\.id))
    }

    static func superseded(householdID: UUID, reading: HouseholdImportReading = .complete,
                           in context: NSManagedObjectContext) throws -> Set<UUID> {
        let events = try PersonalCartRepository.sharedValues(HouseholdDemandEvent.self, kind: "demand", householdID: householdID,
                                                             reading: reading, in: context)
        return events.values.reduce(into: Set<UUID>()) { $0.formUnion($1.replaces) }
    }

    static func purchases(householdID: UUID, reading: HouseholdImportReading = .complete,
                          in context: NSManagedObjectContext) throws -> [HouseholdPurchaseEvent] {
        let receipts = try PersonalCartRepository.sharedValues(HouseholdPurchaseEvent.self, kind: "purchase", householdID: householdID,
                                                               reading: reading, in: context)
        let retractions = try PersonalCartRepository.sharedValues(HouseholdRetractionEvent.self, kind: "retraction", householdID: householdID,
                                                                  reading: reading, in: context)
        let retracted = retractions.values.reduce(into: Set<UUID>()) { $0.formUnion($1.receiptIDs) }
        return receipts.values.filter { !retracted.contains($0.id) }
    }

    static func rulesMatch(_ capture: PersonalCheckoutCapture, in context: NSManagedObjectContext) throws -> Bool {
        let request = Need.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@ AND list.id == %@ AND list.household.id == %@",
            capture.entry.needID as CVarArg, capture.entry.listID as CVarArg, capture.entry.householdID as CVarArg)
        let needs = try context.fetch(request)
        guard needs.count == 1 else { return false }
        return PersonalCartSnapshotBuilder.rulesMatch(captured: capture.purchaseRuleEvidence, need: needs[0])
    }

    /// `HouseholdDemandProjection.fulfilledNeedIDs`: published receipts only.
    static func receiptFulfilledNeedIDs(householdID: UUID, in context: NSManagedObjectContext) throws -> Set<UUID> {
        let receipts = try purchases(householdID: householdID, in: context)
        var result = try superseded(householdID: householdID, in: context)
        for receipt in receipts {
            let needID = receipt.capture.entry.needID
            if try evidence(needID: needID, householdID: householdID, in: context) == receipt.capture.demandEvidence
                && rulesMatch(receipt.capture, in: context) {
                result.insert(needID)
            }
        }
        return result
    }

    // MARK: - PersonalDemandProjection

    /// The household rule, which feeds replacement lineage: an own checkout counts
    /// only while this device may publish it.
    static func fulfilledNeedIDs(householdID: UUID, persistence: PersistenceController,
                                 in context: NSManagedObjectContext, session explicitSession: ShopperSession? = nil) throws -> Set<UUID> {
        try fulfilledNeedIDs(householdID: householdID, persistence: persistence, in: context,
                             session: explicitSession) { repository, id, listID in
            try homeEffectMayPublish(repository, kind: .checkout, subjectID: id, householdID: householdID, listID: listID)
        }
    }

    /// The shopper's own groceries and cart: an own checkout counts at once, even
    /// before native verification, while the durable ledger still authorizes it.
    static func shopperFulfilledNeedIDs(householdID: UUID, persistence: PersistenceController,
                                        in context: NSManagedObjectContext, session explicitSession: ShopperSession? = nil) throws -> Set<UUID> {
        try fulfilledNeedIDs(householdID: householdID, persistence: persistence, in: context,
                             session: explicitSession) { repository, id, listID in
            try homeEffectAuthorized(repository, kind: .checkout, subjectID: id, householdID: householdID, listID: listID)
        }
    }

    private static func fulfilledNeedIDs(householdID: UUID, persistence: PersistenceController,
                                         in context: NSManagedObjectContext, session explicitSession: ShopperSession?,
                                         counts: (PersonalCartRepository, UUID, UUID) throws -> Bool) throws -> Set<UUID> {
        var fulfilled = try receiptFulfilledNeedIDs(householdID: householdID, in: context)
        guard let provider = persistence.personalCartSessionProvider else { return fulfilled }
        let session = try explicitSession ?? provider.currentSession()
        if explicitSession == nil && session.accountBinding != persistence.personalCartInitialBinding {
            throw PersonalCartError.accountChanged
        }
        let repository = PersonalCartRepository(persistence: persistence, context: context, session: session)
        let intents = try repository.values(PersonalCheckoutIntent.self, kind: "checkout")
        let restores = try repository.values(PersonalRestoreIntent.self, kind: "restore")
        for (id, intent) in intents where intent.token.householdID == householdID {
            guard try counts(repository, id, intent.token.listID) else { continue }
            for capture in intent.token.captures where intent.accepted.contains(capture.entry.needID) {
                let needID = capture.entry.needID
                guard !restores.values.contains(where: { $0.checkoutID == id && $0.restoredNeedIDs.contains(needID) }),
                      try evidence(needID: needID, householdID: householdID, in: context) == capture.demandEvidence,
                      try rulesMatch(capture, in: context) else { continue }
                fulfilled.insert(needID)
            }
        }
        return fulfilled
    }

    // MARK: - HomeEffectLedger

    static func homeEffectAccess(_ repository: PersonalCartRepository, householdID: UUID, listID: UUID) throws -> HomeEffectAccess {
        let session = repository.session
        let scope = repository.homeEffectScope(householdID: householdID, listID: listID)
        let records = try repository.values(HomeAccessRecord.self, kind: "homeAccess")
        for (id, record) in records {
            try record.validate()
            guard record.id == id, record.scope.accountBinding == session.accountBinding,
                  record.scope.containerIdentifier == session.containerIdentifier,
                  record.scope.environment == session.environment else { throw PersonalCartError.corruptRecord }
        }
        // Effects can import before the lifecycle records they observed. Their
        // embedded dependencies must also close the boundary, even on a replica
        // that has never seen the original block or grant.
        let checkouts = try repository.values(PersonalCheckoutIntent.self, kind: "checkout")
        let restores = try repository.values(PersonalRestoreIntent.self, kind: "restore")
        let edits = try repository.values(PersonalCartCommandResult.self, kind: "cart").values.compactMap(\.edit)
        var required = Set(try repository.homeLeaves().filter { $0.command.origin.scope == scope }.map { $0.command.quarantineID })
        var requiredRestrictions: Set<UUID> = []
        for intent in checkouts.values where intent.token.householdID == householdID && intent.token.listID == listID {
            required.formUnion(intent.token.homeEffectAuthority?.observedBlockIDs ?? [])
            requiredRestrictions.formUnion(intent.token.homeEffectAuthority?.observedRestrictionIDs ?? [])
        }
        for restore in restores.values {
            if let declared = restore.homeEffectScope {
                guard declared == scope else { continue }
                if let checkout = checkouts[restore.checkoutID] {
                    guard checkout.token.householdID == householdID, checkout.token.listID == listID,
                          checkout.token.accountBinding == session.accountBinding else { throw PersonalCartError.corruptRecord }
                }
            } else if let checkout = checkouts[restore.checkoutID] {
                guard checkout.token.householdID == householdID, checkout.token.listID == listID else { continue }
            } else {
                if restore.homeEffectAuthority != nil { throw PersonalCartError.incompleteImport }
                continue
            }
            required.formUnion(restore.homeEffectAuthority?.observedBlockIDs ?? [])
            requiredRestrictions.formUnion(restore.homeEffectAuthority?.observedRestrictionIDs ?? [])
        }
        for edit in edits where edit.snapshot.householdID == householdID && edit.snapshot.listID == listID {
            required.formUnion(edit.snapshot.token.homeEffectAuthority?.observedBlockIDs ?? [])
            requiredRestrictions.formUnion(edit.snapshot.token.homeEffectAuthority?.observedRestrictionIDs ?? [])
        }
        return try HomeEffectAccess(records: records.values.filter { $0.scope == scope }, requiredBlockIDs: required,
            requiredRestrictionIDs: requiredRestrictions,
            isDeleted: repository.isHomeDeleted(householdID: householdID, listID: listID))
    }

    /// Durable ledger facts plus this device's current native verification.
    static func homeEffectMayPublish(_ repository: PersonalCartRepository, kind: HomeEffectKind, subjectID: UUID,
                                     householdID: UUID, listID: UUID) throws -> Bool {
        if try repository.isHomeDeleted(householdID: householdID, listID: listID) { return false }
        guard try repository.nativePublicationAllowed(householdID: householdID, listID: listID) else { return false }
        return try homeEffectAuthorized(repository, kind: kind, subjectID: subjectID, householdID: householdID, listID: listID)
    }

    /// Durable ledger facts only: deletion, membership loss and restrictions. A
    /// pending native verification never withdraws an effect's authority.
    static func homeEffectAuthorized(_ repository: PersonalCartRepository, kind: HomeEffectKind, subjectID: UUID,
                                     householdID: UUID, listID: UUID) throws -> Bool {
        if try repository.isHomeDeleted(householdID: householdID, listID: listID) { return false }
        let authority = try homeEffectAuthority(repository, kind: kind, subjectID: subjectID, householdID: householdID, listID: listID)
        return try homeEffectAccess(repository, householdID: householdID, listID: listID).permitsPublication(authority)
    }

    /// The home membership an effect was saved under.
    private static func homeEffectAuthority(_ repository: PersonalCartRepository, kind: HomeEffectKind, subjectID: UUID,
                                            householdID: UUID, listID: UUID) throws -> HomeEffectAuthority {
        let session = repository.session
        let authority: HomeEffectAuthority
        switch kind {
        case .checkout:
            guard let intent = try repository.values(PersonalCheckoutIntent.self, kind: "checkout")[subjectID],
                  intent.token.accountBinding == session.accountBinding,
                  intent.token.householdID == householdID, intent.token.listID == listID else {
                throw PersonalCartError.incompleteImport
            }
            authority = intent.token.homeEffectAuthority ?? .legacy
        case .restore:
            guard let restore = try repository.values(PersonalRestoreIntent.self, kind: "restore")[subjectID],
                  let checkout = try repository.values(PersonalCheckoutIntent.self, kind: "checkout")[restore.checkoutID],
                  checkout.token.accountBinding == session.accountBinding,
                  checkout.token.householdID == householdID, checkout.token.listID == listID else {
                throw PersonalCartError.incompleteImport
            }
            if let scope = restore.homeEffectScope,
               scope != repository.homeEffectScope(householdID: householdID, listID: listID) { throw PersonalCartError.corruptRecord }
            authority = restore.homeEffectAuthority ?? checkout.token.homeEffectAuthority ?? .legacy
        case .cartGeneration:
            let tokens = try repository.values(PersonalCartCommandResult.self, kind: "cart").values.compactMap(\.edit)
                .map(\.snapshot.token).filter { $0.generation == subjectID }
            guard let first = tokens.first else { throw PersonalCartError.incompleteImport }
            let original = first.homeEffectAuthority ?? .legacy
            guard tokens.allSatisfy({ $0.accountBinding == session.accountBinding && $0.householdID == householdID
                && $0.listID == listID && ($0.homeEffectAuthority ?? .legacy).grantID == original.grantID }) else {
                throw PersonalCartError.corruptRecord
            }
            authority = HomeEffectAuthority(observedBlockIDs: tokens.reduce(into: Set<UUID>()) {
                $0.formUnion(($1.homeEffectAuthority ?? .legacy).observedBlockIDs)
            }, grantID: original.grantID, observedRestrictionIDs: tokens.reduce(into: Set<UUID>()) {
                $0.formUnion(($1.homeEffectAuthority ?? .legacy).observedRestrictionIDs)
            })
        }
        return authority
    }
}
