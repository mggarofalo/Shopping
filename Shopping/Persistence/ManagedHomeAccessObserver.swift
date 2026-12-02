import CloudKit
import CoreData
import Foundation

/// Refreshes account-wide participant access, independently of the selected screen.
/// Only known managed CKShare records are read; domain data stays in Core Data.
final class ManagedHomeAccessObserver: HomeInvitationAccessPreflighting, @unchecked Sendable {
    struct Observation: Sendable {
        let id = UUID()
        let access: HomeNativeAccessGate.Access
        let changeTag: String?
    }
    private struct Pending: Sendable {
        let request: HomeNativeAccessGate.Request
        let restrictionIDs: Set<UUID>
    }
    /// Durable lost access, distinct from an unverifiable or absent share.
    enum Failure: Error, Equatable, LocalizedError {
        case accessLost
        var errorDescription: String? { "You no longer have access to this shared home." }
    }
    struct ObservedShare {
        let observation: Observation
        let share: CKShare?
    }
    private struct RetainedHome {
        let scope: HomeEffectScope
        let storeIdentifier: String
        let identity: HomeNativeAccessIdentity?
    }
    private let cart: PersonalCartService
    private let persistence: PersistenceController

    init(cart: PersonalCartService, persistence: PersistenceController) {
        self.cart = cart
        self.persistence = persistence
    }

    /// A failure withholds publication, without inventing a durable loss event.
    func refresh() async -> String? {
        guard persistence.configuration.isManaged else { return nil }
        persistence.homeNativeAccess.invalidateVerification()
        do {
            let pending = try await BlockingWriterWork.run(qos: .utility) { try self.capture() }
            var firstFailure: String?
            for item in pending {
                do {
                    let (observation, _) = try await fetch(item.request.identity)
                    try await BlockingWriterWork.run(qos: .utility) { try self.apply(observation, to: item) }
                } catch {
                    if persistence.homeNativeAccess.isCurrent(item.request), firstFailure == nil {
                        firstFailure = error.localizedDescription
                    }
                }
            }
            return firstFailure
        } catch { return error.localizedDescription }
    }

    /// The members screen uses the same observation path as background replay.
    func verifiedShare(_ identity: HomeNativeAccessIdentity) async throws -> CKShare {
        try Self.verifiedShare(from: try await observeShare(identity))
    }

    /// A durable loss is lost access, distinct from an unverifiable or absent share.
    static func verifiedShare(from result: ObservedShare) throws -> CKShare {
        guard result.observation.access != .lost else { throw Failure.accessLost }
        guard let share = result.share else { throw PersonalCartError.unavailable }
        return share
    }

    /// A typed loss is a successful durable observation, not a transport failure.
    func observeShare(_ identity: HomeNativeAccessIdentity) async throws -> ObservedShare {
        let pending = try await BlockingWriterWork.run(qos: .utility) {
            try self.cart.transact(save: false) { repository in
                try self.validateEnvironment(identity)
                let home = try repository.household(identity.scope.householdID)
                guard try repository.nativeAccessIdentity(for: home) == identity else { throw PersonalCartError.scopeChanged }
                let access = try repository.homeEffectAccess(householdID: identity.scope.householdID, listID: identity.scope.listID)
                return Pending(request: self.persistence.homeNativeAccess.begin(identity), restrictionIDs: access.restrictionIDs)
            }
        }
        let (observation, share) = try await fetch(identity)
        try await BlockingWriterWork.run(qos: .utility) { try self.apply(observation, to: pending) }
        return ObservedShare(observation: observation, share: share)
    }

    func validateJoin(share: HomeEffectShare, session: ShopperSession) async throws {
        try validateSession(session)
        try await HomeJoinGate.validate(persistence: persistence, session: session, share: share)
        try validateSession(session)
    }

    func captureAcceptance(share: HomeEffectShare, session: ShopperSession) async throws -> HomeInvitationAcceptance.Capture? {
        guard cart.persistence === persistence, cart.initialAccountBinding == session.accountBinding else {
            throw PersonalCartError.accountChanged
        }
        return try await BlockingWriterWork.run(qos: .utility) {
            try self.cart.transact(save: false) { repository in
                guard repository.session == session else { throw PersonalCartError.accountChanged }
                guard let retained = try self.retainedHome(share: share, repository: repository) else { return nil }
                let access = try repository.homeEffectAccess(householdID: retained.scope.householdID,
                    listID: retained.scope.listID)
                return HomeInvitationAcceptance.Capture(scope: retained.scope, share: share,
                    storeIdentifier: retained.storeIdentifier,
                    nativeRequest: retained.identity.map { self.persistence.homeNativeAccess.begin($0) },
                    restrictionIDs: access.restrictionIDs)
            }
        }
    }

