import CoreData

/// Proves which outbox subjects a full replay has nothing left to do for
/// (SHOPPING-542). A replay is idempotent, so a subject may be skipped exactly
/// when publishing it again would write nothing and report nothing. Each proof
/// reads the logs once for all subjects, where publishing reads them once per
/// subject.
///
/// A subject is settled in two cases. Either every record its publish step would
/// write already exists with an equal payload, and every read that step makes on
/// the way succeeds. Or the step would stop at its home access check, before its
/// first write: access is refused, or the check fails with an error the outbox
/// holds a step for (`PersonalOutboxFailure.isHeld`). Such a subject is settled for
/// this pass only; the next replay asks again. Any other doubt, and any other
/// error, leaves the subject to the publish step itself, which stays the only
/// code that writes or reports.
enum PersonalOutboxPlan {
    struct SettledIntents {
        var checkouts: Set<UUID> = []
        var restores: Set<UUID> = []
    }

    /// Checkouts and restores whose receipts and completion marker are all written,
    /// or whose publish step home access holds for this pass.
    static func settledIntents(in repository: PersonalCartRepository) throws -> SettledIntents {
        let gate = HomeGate(repository: repository)
        let checkouts = try gate.checkouts.get(), restores = try gate.restores.get()
        let markers = Dictionary(grouping: try repository.privateRecords(), by: \.id)
        var shared = SharedRows(context: repository.context)
        // Mirrors PersonalCartRepository.insert's replay of an existing operation.
        func isMarked(_ subjectID: UUID, marker: UUID, kind: String) throws -> Bool {
            guard let rows = markers[marker] else { return false }
            return try rows.allSatisfy {
                try $0.kind == kind && PersonalCartCoding.equivalent(subjectID, $0.command)
                    && PersonalCartCoding.equivalent(subjectID, $0.payload)
            }
        }
        var settled = SettledIntents()
        for (id, intent) in checkouts {
            let householdID = intent.token.householdID, listID = intent.token.listID
            let isSettled = try? {
                if try gate.holdsPublication(kind: .checkout, subjectID: id, householdID: householdID, listID: listID) {
                    return true
                }
                for capture in intent.token.captures where intent.accepted.contains(capture.entry.needID) {
                    let receiptID = PersonalCartCoding.stableID("purchase", id.uuidString, capture.entry.needID.uuidString)
                    let receipt = HouseholdPurchaseEvent(id: receiptID, checkoutID: id,
                        shopperID: repository.session.shopperID, householdID: householdID, listID: listID, capture: capture)
                    guard try shared.holds(receipt, id: receiptID, kind: "purchase", householdID: householdID) else { return false }
                }
                return try isMarked(id, marker: PersonalCartCoding.stableID("published", id.uuidString), kind: "published")
            }()
            if isSettled == true { settled.checkouts.insert(id) }
        }
        for (id, restore) in restores {
            let isSettled = try? {
                // The publish step holds a restore until its checkout has arrived.
                guard let checkout = checkouts[restore.checkoutID] else { return true }
                if !restore.restoredNeedIDs.isEmpty {
                    let householdID = checkout.token.householdID
                    if try gate.holdsPublication(kind: .restore, subjectID: id, householdID: householdID,
                                                 listID: checkout.token.listID) { return true }
                    let receipts = Set(restore.restoredNeedIDs.map {
                        PersonalCartCoding.stableID("purchase", restore.checkoutID.uuidString, $0.uuidString)
                    })
                    guard try shared.holds(HouseholdRetractionEvent(id: id, receiptIDs: receipts), id: id,
                        kind: "retraction", householdID: householdID) else { return false }
                }
                return try isMarked(id, marker: PersonalCartCoding.stableID("restore-published", id.uuidString),
                    kind: "restorePublished")
            }()
            if isSettled == true { settled.restores.insert(id) }
        }
        return settled
    }

