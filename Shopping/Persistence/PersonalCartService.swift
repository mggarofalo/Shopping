import CoreData
import os

/// Commands serialize on the existing persistence writer; tokens carry values across queues.
final class PersonalCartService: @unchecked Sendable {
    /// Points of Interest intervals for every writer transaction. See
    /// docs/ui-responsiveness.md for reading them in Instruments.
    static let signposter = OSSignposter(subsystem: Bundle.main.bundleIdentifier ?? "com.mggarofalo.shopping",
                                         category: .pointsOfInterest)
    let persistence: PersistenceController
    let sessionProvider: any ShopperSessionProviding
    let initialAccountBinding: String?
    private let commandAuthority: UICommandAuthority?
    let checkoutPublication: PersonalCheckoutPublicationQueue
    /// Runs deferred publication for a scoped service. An intent saved under a UI
    /// authority stays publishable after that authority retires. Nil when unscoped.
    private let unscoped: PersonalCartService?
    var failurePoint: ((String) throws -> Void)?

    init(persistence: PersistenceController, sessionProvider: any ShopperSessionProviding) {
        self.persistence = persistence
        self.sessionProvider = sessionProvider
        self.initialAccountBinding = try? sessionProvider.currentSession().accountBinding
        self.commandAuthority = nil
        self.checkoutPublication = PersonalCheckoutPublicationQueue()
        self.unscoped = nil
        persistence.personalCartsEnabled = true
        persistence.personalCartSessionProvider = sessionProvider
        persistence.personalCartInitialBinding = initialAccountBinding
    }

    private init(service: PersonalCartService, authority: UICommandAuthority) {
        persistence = service.persistence
        sessionProvider = service.sessionProvider
        initialAccountBinding = service.initialAccountBinding
        commandAuthority = authority
        checkoutPublication = service.checkoutPublication
        unscoped = service.unscoped ?? service
    }

    var outboxService: PersonalCartService { unscoped ?? self }

    func scoped(to authority: UICommandAuthority) -> PersonalCartService {
        PersonalCartService(service: self, authority: authority)
    }

    func entries(householdID: UUID, listID: UUID) throws -> [PersonalCartEntrySnapshot] {
        try transact(save: false) { try self.displayEntries(householdID: householdID, listID: listID, repository: $0) }
    }

    /// The cart as shown: an incomplete household import cannot hide private entries.
    /// `ledger`, when given, is the home's complete household read.
    func displayEntries(householdID: UUID, listID: UUID, repository: PersonalCartRepository,
                        ledger: HouseholdDemandLedger? = nil) throws -> [PersonalCartEntrySnapshot] {
        do { return try entries(householdID: householdID, listID: listID, repository: repository, ledger: ledger) }
        catch { return try entries(householdID: householdID, listID: listID, repository: repository, includeShared: false) }
    }

    func outstandingNeedIDs(householdID: UUID, listID: UUID) throws -> Set<UUID> {
        try transact(save: false) { try self.outstandingNeedIDs(householdID: householdID, listID: listID, repository: $0) }
    }

    func outstandingNeedIDs(householdID: UUID, listID: UUID, repository: PersonalCartRepository,
                            ledger: HouseholdDemandLedger? = nil) throws -> Set<UUID> {
        let request = Need.fetchRequest()
        request.predicate = NSPredicate(format: "list.id == %@ AND list.household.id == %@ AND archived == NO",
                                        listID as CVarArg, householdID as CVarArg)
        let fulfilled = if let ledger {
            try PersonalDemandProjection.shopperFulfilledNeedIDs(ledger: ledger, householdID: householdID,
                persistence: persistence, in: repository.context, session: repository.session)
        } else {
            try PersonalDemandProjection.shopperFulfilledNeedIDs(householdID: householdID,
                persistence: persistence, in: repository.context, session: repository.session)
        }
        return Set(try repository.context.fetch(request).map(\.id)).subtracting(fulfilled)
    }

    func presence(householdID: UUID, listID: UUID) throws -> [PersonalCartPresenceSnapshot] {
        try transact(save: false) { try self.presence(householdID: householdID, listID: listID, repository: $0) }
    }

