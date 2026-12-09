import CoreData
import SwiftUI
import UIKit

enum NavigationFetchRequests {
    static func stores() -> NSFetchRequest<Store> {
        let request = configured(Store.fetchRequest(), sortKey: "displayOrder")
        request.sortDescriptors?.append(NSSortDescriptor(key: "id", ascending: true))
        return request
    }

    static func needs() -> NSFetchRequest<Need> {
        configured(Need.fetchRequest(), sortKey: "title")
    }

    static func clearOperations() -> NSFetchRequest<ClearOperation> {
        configured(ClearOperation.fetchRequest(), sortKey: "createdAt", ascending: false)
    }

    static func items() -> NSFetchRequest<Item> {
        configured(Item.fetchRequest(), sortKey: "name")
    }

    static func categories() -> NSFetchRequest<Category> {
        let request = configured(Category.fetchRequest(), sortKey: "displayOrder")
        request.sortDescriptors?.append(NSSortDescriptor(key: "id", ascending: true))
        return request
    }

    static func people() -> NSFetchRequest<Person> {
        let request = configured(Person.fetchRequest(), sortKey: "displayOrder")
        request.sortDescriptors?.append(NSSortDescriptor(key: "id", ascending: true))
        return request
    }

    static func lists() -> NSFetchRequest<GroceryList> {
        configured(GroceryList.fetchRequest(), sortKey: "id")
    }

    static func households() -> NSFetchRequest<Household> {
        configured(Household.fetchRequest(), sortKey: "id")
    }

    private static func configured<Result: NSFetchRequestResult>(
        _ request: NSFetchRequest<Result>,
        sortKey: String,
        ascending: Bool = true
    ) -> NSFetchRequest<Result> {
        request.sortDescriptors = [NSSortDescriptor(key: sortKey, ascending: ascending)]
        return request
    }
}

/// What a grocery editor save did, so Groceries can tell an add from an edit or a cart move.
enum GroceryEditorSave: Equatable {
    case addedCatalogItem
    case addedOneTime
    case edited
    case movedOutOfCart
}

struct PendingSavedNeed {
    let id: UUID
    let scope: GroceryAddScope
    let expectsUncarted: Bool
    let originalCategoryID: UUID?
    let savedCategoryID: UUID?
    let wasEditing: Bool
    /// The save put a catalog item on the list, rather than adding a one-time grocery,
    /// editing a need or moving one out of the cart.
    let addsCatalogItem: Bool

    /// Only catalog items the user added on the app's screens are donated to Siri
    /// (SHOPPING-282); one-time groceries and cart moves never are (SHOPPING-431).
    var donatesAdd: Bool { addsCatalogItem && scope.origin == .app }

    /// The Add sheet put a catalog item on the list.
    static func catalogAdd(_ id: UUID, scope: GroceryAddScope) -> Self {
        Self(id: id, scope: scope, expectsUncarted: true, originalCategoryID: nil,
             savedCategoryID: nil, wasEditing: false, addsCatalogItem: true)
    }

    /// The editor created a grocery, saved changes to the need it opened with, or moved a
    /// suggested grocery out of the cart.
    static func editorSave(_ id: UUID, target: GroceryEditorTarget, save: GroceryEditorSave,
                           savedCategoryID: UUID?, expectsUncarted: Bool) -> Self {
        Self(id: id, scope: target.scope, expectsUncarted: expectsUncarted,
             originalCategoryID: target.originalCategoryID, savedCategoryID: savedCategoryID,
             wasEditing: target.needID != nil, addsCatalogItem: save == .addedCatalogItem)
    }

    /// Need again re-added a purchased catalog item, or only moved a need out of the cart.
    static func needAgain(_ id: UUID, scope: GroceryAddScope, savedCategoryID: UUID?, addedToList: Bool) -> Self {
        Self(id: id, scope: scope, expectsUncarted: true, originalCategoryID: nil,
             savedCategoryID: savedCategoryID, wasEditing: false, addsCatalogItem: addedToList)
    }

    /// Undoing a cart move restored a need that was already on the list.
    static func uncarted(_ id: UUID, scope: GroceryAddScope) -> Self {
        Self(id: id, scope: scope, expectsUncarted: true, originalCategoryID: nil,
             savedCategoryID: nil, wasEditing: false, addsCatalogItem: false)
    }
}

enum GroceryRowScope {
    /// Whether a grocery is still on the list. With personal carts, pass the shopper's
    /// outstanding groceries, because checkout fulfils a grocery without archiving it;
    /// without them, pass nil and an unarchived grocery is on the list.
    static func isOutstanding(_ need: Need, outstandingNeedIDs: Set<UUID>?) -> Bool {
        outstandingNeedIDs.map { $0.contains(need.id) } ?? !need.archived
    }

    static func canonicalList(
        _ lists: [GroceryList],
        households: [Household],
        selection: PersistenceSelection
    ) -> GroceryList? {
        guard let householdID = selection.householdID, let listID = selection.listID,
              householdID != PersistenceModel.unsetID, listID != PersistenceModel.unsetID else { return nil }
        let matches = lists.filter { $0.id == listID }
        let matchingHouseholds = households.filter { $0.id == householdID }
        guard matches.count == 1, matchingHouseholds.count == 1,
              matches[0].household == matchingHouseholds[0],
              let household = matches[0].household,
              let store = household.objectID.persistentStore,
              matches[0].objectID.persistentStore == store else { return nil }
        return matches[0]
    }

