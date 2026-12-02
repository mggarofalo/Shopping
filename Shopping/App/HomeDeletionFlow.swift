import Foundation

/// Deletion steps shared by the iCloud Home details and the local Home settings.
@MainActor
enum HomeDeletionFlow {
    struct Outcome {
        let status: HomeDeletionStatus
        let failure: Error?
    }

    /// A thrown confirmation may still have committed. Reconcile before reporting it;
    /// if that read also fails, keep the command as retained so the next step is a
    /// check, never a second unconfirmed submission.
    static func confirm(_ command: HomeDeletionCommand, using actions: HomeDetailsDeletionActions) async -> Outcome {
        do {
            return Outcome(status: try await actions.confirm(command), failure: nil)
        } catch {
            let status = try? await actions.reconcile(command)
            return Outcome(status: status ?? HomeDeletionStatus(command: command, stage: .retained), failure: error)
        }
    }

    /// The durable, unfinished deletion of the given home, if one is recorded. A
    /// screen that reappears resumes from this instead of from its own memory.
    static func unfinished(in statuses: [HomeDeletionStatus], storeIdentifier: String,
                           householdID: UUID, listID: UUID) -> HomeDeletionStatus? {
        statuses.first {
            !$0.completed && $0.command.isLocal && $0.command.graph.storeIdentifier == storeIdentifier
                && $0.command.graph.householdID == householdID && $0.command.graph.listID == listID
        }
    }
}
