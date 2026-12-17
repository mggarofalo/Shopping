import CoreData
import SwiftUI

struct CatalogFilterState: Equatable {
    var selectedStoreID: UUID?
    var includedStoreIDs: Set<UUID> = []
    var excludedStoreIDs: Set<UUID> = []
    var categoryIDs: Set<UUID> = []
    var showArchived = false

    var count: Int {
        includedStoreIDs.count + excludedStoreIDs.count + categoryIDs.count + (showArchived ? 1 : 0)
    }

    func query(text: String) -> CatalogItemFilter {
        CatalogItemFilter(purchase: PurchaseFilter(
            selectedStoreID: selectedStoreID,
            includedStoreIDs: includedStoreIDs,
            excludedStoreIDs: excludedStoreIDs
        ), text: text, categoryIDs: categoryIDs)
    }
}

enum CatalogScope {
    static func canonicalList(
        lists: [GroceryList],
        households: [Household],
        selection: PersistenceSelection
    ) -> GroceryList? {
        GroceryRowScope.canonicalList(lists, households: households, selection: selection)
    }

    static func items(_ items: [Item], household: Household?) -> [Item] {
        guard let household else { return [] }
        let counts = Dictionary(grouping: items, by: \.id).mapValues(\.count)
        return items.filter {
            $0.id != PersistenceModel.unsetID && counts[$0.id] == 1 && $0.household == household &&
                $0.objectID.persistentStore == household.objectID.persistentStore
        }
    }

    static func categories(_ categories: [Category], household: Household?) -> [Category] {
        guard let household else { return [] }
        let counts = Dictionary(grouping: categories, by: \.id).mapValues(\.count)
        return categories.filter {
            $0.id != PersistenceModel.unsetID && counts[$0.id] == 1 && $0.household == household &&
                $0.objectID.persistentStore == household.objectID.persistentStore
        }
    }
}

struct CatalogEditSession: Identifiable {
    let id = UUID()
    let selection: PersistenceSelection
    let itemID: UUID?
    let values: CatalogItemValues
}

struct CatalogArchiveTarget {
    let itemID: UUID
    let householdID: UUID
    let listID: UUID
    let archived: Bool
}

struct CatalogRemovalTarget {
    let itemID: UUID
    let householdID: UUID
    let listID: UUID
    let name: String
    let preview: CatalogRemovalPreview
}

struct CatalogAddConfirmation: Identifiable, Equatable {
    let id = UUID()
    let preview: CatalogAddPreview
    let itemName: String?
}

/// The catalog editor's single lifecycle (SHOPPING-312): edits, one write at a time, and the
/// single-item add confirmation, which keeps the editor open until the add reports success
/// or failure (SHOPPING-296).
///
/// SwiftUI may report the dialog's dismissal before or after it runs the chosen button's
/// action, so dismissal only moves to `dismissing`. The editor finishes on a dismissal
/// without a choice once `dismissalSettled()` confirms no button claimed it.
enum CatalogEditorMode {
    case editing
    case saving
    case archiving
    case confirming(CatalogAddConfirmation)
    case dismissing(CatalogAddConfirmation)
    case adding

    /// The confirmation the dialog presents; nil once it is dismissing.
    var confirmation: CatalogAddConfirmation? {
        if case .confirming(let confirmation) = self { return confirmation }
        return nil
    }

    /// Whether the form and its write controls are enabled.
    var acceptsEdits: Bool {
        if case .editing = self { return true }
        return false
    }

    /// Whether a write is running. While one runs the editor cannot be cancelled or dismissed.
    var isInFlight: Bool {
        switch self {
        case .saving, .archiving, .adding: return true
        case .editing, .confirming, .dismissing: return false
        }
    }

    var isAdding: Bool {
        if case .adding = self { return true }
        return false
    }

    /// Starts a save. Returns false, changing nothing, unless the editor is editing.
    mutating func beginSave() -> Bool {
        guard acceptsEdits else { return false }
        self = .saving
        return true
    }

    /// Starts archiving or restoring. Returns false, changing nothing, unless the editor is editing.
    mutating func beginArchive() -> Bool {
        guard acceptsEdits else { return false }
        self = .archiving
        return true
    }

