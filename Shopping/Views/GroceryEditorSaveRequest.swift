import Foundation

/// The write a grocery editor's Save means, captured from its form before any `await`.
///
/// There are six: edit a remembered or a one-time grocery, add a remembered or a one-time
/// grocery, and remember a one-time grocery by creating a Catalog item or by using an existing one.
enum GroceryEditorSaveRequest: Equatable {
    case editRemembered(needID: UUID, catalog: CatalogItemValues, need: RememberedNeedValues,
        personID: UUID?, allowingCatalogNameCollision: Bool)
    case editOneTime(needID: UUID, title: String, categoryID: UUID?, storeIDs: Set<UUID>, anyStore: Bool,
        need: RememberedNeedValues, personID: UUID?)
    case addRemembered(catalog: CatalogItemValues, need: RememberedNeedValues, personID: UUID?,
        allowingCatalogNameCollision: Bool)
    case addOneTime(title: String, notes: String, categoryID: UUID?, storeIDs: Set<UUID>, anyStore: Bool,
        quantity: Int64?, urgency: NeedUrgency, personID: UUID?)
    case rememberCreatingItem(needID: UUID, catalog: CatalogItemValues, need: RememberedNeedValues,
        personID: UUID?, allowingCatalogNameCollision: Bool)
    case rememberUsingItem(needID: UUID, itemID: UUID, itemCategoryID: UUID?, need: RememberedNeedValues,
        personID: UUID?)

    /// The write for `form`. `promotion` is the editor's promotion choice, if it is promoting;
    /// `existingItem` is the Catalog item chosen for `.existing`. Nil when promoting a new
    /// grocery or using an existing item with none chosen.
    init?(form: GroceryEditorForm, needID: UUID?, promotion: GroceryPromotionChoice?,
          existingItem: (id: UUID, categoryID: UUID?)?, allowingCatalogNameCollision allowDuplicate: Bool) {
        let need = RememberedNeedValues(quantity: form.quantity.map(Int64.init), purchaseNotes: form.purchaseNotes,
            urgency: form.urgency)
        let catalog = CatalogItemValues(name: form.name, notes: form.catalogNotes, categoryID: form.categoryID,
            anyStore: form.anyStore, storeIDs: form.storeIDs)
        if let promotion {
            guard let needID else { return nil }
            switch promotion {
            case .create:
                self = .rememberCreatingItem(needID: needID, catalog: catalog, need: need,
                    personID: form.personID, allowingCatalogNameCollision: allowDuplicate)
            case .existing:
                guard let existingItem else { return nil }
                self = .rememberUsingItem(needID: needID, itemID: existingItem.id,
                    itemCategoryID: existingItem.categoryID, need: need, personID: form.personID)
            }
        } else if let needID {
            self = form.remembered
                ? .editRemembered(needID: needID, catalog: catalog, need: need, personID: form.personID,
                    allowingCatalogNameCollision: allowDuplicate)
                : .editOneTime(needID: needID, title: form.name, categoryID: form.categoryID,
                    storeIDs: form.storeIDs, anyStore: form.anyStore, need: need, personID: form.personID)
        } else if form.remembered {
            self = .addRemembered(catalog: catalog, need: need, personID: form.personID,
                allowingCatalogNameCollision: allowDuplicate)
        } else {
            self = .addOneTime(title: form.name, notes: form.purchaseNotes, categoryID: form.categoryID,
                storeIDs: form.storeIDs, anyStore: form.anyStore, quantity: need.quantity, urgency: form.urgency,
                personID: form.personID)
        }
    }

    var isPromotion: Bool {
        switch self {
        case .rememberCreatingItem, .rememberUsingItem: return true
        default: return false
        }
    }

    /// What the list is told was saved.
    var save: GroceryEditorSave {
        switch self {
        case .editRemembered, .editOneTime, .rememberCreatingItem, .rememberUsingItem: return .edited
        case .addRemembered: return .addedCatalogItem
        case .addOneTime: return .addedOneTime
        }
    }

    /// The category the saved grocery is filed under.
    var savedCategoryID: UUID? {
        switch self {
        case .editRemembered(_, let catalog, _, _, _), .addRemembered(let catalog, _, _, _),
             .rememberCreatingItem(_, let catalog, _, _, _):
            return catalog.categoryID
        case .editOneTime(_, _, let categoryID, _, _, _, _), .addOneTime(_, _, let categoryID, _, _, _, _, _):
            return categoryID
        case .rememberUsingItem(_, _, let itemCategoryID, _, _):
            return itemCategoryID
        }
    }

