import CoreData
import XCTest
@testable import Shopping

final class CatalogFilterTests: XCTestCase {
    func testGroceryCatalogCreateNameNormalizesWhitespaceAndCapitalizesFirstCharacter() {
        let locale = Locale(identifier: "en_US_POSIX")
        XCTAssertEqual(
            GroceryCatalogAddView.proposedCatalogName(from: "  rice   vinegar  ", locale: locale),
            "Rice vinegar"
        )
        XCTAssertEqual(
            GroceryCatalogAddView.proposedCatalogName(from: "Already Named", locale: locale),
            "Already Named"
        )
        let turkish = Locale(identifier: "tr_TR")
        let compatibilitySafe = GroceryCatalogAddView.proposedCatalogName(
            from: "ıspanak", locale: turkish
        )
        XCTAssertEqual(compatibilitySafe, "ıspanak")
        XCTAssertTrue(CatalogProjection.textMatches(compatibilitySafe, query: "ıspanak"))
        XCTAssertEqual(GroceryCatalogAddView.proposedCatalogName(from: "   ", locale: locale), "")
    }

    /// SHOPPING-376: the Groceries search only seeds the sheet's search field.
    func testGroceryAddResultsFollowTheSheetsOwnSearchNotTheCarriedSearch() {
        let milk = CatalogSuggestionCandidate(id: UUID(), name: "Milk")
        let eggs = CatalogSuggestionCandidate(id: UUID(), name: "Eggs")
        let catalog = [milk, eggs]
        // Opened from Groceries searching `mil`.
        XCTAssertEqual(GroceryCatalogAddView.resultIDs(for: "mil", among: catalog), [milk.id])
        // The user replaces `mil` with `eggs`.
        XCTAssertEqual(GroceryCatalogAddView.resultIDs(for: "eggs", among: catalog), [eggs.id],
            "Eggs is found even though it doesn't match the carried-over `mil`")
        XCTAssertEqual(GroceryCatalogAddView.resultIDs(for: "", among: catalog), [milk.id, eggs.id])
    }

    func testGroceryAddSummaryNamesArchivedStoresLikeCatalogRows() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let costco = try service.createStore(name: "Costco", householdID: selection.householdID)
        let publix = try service.createStore(name: "Publix", householdID: selection.householdID)
        let archivedOnly = try service.createItem(
            name: "Paper towels", storeIDs: [costco], householdID: selection.householdID, anyStore: false
        )
        let mixed = try service.createItem(
            name: "Rice", storeIDs: [costco, publix], householdID: selection.householdID, anyStore: false
        )
        _ = try service.setStoreArchived(true, storeID: costco, householdID: selection.householdID)