    /// The saved item needs an add review before it joins the list.
    mutating func review(_ confirmation: CatalogAddConfirmation) {
        guard case .saving = self else { return }
        self = .confirming(confirmation)
    }

    /// A save or archive ended without a review. The editor accepts edits again.
    mutating func writeFinished() {
        switch self {
        case .saving, .archiving: self = .editing
        case .editing, .confirming, .dismissing, .adding: break
        }
    }

    /// Chooses the confirmed add and returns its token; nil unless a review is pending.
    /// Accepts a dismissal SwiftUI reported before the button action.
    mutating func confirm() -> CatalogAddToken? {
        switch self {
        case .confirming(let confirmation), .dismissing(let confirmation):
            self = .adding
            return confirmation.preview.token
        case .editing, .saving, .archiving, .adding:
            return nil
        }
    }

    /// Cancels the review. The editor finishes.
    mutating func cancel() { self = .editing }

    /// The dialog went away. A button action may still follow in this event.
    mutating func dialogDismissed() {
        if case .confirming(let confirmation) = self { self = .dismissing(confirmation) }
    }

    /// Called after the dismissal's event has been handled. Returns whether the editor
    /// should finish: only when the dialog was dismissed without a choice.
    mutating func dismissalSettled() -> Bool {
        guard case .dismissing = self else { return false }
        self = .editing
        return true
    }

    /// The confirmed add completed. Returns whether the editor should finish.
    mutating func addFinished(added: Bool) -> Bool {
        self = .editing
        return added
    }
}

struct CatalogRefreshKey: Equatable {
    let id: UUID
    let revision: Int64
    let archived: Bool
}

/// The list and catalog items one membership read covered.
struct CatalogMembershipRead: Equatable {
    let householdID: UUID
    let listID: UUID
    let itemIDs: Set<UUID>
}

/// Captures one displayed grocery occurrence so a stale swipe cannot remove a replacement.
struct CatalogNeedRemovalTarget: Equatable {
    let needID: UUID
    let revision: Int64
    let householdID: UUID
    let listID: UUID
}

/// Whether a catalog item already has a current need. Add to Groceries results and the item
/// editor's suggestions share this wording so the two lists describe an item the same way.
enum CatalogNeedStatus: Equatable {
    case notNeeded
    case onList
    case inCart

    @MainActor
    init(activeNeed: Need?, personalCart: PersonalCartPresentation?) {
        guard let activeNeed else {
            self = .notNeeded
            return
        }
        self = (personalCart?.contains(activeNeed.id) ?? activeNeed.carted) ? .inCart : .onList
    }

    /// Searching the catalog already implies an item is saved there, so only a current need
    /// has a label. Rows show it beside the name with `ShoppingStatusRowLabel`.
    var label: String? {
        switch self {
        case .notNeeded: nil
        case .onList: "On grocery list"
        case .inCart: "In cart"
        }
    }

    /// The row's spoken value: the item's saved details, then its need state. Store summaries
    /// already use commas, so a middle dot keeps the state from sounding like another store.
    func accessibilityValue(details: String) -> String {
        [details, label].compactMap { $0 }.joined(separator: " · ")
    }
}

/// What one captured Catalog add of a single item does next. A refusal carries the reason
/// shown to the user, so no caller can mistake it for a completed add.
enum CatalogIndividualAddStep: Equatable {
    case apply
    case openExisting
    case confirmNeedAgain
    case refuse(String)

    /// A row Add reports an item already on the list; the editor's Save and Add opens it.
    init(entry: CatalogAddEntry?, opensExisting: Bool) {
        guard let entry else {
            self = .refuse("This catalog item is no longer available.")
            return
        }
        if !opensExisting, entry.needID != nil {
            self = .refuse("Already on the grocery list")
            return
        }
        switch entry.disposition {
        case .add: self = .apply
        case .focusExisting: self = .openExisting
        case .needAgain: self = .confirmNeedAgain
        case .archived: self = .refuse("Restore this catalog item before adding it.")
        case .ineligible: self = .refuse("This item is not available for the selected store.")
        case .outsideFilters: self = .refuse("It doesn’t match the current filters.")
        }
    }
}
