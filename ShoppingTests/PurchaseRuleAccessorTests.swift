import CoreData
import Testing
@testable import Shopping

/// `Item.purchaseRule` and `Need.purchaseRule` read a saved purchase rule for the grocery list,
/// Catalog and Clear carted. The personal cart builds its own (`PersonalCartSnapshotBuilder`).
@Suite("Purchase rule accessors", .tags(.unit))
struct PurchaseRuleAccessorTests {
    /// Unsaved objects in a private context, so each test reads the rule without any service.
    private struct Graph {
        let context: NSManagedObjectContext

        func store() -> Store {
            let store = NSEntityDescription.insertNewObject(forEntityName: "Store", into: context) as! Store
            store.id = UUID()
            return store
        }

        func item(stores: Set<Store>, anyStore: Bool) -> Item {
            let item = NSEntityDescription.insertNewObject(forEntityName: "Item", into: context) as! Item
            item.id = UUID()
            item.stores = stores
            item.anyStore = anyStore
            return item
        }

        func need(kind: NeedKind, item: Item? = nil, stores: Set<Store> = [], anyStore: Bool = false) -> Need {
            let need = NSEntityDescription.insertNewObject(forEntityName: "Need", into: context) as! Need
            need.id = UUID()
            need.kind = kind.rawValue
            need.item = item
            need.oneTimeStores = stores
            need.oneTimeAnyStore = anyStore
            return need
        }
    }

    private func withGraph(_ body: (Graph) -> Void) throws {
        let persistence = try PersistenceController(inMemory: true)
        let context = persistence.container.newBackgroundContext()
        context.performAndWait { body(Graph(context: context)) }
    }

    @Test("A catalog item's rule is its explicit stores, or Any store")
    func itemRule() throws {
        try withGraph { graph in
            let a = graph.store()
            let b = graph.store()
            #expect(graph.item(stores: [a, b], anyStore: false).purchaseRule
                == PurchaseRuleValue(explicitStoreIDs: [a.id, b.id], anyStore: false))
            #expect(graph.item(stores: [a], anyStore: true).purchaseRule
                == PurchaseRuleValue(explicitStoreIDs: [a.id], anyStore: true))
            #expect(graph.item(stores: [], anyStore: false).purchaseRule.allowsAnyStore)
        }
    }

    @Test("A remembered need uses its item's rule, not its own one-time stores")
    func rememberedNeedRule() throws {
        try withGraph { graph in
            let saved = graph.item(stores: [graph.store()], anyStore: false)
            let need = graph.need(kind: .remembered, item: saved, stores: [graph.store()], anyStore: true)
            #expect(need.purchaseRule == saved.purchaseRule)
            #expect(need.purchaseRule.hasResolvedIdentity)
        }
    }

    @Test("A one-time need uses its own stores and Any store choice")
    func oneTimeNeedRule() throws {
        try withGraph { graph in
            let a = graph.store()
            #expect(graph.need(kind: .oneTime, stores: [a], anyStore: false).purchaseRule
                == PurchaseRuleValue(explicitStoreIDs: [a.id], anyStore: false, hasResolvedIdentity: true))
            #expect(graph.need(kind: .oneTime, anyStore: true).purchaseRule
                == PurchaseRuleValue(explicitStoreIDs: [], anyStore: true, hasResolvedIdentity: true))
        }
    }

    /// Only synced, converted or damaged data gives a one-time need an item. The item's rule wins,
    /// as it did before the accessor existed.
    @Test("A one-time need that has an item uses the item's rule")
    func oneTimeNeedWithItemRule() throws {
        try withGraph { graph in
            let saved = graph.item(stores: [graph.store()], anyStore: false)
            let need = graph.need(kind: .oneTime, item: saved, stores: [graph.store()], anyStore: true)
            #expect(need.purchaseRule == saved.purchaseRule)
            #expect(need.purchaseRule.hasResolvedIdentity)
        }
    }

    @Test("A remembered need whose item is missing is unresolved and never becomes Any store")
    func missingItemRule() throws {
        try withGraph { graph in
            let a = graph.store()
            let rule = graph.need(kind: .remembered, stores: [a], anyStore: true).purchaseRule
            #expect(rule == PurchaseRuleValue(explicitStoreIDs: [], anyStore: false, hasResolvedIdentity: false))
            #expect(!rule.allowsAnyStore)
            #expect(!PurchaseFilter(selectedStoreID: a.id).matches(rule, activeStoreIDs: [a.id]))
        }
    }

    /// The accessor calls any present item resolved; the grocery projection must still refuse an
    /// item from another home, so it never reaches a store view as Any store.
    @Test("The grocery projection keeps its stricter identity check for a need's item")
    func projectionRefusesAForeignItem() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold()
        let other = try service.createHousehold(name: "Other home")
        let storeID = try service.createStore(name: "Costco", householdID: home.householdID)
        let localItemID = try service.createItem(name: "Bread", householdID: home.householdID)
        let foreignItemID = try service.createItem(name: "Milk", householdID: other.householdID)
        let localNeedID = try service.addRememberedNeed(itemID: localItemID, listID: home.listID,
            householdID: home.householdID)
        let foreignNeedID = try service.addOneTimeNeed(title: "Milk", listID: home.listID)
        let context = persistence.simulationContext()
        try context.performAndWait {
            let needRequest = Need.fetchRequest()
            needRequest.predicate = NSPredicate(format: "id == %@", foreignNeedID as CVarArg)
            let itemRequest = Item.fetchRequest()
            itemRequest.predicate = NSPredicate(format: "id == %@", foreignItemID as CVarArg)
            let need = try #require(try context.fetch(needRequest).first)
            need.kind = NeedKind.remembered.rawValue
            need.item = try #require(try context.fetch(itemRequest).first)
            #expect(need.purchaseRule.allowsAnyStore, "the accessor alone would call it Any store")
            try context.save()
        }

        let projection = try service.groceryNeedProjection(householdID: home.householdID, listID: home.listID,
            filter: GroceryNeedFilter(purchase: PurchaseFilter(selectedStoreID: storeID)))
        #expect(projection.matchingNeedIDs.contains(localNeedID))
        #expect(!projection.matchingNeedIDs.contains(foreignNeedID))
    }

    @Test("An item that is present counts as resolved; stricter identity checks stay with the caller")
    func presentItemIsResolved() throws {
        try withGraph { graph in
            let orphan = graph.item(stores: [], anyStore: false)
            #expect(orphan.household == nil)
            #expect(graph.need(kind: .remembered, item: orphan).purchaseRule.hasResolvedIdentity)
        }
    }
}