        let context = persistence.container.viewContext
        let stores = try context.fetch(Store.fetchRequest())
        let items = Dictionary(uniqueKeysWithValues: try context.fetch(Item.fetchRequest()).map { ($0.id, $0) })
        let summary = { (id: UUID) in
            GroceryCatalogAddView.purchaseSummary(for: try XCTUnwrap(items[id]), validStores: stores)
        }
        // Add to Groceries reads like Catalog instead of "Unresolved purchase rules" (SHOPPING-374).
        XCTAssertEqual(try summary(archivedOnly), "Costco (archived)")
        XCTAssertEqual(try summary(mixed), "Costco (archived), Publix")
        XCTAssertEqual(try summary(mixed),
            CatalogRowModel(item: try XCTUnwrap(items[mixed]), validStores: stores).storeSummary)
    }

    func testUnicodeSafeCreateNameStillPassesSearchScopeAndAddsToList() throws {
        let persistence = try PersistenceController(storeURL: temporaryStoreURL())
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let searchText = "ıspanak"
        let proposedName = GroceryCatalogAddView.proposedCatalogName(
            from: searchText,
            locale: Locale(identifier: "tr_TR")
        )
        let itemID = try service.createItem(name: proposedName, householdID: selection.householdID)
        let constraint = CatalogAddScopeConstraint(
            purchaseFilter: PurchaseFilter(),
            categoryID: nil,
            urgentOnly: false,
            newNeedUrgency: .normal
        )

        let preview = try service.captureCatalogAdd(
            itemIDs: [itemID],
            householdID: selection.householdID,
            listID: selection.listID,
            selectedStoreID: nil,
            scopeConstraint: constraint
        )
        XCTAssertEqual(preview.addCount, 1)
        XCTAssertEqual(preview.ineligibleCount, 0)

        let result = try service.applyCatalogAdd(
            preview.token,
            renewCarted: false,
            scopeConstraint: constraint
        )
        XCTAssertEqual(result.addedNeedIDs.count, 1)
        XCTAssertEqual(result.ineligibleCount, 0)
    }

    func testCatalogProjectionUsesSettingsCategoryOrderAndDeterministicItemOrder() throws {
        let persistence = try PersistenceController(storeURL: temporaryStoreURL())
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let archivedCategory = try service.createCategory(
            name: "Archived", householdID: selection.householdID, displayOrder: 0
        )
        let produce = try service.createCategory(
            name: "Produce", householdID: selection.householdID, displayOrder: 1
        )
        let pantry = try service.createCategory(
            name: "Pantry", householdID: selection.householdID, displayOrder: 2
        )
        _ = try service.createItem(
            name: "Old favorite", categoryID: archivedCategory, householdID: selection.householdID
        )
        _ = try service.createItem(name: "Apple 10", categoryID: produce, householdID: selection.householdID)
        _ = try service.createItem(name: "Apple 2", categoryID: produce, householdID: selection.householdID)
        _ = try service.createItem(name: "Rice", categoryID: pantry, householdID: selection.householdID)
        _ = try service.createItem(name: "Loose item", householdID: selection.householdID)
        let unavailableItemID = try service.createItem(name: "Imported", householdID: selection.householdID)
        try service.setCategoryArchived(
            true,
            categoryID: archivedCategory,
            householdID: selection.householdID,
            listID: selection.listID
        )

        let context = persistence.simulationContext()
        try context.performAndWait {
            let householdRequest = Household.fetchRequest()
            householdRequest.predicate = NSPredicate(format: "id == %@", selection.householdID as CVarArg)
            let household = try XCTUnwrap(context.fetch(householdRequest).first)
            let unavailableCategory = NSEntityDescription.insertNewObject(
                forEntityName: "Category", into: context
            ) as! Shopping.Category
            unavailableCategory.id = PersistenceModel.unsetID
            unavailableCategory.name = "Imported category"
            unavailableCategory.household = household
            let unavailableItem = try XCTUnwrap(
                context.fetch(Item.fetchRequest()).first { $0.id == unavailableItemID }
            )
            unavailableItem.category = unavailableCategory

            let sections = CatalogCollectionProjection.sections(
                items: try context.fetch(Item.fetchRequest()),
                categories: try context.fetch(Shopping.Category.fetchRequest()),
                household: household
            )

            XCTAssertEqual(
                sections.map(\.title),
                ["Produce", "Pantry", "Archived", "Unavailable category", "Uncategorized"]
            )
            XCTAssertEqual(sections[0].items.map(\.name), ["Apple 2", "Apple 10"])
            XCTAssertEqual(sections[1].items.map(\.name), ["Rice"])
            XCTAssertEqual(sections[2].items.map(\.name), ["Old favorite"])
            XCTAssertEqual(sections[3].items.map(\.name), ["Imported"])
            XCTAssertEqual(sections[4].items.map(\.name), ["Loose item"])
        }
    }

    func testCatalogMetadataRoundTripsAndTagEditDoesNotChangeDemand() throws {
        let url = temporaryStoreURL()
        var householdID: UUID!, itemID: UUID!, needID: UUID!, costcoID: UUID!, publixID: UUID!
        do {
            let persistence = try PersistenceController(storeURL: url)
            let service = NeedService(persistence: persistence)
            let ids = try service.createHousehold()
            householdID = ids.householdID
            costcoID = try service.createStore(name: "Costco", householdID: householdID)
            publixID = try service.createStore(name: "Publix", householdID: householdID)
            let categoryID = try service.createCategory(name: "Frozen", householdID: householdID)
            itemID = try service.createItem(
                name: " Kirkland Strawberries 4 lb ",
                notes: " Best value ",
                categoryID: categoryID,
                storeIDs: [costcoID],
                householdID: householdID,
                anyStore: false
            )
            needID = try service.addRememberedNeed(itemID: itemID, listID: ids.listID)
            try service.setQuantity(2, needID: needID)
            try service.setCarted(true, needID: needID)
            XCTAssertEqual(
                try service.filteredActiveNeedIDs(
                    householdID: householdID,
                    filter: GroceryNeedFilter(purchase: PurchaseFilter(selectedStoreID: costcoID))
                ),
                [needID]
            )
            try service.updateItemMetadata(
                itemID: itemID,
                householdID: householdID,
                name: "Kirkland Organic Strawberries 4 lb",
                notes: "Best value",
                categoryID: categoryID,
                isArchived: false
            )
            XCTAssertEqual(
                try service.filteredActiveNeedIDs(householdID: householdID, filter: GroceryNeedFilter(text: "organic strawberries")),
                [needID]
            )
            XCTAssertEqual(
                try service.filteredActiveNeedIDs(householdID: householdID, filter: GroceryNeedFilter(text: "Kirkland Strawberries")),
                []
            )
            try service.setPurchaseRules(itemID: itemID, anyStore: false, storeIDs: [publixID])
            XCTAssertEqual(
                try service.filteredActiveNeedIDs(
                    householdID: householdID,
                    filter: GroceryNeedFilter(purchase: PurchaseFilter(selectedStoreID: costcoID))
                ),
                []
            )
            XCTAssertEqual(
                try service.filteredActiveNeedIDs(
                    householdID: householdID,
                    filter: GroceryNeedFilter(purchase: PurchaseFilter(selectedStoreID: publixID))
                ),
                [needID]
            )
        }

        let persistence = try PersistenceController(storeURL: url)
        let context = persistence.simulationContext()
        try context.performAndWait {
            let item = try self.fetchItem(itemID, context: context)
            XCTAssertEqual(item.name, "Kirkland Organic Strawberries 4 lb")
            XCTAssertEqual(item.notes, "Best value")
            XCTAssertEqual(Set(item.stores?.map(\.id) ?? []), [publixID])
            let need = try self.fetchNeed(needID, context: context)
            XCTAssertEqual(need.quantity, 2)
            XCTAssertTrue(need.carted)
            XCTAssertEqual(need.item?.id, itemID)
        }
    }

    func testCatalogAndGroceryDatasetsAndSuggestionsRemainDistinct() throws {
        let persistence = try PersistenceController(storeURL: temporaryStoreURL())
        let service = NeedService(persistence: persistence)
        let ids = try service.createHousehold()
        let storeID = try service.createStore(name: "Costco", householdID: ids.householdID)
        let activeItem = try service.createItem(name: "  Oatly   Full Fat  ", householdID: ids.householdID)
        let duplicate = try service.createItem(name: "oatly full fat", householdID: ids.householdID)
        let archivedItem = try service.createItem(
            name: "Hidden brand",
            storeIDs: [storeID],
            householdID: ids.householdID,
            anyStore: false
        )
        let rememberedNeed = try service.addRememberedNeed(itemID: archivedItem, listID: ids.listID)
        try service.updateItemMetadata(itemID: archivedItem, householdID: ids.householdID, name: "Hidden brand", notes: "", categoryID: nil, isArchived: true)
        XCTAssertEqual(try service.addRememberedNeed(itemID: archivedItem, listID: ids.listID), rememberedNeed)
        let oneTimeNeed = try service.addOneTimeNeed(title: "Party ice", listID: ids.listID)

        XCTAssertEqual(try service.catalogSuggestionNames(householdID: ids.householdID), ["Oatly Full Fat"])
        XCTAssertEqual(try service.allCatalogItemIDs(householdID: ids.householdID), [activeItem, duplicate])
        XCTAssertEqual(try service.allActiveNeedIDs(householdID: ids.householdID), [rememberedNeed, oneTimeNeed])
        XCTAssertEqual(
            try service.filteredActiveNeedIDs(
                householdID: ids.householdID,
                filter: GroceryNeedFilter(purchase: PurchaseFilter(selectedStoreID: storeID))
            ),
            [rememberedNeed, oneTimeNeed].sorted { $0.uuidString < $1.uuidString }
        )
    }

    func testStaleArchivedCatalogIDCannotCreateNewDemand() throws {
        let persistence = try PersistenceController(storeURL: temporaryStoreURL())
        let service = NeedService(persistence: persistence)
        let ids = try service.createHousehold()
        let itemID = try service.createItem(name: "Old favorite", householdID: ids.householdID)
        try service.updateItemMetadata(itemID: itemID, householdID: ids.householdID, name: "Old favorite", notes: "", categoryID: nil, isArchived: true)

        XCTAssertThrowsError(try service.addRememberedNeed(itemID: itemID, listID: ids.listID)) {
            XCTAssertEqual($0 as? NeedServiceError, .itemArchived)
        }
        XCTAssertTrue(try service.allActiveNeedIDs(householdID: ids.householdID).isEmpty)
    }

    func testAtomicCatalogCreationDefaultsToAnyStoreAndRejectsInvalidMetadata() throws {
        let persistence = try PersistenceController(storeURL: temporaryStoreURL())
        let service = NeedService(persistence: persistence)
        let local = try service.createHousehold()
        let foreign = try service.createHousehold()
        let archivedStore = try service.createStore(name: "Closed", householdID: local.householdID)
        try service.setStoreArchived(true, storeID: archivedStore, householdID: local.householdID)
        let foreignStore = try service.createStore(name: "Foreign", householdID: foreign.householdID)
        let foreignCategory = try service.createCategory(name: "Foreign", householdID: foreign.householdID)

        XCTAssertThrowsError(try service.createItem(name: " ", householdID: local.householdID))
        let untagged = try service.createItem(name: "Rice", storeIDs: [], householdID: local.householdID, anyStore: false)
        XCTAssertEqual(try service.storeEligibility(itemID: untagged), .anyStore)
        XCTAssertThrowsError(try service.createItem(name: "Rice", storeIDs: [archivedStore], householdID: local.householdID, anyStore: false))
        XCTAssertThrowsError(try service.createItem(name: "Rice", storeIDs: [foreignStore], householdID: local.householdID, anyStore: false))
        XCTAssertThrowsError(try service.createItem(name: "Rice", categoryID: foreignCategory, householdID: local.householdID))
        XCTAssertEqual(try service.allCatalogItemIDs(householdID: local.householdID), [untagged])
    }

    func testStoreCountsUseUnfilteredOutstandingOccurrencesAndExactHome() throws {
        let persistence = try PersistenceController(storeURL: temporaryStoreURL())
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold()
        let a = try service.createStore(name: "A", householdID: home.householdID)
        let b = try service.createStore(name: "B", householdID: home.householdID)
        let closed = try service.createStore(name: "Closed", householdID: home.householdID)
        let only = try service.createItem(name: "Only A", storeIDs: [a], householdID: home.householdID, anyStore: false)
        _ = try service.addRememberedNeed(itemID: only, listID: home.listID, quantity: 8)
        let multi = try service.createItem(name: "Either", storeIDs: [a, b], householdID: home.householdID, anyStore: false)
        _ = try service.addRememberedNeed(itemID: multi, listID: home.listID)
        _ = try service.addOneTimeNeed(title: "Anywhere", quantity: 4, listID: home.listID)
        let restricted = try service.createItem(name: "Closed only", storeIDs: [closed], householdID: home.householdID, anyStore: false)
        _ = try service.addRememberedNeed(itemID: restricted, listID: home.listID)
        try service.setStoreArchived(true, storeID: closed, householdID: home.householdID)
        let legacy = try service.addOneTimeNeed(title: "Legacy cart", storeIDs: [a], anyStore: false, listID: home.listID)
        try service.setCarted(true, needID: legacy)
        let unresolved = try service.createItem(name: "Unresolved", storeIDs: [a], householdID: home.householdID, anyStore: false)
        _ = try service.addRememberedNeed(itemID: unresolved, listID: home.listID)
        let context = persistence.simulationContext()
        try context.performAndWait {
            try fetchItem(unresolved, context: context).id = PersistenceModel.unsetID
            try context.save()
        }
        let other = try service.createHousehold(name: "Other")
        let foreign = try service.createStore(name: "Foreign", householdID: other.householdID)
        _ = try service.addOneTimeNeed(title: "Foreign demand", listID: other.listID)
        let narrowed = GroceryNeedFilter(purchase: PurchaseFilter(selectedStoreID: b), text: "Only A")
        let projection = try service.groceryNeedProjection(householdID: home.householdID, listID: home.listID, filter: narrowed)
        XCTAssertTrue(projection.matchingNeedIDs.isEmpty)
        XCTAssertEqual(projection.storeCounts(excluding: []), [
            a: StorePurchaseCounts(mustBuyCount: 1, canBuyCount: 2),
            b: StorePurchaseCounts(canBuyCount: 2)
        ])
        XCTAssertNil(projection.storeCounts(excluding: [])[closed])
        XCTAssertNil(projection.storeCounts(excluding: [])[foreign])
        let unfiltered = try service.groceryNeedProjection(householdID: home.householdID, listID: home.listID, filter: GroceryNeedFilter())
        XCTAssertEqual(unfiltered.storeCounts(excluding: []), projection.storeCounts(excluding: []))
        XCTAssertEqual(projection.shareableNeedIDs(for: a, excluding: []).count, 3,
            "Sharing ignores narrowed search and selected-store filters but rejects archived, foreign and unresolved needs")
        XCTAssertEqual(projection.shareableNeedIDs(for: b, excluding: []).count, 2)
        XCTAssertTrue(projection.shareableNeedIDs(for: closed, excluding: []).isEmpty)
        XCTAssertTrue(projection.shareableNeedIDs(for: foreign, excluding: []).isEmpty)
        let eligible = projection.shareableNeedIDs(for: a, excluding: [])
        XCTAssertTrue(projection.shareableNeedIDs(for: a, excluding: eligible).isEmpty,
            "The shopper's personal cart is excluded independently of legacy cart flags")
    }

    func testStoreCountsRejectMixedValidAndUnresolvedStoreRelationships() throws {
        let persistence = try PersistenceController(storeURL: temporaryStoreURL())
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold()
        let a = try service.createStore(name: "A", householdID: home.householdID)
        let foreignHome = try service.createHousehold(name: "Other")
        let foreignID = try service.createStore(name: "Foreign", householdID: foreignHome.householdID)
        for anyStore in [false, true] {
            let item = try service.createItem(name: "Remembered \(anyStore)", storeIDs: [a], householdID: home.householdID, anyStore: anyStore)
            let remembered = try service.addRememberedNeed(itemID: item, listID: home.listID)
            let oneTime = try service.addOneTimeNeed(title: "One-time \(anyStore)", storeIDs: [a], anyStore: anyStore, listID: home.listID)
            let context = persistence.simulationContext()
            try context.performAndWait {
                let request = Store.fetchRequest()
                request.predicate = NSPredicate(format: "id IN %@", [a, foreignID])
                let stores = try context.fetch(request)
                let local = try XCTUnwrap(stores.first { $0.id == a })
                let foreign = try XCTUnwrap(stores.first { $0.id == foreignID })
                let incomplete = Store(context: context)
                incomplete.name = "Importing"
                incomplete.household = local.household
                try fetchItem(item, context: context).stores = [local, foreign]
                try fetchNeed(oneTime, context: context).oneTimeStores = [local, incomplete]
                XCTAssertFalse(PurchaseRuleIdentity.storesAreResolved([local, foreign], household: local.household))
                XCTAssertFalse(PurchaseRuleIdentity.storesAreResolved([local, incomplete], household: local.household))
                XCTAssertNotNil(try fetchNeed(remembered, context: context).item)
                try context.save()
            }
        }
        let projection = try service.groceryNeedProjection(householdID: home.householdID, listID: home.listID, filter: GroceryNeedFilter())
        XCTAssertEqual(projection.storeCounts(excluding: []), [a: StorePurchaseCounts()])
        XCTAssertTrue(projection.shareableNeedIDs(for: a, excluding: []).isEmpty,
            "Malformed remembered and one-time purchase identities must never leak into a shared list")
    }

    func testUntaggedRulesSurviveRelaunchAndNeverInventLiteralTagsOrOrphanEligibility() throws {
        let url = temporaryStoreURL()
        let persistence = try PersistenceController(storeURL: url)
        let service = NeedService(persistence: persistence)
        let scope = try service.createHousehold()
        let store = try service.createStore(name: "Market", householdID: scope.householdID)
        let item = try service.createItem(name: "Rice", householdID: scope.householdID)
        let remembered = try service.addRememberedNeed(itemID: item, listID: scope.listID)
        let oneTime = try service.addOneTimeNeed(title: "Basil", anyStore: false, listID: scope.listID)
        let orphanItem = try service.createItem(name: "Pending", householdID: scope.householdID)
        let orphan = try service.addRememberedNeed(itemID: orphanItem, listID: scope.listID)
        for need in [remembered, oneTime, orphan] {
            try service.setCarted(true, needID: need)
        }
        let unresolvedItem = try service.createItem(name: "Unresolved", householdID: scope.householdID)
        let unresolved = try service.addRememberedNeed(itemID: unresolvedItem, listID: scope.listID)
        let context = persistence.simulationContext()
        try context.performAndWait {
            // Legacy/imported rows can have false plus an empty tag relationship.
            try fetchItem(item, context: context).anyStore = false
            try fetchNeed(orphan, context: context).item = nil
            let unresolvedObject = try fetchItem(unresolvedItem, context: context)
            unresolvedObject.id = PersistenceModel.unsetID
            unresolvedObject.anyStore = false
            try context.save()
        }
        let relaunched = try PersistenceController(storeURL: url)
        let reloaded = NeedService(persistence: relaunched)
        let selected = GroceryNeedFilter(purchase: PurchaseFilter(selectedStoreID: store))
        XCTAssertEqual(Set(try reloaded.filteredActiveNeedIDs(householdID: scope.householdID, filter: selected)), [remembered, oneTime])
        XCTAssertTrue(try reloaded.filteredActiveNeedIDs(householdID: scope.householdID, filter: GroceryNeedFilter()).contains(orphan))
        XCTAssertTrue(try reloaded.filteredActiveNeedIDs(householdID: scope.householdID, filter: GroceryNeedFilter()).contains(unresolved))
        XCTAssertTrue(try reloaded.filteredActiveNeedIDs(householdID: scope.householdID, filter: GroceryNeedFilter(purchase: PurchaseFilter(selectedStoreID: store, includedStoreIDs: [store]))).isEmpty)
        XCTAssertEqual(try reloaded.storeEligibility(itemID: item), .anyStore)
        let preview = try reloaded.prepareClearCarted(householdID: scope.householdID, listID: scope.listID, filter: selected)
        XCTAssertEqual(Set(preview.rows.map(\.needID)), [remembered, oneTime])
        let allPreview = try reloaded.prepareClearCarted(householdID: scope.householdID, listID: scope.listID, filter: GroceryNeedFilter())
        XCTAssertEqual(Set(allPreview.rows.map(\.needID)), [remembered, oneTime, orphan])
        try reloaded.setPurchaseRules(itemID: item, anyStore: false, storeIDs: [store])
        XCTAssertEqual(try reloaded.storeEligibility(itemID: item), .activeStores([store]))
        try reloaded.setPurchaseRules(itemID: item, anyStore: false, storeIDs: [])
        XCTAssertEqual(try reloaded.storeEligibility(itemID: item), .anyStore)
    }

    func testCatalogCategoryFilterMatchesAnySelectedCategory() throws {
        let persistence = try PersistenceController(storeURL: temporaryStoreURL())
        let service = NeedService(persistence: persistence)
        let ids = try service.createHousehold()
        let produce = try service.createCategory(name: "Produce", householdID: ids.householdID)
        let pantry = try service.createCategory(name: "Pantry", householdID: ids.householdID)
        let bakery = try service.createCategory(name: "Bakery", householdID: ids.householdID)
        let apples = try service.createItem(name: "Apples", categoryID: produce, householdID: ids.householdID)
        let rice = try service.createItem(name: "Rice", categoryID: pantry, householdID: ids.householdID)
        _ = try service.createItem(name: "Bread", categoryID: bakery, householdID: ids.householdID)
        _ = try service.createItem(name: "Ice", householdID: ids.householdID)

        XCTAssertEqual(
            Set(try service.filteredCatalogItemIDs(
                householdID: ids.householdID,
                filter: CatalogItemFilter(categoryIDs: [produce, pantry])
            )),
            [apples, rice]
        )
    }

    private func fetchItem(_ id: UUID, context: NSManagedObjectContext) throws -> Item {
        let request = Item.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        return try XCTUnwrap(context.fetch(request).first)
    }

    private func fetchNeed(_ id: UUID, context: NSManagedObjectContext) throws -> Need {
        let request = Need.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        return try XCTUnwrap(context.fetch(request).first)
    }

    private func temporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoppingCatalogTests-\(UUID().uuidString).sqlite")
    }
}
