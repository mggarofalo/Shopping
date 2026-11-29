import CoreData

extension PersonalCartService {
    func resumePending() throws {
        let pending = try pendingIntents(unpublishedOnly: false)
        for id in pending.checkouts { try quarantineUnavailable { try publishCheckout(id: id) } }
        for id in pending.restores { try quarantineUnavailable { try publishRestore(id: id) } }
        try quarantineUnavailable { try republishPresence() }
    }

    /// Starts a coalesced outbox pass after a deferred Checkout or Restore.
    func requestCheckoutPublication() {
        let service = outboxService
        checkoutPublication.request { service.publishUnpublishedReceipts() }
    }

    /// Publishes each checkout and restore whose receipts aren't recorded as written.
    /// Publication is idempotent by receipt key, so a concurrent resumePending() is
    /// harmless. Anything that fails stays in the outbox for resumePending().
    func publishUnpublishedReceipts() {
        guard let pending = try? pendingIntents(unpublishedOnly: true) else { return }
        for id in pending.checkouts { try? publishCheckout(id: id) }
        for id in pending.restores { try? publishRestore(id: id) }
    }

    /// The outbox: checkout and restore intents in a stable order, optionally
    /// without those whose receipts are already recorded as written.
    private func pendingIntents(unpublishedOnly: Bool) throws -> (checkouts: [UUID], restores: [UUID]) {
        try transact(save: false) { repository in
            let published = unpublishedOnly ? try repository.publishedEffects() : nil
            let checkouts = try repository.values(PersonalCheckoutIntent.self, kind: "checkout").keys
                .filter { published?.checkouts.contains($0) != true }
            let restores = try repository.values(PersonalRestoreIntent.self, kind: "restore").keys
                .filter { published?.restores.contains($0) != true }
            return (checkouts.sorted { $0.uuidString < $1.uuidString }, restores.sorted { $0.uuidString < $1.uuidString })
        }
    }

    private func quarantineUnavailable(_ publish: () throws -> Void) throws {
        do { try publish() }
        catch let error as PersonalCartError where error == .permissionDenied || error == .unavailable
            || error == .quarantined || error == .incompleteImport { return }
        catch is PersistencePermissionError { return }
    }

    func publishCheckout(id: UUID) throws {
        try transact { repository in
            guard let intent = try repository.values(PersonalCheckoutIntent.self, kind: "checkout")[id] else {
                throw PersonalCartError.corruptRecord
            }
            guard try repository.homeEffectMayPublish(kind: .checkout, subjectID: id,
                householdID: intent.token.householdID, listID: intent.token.listID) else { throw PersonalCartError.quarantined }
            for capture in intent.token.captures where intent.accepted.contains(capture.entry.needID) {
                let receiptID = PersonalCartCoding.stableID("purchase", id.uuidString, capture.entry.needID.uuidString)
                let receipt = HouseholdPurchaseEvent(id: receiptID, checkoutID: id, shopperID: repository.session.shopperID,
                    householdID: intent.token.householdID, listID: intent.token.listID, capture: capture)
                try repository.publish(receipt, id: receiptID, kind: "purchase", householdID: intent.token.householdID,
                    listID: intent.token.listID, effectKind: .checkout, effectID: id)
            }
        }
        try failurePoint?("afterShared")
        try transact { repository in
            let marker = PersonalCartCoding.stableID("published", id.uuidString)
            try repository.insert(id: marker, kind: "published", command: id, value: id)
        }
        try failurePoint?("afterCompletion")
    }

    func publishRestore(id: UUID) throws {
        try transact { repository in
            guard let restore = try repository.values(PersonalRestoreIntent.self, kind: "restore")[id] else {
                throw PersonalCartError.corruptRecord
            }
            guard let checkout = try repository.values(PersonalCheckoutIntent.self, kind: "checkout")[restore.checkoutID] else {
                throw PersonalCartError.incompleteImport
            }
            guard try repository.homeEffectMayPublish(kind: .restore, subjectID: id,
                householdID: checkout.token.householdID, listID: checkout.token.listID) else { throw PersonalCartError.quarantined }
            let receipts = Set(restore.restoredNeedIDs.map {
                PersonalCartCoding.stableID("purchase", restore.checkoutID.uuidString, $0.uuidString)
            })
            if !receipts.isEmpty {
                let event = HouseholdRetractionEvent(id: id, receiptIDs: receipts)
                try repository.publish(event, id: id, kind: "retraction", householdID: checkout.token.householdID,
                    listID: checkout.token.listID, effectKind: .restore, effectID: id)
            }
        }
        try transact { repository in
            let marker = PersonalCartCoding.stableID("restore-published", id.uuidString)
            try repository.insert(id: marker, kind: "restorePublished", command: id, value: id)
        }
    }

