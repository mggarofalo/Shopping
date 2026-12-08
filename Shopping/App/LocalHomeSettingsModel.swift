import Foundation

/// One command at a time for the on-device Home settings screen: copying to iCloud,
/// renaming and deleting share a single operation, and each failure stays with the
/// command that produced it.
@MainActor
final class LocalHomeSettingsModel: ObservableObject {
    enum Operation: Equatable {
        case connecting, renaming, preparingDeletion, deleting, checkingDeletion
    }

    enum FailureScope: Equatable { case connection, homeName, deletion }

    struct Failure: Equatable {
        let scope: FailureScope
        let message: String
    }

    /// Where this home's deletion stands, as far as this screen knows.
    enum Deletion: Equatable {
        case none
        /// A prepared command awaits explicit confirmation.
        case confirming(HomeDeletionCommand)
        /// The confirmed command is being submitted; neither Delete nor Check applies yet.
        case submitting(HomeDeletionCommand)
        /// A confirmed command, possibly uncertain; the next step is a check, not a resubmission.
        case recorded(HomeDeletionStatus)
    }

    @Published private(set) var operation: Operation?
    @Published private(set) var deletion: Deletion = .none
    @Published private(set) var failure: Failure?
    @Published private var actions: HomeDetailsDeletionActions?

    init(deletionActions: HomeDetailsDeletionActions? = nil) {
        actions = deletionActions
    }

    var busy: Bool { operation != nil }
    var hasDeletionAction: Bool { actions != nil }
    var canDelete: Bool { !busy && actions != nil && deletion == .none }
    var confirmation: HomeDeletionCommand? {
        if case .confirming(let command) = deletion { return command }
        return nil
    }
    var deletionStatus: HomeDeletionStatus? {
        if case .recorded(let status) = deletion { return status }
        return nil
    }

    func message(_ scope: FailureScope) -> String? {
        failure?.scope == scope ? failure?.message : nil
    }

    /// Binds deletion actions once, then resumes from the durable deletion record so a
    /// confirmed but unfinished deletion still offers its check after navigation.
    func attach(_ deletionActions: HomeDetailsDeletionActions?, unfinished: HomeDeletionStatus?) {
        if actions == nil { actions = deletionActions }
        // Without actions the check could not run, so the record is not offered.
        if let unfinished, deletionStatus == nil, actions != nil { deletion = .recorded(unfinished) }
    }

    func clearFailure(_ scope: FailureScope) {
        if failure?.scope == scope { failure = nil }
    }

    func connect(_ command: () async throws -> Void) async {
        guard begin(.connecting) else { return }
        defer { operation = nil }
        do { try await command() }
        catch { failure = Failure(scope: .connection, message: HomeSharingErrorPresentation.message(error)) }
    }

    func rename(_ command: () async throws -> Void) async -> Bool {
        guard begin(.renaming) else { return false }
        defer { operation = nil }
        do {
            try await command()
            return true
        } catch {
            failure = Failure(scope: .homeName, message: "Couldn’t rename home. Try again.")
            return false
        }
    }

    func prepareDeletion() async {
        guard canDelete, let actions, begin(.preparingDeletion) else { return }
        defer { operation = nil }
        do {
            let command = try await actions.prepare()
            if deletion == .none { deletion = .confirming(command) }
        } catch {
            failure = Failure(scope: .deletion, message: "Couldn’t prepare deletion. Try again.")
        }
    }

    func cancelDeletion() {
        if case .confirming = deletion { deletion = .none }
    }

    func confirmDeletion(_ command: HomeDeletionCommand) async {
        // Consume this exact confirmation before the first suspension.
        guard !busy, confirmation == command, let actions, begin(.deleting) else { return }
        deletion = .submitting(command)
        defer { operation = nil }
        let outcome = await HomeDeletionFlow.confirm(command, using: actions)
        guard let status = outcome.status else {
            // Refused before anything was recorded: explain it and allow a new attempt.
            deletion = .none
            failure = outcome.failure.map {
                Failure(scope: .deletion, message: HomeSharingErrorPresentation.message($0))
            }
            return
        }
        deletion = .recorded(status)
        if outcome.failure != nil {
            failure = Failure(scope: .deletion, message: "Couldn’t confirm deletion. Check status.")
        }
    }

    func checkDeletion() async {
        guard let status = deletionStatus, let actions, begin(.checkingDeletion) else { return }
        defer { operation = nil }
        do { deletion = .recorded(try await actions.reconcile(status.command)) }
        catch HomeDeletionError.notRecorded {
            // The check proves nothing was recorded, so a new confirmation is safe.
            deletion = .none
            failure = Failure(scope: .deletion, message: HomeSharingErrorPresentation.message(HomeDeletionError.notRecorded))
        } catch { failure = Failure(scope: .deletion, message: "Couldn’t check deletion. Try again.") }
    }

    private func begin(_ operation: Operation) -> Bool {
        guard self.operation == nil else { return false }
        self.operation = operation
        failure = nil
        return true
    }
}
