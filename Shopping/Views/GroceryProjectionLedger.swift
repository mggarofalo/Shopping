import Foundation

/// Which Groceries list read was requested last and which one last published, with the work
/// waiting for a read: a store share and save feedback.
///
/// It is bookkeeping, not view state: a class the view holds in `@State` and never observes.
/// A request must not re-render the screen, because every CloudKit merge requests one and
/// re-rendering rebuilt every row (SHOPPING-272).
final class GroceryProjectionLedger {
    /// What a read that published owes the screen.
    struct Publication {
        /// The share tapped while this read ran; it is the latest read, so it can present.
        let presentsShare: Bool
        /// Save feedback that waited for this read (SHOPPING-414).
        let saveFeedback: PendingSavedNeed?
    }

    private(set) var requested = 0
    private(set) var published = 0
    /// A share tapped while a newer read ran; that read presents it when it publishes.
    private var shareWhenPublished = false
    /// Save feedback waiting for the read that includes the save (SHOPPING-414).
    private var saveFeedback = AwaitingRead<PendingSavedNeed>()

    /// Whether the latest requested read has published.
    var isLatestPublished: Bool { published == requested }

    /// Starts a read and returns its revision.
    func request() -> Int {
        requested += 1
        return requested
    }

    /// A read published. An older read than the latest still publishes, but never presents
    /// a share waiting for the latest one.
    func publish(_ revision: Int) -> Publication {
        published = revision
        let presentsShare = shareWhenPublished && revision == requested
        if presentsShare { shareWhenPublished = false }
        return Publication(presentsShare: presentsShare, saveFeedback: saveFeedback.take(published: revision))
    }

    /// A current read failed: the waiting share and feedback are dropped.
    func fail() {
        shareWhenPublished = false
        saveFeedback.drop()
    }

    /// Asks to share. Returns true when the latest read has published and the share can open
    /// now; otherwise the read that publishes next as the latest presents it.
    func requestShare() -> Bool {
        guard isLatestPublished else {
            shareWhenPublished = true
            return false
        }
        return true
    }

    /// The selected store changed: a share tapped for the previous store must not open.
    func cancelShare() {
        shareWhenPublished = false
    }

    /// Holds save feedback until the latest requested read, which includes the save, publishes.
    func holdSaveFeedback(_ pending: PendingSavedNeed) {
        saveFeedback.hold(pending, untilRead: requested)
    }
}

/// What the Groceries list area shows.
enum GroceryContentState: Equatable {
    case loading, failed, empty, rows

    /// `rowsFailed` is a failed list read; `cartLoad` is the personal cart's load, nil without
    /// personal carts. `visibleRowsEmpty` is nil until the current scope's read completes; it is
    /// evaluated only when the cart allows rows.
    static func resolve(
        rowsFailed: Bool,
        cartLoad: PersonalCartPresentation.Load?,
        visibleRowsEmpty: @autoclosure () -> Bool?
    ) -> GroceryContentState {
        if rowsFailed { return .failed }
        if let cartLoad {
            if cartLoad == .loading { return .loading }
            // Without a complete household read, outstanding needs are unknown, so rows would read as empty.
            if !cartLoad.hasHouseholdProjection { return .failed }
        }
        guard let isEmpty = visibleRowsEmpty() else { return .loading }
        return isEmpty ? .empty : .rows
    }
}
