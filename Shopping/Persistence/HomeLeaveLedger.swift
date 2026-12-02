import Foundation

extension PersonalCartRepository {
    func homeLeaves() throws -> [HomeLeaveStatus] {
        var commands = try values(HomeLeaveCommand.self, kind: "homeLeave")
        let checkpoints = try values(HomeLeaveCheckpoint.self, kind: "homeLeaveCheckpoint")
        for (id, checkpoint) in checkpoints {
            guard id == checkpoint.id, checkpoint.stage.isCheckpoint else { throw PersonalCartError.corruptRecord }
            let command = checkpoint.command
            if let existing = commands[command.id], existing != command { throw PersonalCartError.corruptRecord }
            commands[command.id] = command
        }
        for (id, command) in commands {
            try command.validate()
            let scope = command.origin.scope
            guard id == command.id, scope.accountBinding == session.accountBinding,
                  scope.containerIdentifier == session.containerIdentifier,
                  scope.environment == session.environment else { throw PersonalCartError.corruptRecord }
        }
        return commands.values.map { command in
            HomeLeaveStatus(command: command, stage: StagedHomeOperation(checkpoints: StagedHomeOperation.allCases.filter {
                $0.isCheckpoint && checkpoints[HomeLeaveCheckpoint(command: command, stage: $0).id] != nil
            }))
        }.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    fileprivate func retainHomeLeave(_ command: HomeLeaveCommand) throws {
        guard command.origin.scope == homeEffectScope(householdID: command.origin.scope.householdID,
            listID: command.origin.scope.listID) else { throw PersonalCartError.accountChanged }
        try insert(id: command.id, kind: "homeLeave", command: command, value: command)
        try appendHomeAccess(command.quarantine)
    }

    /// retained → submitted. Returns false, writing nothing, unless the exact
    /// retained command is still only retained and no grant covers its quarantine.
    fileprivate func beginHomeLeaveSubmission(_ command: HomeLeaveCommand, identity: HomeNativeAccessIdentity,
        storeURL: URL) throws -> Bool {
        guard command.matchesNativeOrigin(identity, storeURL: storeURL),
              let retained = try homeLeaves().first(where: { $0.id == command.id }),
              retained.command == command, (try? retained.stage.advance(to: .submitted)) == true,
              try values(HomeAccessRecord.self, kind: "homeAccess")[command.quarantineID] == command.quarantine else {
            return false
        }
        let records = try values(HomeAccessRecord.self, kind: "homeAccess").values
        for record in records { try record.validate() }
        // Leaving must not wait for unrelated private effects or their causal
        // dependencies to finish importing. Any covering grant still wins.
        guard !records.contains(where: {
            guard $0.scope == identity.scope else { return false }
            if case .joined(let ids) = $0.action { return ids.contains(command.quarantineID) }
            return false
        }) else { return false }
        let checkpoint = HomeLeaveCheckpoint(command: command, stage: .submitted)
        try insert(id: checkpoint.id, kind: "homeLeaveCheckpoint", command: checkpoint, value: checkpoint)
        return true
    }

    /// The submission marker alone is not a permanent destructive capability.
    /// Recheck just before invoking native purge: a covering grant may have
    /// arrived while the adapter was awaiting other validation work.
    func requireCurrentHomeLeaveSubmission(_ command: HomeLeaveCommand) throws {
        guard let retained = try homeLeaves().first(where: { $0.id == command.id }),
              retained.command == command, retained.stage == .submitted else {
            throw PersonalCartError.scopeChanged
        }
        let records = try values(HomeAccessRecord.self, kind: "homeAccess")
        guard records[command.quarantineID] == command.quarantine else { throw PersonalCartError.incompleteImport }
        for (id, record) in records {
            try record.validate()
            guard record.id == id else { throw PersonalCartError.corruptRecord }
            if record.scope == command.origin.scope,
               case .joined(let observed) = record.action,
               observed.contains(command.quarantineID) { throw PersonalCartError.scopeChanged }
        }
    }

    func homeLeaveEvidence(scope: HomeEffectScope) throws -> HomeLeaveEvidence {
        guard scope == homeEffectScope(householdID: scope.householdID, listID: scope.listID) else {
            throw PersonalCartError.accountChanged
        }
        let checkouts = try values(PersonalCheckoutIntent.self, kind: "checkout")
        let published = Set(try values(UUID.self, kind: "published").values)
        let restores = try values(PersonalRestoreIntent.self, kind: "restore")
        let restored = Set(try values(UUID.self, kind: "restorePublished").values)
        let ownCheckouts = checkouts.filter {
            $0.value.token.householdID == scope.householdID && $0.value.token.listID == scope.listID
        }
        var ownRestores: Set<UUID> = []
        var unresolvedRestores: Set<UUID> = []
        for (id, restore) in restores where !restored.contains(id) {
            if let declared = restore.homeEffectScope {
                guard declared == scope else { continue }
                if let checkout = checkouts[restore.checkoutID],
                   checkout.token.householdID != scope.householdID || checkout.token.listID != scope.listID {
                    throw PersonalCartError.corruptRecord
                }
                ownRestores.insert(id)
            } else if ownCheckouts[restore.checkoutID] != nil {
                ownRestores.insert(id)
            } else if checkouts[restore.checkoutID] == nil {
                // Legacy restore imports may precede their checkout and have no
                // declared home. Retain that uncertainty without waiting for a peer.
                unresolvedRestores.insert(id)
            }
        }
        let generations = try values(PersonalCartCommandResult.self, kind: "cart").values.compactMap(\.edit)
            .filter { $0.snapshot.householdID == scope.householdID && $0.snapshot.listID == scope.listID }
            .map { $0.snapshot.token.generation }
        return HomeLeaveEvidence(checkoutIDs: Set(ownCheckouts.keys).subtracting(published),
            restoreIDs: ownRestores, unresolvedRestoreIDs: unresolvedRestores, cartGenerations: Set(generations))
    }
}

extension PersonalCartService {
    func captureHomeLeaveEvidence(scope: HomeEffectScope) throws -> HomeLeaveEvidence {
        try transact(save: false) { try $0.homeLeaveEvidence(scope: scope) }
    }

