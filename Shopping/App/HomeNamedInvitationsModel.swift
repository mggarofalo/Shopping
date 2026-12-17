import Combine
import Foundation

/// Named invitations for one Home. Commands, the share sheet and visible failures
/// live in the `HomeActivity` shared with `HomeDetailsModel`.
@MainActor
final class HomeNamedInvitationsModel: ObservableObject {
    /// A share sheet this model opened and whose outcome it still awaits.
    private struct Sharing {
        let deliveryID: UUID
        let recordID: UUID
        /// The command generation that opened it. A later command owns any failure.
        let generation: Int
    }

    let scope: ActiveHomeScope
    let activity: HomeActivity
    private let actions: HomeNamedInvitationActions?
    @Published private(set) var records: [HomeInvitationRecord] = []
    @Published private(set) var refreshError: String?
    @Published private(set) var needsPreparationRetry = false
    private var generation = 0
    private var active = true
    private var operationToken: HomeActivity.Token?
    private var loadTask: Task<Void, Never>?
    private var loadID: UUID?
    private var loadGeneration: Int?
    private var refreshRequested = false
    private var sharing: Sharing?
    private var activityChanges: AnyCancellable?

    init(scope: ActiveHomeScope, actions: HomeNamedInvitationActions?, activity: HomeActivity? = nil) {
        self.scope = scope
        self.actions = actions
        self.activity = activity ?? HomeActivity()
        activityChanges = self.activity.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    /// The command this model holds, if any.
    var operation: HomeActivity.Operation? { ownsOperation ? activity.operation : nil }
    var operatingID: UUID? { operation?.invitationID }
    /// Any Home command, from this model or the membership model, is in flight.
    var busy: Bool { activity.isBusy }
    var available: Bool { actions != nil }
    var error: String? { activity.message(in: [.namedInvitation]) }
    var delivery: HomeInvitationDelivery? {
        guard let (value, source) = activity.presentation?.delivery, case .namedInvitation = source else { return nil }
        return value
    }
    private var ownsOperation: Bool { activity.holds(operationToken) }

    func activate() { active = true }
    func retire() {
        active = false
        generation += 1
        sharing = nil
        activity.end(operationToken)
        operationToken = nil
        activity.dismiss { presentation in
            if case .delivery(_, .namedInvitation) = presentation { return true }
            return false
        }
    }

    func refresh() async {
        guard active, let actions else { return }
        guard !ownsOperation else { refreshRequested = true; return }
        if let loadTask {
            if loadGeneration != generation { refreshRequested = true }
            await loadTask.value
            return
        }
        let request = generation
        let id = UUID()
        loadID = id
        loadGeneration = request
        refreshRequested = false
        let task = Task { [self] in
            do {
                let values = try await actions.load()
                if active, generation == request {
                    guard values.allSatisfy(matchesScope) else { throw HomeMembershipError.scopeChanged }
                    records = values
                    refreshError = nil
                }
            } catch {
                if active, generation == request { refreshError = HomeSharingErrorPresentation.message(error) }
            }
            completeLoad(id)
            if refreshRequested, active, !ownsOperation { await refresh() }
        }
        loadTask = task
        await task.value
    }

    private func completeLoad(_ id: UUID) {
        guard loadID == id else { return }
        loadTask = nil
        loadID = nil
        loadGeneration = nil
    }

    func prepare(name: String) async -> HomeInvitationRecord? {
        guard active, let actions, let request = begin(.savingInvitation) else { return nil }
        var prepared: HomeInvitationRecord?
        do {
            let record = try await actions.prepare(name)
            guard current(request), matchesScope(record) else { throw HomeMembershipError.scopeChanged }
            let alreadyKnown = records.contains { $0.id == record.id }
            prepared = record
            upsert(record)
            // Selecting an existing invitation is navigation, not another submission.
            if record.participantIDs.isEmpty && !alreadyKnown {
                if let operationToken { activity.advance(operationToken, to: .creatingInvitation(record.id)) }
                let result = try await actions.create(record.id, false)
                guard current(request), result.scope == scope else { throw HomeMembershipError.scopeChanged }
            }
        } catch { recordFailure(error, request: request) }
        guard current(request) else { return nil }
        await finish(request)
        return prepared
    }

    func createOrShare(_ record: HomeInvitationRecord, share: Bool) async {
        guard active, let actions, let request = begin(Self.operation(for: record, share: share,
              retryingPreparation: needsPreparationRetry)) else { return }
        do {
            let result = try await actions.create(record.id, needsPreparationRetry)
            guard current(request), result.scope == scope else { throw HomeMembershipError.scopeChanged }
            needsPreparationRetry = false
            if share {
                sharing = Sharing(deliveryID: result.id, recordID: record.id, generation: request)
                activity.present(.delivery(result, .namedInvitation(record.id)))
            }
        } catch { recordFailure(error, request: request) }
        await finish(request)
    }

    /// The progress an invitation page's button starts, matching its title (SHOPPING-476).
    static func operation(for record: HomeInvitationRecord, share: Bool,
                          retryingPreparation: Bool) -> HomeActivity.Operation {
        if share { return .preparingInvitation(record.id) }
        if retryingPreparation { return .retryingPreparation(record.id) }
        return record.participantIDs.isEmpty ? .creatingInvitation(record.id) : .checkingInvitation(record.id)
    }

    func rename(_ record: HomeInvitationRecord, name: String) async -> Bool {
        guard active, let actions, let request = begin(.renamingInvitation(record.id)) else { return false }
        var saved = false
        do { try await actions.rename(record.id, name); saved = current(request) }
        catch { recordFailure(error, request: request) }
        await finish(request)
        return saved
    }

    func label(participantID: String, name: String) async -> HomeInvitationRecord? {
        guard active, let actions, let request = begin(.renamingInvitation(nil)) else { return nil }
        var saved: HomeInvitationRecord?
        do {
            let record = try await actions.label(participantID, name)
            guard current(request), matchesScope(record) else { throw HomeMembershipError.scopeChanged }
            upsert(record)
            saved = record
        } catch { recordFailure(error, request: request) }
        await finish(request)
        return saved
    }

    @discardableResult
    func prepareCancellation(_ record: HomeInvitationRecord, participantID: String? = nil) async -> HomeMembershipRemovalConfirmation? {
        guard active, let actions, let request = begin(.preparingCancellation(record.id)) else { return nil }
        var result: HomeMembershipRemovalConfirmation?
        do {
            let confirmation: HomeMembershipRemovalConfirmation
            if let participantID { confirmation = try await actions.cancelLink(record.id, participantID) }
            else { confirmation = try await actions.cancel(record.id) }
            guard current(request), confirmation.removal.origin == scope else { throw HomeMembershipError.scopeChanged }
            result = confirmation
            // The membership model confirms or cancels this shared presentation.
            activity.present(.removal(confirmation))
        } catch { recordFailure(error, request: request) }
        await finish(request)
        return result
    }

    func finishedSharing(_ value: HomeInvitationDelivery, completed: Bool, failure: Error?) async {
        guard active, value.scope == scope, let sharing, sharing.deliveryID == value.id else { return }
        self.sharing = nil
        activity.dismiss(.delivery(value, .namedInvitation(sharing.recordID)))
        if let failure {
            // Only the command that opened the sheet may report its failure (it may
            // still hold the lock while draining its load); a later command from
            // either model owns the visible failure instead.
            if current(sharing.generation), !activity.isBusy || ownsOperation { activity.fail(.namedInvitation, HomeSharingErrorPresentation.message(failure)) }
            return
        }
        guard completed, let actions else { return }
        let recordID = sharing.recordID
        // A system-sheet callback is an observation, not a competing user command.
        // It must not invalidate a rename/create already awaiting its durable result.
        let request = generation
        do { try await actions.handoff(recordID) }
        catch { recordFailure(error, request: request) }
        if current(request) { await refresh() }
    }

    func clearError() { activity.clearFailure(in: [.namedInvitation]) }

    func discard(_ record: HomeInvitationRecord) async -> Bool {
        guard active, let actions, let request = begin(.removingDraft(record.id)) else { return false }
        var saved = false
        do { try await actions.discard(record.id); saved = current(request) }
        catch { recordFailure(error, request: request) }
        await finish(request)
        return saved
    }

    private func matchesScope(_ record: HomeInvitationRecord) -> Bool {
        record.origin.accountBinding == scope.accountBinding && record.origin.containerIdentifier == scope.containerIdentifier
            && record.origin.environment == scope.environment && record.origin.graph.householdID == scope.graph.householdID
            && record.origin.graph.listID == scope.graph.listID
    }

    private func upsert(_ record: HomeInvitationRecord) {
        records.removeAll { $0.id == record.id }
        records.append(record)
    }

    /// Takes the shared command lock; nil while any Home command is in flight.
    private func begin(_ operation: HomeActivity.Operation) -> Int? {
        guard let token = activity.begin(operation) else { return nil }
        generation += 1
        operationToken = token
        return generation
    }

    private func current(_ request: Int) -> Bool { active && generation == request }

    private func recordFailure(_ failure: Error, request: Int) {
        guard current(request) else { return }
        activity.fail(.namedInvitation, HomeSharingErrorPresentation.message(failure))
        if case HomeSharingError.retryRequired = failure { needsPreparationRetry = true }
    }

    private func finish(_ request: Int) async {
        guard current(request) else { return }
        // Drain a read captured before this command, then publish its private result.
        await loadTask?.value
        guard current(request) else { return }
        activity.end(operationToken)
        operationToken = nil
        await refresh()
    }
}
