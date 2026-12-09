import CloudKit
import CoreData
import Foundation

/// Reads only the known managed share through CloudKit. All membership writes use
/// Core Data's managed share API; domain records never go through raw CloudKit APIs.
final class ManagedHomeMembershipTransport: HomeInvitationTrackingTransport, @unchecked Sendable {
    private struct Graph: Sendable {
        let name: String
        let share: HomeShareIdentity?
        let canEdit: Bool
    }
    private let persistence: PersistenceController
    private let authority: UICommandAuthority
    private let privateRecords: PersonalCartService?
    private let backend: any HomeSharingBackend

    init(persistence: PersistenceController, authority: UICommandAuthority, privateRecords: PersonalCartService?, backend: (any HomeSharingBackend)? = nil) {
        self.persistence = persistence
        self.authority = authority
        self.privateRecords = privateRecords
        self.backend = backend ?? NativeHomeSharingBackend(persistence: persistence, privateRecords: privateRecords)
    }

    /// Local association lookup for owner-private invitation history; no server read.
    func localInvitationShare(scope: ActiveHomeScope) async throws -> HomeShareIdentity? {
        let (store, role) = try environment(scope, requiresVerifiedAccount: false)
        guard role == .ownerPrivate else { throw HomeMembershipError.ownerRequired }
        return try await graph(scope, store: store, requiresVerifiedAccount: false).share
    }

    func refresh(scope: ActiveHomeScope) async throws -> HomeMembershipSnapshot {
        let (store, role) = try environment(scope)
        let graph = try await graph(scope, store: store)
        guard let identity = graph.share else {
            guard role == .ownerPrivate else { throw HomeMembershipError.shareUnavailable }
            _ = try environment(scope)
            return HomeMembershipSnapshot(scope: scope, share: nil, homeName: graph.name,
                access: graph.canEdit ? .owner : .restricted, currentParticipantID: nil,
                members: [], changeTag: nil, observedAt: Date(), source: .localUnshared)
        }
        let share = try await fetch(identity, scope: scope, role: role)
        let result = try snapshot(share, scope: scope, graph: graph, role: role)
        // Catches up a title a failed save or a contributor's rename left behind.
        // A failed save does not fail the read; the next read tries again. A saved
        // title changes the share's version, so membership commands need a new read.
        guard result.access == .owner,
              (try? await retitle(share, to: graph.name, identity: identity, scope: scope, store: store)) == true
        else { return result }
        return try snapshot(try await fetch(identity, scope: scope, role: role), scope: scope, graph: graph, role: role)
    }

    func makeInvitationParticipant(scope: ActiveHomeScope) async throws -> HomeInviteMaterial {
        guard #available(iOS 18.0, *) else { throw HomeMembershipError.unsupportedVersion }
        let current = try await refresh(scope: scope)
        try requireOwner(current)
        return try Self.makeParticipantMaterial()
    }

    @available(iOS 18.0, *)
    static func makeParticipantMaterial() throws -> HomeInviteMaterial {
        guard let participant = ShoppingMakeOneTimeLinkParticipant() else {
            throw HomeMembershipError.unsupportedVersion
        }
        participant.permission = .readWrite
        participant.role = .privateUser
        let id = participant.__participantID
        guard !id.isEmpty else { throw HomeMembershipError.invalidParticipant }
        let archive = try NSKeyedArchiver.archivedData(withRootObject: participant, requiringSecureCoding: true)
        let material = HomeInviteMaterial(participantID: id, archive: archive)
        _ = try restoredParticipant(material)
        return material
    }

    static func restoredParticipant(_ material: HomeInviteMaterial) throws -> CKShare.Participant {
        guard !material.participantID.isEmpty,
              let participant = try NSKeyedUnarchiver.unarchivedObject(ofClass: CKShare.Participant.self, from: material.archive),
              participant.__participantID == material.participantID,
              participant.role == .privateUser, participant.permission == .readWrite,
              participant.acceptanceStatus == .pending,
              participant.userIdentity.lookupInfo == nil else { throw HomeMembershipError.invalidParticipant }
        return participant
    }

