import Foundation
import SwiftUI

/// One Home details screen's command lock, presented surface and visible failure.
///
/// Membership and named-invitation models share one instance, so a command started
/// by either blocks commands from both, only one sheet or alert can be presented,
/// and a failure stays attached to the kind of command that produced it.
@MainActor
final class HomeActivity: ObservableObject {
    enum Operation: Equatable {
        case renaming, inviting, resending(participantID: String)
        case preparingRemoval, removing, preparingLeave, leaving
        case preparingDeletion, deleting, checkingDeletion
        case savingInvitation, creatingInvitation(UUID), preparingInvitation(UUID)
        case renamingInvitation(UUID?), checkingInvitation(UUID), retryingPreparation(UUID)
        case preparingCancellation(UUID), removingDraft(UUID)

        var label: String {
            switch self {
            case .renaming: return "Saving name…"
            case .inviting, .creatingInvitation: return "Creating invitation…"
            case .resending, .preparingInvitation: return "Preparing invitation…"
            case .preparingRemoval: return "Checking membership…"
            case .removing: return "Updating membership…"
            case .preparingLeave: return "Preparing to leave…"
            case .leaving: return "Leaving home…"
            case .preparingDeletion: return "Preparing to delete…"
            case .deleting: return "Deleting home…"
            case .checkingDeletion: return "Checking deletion…"
            case .savingInvitation: return "Saving invitation…"
            case .renamingInvitation: return "Saving invitation name…"
            case .checkingInvitation: return "Checking invitation…"
            case .retryingPreparation: return "Preparing sharing…"
            case .preparingCancellation: return "Preparing to cancel…"
            case .removingDraft: return "Removing draft…"
            }
        }

        /// The named invitation this command is working on, if any.
        var invitationID: UUID? {
            switch self {
            case .creatingInvitation(let id), .preparingInvitation(let id), .checkingInvitation(let id),
                 .retryingPreparation(let id), .preparingCancellation(let id), .removingDraft(let id):
                return id
            case .renamingInvitation(let id): return id
            default: return nil
            }
        }

        var failureScope: FailureScope {
            switch self {
            case .renaming: return .homeName
            case .inviting, .resending: return .invitationLink
            case .preparingRemoval, .removing: return .membership
            case .preparingLeave, .leaving: return .leave
            case .preparingDeletion, .deleting, .checkingDeletion: return .deletion
            case .savingInvitation, .creatingInvitation, .preparingInvitation,
                 .renamingInvitation, .checkingInvitation, .retryingPreparation, .preparingCancellation,
                 .removingDraft: return .namedInvitation
            }
        }
    }

    /// Which kind of command a visible failure belongs to.
    enum FailureScope: Equatable, CaseIterable {
        case homeName, invitationLink, namedInvitation, membership, leave, deletion

        /// Everything except the home-name editor, which shows its own failure.
        static let outsideHomeName = Set(allCases).subtracting([.homeName])

        /// The Home details section holding this kind of command's button, where its
        /// progress and failure show (SHOPPING-417). Renaming happens in a sheet.
        var detailsSection: DetailsSection {
            switch self {
            case .invitationLink, .namedInvitation: return .invitations
            case .leave: return .leave
            case .deletion: return .deletion
            case .membership, .homeName: return .members
            }
        }
    }

    /// Home details sections that show command feedback. Members is always shown.
    enum DetailsSection: Equatable { case members, invitations, leave, deletion }

    struct Failure: Equatable {
        let scope: FailureScope
        let message: String
    }

    enum DeliverySource: Equatable {
        case membership
        case namedInvitation(UUID)
    }

    /// Everything the Home screens present modally. One value, so two sheets or a
    /// sheet and a confirmation can never be presented together.
    enum Presentation: Equatable {
        case homeNameEditor
        /// The alert explaining that inviting needs iOS 18 or later.
        case inviteRequirement
        case invitationName(HomeInvitationRoute?)
        case delivery(HomeInvitationDelivery, DeliverySource)
        case removal(HomeMembershipRemovalConfirmation)
        case leave(HomeLeaveCommand)
        case deletion(HomeDeletionCommand)