    static func validStores(_ stores: [Store], canonicalList: GroceryList?) -> [Store] {
        guard let household = canonicalList?.household,
              let persistentStore = household.objectID.persistentStore else { return [] }
        let counts = Dictionary(grouping: stores, by: \.id).mapValues(\.count)
        return stores.filter {
            $0.id != PersistenceModel.unsetID && counts[$0.id] == 1 &&
                $0.household == household && $0.objectID.persistentStore == persistentStore
        }
    }

    static func validCategories(_ categories: [Category], canonicalList: GroceryList?) -> [Category] {
        guard let household = canonicalList?.household,
              let persistentStore = household.objectID.persistentStore else { return [] }
        let counts = Dictionary(grouping: categories, by: \.id).mapValues(\.count)
        return categories.filter {
            $0.id != PersistenceModel.unsetID && counts[$0.id] == 1 &&
                $0.household == household && $0.objectID.persistentStore == persistentStore
        }
    }

    static func validPeople(_ people: [Person], canonicalList: GroceryList?) -> [Person] {
        guard let household = canonicalList?.household,
              let persistentStore = household.objectID.persistentStore else { return [] }
        return validPeople(people, household: household, persistentStore: persistentStore)
    }

    static func validPeople(
        _ people: [Person],
        households: [Household],
        selection: PersistenceSelection
    ) -> [Person] {
        guard let householdID = selection.householdID,
              householdID != PersistenceModel.unsetID else { return [] }
        let matches = households.filter { $0.id == householdID }
        guard matches.count == 1,
              let persistentStore = matches[0].objectID.persistentStore else { return [] }
        return validPeople(people, household: matches[0], persistentStore: persistentStore)
    }

    private static func validPeople(
        _ people: [Person], household: Household, persistentStore: NSPersistentStore
    ) -> [Person] {
        let counts = Dictionary(grouping: people, by: \.id).mapValues(\.count)
        return people.filter {
            $0.id != PersistenceModel.unsetID && counts[$0.id] == 1 &&
                $0.household == household && $0.objectID.persistentStore == persistentStore
        }
    }

    static func validItems(_ items: [Item], canonicalList: GroceryList?) -> [Item] {
        guard let household = canonicalList?.household,
              let persistentStore = household.objectID.persistentStore else { return [] }
        let counts = Dictionary(grouping: items, by: \.id).mapValues(\.count)
        return items.filter {
            $0.id != PersistenceModel.unsetID && counts[$0.id] == 1 &&
                $0.household == household && $0.objectID.persistentStore == persistentStore
        }
    }

    static func validNeeds(_ needs: [Need], canonicalList: GroceryList?) -> [Need] {
        let counts = Dictionary(grouping: needs, by: \.id).mapValues(\.count)
        return needs.filter {
            $0.id != PersistenceModel.unsetID && counts[$0.id] == 1 &&
                matches($0, canonicalList: canonicalList)
        }
    }

    static func validClearOperations(
        _ operations: [ClearOperation],
        canonicalList: GroceryList?
    ) -> [ClearOperation] {
        ClearOperationSelection.valid(operations, list: canonicalList)
    }

    static func needsStore(_ need: Need) -> Bool {
        guard let household = need.list?.household else { return true }
        let tags: Set<Store>
        let anyStore: Bool
        if let item = need.item {
            tags = item.stores ?? []
            anyStore = item.anyStore
        } else if need.kind == NeedKind.oneTime.rawValue {
            tags = need.oneTimeStores ?? []
            anyStore = need.oneTimeAnyStore
        } else {
            return true
        }
        return !anyStore && !tags.isEmpty && !tags.contains {
            !$0.isArchived && $0.id != PersistenceModel.unsetID &&
                $0.household == household && $0.objectID.persistentStore == household.objectID.persistentStore
        }
    }

    static func needsStore(_ need: Need, activeStores: [Store]) -> Bool {
        let anyStore: Bool
        let tags: Set<Store>
        if let item = need.item {
            anyStore = item.anyStore
            tags = item.stores ?? []
        } else if need.kind == NeedKind.oneTime.rawValue {
            anyStore = need.oneTimeAnyStore
            tags = need.oneTimeStores ?? []
        } else {
            return true
        }
        return !anyStore && !tags.isEmpty && activeStores.allSatisfy { !tags.contains($0) }
    }

    static func matches(_ need: Need, canonicalList: GroceryList?) -> Bool {
        guard let canonicalList else { return false }
        return need.list == canonicalList &&
            need.objectID.persistentStore == canonicalList.objectID.persistentStore
    }
}

enum GroceryDestination: Hashable { case carted, recentlyCleared }

enum GroceryPersonLabel {
    static func text(for person: Person?, people: [Person], household: Household?) -> String? {
        guard let person else { return nil }
        let identityMatches = people.filter { $0.id == person.id }
        guard person.id != PersistenceModel.unsetID,
              identityMatches.count == 1, identityMatches[0] == person,
              let household,
              person.household == household,
              person.objectID.persistentStore == household.objectID.persistentStore else {
            return "Person unavailable"
        }
        return person.isArchived ? "\(person.name) (archived)" : person.name
    }
}

enum GroceryPurchaseRuleLabel {
    static func text(anyStore: Bool, stores: Set<Store>, activeStores: [Store]) -> String? {
        let names = CatalogSuggestionPurchaseSummary.sortedStoreLabels(activeStores.filter { stores.contains($0) }.map(\.name))
        if anyStore {
            return ([CatalogSuggestionPurchaseSummary.anyStoreLabel] + names).joined(separator: ", ")
        }
        guard !names.isEmpty else { return nil }
        return names.joined(separator: ", ")
    }
}