    /// Called only after explicit confirmation and fresh native participant checks.
    /// Authorization and the block commit together, before any destructive API.
    /// Production submits through `retainAndBeginHomeLeaveSubmission`; this alone
    /// leaves the operation `retained`, the state a pre-SHOPPING-304 crash could leave.
    func retainHomeLeave(_ command: HomeLeaveCommand) throws {
        try command.validate()
        try transact { try $0.retainHomeLeave(command) }
    }

    /// Confirmation, quarantine and submission authorization commit in one
    /// transaction, so no interruption can leave a new leave retained but
    /// unsubmitted. Replaying it for an already retained command (a legacy
    /// record or an explicit "Finish leaving") advances it the same way.
    func retainAndBeginHomeLeaveSubmission(_ command: HomeLeaveCommand) throws -> Bool {
        try command.validate()
        return try transact { repository in
            try repository.retainHomeLeave(command)
            try failurePoint?("afterHomeLeaveRetain")
            return try repository.beginHomeLeaveSubmission(command, identity: command.origin, storeURL: command.storeURL)
        }
    }

    func retainedHomeLeaves() throws -> [HomeLeaveStatus] {
        try transact(save: false) { try $0.homeLeaves() }
    }

    /// submitted → completed, called only after the adapter verifies the exact
    /// operation's postcondition. Completing an unsubmitted leave is rejected.
    /// Completion does not grant access or erase the original quarantine.
    func completeHomeLeave(_ command: HomeLeaveCommand) throws {
        try transact { repository in
            guard let retained = try repository.homeLeaves().first(where: { $0.id == command.id }),
                  retained.command == command,
                  try repository.values(HomeAccessRecord.self, kind: "homeAccess")[command.quarantineID] == command.quarantine else {
                throw PersonalCartError.incompleteImport
            }
            guard try retained.stage.advance(to: .completed) else { return }
            let checkpoint = HomeLeaveCheckpoint(command: command, stage: .completed)
            try repository.insert(id: checkpoint.id, kind: "homeLeaveCheckpoint", command: checkpoint, value: checkpoint)
        }
    }

    /// The single transition that authorizes native submission. A submitted but
    /// uncertain operation is reconciliation-only, never an automatic purge retry.
    /// A later grant also retires the authorization even before completion imports.
    func beginHomeLeaveSubmission(_ command: HomeLeaveCommand, identity: HomeNativeAccessIdentity, storeURL: URL) throws -> Bool {
        try transact { try $0.beginHomeLeaveSubmission(command, identity: identity, storeURL: storeURL) }
    }
}
