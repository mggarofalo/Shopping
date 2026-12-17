import Foundation

enum NeedServiceError: Error, Equatable {
    case householdNotFound
    case listNotFound
    case itemNotFound
    case itemArchived
    case needNotFound
    case storeNotFound
    case categoryNotFound
    case personNotFound
    case scopeChanged
    case invalidQuantity
    case invalidName
    case catalogNameCollision([UUID])
    case activeRememberedNeedConflict(UUID)
    case activeRememberedNeedDuplicates(RememberedDuplicateGroup)
    case invalidOccurrenceIdentity
    case invalidCatalogIdentity
    case invalidStoreIdentity
    case invalidPersonIdentity
    case invalidClearOperationIdentity
    case incompleteRecoveryData
    /// Personal carts own cart state; the legacy `Need.carted` flag is review evidence only.
    case legacyCartRetired
}

/// User-facing text for alerts that show `localizedDescription`. Editors may add draft-specific copy.
extension NeedServiceError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .householdNotFound: "This home is no longer available."
        case .listNotFound: "This grocery list is no longer available."
        case .itemNotFound: "This item is no longer available."
        case .itemArchived: "This item is archived in Catalog. Restore it there first."
        case .needNotFound: "This grocery is no longer on the list."
        case .storeNotFound: "A selected store is unavailable. Choose an active store or Any store."
        case .categoryNotFound: "This category is unavailable. Choose another category or Uncategorized."
        case .personNotFound: "This person is no longer available."
        case .scopeChanged: "The home or item changed while this was in progress. Try again."
        case .invalidQuantity: "Enter a quantity from 1 to 99, or clear it."
        case .invalidName: "Enter a name."
        case .catalogNameCollision: "An item with this name already exists."
        case .activeRememberedNeedConflict: "This item is already on the grocery list."
        case .activeRememberedNeedDuplicates: "This item is on the grocery list more than once. Remove one and try again."
        case .invalidOccurrenceIdentity: "This grocery has conflicting saved copies. Nothing was changed."
        case .invalidCatalogIdentity: "A catalog item has conflicting saved copies. Nothing was changed."
        case .invalidStoreIdentity: "A store has conflicting saved copies. Nothing was changed."
        case .invalidPersonIdentity: "A person has conflicting saved copies. Nothing was changed."
        case .invalidClearOperationIdentity: "These removed groceries have conflicting saved records and can’t be restored."
        case .incompleteRecoveryData: "Some details haven’t finished syncing. Try again later."
        case .legacyCartRetired: "Carts are now personal. Use My cart instead."
        }
    }
}
