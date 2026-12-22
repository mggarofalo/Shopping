import CoreData
import os

/// An outbox step that failed for a reason other than home access, so its
/// work stays in the durable outbox. Each step is isolated (SHOPPING-297):
/// one failure never stops later checkouts, restores or presence.
struct PersonalOutboxFailure {
    enum Step: String { case scan, checkout, restore, presence }
    let step: Step
    /// The checkout, restore or need; nil when the outbox could not be read.
    let subjectID: UUID?
    let error: any Error

    /// Whether an error holds a publish step for home access rather than failing it:
    /// the step has written nothing, reports nothing, and is retried by a later replay.
    static func isHeld(_ error: any Error) -> Bool {
        if error is PersistencePermissionError { return true }
        guard let error = error as? PersonalCartError else { return false }
        return error == .permissionDenied || error == .unavailable || error == .quarantined || error == .incompleteImport
    }
}

extension PersonalCartService {
    /// Retries the whole outbox: every checkout, restore and cart presence.
    /// Each step runs even when an earlier one fails; the first failure is
    /// thrown afterwards so the caller can report that work is still waiting.
    func resumePending() throws {
        if let failure = replayOutbox().first {
            throw failure.error
        }
    }

    /// One full pass over the outbox, returning every step that stays pending.
    @discardableResult
    func replayOutbox() -> [PersonalOutboxFailure] {
        drainOutbox(receipts: .all, presence: true)
    }

    /// Starts a coalesced outbox pass after a deferred Checkout or Restore.
    func requestCheckoutPublication() {
        let service = outboxService
        checkoutPublication.request { _ = service.publishUnpublishedReceipts() }
    }

    /// Publishes each checkout and restore whose receipts aren't recorded as written.
    /// Publication is idempotent by receipt key, so a concurrent resumePending() is
    /// harmless. Anything that fails stays in the outbox for resumePending(), is
    /// logged, and is returned.
    @discardableResult
    func publishUnpublishedReceipts() -> [PersonalOutboxFailure] {
        drainOutbox(receipts: .unpublished, presence: false)
    }

    private static let outboxLog = Logger(subsystem: "com.mggarofalo.shopping", category: "CheckoutOutbox")

    private enum PendingReceipts { case all, unpublished }

    private func drainOutbox(receipts: PendingReceipts?, presence: Bool) -> [PersonalOutboxFailure] {
        var failures: [PersonalOutboxFailure] = []
        // Only a publish step may be held for home access; a failed scan always
        // reports, since the pass then never reached the work it should retry.
        func attempt(_ step: PersonalOutboxFailure.Step, _ subjectID: UUID?, _ work: () throws -> Void) {
            do { if step == .scan { try work() } else { try quarantineUnavailable(work) } } catch {
                let failure = PersonalOutboxFailure(step: step, subjectID: subjectID, error: error)
                Self.outboxLog.error("""
                    Outbox \(step.rawValue, privacy: .public) \(subjectID?.uuidString ?? "-", privacy: .public) \
                    stays pending: \(String(reflecting: error), privacy: .public)
                    """)
                failures.append(failure)
            }
        }
        // A full replay skips what it can prove is already written. The quick pass
        // after a command has only the unpublished intents, so it plans nothing.
        let isReplay = receipts == .all && presence
        var subjects = 0, published = 0
        let replay = isReplay ? Self.signposter.beginInterval("Outbox replay") : nil
        defer {
            if let replay {
                Self.signposter.endInterval("Outbox replay", replay, "subjects=\(subjects) published=\(published)")
            }
        }
        func publish(_ step: PersonalOutboxFailure.Step, _ ids: [UUID], except settled: Set<UUID>,
                     _ work: (UUID) throws -> Void) {
            subjects += ids.count
            for id in ids where !settled.contains(id) {
                published += 1
                attempt(step, id) { try work(id) }
            }
        }
        var pending: (checkouts: [UUID], restores: [UUID]) = ([], [])
        if let receipts {
            attempt(.scan, nil) { pending = try pendingIntents(unpublishedOnly: receipts == .unpublished) }
        }
        let intents = isReplay ? settledIntents() : PersonalOutboxPlan.SettledIntents()
        publish(.checkout, pending.checkouts, except: intents.checkouts) { try publishCheckout(id: $0) }
        publish(.restore, pending.restores, except: intents.restores) { try publishRestore(id: $0) }
        guard presence else { return failures }
        var needIDs: [UUID] = []
        attempt(.scan, nil) { needIDs = try presenceNeedIDs() }
        // Planned after the receipts above, so presence sees what they wrote, as it always has.
        publish(.presence, needIDs, except: isReplay ? settledPresence() : []) { try republishPresence(needIDs: [$0]) }
        return failures
    }

    /// The plan's transactions save nothing, yet run as saving ones: a publish step
    /// fails when its command authority has retired, so the plan must fail then too
    /// and leave every subject to that step. A plan that fails settles nothing.
    private func settledIntents() -> PersonalOutboxPlan.SettledIntents {
        // An injected failure between a checkout's two writes must still be reached.
        guard failurePoint == nil else { return PersonalOutboxPlan.SettledIntents() }
        return (try? transact { try PersonalOutboxPlan.settledIntents(in: $0) }) ?? PersonalOutboxPlan.SettledIntents()
    }

    private func settledPresence() -> Set<UUID> {
        (try? transact { repository in
            try PersonalOutboxPlan.settledPresence(in: repository) {
                try self.entries(householdID: $0, listID: $1, repository: repository)
            }
        }) ?? []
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
        do { try publish() } catch let error where PersonalOutboxFailure.isHeld(error) { return }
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
            // An undo that restored nothing writes nothing to the home, so it needs no permission (SHOPPING-365).
            guard !restore.restoredNeedIDs.isEmpty else { return }
            guard try repository.homeEffectMayPublish(kind: .restore, subjectID: id,
                householdID: checkout.token.householdID, listID: checkout.token.listID) else { throw PersonalCartError.quarantined }
            let receipts = Set(restore.restoredNeedIDs.map {
                PersonalCartCoding.stableID("purchase", restore.checkoutID.uuidString, $0.uuidString)
            })
            let event = HouseholdRetractionEvent(id: id, receiptIDs: receipts)
            try repository.publish(event, id: id, kind: "retraction", householdID: checkout.token.householdID,
                listID: checkout.token.listID, effectKind: .restore, effectID: id)
        }
        try transact { repository in
            let marker = PersonalCartCoding.stableID("restore-published", id.uuidString)
            try repository.insert(id: marker, kind: "restorePublished", command: id, value: id)
        }
    }

    /// Every need with a recorded cart edit, in a stable order.
    private func presenceNeedIDs() throws -> [UUID] {
        try transact(save: false) { repository in
            Set(try repository.values(PersonalCartCommandResult.self, kind: "cart").values.compactMap(\.edit)
                .map { $0.snapshot.needID }).sorted { $0.uuidString < $1.uuidString }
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
