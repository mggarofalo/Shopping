import Foundation
import os

/// The `Add to list` interval: from the tap on a catalog result in Add to Groceries until
/// Groceries publishes rows that hold the added grocery. It covers the add command, the
/// sheet closing and the list's next read, which is what the shopper waits for.
/// The sheet takes one add at a time, so one interval is open at most.
@MainActor
enum AddToListTrace {
    private static let signposter = OSSignposter(logHandle: ShoppingPerformanceTrace.log)
    private static var open: (state: OSSignpostIntervalState, needID: UUID?)?

    static func tapped() {
        if let open { signposter.endInterval("Add to list", open.state, "superseded") }
        open = (signposter.beginInterval("Add to list"), nil)
    }

    /// The command returned the grocery the list must now show.
    static func added(_ needID: UUID) {
        open?.needID = needID
    }

    /// The tap added nothing: it failed, or it opened a grocery already on the list.
    static func endedWithoutAdding() {
        guard let open else { return }
        signposter.endInterval("Add to list", open.state, "not added")
        self.open = nil
    }

    static func rowsPublished(holding isShown: (UUID) -> Bool) {
        guard let open, let needID = open.needID, isShown(needID) else { return }
        signposter.endInterval("Add to list", open.state, "shown")
        self.open = nil
    }
}