    func addInvitation(_ material: HomeInviteMaterial, expected: HomeMembershipSnapshot) async throws -> HomeMembershipSnapshot {
        let scope = expected.scope
        let store: NSPersistentStore
        let share: HomeBackendShare
        let graph: Graph
        // Only failures in this block are proof that no native write was submitted.
        do {
            guard #available(iOS 18.0, *) else { throw HomeMembershipError.unsupportedVersion }
            let (currentStore, role) = try environment(scope)
            guard role == .ownerPrivate, let identity = expected.share else { throw HomeMembershipError.ownerRequired }
            store = currentStore
            graph = try await self.graph(scope, store: store)
            guard graph.share == identity else { throw HomeMembershipError.scopeChanged }
            share = try await fetch(identity, scope: scope, role: role)
            let fresh = try snapshot(share, scope: scope, graph: graph, role: role)
            try requireOwner(fresh)
            guard fresh.changeTag == expected.changeTag, fresh.members == expected.members else {
                throw HomeMembershipError.membershipChanged
            }
            guard !share.participants.contains(where: { $0.id == material.participantID }) else {
                throw HomeMembershipError.membershipChanged
            }
            let removals = try await retainedRemovals(scope: scope, share: identity)
            guard !removals.contains(where: { $0.participantIDs.contains(material.participantID) }) else {
                throw HomeMembershipError.invitationCancelled
            }
            _ = try Self.restoredParticipant(material)
            // Never change publicPermission as a shortcut: doing so may remove participants.
            guard share.publicPermission == .none else { throw HomeMembershipError.unsupportedAccess }
            _ = try environment(scope)
        } catch {
            throw HomeMembershipNotSubmitted(reason: error)
        }
        let saved = try await backend.save(share, mutation: .add(material), store: store, authorize: { _ = try self.environment(scope) })
        _ = try environment(scope)
        guard Self.identity(saved) == expected.share else { throw HomeMembershipError.scopeChanged }
        let result = try snapshot(saved, scope: scope, graph: graph, role: .ownerPrivate)
        try requireOwner(result)
        guard result.members.contains(where: { $0.id == material.participantID && $0.role == .contributor }) else {
            throw HomeMembershipError.outcomeUncertain
        }
        return result
    }

    func invitationURL(participantID: String, scope: ActiveHomeScope, share identity: HomeShareIdentity) async throws -> URL {
        guard #available(iOS 18.0, *) else { throw HomeMembershipError.unsupportedVersion }
        let (store, role) = try environment(scope)
        guard role == .ownerPrivate else { throw HomeMembershipError.ownerRequired }
        let graph = try await graph(scope, store: store)
        guard graph.share == identity else { throw HomeMembershipError.scopeChanged }
        let share = try await fetch(identity, scope: scope, role: role)
        let fresh = try snapshot(share, scope: scope, graph: graph, role: role)
        try requireOwner(fresh)
        guard let participant = share.participants.first(where: { $0.id == participantID }) else {
            throw HomeMembershipError.invitationUnavailable
        }
        guard participant.acceptance != .accepted else { throw HomeMembershipError.invitationAlreadyAccepted }
        guard participant.role == .privateUser, participant.permission == .readWrite,
              participant.acceptance == .pending else { throw HomeMembershipError.invalidParticipant }
        guard let url = try backend.invitationURL(share, participantID: participantID) else { throw HomeMembershipError.missingURL }
        let removals = try await retainedRemovals(scope: scope, share: identity)
        guard !removals.contains(where: { $0.participantIDs.contains(participantID) }) else { throw HomeMembershipError.invitationCancelled }
        _ = try environment(scope)
        return url
    }

    func invitationEvents(scope: ActiveHomeScope) async throws -> [HomeInvitationEvent] {
        let (_, role) = try environment(scope, requiresVerifiedAccount: false)
        guard role == .ownerPrivate, let privateRecords else { return [] }
        let result = try await Task.detached(priority: .utility) {
            try privateRecords.retainedHomeInvitationEvents(scope: scope)
        }.value
        _ = try environment(scope, requiresVerifiedAccount: false)
        return result
    }

