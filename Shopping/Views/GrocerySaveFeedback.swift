import Foundation

/// The rules for the feedback Groceries shows after a save, an Add or an undone cart move.
/// The screen looks the grocery up and shows the toast; these rules decide when and what.
enum GrocerySaveFeedback {
    /// What the screen's own context shows of the saved grocery.
    struct VisibleNeed: Equatable {
        let isInMyCart: Bool
        let categoryID: UUID?
    }

    enum Readiness: Equatable {
        /// The editor is still open, or this context has not merged the save yet.
        case wait
        /// The home or list changed, or the list no longer resolves: the feedback is dropped.
        case drop
        case ready
    }

    struct Message: Equatable {
        let text: String
        let severity: ShoppingToastSeverity
        /// The toast offers `Show all`, which clears search and filters.
        let offersShowAll: Bool
    }

    /// Whether the pending feedback can be shown. `need` looks the saved grocery up only once
    /// the editor is closed and the scope still matches; it returns nil while the grocery is
    /// not on the list in this context.
    static func readiness(
        _ pending: PendingSavedNeed,
        editorOpen: Bool,
        selection: PersistenceSelection,
        listResolved: Bool,
        need: () -> VisibleNeed?
    ) -> Readiness {
        guard !editorOpen else { return .wait }
        guard selection.householdID == pending.scope.householdID,
              selection.listID == pending.scope.listID, listResolved else { return .drop }
        guard let need = need() else { return .wait }
        // A writer save can precede its queued main-context merge. Retain the acknowledgement
        // until the renewed occurrence is actually visible to this context.
        guard !pending.expectsUncarted || !need.isInMyCart else { return .wait }
        guard !pending.wasEditing || need.categoryID == pending.savedCategoryID else { return .wait }
        return .ready
    }

    /// The toast for a save, decided from the read that includes it (SHOPPING-414).
    /// `isVisible` says whether that read shows the grocery; nil means no toast.
    static func message(
        _ pending: PendingSavedNeed,
        name: String,
        categoryName: @autoclosure () -> String,
        isInMyCart: Bool,
        isNarrowed: Bool,
        isVisible: Bool
    ) -> Message? {
        let savedWhileFiltered = !isInMyCart && isNarrowed && !isVisible
        if pending.wasEditing, pending.originalCategoryID != pending.savedCategoryID {
            let message = "\(name) moved to \(categoryName())."
            if savedWhileFiltered {
                return Message(text: message + " Current filters hide this item.", severity: .notice,
                               offersShowAll: true)
            }
            return Message(text: message, severity: .success, offersShowAll: false)
        } else if savedWhileFiltered {
            return Message(text: "Saved to groceries. Current filters hide this item.", severity: .notice,
                           offersShowAll: true)
        }
        return nil
    }
}
