import Foundation

/// How a promoted one-time item is saved to Catalog. Raw values are stored in
/// `GroceryEditorDraft.promotionChoice`; keep them stable.
enum GroceryPromotionChoice: String, CaseIterable {
    case create
    case existing
}

/// The grocery editor's single lifecycle (SHOPPING-312).
///
/// At most one write runs at a time, and the form accepts edits only while `editing`.
/// Promoting a one-time item is a sub-mode of editing that a write keeps, so the form
/// does not change shape while the write runs. Once a write commits, the editor is
/// `committed` and refuses every further write: a second Save can never create a
/// second need, even when the editor could not close because the scope changed.
enum GroceryEditorMode: Equatable {
    enum Mutation: Equatable {
        case saving
        case removing
        case applyingSuggestion
    }

    case editing(promotion: GroceryPromotionChoice?)
    case inFlight(Mutation, promotion: GroceryPromotionChoice?)
    case committed(promotion: GroceryPromotionChoice?)

    static let initial = GroceryEditorMode.editing(promotion: nil)

    /// The promotion choice the form shows; nil when the editor is not promoting.
    var promotion: GroceryPromotionChoice? {
        switch self {
        case .editing(let promotion), .inFlight(_, let promotion), .committed(let promotion):
            return promotion
        }
    }

    var isPromoting: Bool { promotion != nil }

    /// Whether the form, Save and the other write controls are enabled.
    var acceptsEdits: Bool {
        if case .editing = self { return true }
        return false
    }

    /// The running write, if any. While one runs the editor cannot be cancelled or dismissed.
    var mutation: Mutation? {
        if case .inFlight(let mutation, _) = self { return mutation }
        return nil
    }

    var isInFlight: Bool { mutation != nil }

    /// Starts a write. Returns false, changing nothing, unless the editor is editing.
    mutating func begin(_ mutation: Mutation) -> Bool {
        guard case .editing(let promotion) = self else { return false }
        self = .inFlight(mutation, promotion: promotion)
        return true
    }

    /// The write failed or changed nothing. The editor accepts edits again.
    mutating func finish() {
        guard case .inFlight(_, let promotion) = self else { return }
        self = .editing(promotion: promotion)
    }

    /// The write committed. No further write is accepted.
    mutating func commit() {
        guard case .inFlight(_, let promotion) = self else { return }
        self = .committed(promotion: promotion)
    }

    /// Starts promoting a one-time item. `eligible` is the editor's check that the edited
    /// need is a current one-time need in scope.
    mutating func enterPromotion(eligible: Bool) {
        guard eligible, case .editing = self else { return }
        self = .editing(promotion: .create)
    }

    mutating func exitPromotion() {
        guard case .editing = self else { return }
        self = .editing(promotion: nil)
    }

    mutating func choosePromotion(_ choice: GroceryPromotionChoice) {
        guard case .editing(.some) = self else { return }
        self = .editing(promotion: choice)
    }

    /// Restores a draft's promotion. A draft that was promoting stays promoting only when
    /// promotion could be entered now; otherwise the editor is not promoting.
    mutating func restorePromotion(isPromoting: Bool, choice: String, eligible: Bool) {
        guard case .editing = self else { return }
        guard isPromoting, eligible else {
            self = .editing(promotion: nil)
            return
        }
        self = .editing(promotion: GroceryPromotionChoice(rawValue: choice) ?? .create)
    }
}
