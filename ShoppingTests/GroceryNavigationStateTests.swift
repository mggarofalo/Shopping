import XCTest
import Combine
import CoreData
@testable import Shopping

@MainActor
final class GroceryNavigationStateTests: XCTestCase {
    func testStoreShareTextNormalizesNewlinesWithoutAddingHeadingsOrDeduplicatingOccurrences() {
        XCTAssertEqual(GroceryStoreShareText.lines(names: ["Milk", "Bananas"]), "Milk\nBananas")
        XCTAssertEqual(GroceryStoreShareText.lines(names: [" Café\r\n au lait ", "Bread\u{2028}rolls", "🍎 Apples", "Milk", "Milk"]),
                       "Café au lait\nBread rolls\n🍎 Apples\nMilk\nMilk")
        XCTAssertEqual(GroceryStoreShareText.lines(names: ["", " ", "\n"]), "")
        XCTAssertEqual(GroceryStoreShareText.lines(names: []), "")
    }

    func testStoreShareIncludesAllEligibleOutstandingNamesDespiteSearchAndCategoryFilters() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold()
        let costco = try service.createStore(name: "Costco", householdID: home.householdID)
        let other = try service.createStore(name: "Other", householdID: home.householdID)
        let category = try service.createCategory(name: "Dairy", householdID: home.householdID)
        let milk = try service.createItem(name: "Milk", categoryID: category, storeIDs: [costco],
                                          householdID: home.householdID, anyStore: false)
        let milkNeed = try service.addRememberedNeed(itemID: milk, listID: home.listID, quantity: 2, notes: "Do not share notes")
        _ = try service.addOneTimeNeed(title: "Bananas", listID: home.listID)
        _ = try service.addOneTimeNeed(title: "Other store only", storeIDs: [other], anyStore: false, listID: home.listID)
        let narrowed = try service.groceryNeedProjection(householdID: home.householdID, listID: home.listID,
            filter: GroceryNeedFilter(purchase: PurchaseFilter(selectedStoreID: costco), text: "Milk", categoryID: category))
        XCTAssertEqual(narrowed.matchingNeedIDs, [milkNeed])