        static func == (lhs: Presentation, rhs: Presentation) -> Bool {
            switch (lhs, rhs) {
            case (.homeNameEditor, .homeNameEditor), (.inviteRequirement, .inviteRequirement): return true
            case (.invitationName(let a), .invitationName(let b)): return a == b
            case (.delivery(let a, let x), .delivery(let b, let y)): return a.id == b.id && x == y
            case (.removal(let a), .removal(let b)): return a.id == b.id
            case (.leave(let a), .leave(let b)): return a == b
            case (.deletion(let a), .deletion(let b)): return a == b
            default: return false
            }
        }
    }

    /// Proof that a caller holds the command lock.
    struct Token: Equatable {
        fileprivate let id: Int
    }

    @Published private(set) var operation: Operation?
    @Published private(set) var presentation: Presentation?
    @Published private(set) var failure: Failure?
    private var holder: Token?
    private var nextToken = 0

    var isBusy: Bool { operation != nil }

    /// Takes the lock for `operation`, clearing the previous failure. Returns nil while
    /// another command holds it.
    func begin(_ operation: Operation) -> Token? {
        guard holder == nil else { return nil }
        nextToken += 1
        let token = Token(id: nextToken)
        holder = token
        self.operation = operation
        failure = nil
        return token
    }

    /// Moves a held command to its next step without releasing the lock.
    func advance(_ token: Token, to operation: Operation) {
        guard holder == token else { return }
        self.operation = operation
    }

    func end(_ token: Token?) {
        guard let token, holder == token else { return }
        holder = nil
        operation = nil
    }

    func holds(_ token: Token?) -> Bool { token != nil && holder == token }

    func fail(_ scope: FailureScope, _ message: String) {
        failure = Failure(scope: scope, message: message)
    }

    func clearFailure(in scopes: Set<FailureScope>) {
        if let failure, scopes.contains(failure.scope) { self.failure = nil }
    }

    func message(in scopes: Set<FailureScope>) -> String? {
        guard let failure, scopes.contains(failure.scope) else { return nil }
        return failure.message
    }

    /// A user-requested surface opens only when nothing else is presented.
    @discardableResult
    func request(_ presentation: Presentation) -> Bool {
        guard self.presentation == nil else { return false }
        self.presentation = presentation
        return true
    }

    /// A command's result replaces whatever its originating surface showed.
    func present(_ presentation: Presentation) {
        self.presentation = presentation
    }

    /// Dismisses only the given presentation; a stale dismissal cannot close its successor.
    func dismiss(_ presentation: Presentation) {
        if self.presentation == presentation { self.presentation = nil }
    }

    func dismiss(where matches: (Presentation) -> Bool) {
        if let presentation, matches(presentation) { self.presentation = nil }
    }
}

extension HomeActivity.Presentation {
    var delivery: (HomeInvitationDelivery, HomeActivity.DeliverySource)? {
        if case .delivery(let value, let source) = self { return (value, source) }
        return nil
    }
    var removal: HomeMembershipRemovalConfirmation? {
        if case .removal(let value) = self { return value }
        return nil
    }
    var leave: HomeLeaveCommand? {
        if case .leave(let value) = self { return value }
        return nil
    }
    var deletion: HomeDeletionCommand? {
        if case .deletion(let value) = self { return value }
        return nil
    }
}

extension HomeActivity {
    /// A share sheet item that remembers which model opened it, so its callbacks reach
    /// that model even after the presentation itself has been dismissed.
    struct DeliveryItem: Identifiable {
        let delivery: HomeInvitationDelivery
        let source: DeliverySource
        var id: UUID { delivery.id }
    }

    /// Presents `presentation` while true. Setting false dismisses only that presentation.
    func isPresenting(_ presentation: Presentation) -> Binding<Bool> {
        Binding(get: { self.presentation == presentation },
                set: { shown in
                    if shown { self.request(presentation) } else { self.dismiss(presentation) }
                })
    }

    /// The presented share sheet whose source passes `includes`.
    func delivery(where includes: @escaping (DeliverySource) -> Bool) -> Binding<DeliveryItem?> {
        Binding(get: {
            guard let (delivery, source) = self.presentation?.delivery, includes(source) else { return nil }
            return DeliveryItem(delivery: delivery, source: source)
        }, set: { item in
            guard item == nil, let (delivery, source) = self.presentation?.delivery, includes(source) else { return }
            self.dismiss(.delivery(delivery, source))
        })
    }
}