    /// Runs the write and returns the saved need's ID.
    func run(on service: NeedService, householdID: UUID, listID: UUID) async throws -> UUID {
        switch self {
        case let .editRemembered(needID, catalog, need, personID, allowDuplicate):
            try await service.saveRememberedGrocery(
                needID: needID, householdID: householdID,
                listID: listID, catalog: catalog, need: need,
                personID: personID,
                allowingCatalogNameCollision: allowDuplicate)
            return needID
        case let .editOneTime(needID, title, categoryID, storeIDs, anyStore, need, personID):
            try await service.saveOneTimeGrocery(
                needID: needID, householdID: householdID,
                listID: listID, title: title, categoryID: categoryID, storeIDs: storeIDs,
                anyStore: anyStore, need: need, personID: personID)
            return needID
        case let .addRemembered(catalog, need, personID, allowDuplicate):
            return try await BlockingWriterWork.run {
                try service.createRememberedGrocery(householdID: householdID, listID: listID,
                    catalog: catalog, need: need, personID: personID,
                    allowingCatalogNameCollision: allowDuplicate).needID
            }
        case let .addOneTime(title, notes, categoryID, storeIDs, anyStore, quantity, urgency, personID):
            return try await BlockingWriterWork.run {
                try service.addOneTimeNeed(title: title, notes: notes, categoryID: categoryID,
                    storeIDs: storeIDs, anyStore: anyStore, quantity: quantity, urgency: urgency,
                    personID: personID, householdID: householdID, listID: listID)
            }
        case let .rememberCreatingItem(needID, catalog, need, personID, allowDuplicate):
            _ = try await BlockingWriterWork.run {
                try service.rememberOneTimeGroceryCreatingItem(
                    needID: needID, householdID: householdID, listID: listID,
                    catalog: catalog, need: need, personID: personID,
                    allowingCatalogNameCollision: allowDuplicate)
            }
            return needID
        case let .rememberUsingItem(needID, itemID, _, need, personID):
            _ = try await BlockingWriterWork.run {
                try service.rememberOneTimeGrocery(
                    needID: needID, householdID: householdID, listID: listID,
                    existingItemID: itemID, need: need, personID: personID)
            }
            return needID
        }
    }
}

/// The grocery editor's error messages.
enum GroceryEditorErrorCopy {
    /// Where the editor shows the items a name collides with, if anywhere.
    enum CollisionMatches { case above, below, none }

    static func collisionMessage(shownMatches: CollisionMatches) -> String {
        let lead = "A remembered item already has this name."
        switch shownMatches {
        case .above: return "\(lead) Choose an existing match above or explicitly create a distinct item."
        case .below: return "\(lead) Use an existing item below or explicitly create a distinct item."
        case .none: return "\(lead) Change the name or explicitly create a distinct item."
        }
    }

    /// The message for `error`. `shownCollisionMatches` says where the form shows a collision's items.
    static func message(for error: Error, shownCollisionMatches: ([UUID]) -> CollisionMatches) -> String {
        guard let serviceError = error as? NeedServiceError else { return error.localizedDescription }
        switch serviceError {
        case .catalogNameCollision(let ids):
            return collisionMessage(shownMatches: shownCollisionMatches(ids))
        case .activeRememberedNeedConflict:
            return
                "That Catalog item is already on the current list. Both items were kept; you can view the existing item or choose another Catalog item."
        case .invalidQuantity:
            return "Enter a quantity from 1 to 99, or clear it."
        case .invalidName:
            return "Enter an item name."
        case .storeNotFound, .invalidStoreIdentity:
            return "A selected store is unavailable. Choose an active store or Any store and try again."
        case .categoryNotFound:
            return "This category is unavailable. Choose another category or Uncategorized."
        case .itemArchived:
            return "This item is archived in Catalog. Restore it there before adding it again."
        case .activeRememberedNeedDuplicates, .invalidCatalogIdentity, .invalidOccurrenceIdentity:
            return
                "This item has conflicting saved records. Your draft has been kept and nothing was changed."
        case .scopeChanged, .householdNotFound, .listNotFound, .itemNotFound, .needNotFound:
            return
                "The item or household changed. Your draft has been kept; close it and reopen the current item."
        default:
            return "The item could not be saved. Your draft has been kept; try again."
        }
    }
}