    func observeAcceptance(_ capture: HomeInvitationAcceptance.Capture) async throws -> Observation {
        try validateAcceptanceEnvironment(capture)
        let (observation, _) = try await fetch(scope: capture.scope, share: capture.share)
        try validateAcceptanceEnvironment(capture)
        return observation
    }

    func persistAcceptance(_ observation: Observation, capture: HomeInvitationAcceptance.Capture) async throws {
        try await BlockingWriterWork.run(qos: .utility) {
            try self.cart.transact { repository in
                try self.validateAcceptanceEnvironment(capture)
                guard let retained = try self.retainedHome(share: capture.share, repository: repository),
                      retained.scope == capture.scope, retained.storeIdentifier == capture.storeIdentifier,
                      retained.identity == capture.nativeRequest?.identity else { throw PersonalCartError.scopeChanged }
                if let request = capture.nativeRequest {
                    guard self.persistence.homeNativeAccess.isCurrent(request) else { throw PersonalCartError.scopeChanged }
                    if observation.access != .writable { try self.persistence.homeNativeAccess.restrict(request, to: observation.access) }
                }
                let access = try repository.homeEffectAccess(householdID: capture.scope.householdID, listID: capture.scope.listID)
                if let record = try Self.record(observation, scope: capture.scope, share: capture.share,
                    access: access, capturedRestrictionIDs: capture.restrictionIDs) {
                    try repository.appendHomeAccess(record)
                }
            }
            try self.validateAcceptanceEnvironment(capture)
            if let request = capture.nativeRequest,
               !self.persistence.homeNativeAccess.finish(request, access: observation.access) {
                throw PersonalCartError.scopeChanged
            }
        }
    }

    private func retainedHome(share identity: HomeEffectShare, repository: PersonalCartRepository) throws -> RetainedHome? {
        try validateSession(repository.session)
        let store = try participantStore(session: repository.session)
        guard let storeID = store.identifier,
              let cloud = persistence.container as? NSPersistentCloudKitContainer else { throw PersonalCartError.unavailable }
        let records = try repository.values(HomeAccessRecord.self, kind: "homeAccess")
        for (id, record) in records {
            try record.validate()
            guard record.id == id, record.scope == repository.homeEffectScope(
                householdID: record.scope.householdID, listID: record.scope.listID) else { throw PersonalCartError.corruptRecord }
        }
        var scopes = Set(records.values.filter { $0.share == identity }.map(\.scope))
        scopes.formUnion(try repository.homeLeaves().filter { $0.command.origin.share == identity }.map { $0.command.origin.scope })
        let request = Household.fetchRequest()
        request.affectedStores = [store]
        let homes = try repository.context.fetch(request)
        let shares = try cloud.fetchShares(matching: homes.map(\.objectID))
        let matches = homes.filter { home in
            guard let share = shares[home.objectID] else { return false }
            return HomeEffectShare(recordName: share.recordID.recordName, zoneName: share.recordID.zoneID.zoneName,
                zoneOwnerName: share.recordID.zoneID.ownerName) == identity
        }
        guard matches.count <= 1 else { throw PersonalCartError.scopeChanged }
        let native: HomeNativeAccessIdentity?
        if let home = matches.first {
            guard try repository.household(home.id).objectID == home.objectID,
                  let found = try repository.nativeAccessIdentity(for: home), found.share == identity else {
                throw PersonalCartError.scopeChanged
            }
            scopes.insert(found.scope)
            native = found
        } else { native = nil }
        guard scopes.count <= 1 else { throw PersonalCartError.scopeChanged }
        guard let scope = scopes.first else { return nil }
        // A known portable scope may have no imported root yet. A present but
        // incomplete or differently shared root is ambiguity, not a new home.
        for home in homes where home.id == scope.householdID {
            guard home.objectID.uriRepresentation().absoluteString == native?.rootURI else { throw PersonalCartError.scopeChanged }
        }
        return RetainedHome(scope: scope, storeIdentifier: storeID, identity: native)
    }

    private func validateAcceptanceEnvironment(_ capture: HomeInvitationAcceptance.Capture) throws {
        let session = try cart.sessionProvider.currentSession()
        try validateSession(session)
        guard cart.persistence === persistence, cart.initialAccountBinding == session.accountBinding,
              capture.scope == HomeEffectScope(session: session, householdID: capture.scope.householdID, listID: capture.scope.listID),
              try participantStore(session: session).identifier == capture.storeIdentifier else { throw PersonalCartError.scopeChanged }
        if let identity = capture.nativeRequest?.identity { try validateEnvironment(identity) }
    }