    func presence(householdID: UUID, listID: UUID, repository: PersonalCartRepository) throws -> [PersonalCartPresenceSnapshot] {
        let events = try PersonalCartRepository.sharedValues(HouseholdPresenceEvent.self, kind: "presence", householdID: householdID, in: repository.context)
        let groups = Dictionary(grouping: events.values.filter { $0.listID == listID && $0.shopperID != repository.session.shopperID },
                                by: { "\($0.shopperID)/\($0.needID)" })
        return groups.values.compactMap { values -> PersonalCartPresenceSnapshot? in
            let tips = values.filter { event in
                !values.contains { event.evidence.isStrictSubset(of: $0.evidence) }
            }
            guard !tips.contains(where: \.removed), let winner = tips.max(by: { $0.id.uuidString < $1.id.uuidString }) else { return nil }
            return PersonalCartPresenceSnapshot(needID: winner.needID, shopperID: winner.shopperID, quantity: winner.quantity)
        }
        // One order for the same records: the presentation publishes only when the array changes.
        .sorted { ($0.shopperID.uuidString, $0.needID.uuidString) < ($1.shopperID.uuidString, $1.needID.uuidString) }
    }

    func retainedScopes() throws -> [PersonalCartScopeSnapshot] {
        try transact(save: false) { try self.retainedScopes(repository: $0) }
    }

    func retainedScopes(repository: PersonalCartRepository) throws -> [PersonalCartScopeSnapshot] {
        let edits = try repository.values(PersonalCartCommandResult.self, kind: "cart").values.compactMap(\.edit)
        let intents = try repository.values(PersonalCheckoutIntent.self, kind: "checkout").values
        var scopes = Set(edits.map { PersonalCartScopeSnapshot(householdID: $0.snapshot.householdID, listID: $0.snapshot.listID) })
        scopes.formUnion(intents.map { PersonalCartScopeSnapshot(householdID: $0.token.householdID, listID: $0.token.listID) })
        return scopes.sorted { ($0.householdID.uuidString, $0.listID.uuidString) < ($1.householdID.uuidString, $1.listID.uuidString) }
    }

    func history(householdID: UUID, listID: UUID) throws -> [PersonalCheckoutHistoryEntry] {
        try transact(save: false) { try self.history(householdID: householdID, listID: listID, repository: $0) }
    }

    func history(householdID: UUID, listID: UUID, repository: PersonalCartRepository) throws -> [PersonalCheckoutHistoryEntry] {
        let intents = try repository.values(PersonalCheckoutIntent.self, kind: "checkout")
        let restores = try repository.values(PersonalRestoreIntent.self, kind: "restore")
        let published = try repository.publishedEffects()
        return intents.compactMap { id, intent in
            // A checkout that accepted nothing stays saved for replay but is no purchase (SHOPPING-361).
            guard intent.token.householdID == householdID, intent.token.listID == listID,
                  !intent.accepted.isEmpty else { return nil }
            let restoredIDs = restores.values.filter { $0.checkoutID == id }
                .reduce(into: Set<UUID>()) { $0.formUnion($1.restoredNeedIDs) }
            return PersonalCheckoutHistoryEntry(id: id, createdAt: intent.createdAt,
                entries: intent.token.captures.filter { intent.accepted.contains($0.entry.needID) }.map(\.entry),
                storeName: intent.token.storeName,
                restored: !intent.accepted.isEmpty && intent.accepted.isSubset(of: restoredIDs),
                restoredNeedIDs: restoredIDs,
                publication: publication(of: id, scope: intent.token, restores: restores, published: published,
                    repository: repository))
        }.sorted { $0.createdAt > $1.createdAt }
    }