    /// Needs whose presence event, as `republishPresence` would write it now, is
    /// already written, or is held by home access for this pass. `entries` reads a
    /// home's cart once for all of its needs.
    static func settledPresence(in repository: PersonalCartRepository,
        entries: (_ householdID: UUID, _ listID: UUID) throws -> [PersonalCartEntrySnapshot]) throws -> Set<UUID> {
        let gate = HomeGate(repository: repository)
        let checkouts = try gate.checkouts.get(), restores = try gate.restores.get()
        let groups = Dictionary(grouping: try gate.edits.get(), by: \.snapshot.needID)
        var checkoutIDs: [UUID: Set<UUID>] = [:], restoreIDs: [UUID: Set<UUID>] = [:]
        for (id, intent) in checkouts { for needID in intent.accepted { checkoutIDs[needID, default: []].insert(id) } }
        for (id, restore) in restores { for needID in restore.restoredNeedIDs { restoreIDs[needID, default: []].insert(id) } }
        var carts = Memo<HomeEffectScope, [UUID: PersonalCartEntrySnapshot]>()
        var demand = Memo<UUID, [UUID: Set<UUID>]>()
        var shared = SharedRows(context: repository.context)
        var settled: Set<UUID> = []
        for (needID, group) in groups {
            let isSettled = try? {
                guard let reference = group.min(by: { $0.id.uuidString < $1.id.uuidString })?.snapshot else { return false }
                let householdID = reference.householdID, listID = reference.listID
                let scope = repository.homeEffectScope(householdID: householdID, listID: listID)
                let entry = try carts.value(for: scope) {
                    // The first entry for a need wins, as `first(where:)` does when publishing.
                    Dictionary(try entries(householdID, listID).map { ($0.needID, $0) }) { first, _ in first }
                }[needID]
                let tips = group.filter { candidate in !group.contains { $0.ancestors.contains(candidate.id) } }
                guard let generation = entry?.id ?? tips.max(by: { $0.id.uuidString < $1.id.uuidString })?.snapshot.id else {
                    return false
                }
                let demandIDs = try demand.value(for: householdID) {
                    let events = try PersonalCartRepository.sharedValues(HouseholdDemandEvent.self, kind: "demand",
                        householdID: householdID, in: repository.context)
                    return events.values.reduce(into: [UUID: Set<UUID>]()) { ids, event in
                        ids[event.needID, default: []].insert(event.id)
                        for replaced in event.replaces { ids[replaced, default: []].insert(event.id) }
                    }
                }[needID] ?? []
                let evidence = Set(group.map(\.id)).union(checkoutIDs[needID] ?? []).union(restoreIDs[needID] ?? [])
                    .union(demandIDs)
                let publication = PersonalCartPresencePublication(session: repository.session,
                    reference: reference, entry: entry, generation: generation, evidence: evidence)
                // Asked here, after every read above, as the publish step asks.
                if try gate.holdsPublication(kind: .cartGeneration, subjectID: publication.authorityGeneration,
                                             householdID: householdID, listID: listID) { return true }
                let existing = try shared.value(HouseholdPresenceEvent.self, id: publication.event.id, kind: "presence",
                    householdID: householdID)
                let event = try publication.retaining(existing)
                return try shared.holds(event, id: event.id, kind: "presence", householdID: householdID)
            }()
            if isSettled == true { settled.insert(needID) }
        }
        return settled
    }

    /// `homeEffectMayPublish` for many subjects in one transaction: the same answer
    /// and the same error in the same order (deleted, then native, then ledger),
    /// with each log decoded once and each home's facts computed once.
    final class HomeGate {
        private let repository: PersonalCartRepository
        private(set) lazy var checkouts = Result { try repository.values(PersonalCheckoutIntent.self, kind: "checkout") }
        private(set) lazy var restores = Result { try repository.values(PersonalRestoreIntent.self, kind: "restore") }
        private(set) lazy var edits = Result {
            try repository.values(PersonalCartCommandResult.self, kind: "cart").values.compactMap(\.edit)
        }
        private lazy var tokens = edits.map { Dictionary(grouping: $0.map(\.snapshot.token), by: \.generation) }
        private var deleted = Memo<HomeEffectScope, Bool>()
        private var native = Memo<HomeEffectScope, Bool>()
        private var access = Memo<HomeEffectScope, HomeEffectAccess>()

        init(repository: PersonalCartRepository) { self.repository = repository }

        func mayPublish(kind: HomeEffectKind, subjectID: UUID, householdID: UUID, listID: UUID) throws -> Bool {
            let repository = repository
            let scope = repository.homeEffectScope(householdID: householdID, listID: listID)
            if try deleted.value(for: scope, { try repository.isHomeDeleted(householdID: householdID, listID: listID) }) {
                return false
            }
            guard try native.value(for: scope, {
                try repository.nativePublicationAllowed(householdID: householdID, listID: listID)
            }) else { return false }
            let authority = try authority(kind: kind, subjectID: subjectID, scope: scope)
            return try access.value(for: scope) {
                try repository.homeEffectAccess(householdID: householdID, listID: listID)
            }.permitsPublication(authority)
        }