    private func capture() throws -> [Pending] {
        try cart.transact(save: false) { repository in
            try validateSession(repository.session)
            let homes = try repository.context.fetch(Household.fetchRequest())
            let counts = Dictionary(grouping: homes, by: \.id)
            var pending: [Pending] = []
            for home in homes {
                guard let store = home.objectID.persistentStore,
                      persistence.role(of: store) == .participantShared else { continue }
                // Partial roots are retained. Their missing verification denies publication.
                guard counts[home.id]?.count == 1, home.id != PersistenceModel.unsetID,
                      let identity = try? repository.nativeAccessIdentity(for: home) else { continue }
                try validateEnvironment(identity)
                let access = try repository.homeEffectAccess(householdID: identity.scope.householdID,
                    listID: identity.scope.listID)
                pending.append(Pending(request: persistence.homeNativeAccess.begin(identity),
                    restrictionIDs: access.restrictionIDs))
            }
            return pending
        }
    }

    private func fetch(_ identity: HomeNativeAccessIdentity) async throws -> (Observation, CKShare?) {
        try validateEnvironment(identity)
        let result = try await fetch(scope: identity.scope, share: identity.share)
        try validateEnvironment(identity)
        return result
    }

    private func fetch(scope: HomeEffectScope, share identity: HomeEffectShare) async throws -> (Observation, CKShare?) {
        func validateScope() throws {
            let session = try cart.sessionProvider.currentSession()
            guard scope == HomeEffectScope(session: session, householdID: scope.householdID, listID: scope.listID) else {
                throw PersonalCartError.accountChanged
            }
            _ = try participantStore(session: session)
        }
        try validateScope()
        let database = CKContainer(identifier: scope.containerIdentifier).sharedCloudDatabase
        let id = CKRecord.ID(recordName: identity.recordName,
            zoneID: CKRecordZone.ID(zoneName: identity.zoneName, ownerName: identity.zoneOwnerName))
        let record: CKRecord
        do { record = try await database.record(for: id) }
        catch {
            try validateScope()
            // This classification is restricted to an exact, previously known
            // participant share in the verified account's shared database.
            if Self.isKnownShareLoss(error) { return (Observation(access: .lost, changeTag: nil), nil) }
            throw error
        }
        try validateScope()
        guard let share = record as? CKShare, share.recordID == id, share.publicPermission == .none else {
            throw PersonalCartError.unavailable
        }
        guard let participant = share.currentUserParticipant, participant.acceptanceStatus == .accepted else {
            return (Observation(access: .lost, changeTag: share.recordChangeTag), share)
        }
        guard participant.role == .privateUser, !participant.__participantID.isEmpty,
              share.participants.contains(where: { $0.__participantID == participant.__participantID }),
              let tag = share.recordChangeTag, !tag.isEmpty else { throw PersonalCartError.unavailable }
        switch participant.permission {
        case .readWrite: return (Observation(access: .writable, changeTag: tag), share)
        case .readOnly: return (Observation(access: .readOnly, changeTag: tag), share)
        default: return (Observation(access: .lost, changeTag: tag), share)
        }
    }

    static func isKnownShareLoss(_ error: Error) -> Bool {
        guard let error = error as? CKError else { return false }
        return error.code == .unknownItem || error.code == .permissionFailure || error.code == .zoneNotFound
    }

    private func apply(_ observation: Observation, to pending: Pending) throws {
        let request = pending.request, identity = request.identity
        try cart.transact { repository in
            try validateEnvironment(identity)
            guard persistence.homeNativeAccess.isCurrent(request),
                  let home = try? repository.household(identity.scope.householdID),
                  try repository.nativeAccessIdentity(for: home) == identity else { throw PersonalCartError.scopeChanged }
            let access = try repository.homeEffectAccess(householdID: identity.scope.householdID, listID: identity.scope.listID)
            if observation.access != .writable {
                try persistence.homeNativeAccess.restrict(request, to: observation.access)
            }
            guard let record = try Self.record(observation, identity: identity, access: access,
                capturedRestrictionIDs: pending.restrictionIDs) else { return }
            try repository.appendHomeAccess(record)
        }
        try validateEnvironment(identity)
        guard persistence.homeNativeAccess.finish(request, access: observation.access) else { throw PersonalCartError.scopeChanged }
    }

    static func record(_ observation: Observation, identity: HomeNativeAccessIdentity,
                       access: HomeEffectAccess, capturedRestrictionIDs: Set<UUID>) throws -> HomeAccessRecord? {
        try record(observation, scope: identity.scope, share: identity.share, access: access,
            capturedRestrictionIDs: capturedRestrictionIDs)
    }

