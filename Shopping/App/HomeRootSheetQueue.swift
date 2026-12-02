import Foundation

enum HomeRootSheet: Identifiable, Equatable {
    case homes
    case invitation(UUID)

    var id: String {
        switch self {
        case .homes: "homes"
        case .invitation(let id): "invitation-\(id.uuidString)"
        }
    }
}

/// Sheet routing for the root screen: the sheet on screen, the one waiting for it to close,
/// and the invitation the user already closed so a still-active join doesn't reopen it.
struct HomeRootSheetQueue: Equatable {
    /// The sheet SwiftUI shows. SwiftUI clears it when the user swipes the sheet away.
    var current: HomeRootSheet?
    /// Shown when pausing a closed join fails; the join is still in progress.
    var showingJoinPauseError = false
    /// The sheet whose dismissal hasn't been handled yet.
    private(set) var presented: HomeRootSheet?
    /// Presented once the current sheet finishes closing.
    private(set) var next: HomeRootSheet?
    /// The invitation the user closed; it is not presented again while its join stays requested.
    private(set) var closedInvitationID: UUID?
    /// An invitation closed while it showed a replacement in progress, rather than a join to pause.
    private var closedReplacementID: UUID?

    /// Shows `route`. A different sheet on screen closes first, and `route` follows it.
    mutating func present(_ route: HomeRootSheet) {
        if current != nil && current != route {
            next = route
            current = nil
            return
        }
        presented = route
        current = route
    }

    /// The invitation sheet finished. A replacement in progress is reported elsewhere,
    /// so closing it doesn't pause a join.
    mutating func closeInvitation(_ id: UUID, replacementInProgress: Bool) {
        if replacementInProgress { closedReplacementID = id }
        current = nil
    }

    /// Handles the end of a sheet's dismissal: presents the queued sheet, or records a closed
    /// invitation. Returns the invitation whose active join the user closed, which the caller pauses.
    mutating func sheetDismissed(activeJoinInvitationID: UUID?) -> UUID? {
        let dismissed = presented
        presented = nil
        if let next {
            self.next = nil
            presented = next
            current = next
            return nil
        }
        guard case .invitation(let id) = dismissed else { return nil }
        if closedReplacementID == id {
            closedReplacementID = nil
            closedInvitationID = id
            return nil
        }
        guard activeJoinInvitationID == id else { return nil }
        closedInvitationID = id
        return id
    }

    mutating func joinPauseFailed() {
        showingJoinPauseError = true
    }

    mutating func reopenClosedInvitation() {
        if let closedInvitationID { present(.invitation(closedInvitationID)) }
    }

    /// Follows the invitation the app currently asks to show. A new request presents it unless the
    /// user closed it; no request forgets the closed invitation and drops any invitation sheet.
    mutating func requestedInvitationChanged(_ id: UUID?) {
        if let id {
            if closedInvitationID != id { present(.invitation(id)) }
            return
        }
        closedInvitationID = nil
        if case .invitation = next { next = nil }
        if case .invitation = current { current = nil }
    }

    /// Closes Homes when the home it opened over changes, or when no homes remain to choose from.
    mutating func homeRootChanged(from previous: HomeEntrySnapshot.Root, to root: HomeEntrySnapshot.Root) {
        guard current == .homes else { return }
        if root == .noHomes {
            current = nil
            return
        }
        switch previous {
        case .activeHome, .localHome: current = nil
        default: break
        }
    }
}