    /// Published once the checkout's receipts and those of its restores are written;
    /// held while a local fact holds any receipt still unwritten.
    private func publication(of checkoutID: UUID, scope: PersonalCheckoutToken, restores: [UUID: PersonalRestoreIntent],
                             published: PersonalCartRepository.PublishedEffects,
                             repository: PersonalCartRepository) -> PersonalPublicationState {
        var unpublished: [(HomeEffectKind, UUID)] = published.checkouts.contains(checkoutID) ? [] : [(.checkout, checkoutID)]
        unpublished += restores.filter { $0.value.checkoutID == checkoutID && !published.restores.contains($0.key) }
            .map { (.restore, $0.key) }
        guard !unpublished.isEmpty else { return .published }
        let reasons = unpublished.compactMap { kind, id in
            try? repository.homeEffectNeverSent(kind: kind, subjectID: id,
                householdID: scope.householdID, listID: scope.listID)
        }
        // Blocks only accumulate, so a loss after the checkout also follows its undos:
        // the undo alone is unsent only when the checkout itself was published.
        let undoOnly = published.checkouts.contains(checkoutID)
        if let reason = reasons.first(where: { $0 == .homeDeleted })
            ?? reasons.first(where: { $0 == .savedWithoutAccess }) ?? reasons.first(where: { $0 == .lostAccess })
            ?? reasons.first { return .notSent(reason, undoOnly: undoOnly) }
        let held = unpublished.contains { kind, id in
            (try? repository.homeEffectPublicationHeld(kind: kind, subjectID: id,
                householdID: scope.householdID, listID: scope.listID)) ?? true
        }
        return held ? .held : .pending
    }

    func entries(householdID: UUID, listID: UUID, repository: PersonalCartRepository, includeShared: Bool = true,
                 ledger shared: HouseholdDemandLedger? = nil) throws -> [PersonalCartEntrySnapshot] {
        let results = try repository.values(PersonalCartCommandResult.self, kind: "cart")
        var edits: [UUID: PersonalCartEdit] = [:]
        for (id, result) in results {
            guard let edit = result.edit else { continue }
            guard edit.id == id, edit.snapshot.token.accountBinding == repository.session.accountBinding,
                  edit.snapshot.quantity == nil || (1...99).contains(edit.snapshot.quantity!),
                  edit.snapshot.id != PersistenceModel.unsetID else { throw PersonalCartError.corruptRecord }
            edits[id] = edit
        }
        let checkouts = try repository.values(PersonalCheckoutIntent.self, kind: "checkout")
        let restores = try repository.values(PersonalRestoreIntent.self, kind: "restore")
        // A household record still importing concerns no need yet, so it never fails
        // the cart or checkout of unrelated needs (SHOPPING-285).
        let ledger = includeShared ? try shared ?? HouseholdDemandLedger(householdID: householdID, reading: .arrived,
                                                                         in: repository.context) : nil
        var purchases = ledger?.purchases ?? []
        // This shopper's own restore retracts its receipts once published. The local
        // intent already says so, so a restored purchase never reads as a notice
        // while its retraction waits in the outbox (SHOPPING-291).
        purchases.removeAll { purchase in
            restores.values.contains {
                $0.checkoutID == purchase.checkoutID && $0.restoredNeedIDs.contains(purchase.capture.entry.needID)
            }
        }
        for (id, intent) in checkouts where intent.token.householdID == householdID {
            for capture in intent.token.captures where intent.accepted.contains(capture.entry.needID) {
                guard !restores.values.contains(where: { $0.checkoutID == id && $0.restoredNeedIDs.contains(capture.entry.needID) }) else { continue }
                let receiptID = PersonalCartCoding.stableID("purchase", id.uuidString, capture.entry.needID.uuidString)
                if !purchases.contains(where: { $0.id == receiptID }) {
                    purchases.append(HouseholdPurchaseEvent(id: receiptID, checkoutID: id, shopperID: repository.session.shopperID,
                        householdID: householdID, listID: listID, capture: capture))
                }
            }
        }
        let demand = ledger?.demand ?? .none
        let reducer = PersonalCartReducer(edits: edits, checkouts: checkouts, restores: restores,
                                          purchases: purchases, demandEvidence: demand.byNeed, superseded: demand.superseded, validateSharedRecovery: includeShared)
        return try reducer.entries(accountBinding: repository.session.accountBinding, householdID: householdID, listID: listID).map { saved in
            guard includeShared, let need = try repository.need(saved.needID, householdID: householdID, listID: listID) else {
                return self.withMetadata(saved, from: nil, demandUnknown: !includeShared)
            }
            let fresh = try PersonalCartSnapshotBuilder.make(need: need, session: repository.session,
                generation: saved.id, evidence: saved.token.evidence, quantity: saved.quantity)
            return self.withMetadata(saved, from: fresh)
        }
    }