    func retainInvitationEvent(_ event: HomeInvitationEvent, scope: ActiveHomeScope) async throws {
        let (store, role) = try environment(scope, requiresVerifiedAccount: false)
        guard role == .ownerPrivate, let privateRecords, event.matches(scope: scope) else {
            throw HomeMembershipError.ownerRequired
        }
        if let share = event.share {
            let current = try await graph(scope, store: store, requiresVerifiedAccount: false)
            guard current.share == share else { throw HomeMembershipError.scopeChanged }
        }
        try await Task.detached(priority: .userInitiated) { try privateRecords.retainHomeInvitationEvent(event) }.value
        _ = try environment(scope, requiresVerifiedAccount: false)
    }

    func retainedRemovals(scope: ActiveHomeScope, share: HomeShareIdentity) async throws -> [HomeMembershipRemoval] {
        let (_, role) = try environment(scope, requiresVerifiedAccount: false)
        guard role == .ownerPrivate else { return [] }
        guard let privateRecords else { throw HomeMembershipError.shareUnavailable }
        let result = try await Task.detached(priority: .utility) {
            try privateRecords.retainedHomeMemberRemovals(scope: scope, share: share)
        }.value
        _ = try environment(scope, requiresVerifiedAccount: false)
        return result
    }

    func retainRemoval(_ removal: HomeMembershipRemoval, scope: ActiveHomeScope) async throws {
        let (store, role) = try environment(scope)
        guard role == .ownerPrivate, let privateRecords,
              removal.matches(scope: scope, share: removal.share) else { throw HomeMembershipError.ownerRequired }
        let graph = try await graph(scope, store: store)
        guard graph.share == removal.share else { throw HomeMembershipError.scopeChanged }
        try await Task.detached(priority: .userInitiated) { try privateRecords.retainHomeMemberRemoval(removal) }.value
        _ = try environment(scope)
    }

    func removeParticipants(_ participantIDs: Set<String>, expected: HomeMembershipSnapshot) async throws -> HomeMembershipSnapshot {
        let scope = expected.scope
        let store: NSPersistentStore
        let graph: Graph
        let share: HomeBackendShare
        do {
            let (currentStore, role) = try environment(scope)
            guard role == .ownerPrivate, let identity = expected.share else { throw HomeMembershipError.ownerRequired }
            store = currentStore
            graph = try await self.graph(scope, store: store)
            guard graph.share == identity else { throw HomeMembershipError.scopeChanged }
            share = try await fetch(identity, scope: scope, role: role)
            let fresh = try snapshot(share, scope: scope, graph: graph, role: role)
            try requireOwner(fresh)
            guard !participantIDs.isEmpty, !participantIDs.contains(fresh.currentParticipantID!),
                  !share.participants.contains(where: { participantIDs.contains($0.id) && $0.role == .owner }) else {
                throw HomeMembershipError.invalidParticipant
            }
            guard fresh.changeTag == expected.changeTag, fresh.members == expected.members else { throw HomeMembershipError.membershipChanged }
            let authorizations = try await retainedRemovals(scope: scope, share: identity)
            let authorized = authorizations.reduce(into: Set<String>()) { $0.formUnion($1.participantIDs) }
            guard participantIDs.isSubset(of: authorized) else { throw HomeMembershipError.invalidParticipant }
            let targets = share.participants.filter { participantIDs.contains($0.id) }
            guard !targets.isEmpty else { return fresh }
            _ = try environment(scope)
        } catch {
            throw HomeMembershipNotSubmitted(reason: error)
        }
        let saved = try await backend.save(share, mutation: .remove(participantIDs), store: store, authorize: { _ = try self.environment(scope) })
        _ = try environment(scope)
        guard Self.identity(saved) == expected.share else { throw HomeMembershipError.scopeChanged }
        // Callback confirms this managed export; a new server read confirms current
        // membership. Neither claim implies that offline peers erased their caches.
        let observed = try await fetch(Self.identity(saved), scope: scope, role: .ownerPrivate)
        let result = try snapshot(observed, scope: scope, graph: graph, role: .ownerPrivate)
        try requireOwner(result)
        return result
    }

