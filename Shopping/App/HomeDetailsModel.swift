import CloudKit
import Combine
import Foundation
import SwiftUI

/// UI state contains values only. Every action revalidates the captured home before
/// execution; a retired presentation cannot publish a link into its replacement.
///
/// Commands, presentations and visible failures live in the shared `HomeActivity`, so
/// this model and the named-invitation model cannot run commands or present surfaces
/// at the same time.
@MainActor
final class HomeDetailsModel: ObservableObject {
    typealias Operation = HomeActivity.Operation

    /// Whether this presentation may act for its home.
    enum Lifecycle: Equatable {
        /// Actions follow the verified snapshot.
        case active
        /// Lost access or a changed account withholds actions until a matching refresh.
        case revoked
        /// Off screen; nothing publishes. Reactivation restores the prior standing.
        case retired(revoked: Bool)
    }

    let scope: ActiveHomeScope
    let activity: HomeActivity
    private let actions: HomeDetailsActions
    private let initialAccess: HomeCandidate.Access?
    @Published private(set) var snapshot: HomeMembershipSnapshot?
    @Published private(set) var pending: HomeMembershipCoordinator.Pending?
    @Published private(set) var lifecycle: Lifecycle = .active
    @Published private(set) var isRefreshing = false
    @Published private(set) var refreshError: String?
    @Published private(set) var isCurrent = false
    @Published private(set) var needsPreparationRetry = false
    @Published private(set) var leaveStatus: HomeLeaveStatus?
    @Published private(set) var deletionStatus: HomeDeletionStatus?
    private var generation = 0
    private var operationToken: HomeActivity.Token?
    private var refreshTask: Task<Void, Never>?
    private var refreshID: UUID?
    private var refreshGeneration: Int?
    private var refreshRequested = false
    private var activityChanges: AnyCancellable?

    /// Failures this model's commands report.
    static let failureScopes: Set<HomeActivity.FailureScope> = [.homeName, .invitationLink, .membership, .leave, .deletion]