    func withMetadata(_ saved: PersonalCartEntrySnapshot, from fresh: PersonalCartEntrySnapshot?,
                      demandUnknown: Bool = false) -> PersonalCartEntrySnapshot {
        let display = fresh ?? saved
        return PersonalCartEntrySnapshot(title: display.title, quantity: saved.quantity, notes: display.notes,
            categoryID: display.categoryID, categoryName: display.categoryName, categoryOrder: display.categoryOrder,
            urgency: display.urgency, anyStore: display.anyStore, storeIDs: display.storeIDs,
            purchaseRulesResolved: display.purchaseRulesResolved, token: saved.token,
            purchaseNotices: saved.purchaseNotices, demandAvailable: fresh?.demandAvailable ?? false,
            demandUnknown: demandUnknown)
    }

    func evidence(needID: UUID, repository: PersonalCartRepository) throws -> Set<UUID> {
        let results = try repository.values(PersonalCartCommandResult.self, kind: "cart")
        return Set(results.values.compactMap(\.edit).filter { $0.snapshot.needID == needID }.map(\.id))
    }

    func transact<T>(save: Bool = true, additionalAuthority: UICommandAuthority? = nil, caller: String = #function,
        _ body: (PersonalCartRepository) throws -> T) throws -> T {
        #if DEBUG
        PersonalCartWorkCounts.countTransaction()
        #endif
        let session = try sessionProvider.currentSession()
        guard session.accountBinding == initialAccountBinding else { throw PersonalCartError.accountChanged }
        if case .managed(let privateURL, _, _) = persistence.configuration {
            guard privateURL.deletingLastPathComponent().lastPathComponent == session.accountBinding else {
                throw PersonalCartError.accountChanged
            }
        }
        var result: Result<T, Error>!
        var saved = false
        // Wait spans enqueued to acquired: queueing behind other writer work.
        // Work spans acquired to finished: replay, fetches and the save itself.
        let signposter = Self.signposter, signpostID = signposter.makeSignpostID()
        let waiting = signposter.beginInterval("Cart writer wait", id: signpostID, "\(caller, privacy: .public)")
        persistence.writer.performAndWait {
            signposter.endInterval("Cart writer wait", waiting)
            let working = signposter.beginInterval("Cart writer work", id: signpostID, "\(caller, privacy: .public)")
            defer { signposter.endInterval("Cart writer work", working, "saved=\(saved)") }
            let context = persistence.writer
            context.reset()
            context.userInfo.removeObject(forKey: HomeDeletionSaveAuthority.key)
            context.userInfo[PersonalCartPersistencePolicy.authorizedAccountKey] = session.accountBinding
            defer {
                context.userInfo.removeObject(forKey: PersonalCartPersistencePolicy.authorizedAccountKey)
                context.userInfo.removeObject(forKey: HomeDeletionSaveAuthority.key)
            }
            do {
                if save {
                    try commandAuthority?.validate()
                    try additionalAuthority?.validate()
                }
                let repository = PersonalCartRepository(persistence: persistence, context: context, session: session)
                let value = try body(repository)
                guard try sessionProvider.currentSession() == session else { throw PersonalCartError.accountChanged }
                if save && context.hasChanges {
                    try persistence.prepareForSave(context)
                    try commandAuthority?.validate()
                    try additionalAuthority?.validate()
                    let saving = signposter.beginInterval("Cart writer save", id: signpostID)
                    defer { signposter.endInterval("Cart writer save", saving) }
                    try context.save()
                    saved = true
                }
                result = .success(value)
            } catch {
                context.rollback()
                result = .failure(error)
            }
        }
        if saved && persistence.shareAssociationJournal != nil {
            NotificationCenter.default.post(name: PersistenceController.pendingShareAssociation, object: persistence)
        }
        return try result.get()
    }
}