    /// Owner only: sets the share's title, which recipients see before the home
    /// imports, to the saved home name. An unshared home, or one this account does
    /// not own, is left alone: its share is titled at creation or only the owner may edit it.
    func retitleShare(scope: ActiveHomeScope) async throws {
        let (store, role) = try environment(scope)
        guard role == .ownerPrivate else { return }
        let graph = try await self.graph(scope, store: store)
        guard let identity = graph.share else { return }
        let share = try await fetch(identity, scope: scope, role: role)
        try requireOwner(try snapshot(share, scope: scope, graph: graph, role: role))
        try await retitle(share, to: graph.name, identity: identity, scope: scope, store: store)
    }

    /// Saves `name` as the share's title unless it already is, and reports whether it
    /// saved. Callers have checked ownership.
    @discardableResult
    private func retitle(_ share: HomeBackendShare, to name: String, identity: HomeShareIdentity,
                         scope: ActiveHomeScope, store: NSPersistentStore) async throws -> Bool {
        guard share.title != name else { return false }
        let saved = try await backend.save(share, mutation: .retitle(name), store: store,
            authorize: { _ = try self.environment(scope) })
        guard Self.identity(saved) == identity else { throw HomeMembershipError.scopeChanged }
        return true
    }

    private func environment(_ scope: ActiveHomeScope, requiresVerifiedAccount: Bool = true) throws -> (NSPersistentStore, PersistenceStoreRole) {
        try authority.validate()
        guard let provider = persistence.personalCartSessionProvider as? ShopperSessionProvider,
              let session = try? provider.currentSession(),
              session.accountBinding == scope.accountBinding,
              session.containerIdentifier == scope.containerIdentifier,
              session.environment == scope.environment,
              persistence.personalCartInitialBinding == scope.accountBinding else { throw HomeMembershipError.scopeChanged }
        if requiresVerifiedAccount {
            guard case .ready = provider.state else { throw CKError(.networkUnavailable) }
        }
        let (store, role) = try backend.environment(scope: scope)
        guard role == .ownerPrivate || role == .participantShared,
              store.identifier == scope.graph.storeIdentifier,
              persistence.container.persistentStoreCoordinator.persistentStores.contains(where: { $0 === store }) else {
            throw HomeMembershipError.shareUnavailable
        }
        return (store, role)
    }

    private func graph(_ scope: ActiveHomeScope, store: NSPersistentStore, requiresVerifiedAccount: Bool = true) async throws -> Graph {
        let context = persistence.container.newBackgroundContext()
        return try await context.perform {
            _ = try self.environment(scope, requiresVerifiedAccount: requiresVerifiedAccount)
            guard let uri = URL(string: scope.graph.rootURI),
                  let id = self.persistence.container.persistentStoreCoordinator.managedObjectID(forURIRepresentation: uri),
                  id.persistentStore === store,
                  let root = try context.existingObject(with: id) as? Household,
                  root.id == scope.graph.householdID,
                  let list = root.groceryList, list.id == scope.graph.listID,
                  list.household == root, list.objectID.persistentStore === store else { throw HomeMembershipError.scopeChanged }
            let roots = Household.fetchRequest(); roots.predicate = NSPredicate(format: "id == %@", root.id as CVarArg)
            let lists = GroceryList.fetchRequest(); lists.predicate = NSPredicate(format: "id == %@", list.id as CVarArg)
            guard try context.count(for: roots) == 1, try context.count(for: lists) == 1 else { throw HomeMembershipError.scopeChanged }
            let shares = try self.backend.associatedShares([root.objectID, list.objectID])
            let rootShare = shares[root.objectID], listShare = shares[list.objectID]
            guard rootShare.map(Self.identity) == listShare.map(Self.identity) else { throw HomeMembershipError.shareUnavailable }
            _ = try self.environment(scope, requiresVerifiedAccount: requiresVerifiedAccount)
            return Graph(name: root.name, share: rootShare.map(Self.identity),
                canEdit: self.backend.canUpdate(root.objectID))
        }
    }

