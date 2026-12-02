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

    var id: String {
        switch self {
        case .storeShare(let share): "storeShare-\(share.id.uuidString)"
        case .filters: "filters"
        case .categoryFill: "categoryFill"
        case .editor(let target): "editor-\(target.id.uuidString)"
        case .catalogAdd(let request): "catalogAdd-\(request.scope.id.uuidString)"
        }
    }

    fileprivate var kind: Kind {
        switch self {
        case .storeShare: .storeShare
        case .filters: .filters
        case .categoryFill: .categoryFill
        case .editor: .editor
        case .catalogAdd: .catalogAdd
        }
    }

    fileprivate enum Kind { case storeShare, filters, categoryFill, editor, catalogAdd }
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
        /// The Add sheet closed; `completion` is the catalog add it made, if any.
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
    /// finishes closing first and `sheet` follows it. A sheet already closing doesn't hold the
    /// request back: SwiftUI never reports the dismissal of a sheet it didn't get to present.
    mutating func present(_ sheet: GrocerySheet) {
        if let current, current.kind != sheet.kind {
            next = sheet
        } else {
            show(sheet)
        }
    }

    /// The sheet started closing, from a swipe, its own dismiss, or the screen.
    mutating func close() {
        current = nil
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
        case .storeShare, .filters, .categoryFill:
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
