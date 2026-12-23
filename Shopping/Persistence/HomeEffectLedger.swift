import Foundation

extension PersonalCartRepository {
    func homeEffectScope(householdID: UUID, listID: UUID) -> HomeEffectScope {
        HomeEffectScope(session: session, householdID: householdID, listID: listID)
    }

    func homeEffectAccess(householdID: UUID, listID: UUID) throws -> HomeEffectAccess {
        let scope = homeEffectScope(householdID: householdID, listID: listID)
        let records = try values(HomeAccessRecord.self, kind: "homeAccess")
        for (id, record) in records {
            try record.validate()
            guard record.id == id, record.scope.accountBinding == session.accountBinding,
                  record.scope.containerIdentifier == session.containerIdentifier,
                  record.scope.environment == session.environment else { throw PersonalCartError.corruptRecord }
        }
        // Effects can import before the lifecycle records they observed. Their
        // embedded dependencies must also close the boundary, even on a replica
        // that has never seen the original block or grant.
        let checkouts = try values(PersonalCheckoutIntent.self, kind: "checkout")
        let restores = try values(PersonalRestoreIntent.self, kind: "restore")
        let edits = try values(PersonalCartCommandResult.self, kind: "cart").values.compactMap(\.edit)
        var required = Set(try homeLeaves().filter { $0.command.origin.scope == scope }.map { $0.command.quarantineID })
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
            isDeleted: isHomeDeleted(householdID: householdID, listID: listID))
    }

    /// Durable ledger facts plus this device's current native verification.
    func homeEffectMayPublish(kind: HomeEffectKind, subjectID: UUID,
                             householdID: UUID, listID: UUID) throws -> Bool {
        if try isHomeDeleted(householdID: householdID, listID: listID) { return false }
        guard try nativePublicationAllowed(householdID: householdID, listID: listID) else { return false }
        return try homeEffectAuthorized(kind: kind, subjectID: subjectID, householdID: householdID, listID: listID)
    }

    /// Whether an effect's household publication is held now, from local facts only:
    /// the durable ledger and the last finished native verification. A command
    /// reports it without waiting for CloudKit; the outbox retries held effects.
    func homeEffectPublicationHeld(kind: HomeEffectKind, subjectID: UUID,
                                   householdID: UUID, listID: UUID) throws -> Bool {
        try !homeEffectAuthorized(kind: kind, subjectID: subjectID, householdID: householdID, listID: listID)
            || !nativePublicationVerified(householdID: householdID, listID: listID)
    }

    /// Durable ledger facts only: deletion, membership loss and restrictions. A
    /// pending native verification never withdraws an effect's authority.
    func homeEffectAuthorized(kind: HomeEffectKind, subjectID: UUID,
                              householdID: UUID, listID: UUID) throws -> Bool {
        if try isHomeDeleted(householdID: householdID, listID: listID) { return false }
        let authority = try homeEffectAuthority(kind: kind, subjectID: subjectID, householdID: householdID, listID: listID)
        return try homeEffectAccess(householdID: householdID, listID: listID).permitsPublication(authority)
    }

    /// Why an effect's publication can never happen, or nil when it still may: the home
    /// was deleted, the effect was saved without access, or a loss of access was recorded
    /// after the effect was saved. None of these clears.
    func homeEffectNeverSent(kind: HomeEffectKind, subjectID: UUID,
                             householdID: UUID, listID: UUID) throws -> HomeEffectNotSentReason? {
        if try isHomeDeleted(householdID: householdID, listID: listID) { return .homeDeleted }
        let authority = try homeEffectAuthority(kind: kind, subjectID: subjectID, householdID: householdID, listID: listID)
        let access = try homeEffectAccess(householdID: householdID, listID: listID)
        if access.savedWithoutAccess(authority) { return .savedWithoutAccess }
        switch access.lossAfter(authority) {
        case nil: return nil
        case .left: return .leftHome
        case .revoked: return .lostAccess
        }
    }

    /// The home membership an effect was saved under.
    private func homeEffectAuthority(kind: HomeEffectKind, subjectID: UUID,
                                     householdID: UUID, listID: UUID) throws -> HomeEffectAuthority {
        let authority: HomeEffectAuthority
        switch kind {
        case .checkout:
            guard let intent = try values(PersonalCheckoutIntent.self, kind: "checkout")[subjectID],
                  intent.token.accountBinding == session.accountBinding,
                  intent.token.householdID == householdID, intent.token.listID == listID else {
                throw PersonalCartError.incompleteImport
            }
            authority = intent.token.homeEffectAuthority ?? .legacy
        case .restore:
            guard let restore = try values(PersonalRestoreIntent.self, kind: "restore")[subjectID],
                  let checkout = try values(PersonalCheckoutIntent.self, kind: "checkout")[restore.checkoutID],
                  checkout.token.accountBinding == session.accountBinding,
                  checkout.token.householdID == householdID, checkout.token.listID == listID else {
                throw PersonalCartError.incompleteImport
            }
            if let scope = restore.homeEffectScope,
               scope != homeEffectScope(householdID: householdID, listID: listID) { throw PersonalCartError.corruptRecord }
            authority = restore.homeEffectAuthority ?? checkout.token.homeEffectAuthority ?? .legacy
        case .cartGeneration:
            let tokens = try values(PersonalCartCommandResult.self, kind: "cart").values.compactMap(\.edit)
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

/// Whether each of a shopper's own checkouts counts, for one read of one home. A list's
/// deletion, native verification and ledger access are decided when its first checkout
/// asks and kept for the rest of the read, so the cost does not grow with the checkouts.
struct OwnCheckoutAuthorization {
    enum Rule {
        /// The durable ledger plus this device's current native verification.
        case mayPublish
        /// The durable ledger only.
        case authorized
    }

    let repository: PersonalCartRepository
    let householdID: UUID
    let rule: Rule
    private var deleted: [UUID: Bool] = [:]
    private var nativelyAllowed: [UUID: Bool] = [:]
    private var access: [UUID: HomeEffectAccess] = [:]

    init(repository: PersonalCartRepository, householdID: UUID, rule: Rule) {
        self.repository = repository
        self.householdID = householdID
        self.rule = rule
    }

    /// The same answer, and the same error, as `homeEffectMayPublish` or `homeEffectAuthorized`
    /// for this checkout of `householdID`: deleted first, then native, then the ledger.
    mutating func counts(_ intent: PersonalCheckoutIntent) throws -> Bool {
        let listID = intent.token.listID
        if try isDeleted(listID) { return false }
        if rule == .mayPublish, try !isNativelyAllowed(listID) { return false }
        guard intent.token.accountBinding == repository.session.accountBinding else {
            throw PersonalCartError.incompleteImport
        }
        return try access(listID).permitsPublication(intent.token.homeEffectAuthority ?? .legacy)
    }

    private mutating func isDeleted(_ listID: UUID) throws -> Bool {
        if let known = deleted[listID] { return known }
        let value = try repository.isHomeDeleted(householdID: householdID, listID: listID)
        deleted[listID] = value
        return value
    }

    /// Asked once per list per read. Native verification finishes on another thread
    /// (`HomeNativeAccessGate`), so asking per checkout, as the code once did, let two
    /// checkouts of one list disagree within a single read. Keep the one answer.
    private mutating func isNativelyAllowed(_ listID: UUID) throws -> Bool {
        if let known = nativelyAllowed[listID] { return known }
        let value = try repository.nativePublicationAllowed(householdID: householdID, listID: listID)
        nativelyAllowed[listID] = value
        return value
    }

    private mutating func access(_ listID: UUID) throws -> HomeEffectAccess {
        if let known = access[listID] { return known }
        let value = try repository.homeEffectAccess(householdID: householdID, listID: listID)
        access[listID] = value
        return value
    }
}

/// The only writer of `homeAccess` rows. The guard for each transition is chosen by
/// the row's action and runs in the caller's transaction, so no caller can append a
/// grant or writable resolution against a stale boundary.
extension PersonalCartRepository {
    /// - `blocked`: unconditional. Loss evidence is never refused by a stale or partial ledger.
    /// - `readOnly`: unconditional. Retrying the same observation is idempotent; each newer
    ///   observation advances the boundary so an older writable response cannot clear it.
    /// - `joined`: the caller must first verify accepted membership for this exact share.
    /// - `writable`: appends nothing when no restriction is unresolved.
    func appendHomeAccess(_ record: HomeAccessRecord) throws {
        let scope = record.scope
        switch record.action {
        case .blocked, .readOnly:
            break
        case .joined(let observed):
            try homeEffectAccess(householdID: scope.householdID, listID: scope.listID)
                .requireGrant(share: record.share, observedBlockIDs: observed)
        case .writable(let observed):
            guard try homeEffectAccess(householdID: scope.householdID, listID: scope.listID)
                .requiresWritableResolution(observedRestrictionIDs: observed) else { return }
        }
        try record.validate()
        try insert(id: record.id, kind: "homeAccess", command: record, value: record)
    }
}

extension PersonalCartService {
    func homeEffectBoundary(householdID: UUID, listID: UUID) throws -> Set<UUID> {
        try transact(save: false) { try $0.homeEffectAccess(householdID: householdID, listID: listID).blockIDs }
    }

    /// Call only for a confirmed leave or a typed observation of actual access loss.
    /// Network/account errors and locally missing share metadata are not revocation.
    func blockHomeEffects(householdID: UUID, listID: UUID, share: HomeEffectShare,
                          reason: HomeAccessRecord.Loss, operationID: UUID) throws {
        try transact { repository in
            try repository.appendHomeAccess(HomeAccessRecord(id: operationID,
                scope: repository.homeEffectScope(householdID: householdID, listID: listID),
                share: share, action: .blocked(reason)))
        }
    }

    /// The caller must first verify accepted membership for this exact share. The
    /// captured boundary is checked again atomically so an intervening loss wins.
    func grantHomeEffects(householdID: UUID, listID: UUID, share: HomeEffectShare,
                          observedBlockIDs: Set<UUID>, operationID: UUID) throws {
        try transact { repository in
            try repository.appendHomeAccess(HomeAccessRecord(id: operationID,
                scope: repository.homeEffectScope(householdID: householdID, listID: listID),
                share: share, action: .joined(observedBlockIDs: observedBlockIDs)))
        }
    }
}