    private func fetch(_ identity: HomeShareIdentity, scope: ActiveHomeScope, role: PersistenceStoreRole) async throws -> HomeBackendShare {
        _ = try environment(scope)
        let share = try await backend.fetch(identity, scope: scope, role: role)
        _ = try environment(scope)
        guard share.identity == identity else { throw HomeMembershipError.shareUnavailable }
        return share
    }

    /// A member's role from share permission; the viewer's own row follows their access,
    /// which also needs an editable home (SHOPPING-476).
    static func memberRole(_ participant: HomeBackendParticipant, isCurrentUser: Bool,
                           access: HomeMembershipSnapshot.Access) -> HomeMember.Role {
        if isCurrentUser {
            switch access {
            case .owner: return .owner
            case .contributor: return .contributor
            case .restricted: return .restricted
            }
        }
        if participant.role == .owner { return .owner }
        return participant.permission == .readWrite ? .contributor : .restricted
    }

    private func snapshot(_ share: HomeBackendShare, scope: ActiveHomeScope, graph: Graph,
                          role: PersistenceStoreRole) throws -> HomeMembershipSnapshot {
        guard share.publicPermission == .none, let current = share.participants.first(where: { $0.id == share.currentParticipantID }),
              current.acceptance == .accepted,
              current.role == .owner || current.role == .privateUser,
              current.permission == .readWrite || current.permission == .readOnly,
              (current.role == .owner) == (role == .ownerPrivate) else { throw HomeMembershipError.unsupportedAccess }
        let ids = share.participants.map(\.id)
        guard ids.allSatisfy({ !$0.isEmpty }), Set(ids).count == ids.count,
              share.participants.filter({ $0.role == .owner }).count == 1,
              ids.contains(current.id) else { throw HomeMembershipError.unsupportedAccess }
        let access: HomeMembershipSnapshot.Access
        if current.role == .owner {
            guard current.permission == .readWrite, graph.canEdit else { throw HomeMembershipError.unsupportedAccess }
            access = .owner
        } else { access = current.permission == .readWrite && graph.canEdit ? .contributor : .restricted }
        let members = try share.participants.filter { $0.acceptance != .removed }.map { participant -> HomeMember in
            guard participant.role == .owner || participant.role == .privateUser else { throw HomeMembershipError.unsupportedAccess }
            let status: HomeMember.Acceptance
            switch participant.acceptance {
            case .accepted: status = .accepted
            case .pending: status = .pending
            default: status = .unknown
            }
            let role = Self.memberRole(participant, isCurrentUser: participant.id == current.id, access: access)
            let name = participant.name
            let canResend: Bool
            if #available(iOS 18.0, *) {
                canResend = access == .owner && status == .pending && role == .contributor
                    && participant.hasInvitationURL
            } else { canResend = false }
            return HomeMember(id: participant.id, name: name, role: role,
                acceptance: status, isCurrentUser: participant.id == current.id, canResend: canResend,
                email: participant.email)
        }.sorted(by: HomeMember.listedBefore)
        return HomeMembershipSnapshot(scope: scope, share: Self.identity(share), homeName: graph.name, access: access,
            currentParticipantID: current.id, members: members, changeTag: share.changeTag,
            observedAt: Date(), source: .server)
    }

    private func requireOwner(_ snapshot: HomeMembershipSnapshot) throws {
        guard snapshot.access == .owner, snapshot.source == .server, snapshot.share != nil,
              snapshot.members.contains(where: { $0.isCurrentUser && $0.role == .owner && $0.acceptance == .accepted }) else {
            throw HomeMembershipError.ownerRequired
        }
    }

    private static func identity(_ share: HomeBackendShare) -> HomeShareIdentity {
        share.identity
    }
}
