import Foundation

/// Opens the Add sheet for a scope, with the name a Siri or Shortcuts creation request asked for.
struct GroceryCatalogAddRequest {
    let scope: GroceryAddScope
    let initialCreationName: String?
}

enum GrocerySheet: Identifiable {
    case storeShare(GroceryStoreShare)
    case filters
    case categoryFill
    case editor(GroceryEditorTarget)
    case catalogAdd(GroceryCatalogAddRequest)
    case storePicker
    case quantity(GroceryQuantityRequest)

    var id: String {
        switch self {
        case .storeShare(let share): "storeShare-\(share.id.uuidString)"
        case .filters: "filters"
        case .categoryFill: "categoryFill"
        case .editor(let target): "editor-\(target.id.uuidString)"
        case .catalogAdd(let request): "catalogAdd-\(request.scope.id.uuidString)"
        case .storePicker: "storePicker"
        case .quantity(let request): "quantity-\(request.id.uuidString)"
        }
    }

    fileprivate var kind: Kind {
        switch self {
        case .storeShare: .storeShare
        case .filters: .filters
        case .categoryFill: .categoryFill
        case .editor: .editor
        case .catalogAdd: .catalogAdd
        case .storePicker: .storePicker
        case .quantity: .quantity
        }
    }

    fileprivate enum Kind { case storeShare, filters, categoryFill, editor, catalogAdd, storePicker, quantity }
}

/// Sheet routing for Groceries: the sheet on screen, the one waiting for it to close, and what
/// the Add sheet chose, which is handed off once it finishes closing.
struct GrocerySheetQueue {
    /// What the Add sheet chose before it closed. Only the latest choice is kept.
    private enum CatalogAddOutcome {
        case completed(GroceryCatalogAddCompletion, scope: GroceryAddScope)
        case oneTime(GroceryEditorTarget)
    }

    /// What finished closing, for the caller's follow-up work.
    enum Dismissal {
        /// Nothing finished closing: a sheet was replaced in place, or none was shown.
        case none
        case editor
        /// The Add sheet closed, or a queued one was dropped before it opened; `completion` is
        /// the catalog add it made, if any.
        case catalogAdd(completion: (GroceryCatalogAddCompletion, scope: GroceryAddScope)?)
        case other
    }

    /// The sheet SwiftUI shows.
    private(set) var current: GrocerySheet?
    /// The sheet whose dismissal hasn't been handled yet.
    private var presented: GrocerySheet?
    /// Presented once the current sheet finishes closing.
    private(set) var next: GrocerySheet?
    private var catalogAddOutcome: CatalogAddOutcome?

    var editorTarget: GroceryEditorTarget? {
        guard case .editor(let target) = current else { return nil }
        return target
    }

    /// Shows `sheet`. A sheet of the same kind is replaced in place; a different one on screen
    /// finishes closing first and `sheet` follows it.
    ///
    /// Returns the follow-up the caller owes for a sheet this request settles, as `sheetDismissed`
    /// would. A sheet still closing is settled now: once another sheet is presented over it,
    /// SwiftUI's later dismissal no longer reports it, and a sheet cleared before SwiftUI showed
    /// it never reports one at all. Its handed-off sheet, such as a one-time editor the user
    /// chose, opens first and `sheet` follows it. A queued Add sheet that `sheet` replaces is
    /// reported as closed, so the creation it held is released.
    @discardableResult
    mutating func present(_ sheet: GrocerySheet) -> Dismissal {
        if current == nil, presented != nil {
            let settled = sheetDismissed()
            if current != nil {
                next = sheet
            } else {
                show(sheet)
            }
            return settled
        }
        guard let current, current.kind != sheet.kind else {
            show(sheet)
            return .none
        }
        let replaced = next
        next = sheet
        if let replaced, replaced.kind == .catalogAdd, sheet.kind != .catalogAdd {
            return .catalogAdd(completion: nil)
        }
        return .none
    }

    /// The sheet started closing, from a swipe, its own dismiss, or the screen.
    mutating func close() {
        current = nil
    }

    /// The selected store changed: a share waiting behind another sheet was made for the
    /// previous store and must not open.
    mutating func dropWaitingStoreShare() {
        if case .storeShare = next { next = nil }
    }

    mutating func closeEditor() {
        if editorTarget != nil { current = nil }
    }

    mutating func catalogAddCompleted(_ completion: GroceryCatalogAddCompletion, scope: GroceryAddScope) {
        catalogAddOutcome = .completed(completion, scope: scope)
    }

    /// The Add sheet asked for a one-time item; its editor opens once the Add sheet closes.
    mutating func catalogAddChoseOneTime(_ target: GroceryEditorTarget) {
        catalogAddOutcome = .oneTime(target)
    }

    /// Handles the end of a sheet's dismissal and presents what was waiting for it.
    mutating func sheetDismissed() -> Dismissal {
        guard current == nil, let dismissed = presented else { return .none }
        presented = nil
        let result: Dismissal
        switch dismissed.kind {
        case .catalogAdd:
            let outcome = catalogAddOutcome
            catalogAddOutcome = nil
            switch outcome {
            case .completed(let completion, let scope):
                result = .catalogAdd(completion: (completion, scope))
            case .oneTime(let target):
                next = .editor(target)
                result = .catalogAdd(completion: nil)
            case nil:
                result = .catalogAdd(completion: nil)
            }
        case .editor:
            result = .editor
        case .storeShare, .filters, .categoryFill, .storePicker, .quantity:
            result = .other
        }
        if let next {
            self.next = nil
            show(next)
        }
        return result
    }

    private mutating func show(_ sheet: GrocerySheet) {
        // A new Add sheet starts without the choice of one it replaced.
        if sheet.kind == .catalogAdd { catalogAddOutcome = nil }
        presented = sheet
        current = sheet
    }
}