    static func record(_ observation: Observation, scope: HomeEffectScope, share: HomeEffectShare,
                       access: HomeEffectAccess, capturedRestrictionIDs: Set<UUID>) throws -> HomeAccessRecord? {
        let action: HomeAccessRecord.Action
        let boundary: Set<UUID>
        switch observation.access {
        case .readOnly:
            action = .readOnly
            boundary = []
        case .lost:
            // Each native observation is independent, even when an intervening
            // rejoin has not imported yet. Retry of this same observation keeps its ID.
            boundary = []
            action = .blocked(.revoked)
        case .writable:
            guard try access.requiresWritableResolution(observedRestrictionIDs: capturedRestrictionIDs) else { return nil }
            boundary = capturedRestrictionIDs
            action = .writable(observedRestrictionIDs: capturedRestrictionIDs)
        }
        let id = operationID(scope: scope, share: share, observation: observation, boundary: boundary)
        let record = HomeAccessRecord(id: id, scope: scope, share: share, action: action)
        try record.validate()
        return record
    }

    static func operationID(identity: HomeNativeAccessIdentity, observation: Observation, boundary: Set<UUID>) -> UUID {
        operationID(scope: identity.scope, share: identity.share, observation: observation, boundary: boundary)
    }

    private static func operationID(scope: HomeEffectScope, share: HomeEffectShare,
        observation: Observation, boundary: Set<UUID>) -> UUID {
        // Native tags change whenever the server saves the record. Re-reading the
        // same version must not create an import/refresh/private-write feedback loop.
        let access: String
        switch observation.access { case .writable: access = "writable"; case .readOnly: access = "readOnly"; case .lost: access = "lost" }
        let components = [scope.accountBinding, scope.containerIdentifier, scope.environment,
            scope.householdID.uuidString, scope.listID.uuidString, share.recordName,
            share.zoneName, share.zoneOwnerName, access, observation.changeTag ?? "no-version",
            observation.access == .readOnly ? "" : boundary.map(\.uuidString).sorted().joined(separator: ","),
            observation.access == .lost ? observation.id.uuidString : ""]
        let encoded = try! JSONEncoder().encode(components) // Strings are always encodable.
        return PersonalCartCoding.stableID("native-home-access", encoded.base64EncodedString())
    }

    private func validateSession(_ session: ShopperSession) throws {
        guard let provider = persistence.personalCartSessionProvider as? ShopperSessionProvider,
              case .ready(let verified) = provider.state, verified == session,
              try provider.currentSession() == session,
              persistence.personalCartInitialBinding == session.accountBinding else { throw PersonalCartError.accountChanged }
    }

    private func validateEnvironment(_ identity: HomeNativeAccessIdentity) throws {
        guard let provider = persistence.personalCartSessionProvider else { throw PersonalCartError.accountChanged }
        let session = try provider.currentSession()
        try validateSession(session)
        guard HomeEffectScope(session: session, householdID: identity.scope.householdID, listID: identity.scope.listID) == identity.scope,
              try participantStore(session: session).identifier == identity.storeIdentifier else { throw PersonalCartError.scopeChanged }
    }

    private func participantStore(session: ShopperSession) throws -> NSPersistentStore {
        try validateSession(session)
        guard case .managed(let privateURL, let sharedURL, let containerID) = persistence.configuration,
              containerID == session.containerIdentifier,
              privateURL.deletingLastPathComponent().lastPathComponent == session.accountBinding,
              let store = persistence.store(for: .participantShared),
              store.url == sharedURL, sharedURL.deletingLastPathComponent().lastPathComponent == session.accountBinding,
              persistence.container.persistentStoreCoordinator.persistentStores.contains(where: { $0 === store }),
              let description = persistence.container.persistentStoreDescriptions.first(where: { $0.url == sharedURL }),
              description.cloudKitContainerOptions?.databaseScope == .shared,
              description.cloudKitContainerOptions?.containerIdentifier == containerID else { throw PersonalCartError.scopeChanged }
        return store
    }
}

extension PersonalCartService {
    func refreshNativeHomeAccessAndReplay(recheckIfRunning: Bool = false) async -> String? {
        await persistence.homeAccessRefreshQueue.run(recheckIfRunning: recheckIfRunning) { [self] in
            let failure = await ManagedHomeAccessObserver(cart: self, persistence: persistence).refresh()
            return await BlockingWriterWork.run(qos: .utility) {
                do { try self.resumePending(); return failure }
                catch { return failure ?? error.localizedDescription }
            }
        }
    }
}