    func republishPresence() throws {
        let needIDs = try transact(save: false) { repository in
            Set(try repository.values(PersonalCartCommandResult.self, kind: "cart").values.compactMap(\.edit).map { $0.snapshot.needID })
        }
        for needID in needIDs {
            try quarantineUnavailable { try republishPresence(needIDs: [needID]) }
        }
    }

    /// Publishes each need on its own, so a failure keeps only that need dirty.
    /// Returns the needs that are settled: published, or held back by home access,
    /// which resumePending() republishes once access is restored.
    @discardableResult
    func republishPresence(each needIDs: Set<UUID>) -> Set<UUID> {
        needIDs.filter { needID in (try? quarantineUnavailable { try republishPresence(needIDs: [needID]) }) != nil }
    }

    /// Publish only the latest causal state of the changed needs. Errors remain
    /// visible to the caller so its coalescer can retain the dirty IDs. The
    /// persisted private commands let full recovery reconstruct this work after
    /// termination, even if that in-memory dirty set has been lost.
    func republishPresence(needIDs: Set<UUID>) throws {
        for needID in needIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
            try transact { repository in
                let results = try repository.values(PersonalCartCommandResult.self, kind: "cart")
                let group = results.values.compactMap(\.edit).filter { $0.snapshot.needID == needID }
                guard let reference = group.sorted(by: { $0.id.uuidString < $1.id.uuidString }).first?.snapshot else { return }
                let entries = try self.entries(householdID: reference.householdID, listID: reference.listID, repository: repository)
                let entry = entries.first { $0.needID == needID }
                let tips = group.filter { candidate in !group.contains { $0.ancestors.contains(candidate.id) } }
                guard let generation = entry?.id ?? tips.max(by: { $0.id.uuidString < $1.id.uuidString })?.snapshot.id else {
                    throw PersonalCartError.corruptRecord
                }
                let evidence = Set(group.map(\.id))
                let checkoutIDs = try repository.values(PersonalCheckoutIntent.self, kind: "checkout").filter {
                    $0.value.accepted.contains(needID)
                }.map(\.key)
                let restoreIDs = try repository.values(PersonalRestoreIntent.self, kind: "restore").filter {
                    $0.value.restoredNeedIDs.contains(needID)
                }.map(\.key)
                let demandEvents = try PersonalCartRepository.sharedValues(HouseholdDemandEvent.self, kind: "demand",
                    householdID: reference.householdID, in: repository.context)
                let demandIDs = demandEvents.values.filter { $0.needID == needID || $0.replaces.contains(needID) }.map(\.id)
                let allEvidence = evidence.union(checkoutIDs).union(restoreIDs).union(demandIDs)
                let publication = PersonalCartPresencePublication(session: repository.session,
                    reference: reference, entry: entry, generation: generation, evidence: allEvidence)
                guard try repository.homeEffectMayPublish(kind: .cartGeneration,
                    subjectID: publication.authorityGeneration, householdID: reference.householdID,
                    listID: reference.listID) else { throw PersonalCartError.quarantined }
                let existing = try PersonalCartRepository.sharedValues(HouseholdPresenceEvent.self,
                    kind: "presence", householdID: reference.householdID, id: publication.event.id,
                    in: repository.context)[publication.event.id]
                let event = try publication.retaining(existing)
                try repository.publish(event, id: event.id, kind: "presence",
                    householdID: reference.householdID, listID: reference.listID,
                    effectKind: .cartGeneration, effectID: publication.authorityGeneration)
            }
        }
    }
}