    init(scope: ActiveHomeScope, actions: HomeDetailsActions, initialAccess: HomeCandidate.Access? = nil,
         activity: HomeActivity? = nil) {
        self.scope = scope
        self.actions = actions
        self.initialAccess = initialAccess
        self.activity = activity ?? HomeActivity()
        activityChanges = self.activity.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    /// The command this model holds, if any.
    var operation: Operation? { ownsOperation ? activity.operation : nil }
    /// Any Home command, from this model or the named-invitation model, is in flight.
    var busy: Bool { activity.isBusy }
    var error: String? { activity.message(in: Self.failureScopes) }
    var delivery: HomeInvitationDelivery? {
        guard let (value, source) = activity.presentation?.delivery, source == .membership else { return nil }
        return value
    }
    var removalConfirmation: HomeMembershipRemovalConfirmation? { activity.presentation?.removal }
    var leaveConfirmation: HomeLeaveCommand? { activity.presentation?.leave }
    var deletionConfirmation: HomeDeletionCommand? { activity.presentation?.deletion }
    /// Members are shown only while this presentation still acts for the home. A revoked
    /// or retired presentation keeps its scoped snapshot but no longer renders it.
    var showsMembers: Bool { lifecycle == .active }

    private var active: Bool { if case .retired = lifecycle { return false } else { return true } }
    private var mayAct: Bool { lifecycle == .active }
    private var ownsOperation: Bool { activity.holds(operationToken) }

    var canInvite: Bool { mayAct && !busy && (snapshot?.canInvite ?? (initialAccess == .owner)) }
    var canRename: Bool { mayAct && !busy && (snapshot?.canEditName ?? (initialAccess == .owner || initialAccess == .contributor)) }
    var canManageMembers: Bool { canInvite && snapshot?.source == .server && actions.removals != nil }

    var canLeave: Bool {
        mayAct && !busy && actions.leave != nil && leaveStatus == nil && acceptedParticipant != nil
    }

    var canDelete: Bool {
        mayAct && !busy && snapshot?.access == .owner && actions.deletion != nil && deletionStatus == nil
    }
    var hasDeletionAction: Bool { actions.deletion != nil }

    private var acceptedParticipant: HomeMember? {
        guard let snapshot, snapshot.scope == scope, snapshot.source == .server,
              snapshot.access != .owner, snapshot.share != nil,
              let participantID = snapshot.currentParticipantID, !participantID.isEmpty else { return nil }
        let current = snapshot.members.filter { $0.isCurrentUser }
        guard current.count == 1, let member = current.first, member.id == participantID,
              snapshot.members.filter({ $0.id == participantID }).count == 1,
              member.role != .owner, member.acceptance == .accepted else { return nil }
        return member
    }

    func activate() {
        if case .retired(let revoked) = lifecycle { lifecycle = revoked ? .revoked : .active }
    }

    func retire() {
        if active { lifecycle = .retired(revoked: lifecycle == .revoked) }
        generation += 1
        isCurrent = false
        activity.end(operationToken)
        operationToken = nil
        isRefreshing = false
        refreshRequested = false
        activity.dismiss { presentation in
            switch presentation {
            case .delivery(_, .membership), .removal, .leave, .deletion: return true
            default: return false
            }
        }
    }

    /// Concurrent appearance/import requests share one read. A command invalidates
    /// its publication generation without cancelling durable coordinator work.
    func refresh() async {
        guard active else { return }
        guard !ownsOperation else {
            refreshRequested = true
            return
        }
        if let refreshTask {
            if refreshGeneration != generation { refreshRequested = true }
            await refreshTask.value
            return
        }
        let request = generation
        let id = UUID()
        refreshID = id
        refreshGeneration = request
        isRefreshing = true
        refreshError = nil
        let task = Task { [self] in
            await refreshState(request: request)
            guard refreshID == id else { return }
            refreshTask = nil
            refreshID = nil
            refreshGeneration = nil
            isRefreshing = false
            if refreshRequested, active, !ownsOperation {
                refreshRequested = false
                await refresh()
            }
        }
        refreshTask = task
        await task.value
    }

    /// Takes the shared command lock; nil while any Home command is in flight.
    private func begin(_ operation: Operation) -> Int? {
        guard let token = activity.begin(operation) else { return nil }
        generation += 1
        operationToken = token
        return generation
    }

    private func current(_ request: Int) -> Bool { active && generation == request }

    private func finish(_ request: Int) {
        guard current(request) else { return }
        activity.end(operationToken)
        operationToken = nil
        if refreshRequested, refreshTask == nil {
            refreshRequested = false
            Task { await refresh() }
        }
    }

    private func fail(_ scope: HomeActivity.FailureScope, _ failure: Error) {
        activity.fail(scope, HomeSharingErrorPresentation.message(failure))
    }

    private func recordRefreshFailure(_ failure: Error) {
        isCurrent = false
        refreshError = HomeSharingErrorPresentation.message(failure)
        if Self.revokesAuthority(failure), active { lifecycle = .revoked }
    }

    /// Lost access or a changed account retires the old presentation's actions until a
    /// matching refresh succeeds. Connectivity and service failures do not: offline
    /// readers keep their cached affordances, and native effects still re-check authority.
    private static func revokesAuthority(_ failure: Error) -> Bool {
        if let failure = failure as? HomeMembershipError {
            switch failure {
            case .scopeChanged, .ownerRequired, .unsupportedAccess, .membershipChanged: return true
            default: return false
            }
        }
        if let failure = failure as? ShopperSessionError {
            switch failure {
            case .accountChanged, .noAccount, .restricted, .invalidIdentity: return true
            default: return false
            }
        }
        if let failure = failure as? PersonalCartError {
            return failure == .accountChanged || failure == .scopeChanged
        }
        if failure as? UICommandAuthority.Failure == .retired { return true }
        if failure as? ManagedHomeAccessObserver.Failure == .accessLost { return true }
        if let failure = failure as? CKError {
            return [.permissionFailure, .notAuthenticated, .userDeletedZone].contains(failure.code)
        }
        return false
    }

    /// Durable recovery is useful even when membership cannot be fetched from iCloud.
    private func refreshState(request: Int) async {
        do {
            let pending = try await actions.pending()
            let preparation = try await actions.preparationNeedsRetry?()
            guard current(request) else { return }
            self.pending = pending
            if let preparation { needsPreparationRetry = preparation }
        } catch {
            guard current(request) else { return }
            recordRefreshFailure(error)
            HomeSharingErrorPresentation.record(error, operation: "Read invitation recovery")
            return
        }
        do {
            let result = try await actions.refresh()
            // Membership reconciliation may retire an already accepted invitation.
            let pending = try await actions.pending()
            guard current(request) else { return }
            guard result.scope == scope else { throw HomeMembershipError.scopeChanged }
            snapshot = result
            self.pending = pending
            isCurrent = true
            lifecycle = .active
            refreshError = nil
        } catch {
            guard current(request) else { return }
            recordRefreshFailure(error)
            HomeSharingErrorPresentation.record(error, operation: "Refresh members")
        }
    }

    func invite(retryPreparation: Bool = false) async {
        guard canInvite else { return }
        await deliver(operation: .inviting) { try await self.actions.invite(retryPreparation) }
    }

    func resend(_ participantID: String) async {
        guard canInvite else { return }
        await deliver(operation: .resending(participantID: participantID)) { try await self.actions.resend(participantID) }
    }

    func prepareLeave() async {
        guard canLeave, let actions = actions.leave, let request = begin(.preparingLeave) else { return }
        activity.dismiss { $0.leave != nil }
        defer { finish(request) }
        do {
            let command = try await actions.prepare()
            guard current(request) else { return }
            try command.validate()
            guard matchesLeave(command) else { throw HomeMembershipError.scopeChanged }
            activity.present(.leave(command))
        } catch {
            guard current(request) else { return }
            fail(.leave, error)
        }
    }

    static func leaveMessage(for command: HomeLeaveCommand?) -> String {
        let rejoin = "You’ll need another invite to rejoin."
        guard command?.evidence.holdsUnsentWork == true else { return rejoin }
        return rejoin + " Unsent checkouts and undos won’t reach this home."
    }

    func cancelLeave() { activity.dismiss { $0.leave != nil } }

    func prepareDeletion() async {
        guard canDelete, let deletion = actions.deletion, let request = begin(.preparingDeletion) else { return }
        defer { finish(request) }
        do {
            let command = try await deletion.prepare()
            guard current(request) else { return }
            guard command.scope == scope else { throw HomeDeletionError.scopeChanged }
            activity.present(.deletion(command))
        } catch {
            guard current(request) else { return }
            fail(.deletion, error)
        }
    }

    func cancelDeletion() { activity.dismiss { $0.deletion != nil } }

    func confirmDeletion(_ command: HomeDeletionCommand) async {
        guard canDelete, deletionConfirmation == command, command.scope == scope, let deletion = actions.deletion else { return }
        // Consume this exact confirmation before the first suspension.
        activity.dismiss(.deletion(command))
        guard let request = begin(.deleting) else { return }
        defer { finish(request) }
        let outcome = await HomeDeletionFlow.confirm(command, using: deletion)
        guard current(request) else { return }
        deletionStatus = outcome.status
        if let failure = outcome.failure { fail(.deletion, failure) }
    }

    func retryDeletion() async {
        guard active, let status = deletionStatus, let deletion = actions.deletion,
              let request = begin(.checkingDeletion) else { return }
        defer { finish(request) }
        do {
            let refreshed = try await deletion.reconcile(status.command)
            guard current(request) else { return }
            deletionStatus = refreshed
        } catch HomeDeletionError.notRecorded {
            // The check proves nothing was recorded, so a new confirmation is safe.
            guard current(request) else { return }
            deletionStatus = nil
            fail(.deletion, HomeDeletionError.notRecorded)
        } catch {
            guard current(request) else { return }
            fail(.deletion, error)
        }
    }

    func confirmLeave(_ command: HomeLeaveCommand) async {
        guard canLeave, leaveConfirmation == command, matchesLeave(command),
              let actions = actions.leave else { return }
        // Consume this exact confirmation before the first suspension. A repeated
        // tap cannot submit it again, even if its native outcome is uncertain.
        activity.dismiss(.leave(command))
        guard let request = begin(.leaving) else { return }
        defer { finish(request) }
        do {
            let status = try await actions.confirm(command)
            guard current(request) else { return }
            guard status.command == command, matchesLeave(command) else { throw HomeMembershipError.scopeChanged }
            leaveStatus = status
        } catch {
            guard current(request) else { return }
            fail(.leave, error)
        }
    }

    private func matchesLeave(_ command: HomeLeaveCommand) -> Bool {
        guard let member = acceptedParticipant, let share = snapshot?.share else { return false }
        let origin = command.origin
        return command.participantID == member.id
            && origin.scope.accountBinding == scope.accountBinding
            && origin.scope.containerIdentifier == scope.containerIdentifier
            && origin.scope.environment == scope.environment
            && origin.scope.householdID == scope.graph.householdID
            && origin.scope.listID == scope.graph.listID
            && origin.storeIdentifier == scope.graph.storeIdentifier
            && origin.rootURI == scope.graph.rootURI
            && origin.share.recordName == share.recordName
            && origin.share.zoneName == share.zoneName
            && origin.share.zoneOwnerName == share.zoneOwnerName
    }

    func prepareRemoval(_ purpose: HomeMembershipRemoval.Purpose, participantID: String? = nil) async {
        guard canManageMembers, let actions = actions.removals, let request = begin(.preparingRemoval) else { return }
        defer { finish(request) }
        do {
            let confirmation = try await actions.prepare(purpose, participantID)
            guard current(request) else { return }
            guard confirmation.removal.origin == scope else { throw HomeMembershipError.scopeChanged }
            activity.present(.removal(confirmation))
        } catch {
            guard current(request) else { return }
            fail(.membership, error)
        }
    }

    func cancelRemoval() { activity.dismiss { $0.removal != nil } }

    func confirmRemoval(_ confirmation: HomeMembershipRemovalConfirmation) async {
        guard canManageMembers, removalConfirmation?.id == confirmation.id,
              confirmation.removal.origin == scope, let actions = actions.removals else { return }
        activity.dismiss(.removal(confirmation))
        await updateRemoval { try await actions.confirm(confirmation) }
    }

    func retryRemovals() async {
        guard canManageMembers, let actions = actions.removals else { return }
        await updateRemoval { try await actions.retry() }
    }

    private func updateRemoval(_ operation: () async throws -> HomeMembershipSnapshot) async {
        guard let request = begin(.removing) else { return }
        defer { finish(request) }
        do {
            let result = try await operation()
            let pending = try await actions.pending()
            guard current(request) else { return }
            guard result.scope == scope else { throw HomeMembershipError.scopeChanged }
            snapshot = result
            self.pending = pending
            isCurrent = true
        } catch {
            guard current(request) else { return }
            fail(.membership, error)
            // The durable intent may already exist even if iCloud did not finish.
            // Refresh exposes that retained state without repeating its mutation.
            do {
                await refreshTask?.value
                guard current(request) else { return }
                let result = try await actions.refresh()
                let pending = try await actions.pending()
                guard current(request) else { return }
                guard result.scope == scope else { throw HomeMembershipError.scopeChanged }
                snapshot = result
                self.pending = pending
                isCurrent = true
            } catch {
                guard current(request) else { return }
                recordRefreshFailure(error)
                HomeSharingErrorPresentation.record(error, operation: "Refresh members after removal")
            }
        }
    }

    private func deliver(operation: Operation, action: () async throws -> HomeInvitationDelivery) async {
        guard let request = begin(operation) else { return }
        defer { finish(request) }
        needsPreparationRetry = false
        do {
            let result = try await action()
            guard current(request) else { return }
            guard result.scope == scope else { throw HomeMembershipError.scopeChanged }
            activity.present(.delivery(result, .membership))
        } catch {
            guard current(request) else { return }
            fail(.invitationLink, error)
            HomeSharingErrorPresentation.record(error, operation: "Deliver invitation")
            if case HomeSharingError.retryRequired = error { needsPreparationRetry = true }
        }
        guard current(request) else { return }
        // Drain an older passive read before reconciling the command result.
        // Its generation cannot overwrite the command's presentation.
        await refreshTask?.value
        guard current(request) else { return }
        await refreshState(request: request)
    }

    func presented(_ delivery: HomeInvitationDelivery) async {
        guard active, delivery.scope == scope, self.delivery?.id == delivery.id else { return }
        let request = generation
        do {
            try await actions.acknowledge(delivery)
            guard current(request) else { return }
            if pending?.id == delivery.id { pending = nil }
        } catch {
            guard current(request) else { return }
            fail(.invitationLink, error)
        }
    }

    /// The share sheet closed; a later delivery is not dismissed by an older sheet.
    func dismissDelivery(_ delivery: HomeInvitationDelivery) {
        activity.dismiss(.delivery(delivery, .membership))
    }

    /// A failure leaves the editor and draft intact.
    func rename(_ name: String) async -> Bool {
        guard canRename, let request = begin(.renaming) else { return false }
        defer { finish(request) }
        do {
            try await actions.rename(name)
            guard current(request) else { return false }
            if let old = snapshot {
                snapshot = HomeMembershipSnapshot(scope: old.scope, share: old.share,
                    homeName: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    access: old.access, currentParticipantID: old.currentParticipantID,
                    members: old.members, changeTag: old.changeTag, observedAt: old.observedAt,
                    source: old.source, removals: old.removals)
            }
            return true
        } catch {
            guard current(request) else { return false }
            fail(.homeName, error)
            return false
        }
    }

}