        /// Whether the publish step would stop at this check, before any write, and
        /// report nothing: the home refuses publication now, or the check fails with
        /// an error the outbox holds the step for. Any other error is thrown.
        func holdsPublication(kind: HomeEffectKind, subjectID: UUID, householdID: UUID, listID: UUID) throws -> Bool {
            do {
                return try !mayPublish(kind: kind, subjectID: subjectID, householdID: householdID, listID: listID)
            } catch let error where PersonalOutboxFailure.isHeld(error) {
                return true
            }
        }

        /// The home membership an effect was saved under: the rule of
        /// `PersonalCartRepository.homeEffectAuthority`, over the decoded logs.
        private func authority(kind: HomeEffectKind, subjectID: UUID, scope: HomeEffectScope) throws -> HomeEffectAuthority {
            func isInScope(_ token: PersonalCheckoutToken) -> Bool {
                token.accountBinding == scope.accountBinding && token.householdID == scope.householdID
                    && token.listID == scope.listID
            }
            switch kind {
            case .checkout:
                guard let intent = try checkouts.get()[subjectID], isInScope(intent.token) else {
                    throw PersonalCartError.incompleteImport
                }
                return intent.token.homeEffectAuthority ?? .legacy
            case .restore:
                guard let restore = try restores.get()[subjectID],
                      let checkout = try checkouts.get()[restore.checkoutID], isInScope(checkout.token) else {
                    throw PersonalCartError.incompleteImport
                }
                if let declared = restore.homeEffectScope, declared != scope { throw PersonalCartError.corruptRecord }
                return restore.homeEffectAuthority ?? checkout.token.homeEffectAuthority ?? .legacy
            case .cartGeneration:
                guard let tokens = try tokens.get()[subjectID], let first = tokens.first else {
                    throw PersonalCartError.incompleteImport
                }
                let original = first.homeEffectAuthority ?? .legacy
                guard tokens.allSatisfy({ $0.accountBinding == scope.accountBinding && $0.householdID == scope.householdID
                    && $0.listID == scope.listID && ($0.homeEffectAuthority ?? .legacy).grantID == original.grantID }) else {
                    throw PersonalCartError.corruptRecord
                }
                return HomeEffectAuthority(observedBlockIDs: tokens.reduce(into: Set<UUID>()) {
                    $0.formUnion(($1.homeEffectAuthority ?? .legacy).observedBlockIDs)
                }, grantID: original.grantID, observedRestrictionIDs: tokens.reduce(into: Set<UUID>()) {
                    $0.formUnion(($1.homeEffectAuthority ?? .legacy).observedRestrictionIDs)
                })
            }
        }
    }

    /// A home's household records by ID, fetched once per home.
    private struct SharedRows {
        let context: NSManagedObjectContext
        private var homes = Memo<UUID, [UUID: [HouseholdCartRecord]]>()

        init(context: NSManagedObjectContext) { self.context = context }

        private mutating func rows(id: UUID, householdID: UUID) throws -> [HouseholdCartRecord] {
            let context = context
            return try homes.value(for: householdID) {
                let request = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
                request.predicate = NSPredicate(format: "household.id == %@", householdID as CVarArg)
                return Dictionary(grouping: try context.cartFetch(request), by: \.id)
            }[id] ?? []
        }

        /// Whether `PersonalCartRepository.publish` would find the record already written.
        mutating func holds<T: Codable & Equatable>(_ value: T, id: UUID, kind: String, householdID: UUID) throws -> Bool {
            let rows = try rows(id: id, householdID: householdID)
            return try !rows.isEmpty && rows.allSatisfy { try $0.kind == kind && PersonalCartCoding.equivalent(value, $0.payload) }
        }

        /// What `PersonalCartRepository.sharedValues` reads for one ID.
        mutating func value<T: Codable & Equatable>(_ type: T.Type, id: UUID, kind: String, householdID: UUID) throws -> T? {
            var result: T?
            for row in try rows(id: id, householdID: householdID) where row.kind == kind {
                let value = try PersonalCartCoding.decode(type, row.payload)
                if let result, result != value { throw PersonalCartError.corruptRecord }
                result = value
            }
            return result
        }
    }

    /// A value computed once per key, with its error remembered as well.
    private struct Memo<Key: Hashable, Value> {
        private var results: [Key: Result<Value, any Error>] = [:]

        mutating func value(for key: Key, _ compute: () throws -> Value) throws -> Value {
            if let result = results[key] { return try result.get() }
            let result = Result { try compute() }
            results[key] = result
            return try result.get()
        }
    }
}