        let context = persistence.simulationContext()
        try context.performAndWait {
            let needs = try context.fetch(Need.fetchRequest())
            let stores = try context.fetch(Store.fetchRequest())
            let categories = try context.fetch(Shopping.Category.fetchRequest())
            let household = try XCTUnwrap(context.fetch(Household.fetchRequest()).first)
            let eligible = narrowed.shareableNeedIDs(for: costco, excluding: [])
            let text = GroceryStoreShareText.text(outstandingNeeds: needs.filter { eligible.contains($0.id) }, selectedStoreID: costco,
                activeStores: stores, categories: categories, household: household)
            XCTAssertEqual(text, "Milk\nBananas", "Keep category order without category headings; ignore narrower view filters")
            XCTAssertEqual(GroceryStoreShareText.text(outstandingNeeds: needs, selectedStoreID: nil,
                activeStores: stores, categories: categories, household: household), "")
            XCTAssertEqual(GroceryStoreShareText.text(outstandingNeeds: needs, selectedStoreID: UUID(),
                activeStores: stores, categories: categories, household: household), "")
            XCTAssertEqual(GroceryStoreShareText.text(outstandingNeeds: [], selectedStoreID: costco,
                activeStores: stores, categories: categories, household: household), "")
            let selectedStore = try XCTUnwrap(stores.first { $0.id == costco })
            selectedStore.isArchived = true
            XCTAssertEqual(GroceryStoreShareText.text(outstandingNeeds: needs, selectedStoreID: costco,
                activeStores: stores, categories: categories, household: household), "")
        }
    }

    func testNavigationFetchRequestRemainsEntitySafeWithTwoRetainedModels() throws {
        let firstPersistence = try PersistenceController(inMemory: true)
        let secondPersistence = try PersistenceController(inMemory: true)
        let firstService = NeedService(persistence: firstPersistence)
        let secondService = NeedService(persistence: secondPersistence)
        let firstSelection = try firstService.createHousehold(name: "First")
        let secondSelection = try secondService.createHousehold(name: "Second")
        _ = try firstService.createStore(name: "Costco", householdID: firstSelection.householdID)
        _ = try secondService.createStore(name: "Publix", householdID: secondSelection.householdID)

        let firstController = NSFetchedResultsController(
            fetchRequest: NavigationFetchRequests.stores(),
            managedObjectContext: firstPersistence.container.viewContext,
            sectionNameKeyPath: nil,
            cacheName: nil
        )
        let secondController = NSFetchedResultsController(
            fetchRequest: NavigationFetchRequests.stores(),
            managedObjectContext: secondPersistence.container.viewContext,
            sectionNameKeyPath: nil,
            cacheName: nil
        )

        XCTAssertNoThrow(try firstController.performFetch())
        XCTAssertNoThrow(try secondController.performFetch())
        XCTAssertEqual(firstController.fetchedObjects?.map { $0.name }, ["Costco"])
        XCTAssertEqual(secondController.fetchedObjects?.map { $0.name }, ["Publix"])
    }

    func testFiltersPersistPerHouseholdAndRestoreIndependently() throws {
        let suite = "GroceryNavigationStateTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let firstHousehold = UUID()
        let secondHousehold = UUID()
        let costco = UUID()
        let publix = UUID()

        let state = GroceryNavigationState(defaults: defaults, keyPrefix: "test.filter")
        state.configure(householdID: firstHousehold, activeStoreIDs: [costco, publix])
        state.selectStore(costco)
        state.setIncluded(true, storeID: publix)
        state.urgentOnly = true
        let category = UUID()
        state.configure(
            householdID: firstHousehold,
            activeStoreIDs: [costco, publix],
            activeCategoryIDs: [category]
        )
        state.categoryID = category
        state.configure(householdID: secondHousehold, activeStoreIDs: [publix])
        XCTAssertNil(state.selectedStoreID)
        XCTAssertTrue(state.includedStoreIDs.isEmpty)

        state.configure(householdID: firstHousehold, activeStoreIDs: [costco, publix], activeCategoryIDs: [category])
        XCTAssertEqual(state.selectedStoreID, costco)
        XCTAssertEqual(state.includedStoreIDs, [publix])
        XCTAssertTrue(state.urgentOnly)
        XCTAssertEqual(state.categoryID, category)
    }

    func testNeedFilterCarriesTheViewForGroceriesAndInCart() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let household = UUID(), costco = UUID(), publix = UUID(), aldi = UUID(), category = UUID()
        let state = GroceryNavigationState(defaults: defaults, keyPrefix: "test.filter")
        state.configure(householdID: household, activeStoreIDs: [costco, publix, aldi], activeCategoryIDs: [category])
        XCTAssertEqual(state.needFilter(carted: nil), GroceryNeedFilter())
        XCTAssertEqual(state.needFilter(carted: true), GroceryNeedFilter(carted: true))

        state.selectStore(costco)
        state.setIncluded(true, storeID: publix)
        state.setExcluded(true, storeID: aldi)
        state.searchText = "milk"
        state.categoryID = category
        state.urgentOnly = true
        let purchase = PurchaseFilter(selectedStoreID: costco, includedStoreIDs: [publix], excludedStoreIDs: [aldi])
        XCTAssertEqual(state.needFilter(carted: nil), GroceryNeedFilter(purchase: purchase, text: "milk",
            categoryID: category, urgency: NeedUrgency.urgent.rawValue))
        XCTAssertEqual(state.needFilter(carted: true), GroceryNeedFilter(purchase: purchase, text: "milk",
            categoryID: category, carted: true, urgency: NeedUrgency.urgent.rawValue))
    }

    func testIsNarrowedByEachPartOfTheViewAndResetViewClearsThemAll() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let household = UUID(), costco = UUID(), category = UUID()
        let state = GroceryNavigationState(defaults: defaults, keyPrefix: "test.filter")
        state.configure(householdID: household, activeStoreIDs: [costco], activeCategoryIDs: [category])
        XCTAssertFalse(state.isNarrowed)

        let narrowings: [(String, (GroceryNavigationState) -> Void)] = [
            ("search", { $0.searchText = "milk" }),
            ("selected store", { $0.selectStore(costco) }),
            ("included store", { $0.setIncluded(true, storeID: costco) }),
            ("excluded store", { $0.setExcluded(true, storeID: costco) }),
            ("urgent", { $0.urgentOnly = true }),
            ("category", { $0.categoryID = category }),
        ]
        for (name, narrow) in narrowings {
            narrow(state)
            XCTAssertTrue(state.isNarrowed, name)
            state.resetView()
            XCTAssertFalse(state.isNarrowed, name)
        }

        narrowings.forEach { $0.1(state) }
        state.resetView()
        XCTAssertEqual(state.searchText, "")
        XCTAssertNil(state.selectedStoreID)
        XCTAssertEqual(state.needFilter(carted: nil), GroceryNeedFilter())
        let relaunched = GroceryNavigationState(defaults: defaults, keyPrefix: "test.filter")
        relaunched.configure(householdID: household, activeStoreIDs: [costco], activeCategoryIDs: [category])
        XCTAssertFalse(relaunched.isNarrowed, "the reset view is saved")
    }

    func testSelectionConfigureAlwaysDerivesTheHomeNamespace() throws {
        let suite = "GroceryNavigationStateTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let graph = HomeGraphIdentity(storeIdentifier: "private", rootURI: "x-coredata://" + UUID().uuidString,
                                      householdID: UUID(), listID: UUID())
        let session = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.shopping",
            environment: "Development", accountRecordName: "A")
        let scope = ActiveHomeScope(session: session, graph: graph)
        let scoped = PersistenceSelection(householdID: graph.householdID, listID: graph.listID, homeScope: scope)
        let unscoped = PersistenceSelection(householdID: graph.householdID, listID: graph.listID)
        let store = UUID()

        let state = GroceryNavigationState(defaults: defaults, keyPrefix: "test.filter")
        state.configure(selection: scoped, activeStoreIDs: [store], activeCategoryIDs: [])
        state.selectStore(store)
        XCTAssertNotNil(defaults.data(forKey: "test.filter.scope.\(scope.preferenceNamespace)"))
        XCTAssertNil(defaults.data(forKey: "test.filter.\(graph.householdID.uuidString.lowercased())"))

        state.configure(selection: unscoped, activeStoreIDs: [store], activeCategoryIDs: [])
        XCTAssertNil(state.selectedStoreID, "a selection without a home scope uses the household key")
        state.configure(selection: scoped, activeStoreIDs: [store], activeCategoryIDs: [])
        XCTAssertEqual(state.selectedStoreID, store)
    }

    /// Groceries and In cart share one navigation state; opening In cart reconfigures it with
    /// the same selection and must keep the view. The selection names an active home: a
    /// configure that dropped its namespace would switch saved views and clear the search.
    func testFiltersAndSearchSurviveOpeningInCart() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let session = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.navigation",
            environment: "Development", accountRecordName: "alice")
        let graph = HomeGraphIdentity(storeIdentifier: "one", rootURI: "x-coredata://one/root",
            householdID: UUID(), listID: UUID())
        let selection = PersistenceSelection(householdID: graph.householdID, listID: graph.listID,
            homeScope: ActiveHomeScope(session: session, graph: graph))
        let store = UUID(), category = UUID()
        let state = GroceryNavigationState(defaults: defaults, keyPrefix: "test.filter")
        state.configure(selection: selection, activeStoreIDs: nil, activeCategoryIDs: [])
        state.configure(selection: selection, activeStoreIDs: [store], activeCategoryIDs: [category])
        state.selectStore(store)
        state.categoryID = category
        state.searchText = "milk"
        let groceries = state.needFilter(carted: nil)

        state.configure(selection: selection, activeStoreIDs: [store], activeCategoryIDs: [category])
        XCTAssertEqual(state.needFilter(carted: true), GroceryNeedFilter(purchase: groceries.purchase,
            text: "milk", categoryID: category, carted: true))
        XCTAssertTrue(state.isNarrowed)
    }

    func testSearchIsSharedAcrossGroceryDestinationsButResetsForAnotherHousehold() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let firstHousehold = UUID()
        let secondHousehold = UUID()
        let state = GroceryNavigationState(defaults: defaults, keyPrefix: "test.filter")

        state.configure(householdID: firstHousehold, activeStoreIDs: [])
        state.searchText = "milk"
        state.configure(householdID: firstHousehold, activeStoreIDs: [])
        XCTAssertEqual(state.searchText, "milk")

        state.configure(householdID: secondHousehold, activeStoreIDs: [])
        XCTAssertEqual(state.searchText, "")
    }

    /// SHOPPING-415: an unresolved list has no known active stores; it must not erase the saved view.
    func testUnresolvedListKeepsTheSavedView() throws {
        let suite = "GroceryNavigationStateTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let household = UUID(), costco = UUID(), publix = UUID(), category = UUID()
        let state = GroceryNavigationState(defaults: defaults, keyPrefix: "test.filter")
        state.configure(householdID: household, activeStoreIDs: [costco, publix], activeCategoryIDs: [category])
        state.selectStore(costco)
        state.setIncluded(true, storeID: publix)
        state.categoryID = category

        state.configure(householdID: household, activeStoreIDs: nil)
        XCTAssertEqual(state.selectedStoreID, costco)
        XCTAssertEqual(state.includedStoreIDs, [publix])
        XCTAssertEqual(state.categoryID, category)

        let relaunched = GroceryNavigationState(defaults: defaults, keyPrefix: "test.filter")
        relaunched.configure(householdID: household, activeStoreIDs: nil)
        XCTAssertEqual(relaunched.selectedStoreID, costco)
        XCTAssertEqual(relaunched.categoryID, category)
        relaunched.configure(householdID: household, activeStoreIDs: [publix], activeCategoryIDs: [category])
        XCTAssertNil(relaunched.selectedStoreID, "a resolved list still drops an inactive store")
        XCTAssertEqual(relaunched.categoryID, category)
    }

    func testSanitizeRemovesMissingAndArchivedStoreIDs() throws {
        let suite = "GroceryNavigationStateTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let household = UUID()
        let active = UUID()
        let removed = UUID()
        let state = GroceryNavigationState(defaults: defaults, keyPrefix: "test.filter")
        state.configure(householdID: household, activeStoreIDs: [active, removed])
        state.selectStore(removed)
        state.setIncluded(true, storeID: removed)
        state.setExcluded(true, storeID: active)

        state.sanitize(activeStoreIDs: [active])
        XCTAssertNil(state.selectedStoreID)
        XCTAssertTrue(state.includedStoreIDs.isEmpty)
        XCTAssertEqual(state.excludedStoreIDs, [active])

        let restored = GroceryNavigationState(defaults: defaults, keyPrefix: "test.filter")
        restored.configure(householdID: household, activeStoreIDs: [active])
        XCTAssertNil(restored.selectedStoreID)
        XCTAssertEqual(restored.excludedStoreIDs, [active])
    }

    /// Screens sanitize on every store change, including CloudKit merges (SHOPPING-272).
    func testSanitizeWithValidFiltersPublishesNothing() throws {
        let suite = "GroceryNavigationStateTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UUID()
        let category = UUID()
        let state = GroceryNavigationState(defaults: defaults, keyPrefix: "test.filter")
        state.configure(householdID: UUID(), activeStoreIDs: [store], activeCategoryIDs: [category])
        state.selectStore(store)
        state.setIncluded(true, storeID: store)
        state.categoryID = category
        var publications = 0
        let observation = state.objectWillChange.sink { publications += 1 }
        defer { observation.cancel() }

        state.sanitize(activeStoreIDs: [store], activeCategoryIDs: [category])
        XCTAssertEqual(publications, 0)
        XCTAssertEqual(state.selectedStoreID, store)
        XCTAssertEqual(state.includedStoreIDs, [store])
        XCTAssertEqual(state.categoryID, category)
    }

    func testIncludeAndExcludeRemainIndependentAndExclusionWins() {
        let state = GroceryNavigationState(defaults: UserDefaults(suiteName: UUID().uuidString)!, keyPrefix: "test.filter")
        let household = UUID()
        let store = UUID()
        state.configure(householdID: household, activeStoreIDs: [store])
        state.setIncluded(true, storeID: store)
        XCTAssertEqual(state.activeFilterCount, 1)
        state.setExcluded(true, storeID: store)
        XCTAssertTrue(state.includedStoreIDs.contains(store))
        XCTAssertTrue(state.excludedStoreIDs.contains(store))
        state.urgentOnly = true
        XCTAssertEqual(state.activeFilterCount, 3)
        XCTAssertFalse(PurchaseFilter(includedStoreIDs: [store], excludedStoreIDs: [store]).matches(
            PurchaseRuleValue(explicitStoreIDs: [store], anyStore: false),
            activeStoreIDs: [store]
        ))
    }

    func testUrgencyCompositionCannotWidenSelectedStoreEligibility() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let costco = try service.createStore(name: "Costco", householdID: selection.householdID)
        let publix = try service.createStore(name: "Publix", householdID: selection.householdID)
        let item = try service.createItem(
            name: "Granola", storeIDs: [costco], householdID: selection.householdID, anyStore: false
        )
        let need = try service.addRememberedNeed(itemID: item, listID: selection.listID, urgency: .urgent)

        let before = try service.allActiveNeedIDs(householdID: selection.householdID)
        XCTAssertEqual(try service.filteredActiveNeedIDs(
            householdID: selection.householdID,
            filter: GroceryNeedFilter(
                purchase: PurchaseFilter(selectedStoreID: publix),
                urgency: NeedUrgency.urgent.rawValue
            )
        ), [])
        XCTAssertEqual(try service.filteredActiveNeedIDs(
            householdID: selection.householdID,
            filter: GroceryNeedFilter(
                purchase: PurchaseFilter(selectedStoreID: costco),
                urgency: NeedUrgency.urgent.rawValue
            )
        ), [need])
        XCTAssertEqual(try service.allActiveNeedIDs(householdID: selection.householdID), before)
    }

    func testPurchaseRuleLabelsShowExplicitActiveStoresWithoutArchivedContradictions() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let costco = try service.createStore(name: "Costco", householdID: selection.householdID)
        let closed = try service.createStore(name: "Closed Market", householdID: selection.householdID)
        let anyItem = try service.createItem(
            name: "Bananas", storeIDs: [costco], householdID: selection.householdID, anyStore: true
        )
        let rememberedAny = try service.addRememberedNeed(itemID: anyItem, listID: selection.listID)
        let oneTimeAny = try service.addOneTimeNeed(
            title: "Party cups", storeIDs: [costco], anyStore: true, listID: selection.listID
        )
        let archivedOnlyItem = try service.createItem(
            name: "Old favorite", storeIDs: [closed], householdID: selection.householdID, anyStore: false
        )
        let archivedOnly = try service.addRememberedNeed(itemID: archivedOnlyItem, listID: selection.listID)
        let mixedItem = try service.createItem(
            name: "Rice", storeIDs: [costco, closed], householdID: selection.householdID, anyStore: false
        )
        let mixed = try service.addRememberedNeed(itemID: mixedItem, listID: selection.listID)
        try service.setStoreArchived(true, storeID: closed, householdID: selection.householdID)

        let context = persistence.simulationContext()
        try context.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id IN %@", [rememberedAny, oneTimeAny, archivedOnly, mixed])
            let needs = try context.fetch(request)
            func need(_ id: UUID) throws -> Need { try XCTUnwrap(needs.first { $0.id == id }) }
            let remembered = try need(rememberedAny)
            let oneTime = try need(oneTimeAny)
            let archived = try need(archivedOnly)
            let mixedNeed = try need(mixed)

            XCTAssertEqual(GroceryPurchaseRuleLabel.text(
                anyStore: remembered.item!.anyStore,
                stores: remembered.item!.stores ?? [],
                activeStores: Array(remembered.item!.stores ?? []).filter { !$0.isArchived }
            ), "Any store, Costco")
            XCTAssertEqual(GroceryPurchaseRuleLabel.text(
                anyStore: oneTime.oneTimeAnyStore,
                stores: oneTime.oneTimeStores ?? [],
                activeStores: Array(oneTime.oneTimeStores ?? []).filter { !$0.isArchived }
            ), "Any store, Costco")
            XCTAssertNil(GroceryPurchaseRuleLabel.text(
                anyStore: archived.item!.anyStore,
                stores: archived.item!.stores ?? [],
                activeStores: []
            ))
            XCTAssertTrue(GroceryRowScope.needsStore(archived))
            XCTAssertEqual(GroceryPurchaseRuleLabel.text(
                anyStore: mixedNeed.item!.anyStore,
                stores: mixedNeed.item!.stores ?? [],
                activeStores: Array(mixedNeed.item!.stores ?? []).filter { !$0.isArchived }
            ), "Costco")
            XCTAssertFalse(GroceryRowScope.needsStore(mixedNeed))
        }
    }

    func testSavedFilterWithoutCategoryDecodesAndCategorySanitizesWhenRemoved() throws {
        let suite = "GroceryNavigationStateTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let household = UUID(), store = UUID(), category = UUID()
        let keyPrefix = "test.compatibility"
        let legacy = """
        {"selectedStoreID":null,"includedStoreIDs":["\(store.uuidString)"],"excludedStoreIDs":[],"urgentOnly":true}
        """.data(using: .utf8)!
        defaults.set(legacy, forKey: "\(keyPrefix).\(household.uuidString.lowercased())")

        let state = GroceryNavigationState(defaults: defaults, keyPrefix: keyPrefix)
        state.configure(householdID: household, activeStoreIDs: [store], activeCategoryIDs: [category])
        XCTAssertEqual(state.includedStoreIDs, [store])
        XCTAssertTrue(state.urgentOnly)
        XCTAssertNil(state.categoryID)

        state.categoryID = category
        XCTAssertEqual(state.activeFilterCount, 3)
        state.sanitize(activeStoreIDs: [store], activeCategoryIDs: [])
        XCTAssertNil(state.categoryID)
        XCTAssertEqual(state.activeFilterCount, 2)
        state.resetFilters()
        XCTAssertEqual(state.activeFilterCount, 0)
    }

    func testCanonicalProjectionRejectsDuplicateHouseholdListStoreAndNeedIdentities() throws {
        let persistence = try PersistenceController(
            storeURL: temporaryStoreURL(), additionalStoreURLs: [temporaryStoreURL()]
        )
        let service = NeedService(persistence: persistence)
        let local = try service.createHousehold()
        _ = try service.createStore(name: "Local", householdID: local.householdID)
        _ = try service.addOneTimeNeed(title: "Local need", listID: local.listID)
        try insertSecondaryGraph(
            householdID: local.householdID,
            listID: UUID(),
            storeID: UUID(),
            needID: UUID(),
            persistence: persistence
        )

        let context = persistence.simulationContext()
        try context.performAndWait {
            let selection = PersistenceSelection(householdID: local.householdID, listID: local.listID)
            XCTAssertNil(GroceryRowScope.canonicalList(
                try context.fetch(GroceryList.fetchRequest()),
                households: try context.fetch(Household.fetchRequest()),
                selection: selection
            ), "A duplicated household identity makes the selected graph ambiguous")
        }

        let isolated = try PersistenceController(
            storeURL: temporaryStoreURL(), additionalStoreURLs: [temporaryStoreURL()]
        )
        let isolatedService = NeedService(persistence: isolated)
        let selected = try isolatedService.createHousehold()
        let selectedStore = try isolatedService.createStore(name: "Selected", householdID: selected.householdID)
        let selectedNeed = try isolatedService.addOneTimeNeed(
            title: "Selected need", storeIDs: [selectedStore], anyStore: false, listID: selected.listID
        )
        try insertSecondaryGraph(
            householdID: UUID(),
            listID: UUID(),
            storeID: selectedStore,
            needID: selectedNeed,
            persistence: isolated
        )
        let isolatedContext = isolated.simulationContext()
        try isolatedContext.performAndWait {
            let list = try XCTUnwrap(GroceryRowScope.canonicalList(
                try isolatedContext.fetch(GroceryList.fetchRequest()),
                households: try isolatedContext.fetch(Household.fetchRequest()),
                selection: PersistenceSelection(householdID: selected.householdID, listID: selected.listID)
            ))
            let activeStores = GroceryRowScope.validStores(
                try isolatedContext.fetch(Store.fetchRequest()), canonicalList: list
            ).filter { !$0.isArchived }
            XCTAssertTrue(activeStores.isEmpty, "A duplicate Store UUID must not expose either row")
            XCTAssertTrue(GroceryRowScope.validNeeds(
                try isolatedContext.fetch(Need.fetchRequest()), canonicalList: list
            ).isEmpty, "A duplicate occurrence UUID must not alias a selected-list row")
            let localNeed = try XCTUnwrap(
                list.needs?.first(where: { $0.objectID.persistentStore == list.objectID.persistentStore })
            )
            XCTAssertTrue(GroceryRowScope.needsStore(localNeed, activeStores: activeStores))
            XCTAssertNil(GroceryPurchaseRuleLabel.text(
                anyStore: localNeed.oneTimeAnyStore,
                stores: localNeed.oneTimeStores ?? [],
                activeStores: activeStores
            ))
        }
    }

    func testDuplicateForeignCategoryIdentityGroupsOwnUrgentNeedAsUnavailableWithoutMutation() throws {
        let persistence = try PersistenceController(
            storeURL: temporaryStoreURL(), additionalStoreURLs: [temporaryStoreURL()]
        )
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let categoryID = try service.createCategory(name: "Produce", householdID: selection.householdID)
        let itemID = try service.createItem(
            name: "Apples", categoryID: categoryID, householdID: selection.householdID
        )
        let needID = try service.addRememberedNeed(
            itemID: itemID,
            listID: selection.listID,
            quantity: 4,
            notes: "Honeycrisp",
            urgency: .urgent
        )
        try insertSecondaryCategory(id: categoryID, persistence: persistence)

        let context = persistence.simulationContext()
        try context.performAndWait {
            let list = try XCTUnwrap(GroceryRowScope.canonicalList(
                try context.fetch(GroceryList.fetchRequest()),
                households: try context.fetch(Household.fetchRequest()),
                selection: PersistenceSelection(
                    householdID: selection.householdID,
                    listID: selection.listID
                )
            ))
            let allCategories = try context.fetch(Shopping.Category.fetchRequest())
            let categories = GroceryRowScope.validCategories(
                allCategories,
                canonicalList: list
            )
            XCTAssertTrue(categories.isEmpty, "A globally duplicated category UUID cannot identify either row")
            let needRequest = Need.fetchRequest()
            needRequest.predicate = NSPredicate(format: "id == %@", needID as CVarArg)
            let need = try XCTUnwrap(context.fetch(needRequest).first)
            let groups = CategoryGrouping.groups(
                needs: [need],
                categories: allCategories,
                household: list.household
            )

            XCTAssertEqual(groups.map(\.urgency), [.urgent])
            XCTAssertEqual(groups[0].categories.map(\.title), ["Unavailable category"])
            XCTAssertEqual(groups[0].categories[0].needs.map(\.id), [needID])
            XCTAssertEqual(need.quantity, 4)
            XCTAssertEqual(need.notes, "Honeycrisp")
            XCTAssertEqual(need.urgency, NeedUrgency.urgent.rawValue)
            XCTAssertEqual(need.item?.category?.id, categoryID, "Presentation grouping must not mutate the relationship")
        }
    }
    func testAddScopeKeepsPresentedStoreAndRejectsArchiveWithoutCreatingNeed() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let storeID = try service.createStore(name: "Costco", householdID: selection.householdID)
        let scope = GroceryAddScope(
            householdID: selection.householdID,
            listID: selection.listID,
            selectedStoreID: storeID,
            selectedStoreName: "Costco"
        )
        let navigation = GroceryNavigationState(defaults: UserDefaults(suiteName: UUID().uuidString)!, keyPrefix: "test.filter")
        navigation.configure(householdID: selection.householdID, activeStoreIDs: [storeID])
        navigation.selectStore(storeID)
        try service.setStoreArchived(true, storeID: storeID, householdID: selection.householdID)
        navigation.sanitize(activeStoreIDs: [])

        XCTAssertNil(navigation.selectedStoreID)
        XCTAssertEqual(scope.selectedStoreID, storeID, "The presented draft keeps its original store scope")
        XCTAssertThrowsError(try service.addOneTimeNeed(
            title: "Milk", storeIDs: [try XCTUnwrap(scope.selectedStoreID)], anyStore: false, listID: selection.listID
        )) { XCTAssertEqual($0 as? NeedServiceError, .storeNotFound) }
        XCTAssertTrue(try service.allActiveNeedIDs(householdID: selection.householdID).isEmpty)

        let anyStoreID = try service.addOneTimeNeed(title: "Milk", storeIDs: [], anyStore: true, listID: selection.listID)
        XCTAssertEqual(try service.allActiveNeedIDs(householdID: selection.householdID), [anyStoreID])
    }

    private func insertSecondaryGraph(
        householdID: UUID,
        listID: UUID,
        storeID: UUID,
        needID: UUID,
        persistence: PersistenceController
    ) throws {
        let secondary = try XCTUnwrap(persistence.container.persistentStoreCoordinator.persistentStores.last)
        let context = persistence.simulationContext()
        try context.performAndWait {
            let household = NSEntityDescription.insertNewObject(forEntityName: "Household", into: context) as! Household
            household.id = householdID
            household.name = "Imported"
            context.assign(household, to: secondary)
            let list = NSEntityDescription.insertNewObject(forEntityName: "GroceryList", into: context) as! GroceryList
            list.id = listID
            context.assign(list, to: secondary)
            list.household = household
            let store = NSEntityDescription.insertNewObject(forEntityName: "Store", into: context) as! Store
            store.id = storeID
            store.name = "Imported store"
            store.displayOrder = 0
            store.isArchived = false
            context.assign(store, to: secondary)
            store.household = household
            let need = NSEntityDescription.insertNewObject(forEntityName: "Need", into: context) as! Need
            need.id = needID
            need.kind = NeedKind.oneTime.rawValue
            need.title = "Imported need"
            need.notes = ""
            need.quantity = 1
            need.carted = false
            need.urgency = NeedUrgency.normal.rawValue
            need.revision = 0
            need.archived = false
            need.oneTimeAnyStore = true
            context.assign(need, to: secondary)
            need.list = list
            try context.save()
        }
    }

    private func insertSecondaryCategory(id: UUID, persistence: PersistenceController) throws {
        let secondary = try XCTUnwrap(persistence.container.persistentStoreCoordinator.persistentStores.last)
        let context = persistence.simulationContext()
        try context.performAndWait {
            let household = NSEntityDescription.insertNewObject(forEntityName: "Household", into: context) as! Household
            household.id = UUID()
            household.name = "Foreign"
            context.assign(household, to: secondary)
            let list = NSEntityDescription.insertNewObject(forEntityName: "GroceryList", into: context) as! GroceryList
            list.id = UUID()
            context.assign(list, to: secondary)
            list.household = household
            let category = NSEntityDescription.insertNewObject(forEntityName: "Category", into: context) as! Shopping.Category
            category.id = id
            category.name = "Foreign duplicate"
            category.displayOrder = 0
            context.assign(category, to: secondary)
            category.household = household
            try context.save()
        }
    }

    private func temporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoppingNavigationTests-\(UUID().uuidString).sqlite")
    }


}
