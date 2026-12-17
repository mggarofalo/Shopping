import CoreData
import XCTest
@testable import Shopping

final class CategoryManagementTests: XCTestCase {
    func testArchiveAndRestorePreserveCategoryRelationshipsAndActiveReordering() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let archivedID = try service.createCategory(name: "Frozen", householdID: selection.householdID)
        let activeID = try service.createCategory(name: "Produce", householdID: selection.householdID)
        let itemID = try service.createItem(name: "Peas", categoryID: archivedID, householdID: selection.householdID)

        try service.setCategoryArchived(
            true, categoryID: archivedID, householdID: selection.householdID, listID: selection.listID
        )
        try service.reorderCategories([activeID], householdID: selection.householdID, listID: selection.listID)

        let context = persistence.simulationContext()
        try context.performAndWait {
            let category = try fetch(Shopping.Category.self, entity: "Category", id: archivedID, in: context)
            let item = try fetch(Item.self, entity: "Item", id: itemID, in: context)
            XCTAssertTrue(category.isArchived)
            XCTAssertEqual(item.category, category)
        }

        try service.setCategoryArchived(
            false, categoryID: archivedID, householdID: selection.householdID, listID: selection.listID
        )
        try context.performAndWait {
            context.reset()
            let restored = try fetch(Shopping.Category.self, entity: "Category", id: archivedID, in: context)
            let active = try fetch(Shopping.Category.self, entity: "Category", id: activeID, in: context)
            XCTAssertFalse(restored.isArchived)
            XCTAssertEqual(active.displayOrder, 0)
            XCTAssertEqual(restored.displayOrder, 1)
        }
    }

    func testArchivedCategoryCannotBeAssignedToNewDataButExistingRelationshipCanBeSaved() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let categoryID = try service.createCategory(name: "Frozen", householdID: selection.householdID)
        let itemID = try service.createItem(name: "Peas", categoryID: categoryID, householdID: selection.householdID)
        try service.setCategoryArchived(
            true, categoryID: categoryID, householdID: selection.householdID, listID: selection.listID
        )

        XCTAssertThrowsError(try service.createItem(
            name: "Ice", categoryID: categoryID, householdID: selection.householdID
        )) { XCTAssertEqual($0 as? NeedServiceError, .categoryNotFound) }
        try service.saveCatalogItem(
            itemID: itemID, householdID: selection.householdID, listID: selection.listID,
            values: CatalogItemValues(
                name: "Frozen peas", notes: "", categoryID: categoryID,
                anyStore: true, storeIDs: []
            )
        )
    }

    func testCategoryCreationAppendsByDefaultAndPreservesExplicitOrder() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()

        let produce = try service.createCategory(
            name: "Produce", householdID: selection.householdID, displayOrder: 3
        )
        let pantry = try service.createCategory(
            name: "  Pantry \n", householdID: selection.householdID
        )
        let bakery = try service.createCategory(
            name: "Bakery", householdID: selection.householdID
        )

        let states = try categoryStates(selection.householdID, persistence: persistence)
        XCTAssertEqual(states.map(\.id), [produce, pantry, bakery])
        XCTAssertEqual(states.map(\.name), ["Produce", "Pantry", "Bakery"])
        XCTAssertEqual(states.map(\.order), [3, 4, 5])
    }

    func testRenameAndExactReorderAreAtomicAndHouseholdScoped() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let local = try service.createHousehold()
        let foreign = try service.createHousehold()
        let produce = try service.createCategory(name: "Produce", householdID: local.householdID)
        let bakery = try service.createCategory(name: "Bakery", householdID: local.householdID)
        let foreignCategory = try service.createCategory(name: "Foreign", householdID: foreign.householdID)

        try service.renameCategory(name: "  Fresh produce  ", categoryID: produce, householdID: local.householdID)
        try service.reorderCategories([bakery, produce], householdID: local.householdID)
        XCTAssertEqual(try categoryStates(local.householdID, persistence: persistence).map(\.name), ["Bakery", "Fresh produce"])

        XCTAssertThrowsError(try service.renameCategory(name: " ", categoryID: produce, householdID: local.householdID)) {
            XCTAssertEqual($0 as? NeedServiceError, .invalidName)
        }
        XCTAssertThrowsError(try service.renameCategory(name: "Wrong", categoryID: produce, householdID: foreign.householdID)) {
            XCTAssertEqual($0 as? NeedServiceError, .scopeChanged)
        }
        for invalid in [[produce], [bakery, bakery], [bakery, foreignCategory], [bakery, PersistenceModel.unsetID]] {
            XCTAssertThrowsError(try service.reorderCategories(invalid, householdID: local.householdID)) {
                XCTAssertEqual($0 as? NeedServiceError, .scopeChanged)
            }
            XCTAssertEqual(try categoryStates(local.householdID, persistence: persistence).map(\.id), [bakery, produce])
        }
        XCTAssertEqual(try categoryName(produce, persistence: persistence), "Fresh produce")
    }

    func testReorderRejectsImportedDuplicateAndZeroCategoryIdentitiesWithoutMutation() throws {
        for badID in [PersistenceModel.unsetID, UUID()] {
            let persistence = try makePersistence()
            let service = NeedService(persistence: persistence)
            let selection = try service.createHousehold()
            let valid = try service.createCategory(name: "Valid", householdID: selection.householdID, displayOrder: 7)
            try insertCategory(id: badID, name: "Imported A", order: 8, householdID: selection.householdID, persistence: persistence)
            if badID != PersistenceModel.unsetID {
                try insertCategory(id: badID, name: "Imported B", order: 9, householdID: selection.householdID, persistence: persistence)
            }
            let before = try categoryStates(selection.householdID, persistence: persistence)
            let requested = badID == PersistenceModel.unsetID ? [valid, badID] : [valid, badID, badID]
            XCTAssertThrowsError(try service.reorderCategories(requested, householdID: selection.householdID)) {
                XCTAssertEqual($0 as? NeedServiceError, .scopeChanged)
            }
            XCTAssertEqual(try categoryStates(selection.householdID, persistence: persistence), before)
        }
    }

    func testRemoveNullifiesCatalogAndOneTimeCategoriesWithoutDeletingData() throws {
        let url = temporaryStoreURL()
        var householdID: UUID!, categoryID: UUID!, itemID: UUID!, rememberedID: UUID!, oneTimeID: UUID!
        do {
            let persistence = try PersistenceController(storeURL: url)
            let service = NeedService(persistence: persistence)
            let selection = try service.createHousehold()
            householdID = selection.householdID
            categoryID = try service.createCategory(name: "Frozen", householdID: householdID)
            itemID = try service.createItem(name: "Peas", categoryID: categoryID, householdID: householdID)
            rememberedID = try service.addRememberedNeed(itemID: itemID, listID: selection.listID)
            oneTimeID = try service.addOneTimeNeed(title: "Ice", categoryID: categoryID, listID: selection.listID)
            try service.deleteCategoryMovingItemsToUncategorized(
                categoryID: categoryID, householdID: householdID, listID: selection.listID)
        }

        let reopened = try PersistenceController(storeURL: url)
        let context = reopened.simulationContext()
        try context.performAndWait {
            XCTAssertNil(try fetch(Item.self, entity: "Item", id: itemID, in: context).category)
            XCTAssertNil(try fetch(Need.self, entity: "Need", id: oneTimeID, in: context).oneTimeCategory)
            let needIDs = Set(try context.fetch(Need.fetchRequest()).filter { !$0.archived }.map(\.id))
            XCTAssertEqual(needIDs, [rememberedID, oneTimeID])
            XCTAssertEqual(try context.fetch(Item.fetchRequest()).map(\.id), [itemID])
            XCTAssertTrue(try context.fetch(Shopping.Category.fetchRequest()).isEmpty)
        }
    }

    // SHOPPING-295: category removal is display bookkeeping, not a demand edit, so it keeps the
    // one-time need's revision and an earlier confirmed clear still applies to it.
    func testRemoveCategoryKeepsActiveOneTimeRevisionSoEarlierClearStillApplies() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let categoryID = try service.createCategory(name: "Party", householdID: selection.householdID)
        let needID = try service.addOneTimeNeed(title: "Ice", categoryID: categoryID, listID: selection.listID)
        try service.setCarted(true, needID: needID)
        let token = try service.captureCarted(householdID: selection.householdID, listID: selection.listID)

        try service.deleteCategoryMovingItemsToUncategorized(
            categoryID: categoryID, householdID: selection.householdID, listID: selection.listID)
        XCTAssertEqual(try service.clearCarted(using: token), 1)

        let context = persistence.simulationContext()
        try context.performAndWait {
            let need = try fetch(Need.self, entity: "Need", id: needID, in: context)
            XCTAssertTrue(need.archived)
            XCTAssertNil(need.oneTimeCategory)
            XCTAssertEqual(need.clearOperationID, token.id)
        }
    }

    func testRemoveCategoryKeepsClearedOneTimeRecoveryLinkAndUndoRestoresUncategorized() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let categoryID = try service.createCategory(name: "Party", householdID: selection.householdID)
        let needID = try service.addOneTimeNeed(title: "Ice", categoryID: categoryID, listID: selection.listID)
        try service.setCarted(true, needID: needID)
        let token = try service.captureCarted(householdID: selection.householdID, listID: selection.listID)
        XCTAssertEqual(try service.clearCarted(using: token), 1)

        try service.deleteCategoryMovingItemsToUncategorized(
            categoryID: categoryID, householdID: selection.householdID, listID: selection.listID)
        XCTAssertEqual(try service.undoClear(operationID: token.id), 1)

        let context = persistence.simulationContext()
        try context.performAndWait {
            let need = try fetch(Need.self, entity: "Need", id: needID, in: context)
            XCTAssertFalse(need.archived)
            XCTAssertNil(need.oneTimeCategory)
            XCTAssertNil(need.clearOperationID)
        }
    }

    func testCategoryManagementScopeUsesCanonicalListGraphAndRejectsGlobalDuplicateCategoryIDs() throws {
        let persistence = try PersistenceController(
            storeURL: temporaryStoreURL(), additionalStoreURLs: [temporaryStoreURL()]
        )
        let service = NeedService(persistence: persistence)
        let local = try service.createHousehold()
        let localCategoryID = try service.createCategory(name: "Local", householdID: local.householdID)
        let foreignHouseholdID = UUID()
        try insertSecondaryCategoryGraph(
            householdID: foreignHouseholdID,
            listID: UUID(),
            categories: [(UUID(), "Foreign unique")],
            persistence: persistence
        )
        XCTAssertEqual(
            try scopedCategoryIDs(householdID: local.householdID, listID: local.listID, persistence: persistence),
            [localCategoryID]
        )

        try insertCategoryInSecondaryHousehold(
            id: localCategoryID, name: "Foreign duplicate", householdID: foreignHouseholdID, persistence: persistence
        )
        XCTAssertEqual(
            try scopedCategoryIDs(householdID: local.householdID, listID: local.listID, persistence: persistence),
            []
        )

        let duplicateListPersistence = try PersistenceController(
            storeURL: temporaryStoreURL(), additionalStoreURLs: [temporaryStoreURL()]
        )
        let duplicateListService = NeedService(persistence: duplicateListPersistence)
        let duplicateListLocal = try duplicateListService.createHousehold()
        _ = try duplicateListService.createCategory(name: "Local", householdID: duplicateListLocal.householdID)
        try insertSecondaryCategoryGraph(
            householdID: UUID(),
            listID: duplicateListLocal.listID,
            categories: [(UUID(), "Other graph")],
            persistence: duplicateListPersistence
        )
        let context = duplicateListPersistence.simulationContext()
        try context.performAndWait {
            let lists = try context.fetch(GroceryList.fetchRequest())
            let households = try context.fetch(Household.fetchRequest())
            XCTAssertNil(GroceryRowScope.canonicalList(
                lists, households: households,
                selection: PersistenceSelection(householdID: duplicateListLocal.householdID, listID: duplicateListLocal.listID)
            )?.household)
            XCTAssertTrue(GroceryRowScope.validCategories(
                try context.fetch(Shopping.Category.fetchRequest()),
                canonicalList: GroceryRowScope.canonicalList(
                    lists, households: households,
                    selection: PersistenceSelection(householdID: duplicateListLocal.householdID, listID: duplicateListLocal.listID)
                )
            ).isEmpty)
        }
    }

    func testCategoryAndCatalogUIScopesRejectDuplicateHouseholdIdentity() throws {
        let persistence = try PersistenceController(
            storeURL: temporaryStoreURL(), additionalStoreURLs: [temporaryStoreURL()]
        )
        let service = NeedService(persistence: persistence)
        let local = try service.createHousehold(name: "Local")
        let categoryID = try service.createCategory(name: "Produce", householdID: local.householdID)
        _ = try service.createCatalogItem(
            values: CatalogItemValues(
                name: "Apples", notes: "", categoryID: categoryID,
                anyStore: true, storeIDs: []
            ),
            householdID: local.householdID
        )
        try insertSecondaryCategoryGraph(
            householdID: local.householdID, listID: UUID(), categories: [],
            persistence: persistence
        )

        let context = persistence.simulationContext()
        try context.performAndWait {
            let lists = try context.fetch(GroceryList.fetchRequest())
            let households = try context.fetch(Household.fetchRequest())
            let categories = try context.fetch(Shopping.Category.fetchRequest())
            let items = try context.fetch(Item.fetchRequest())
            XCTAssertNil(GroceryRowScope.canonicalList(
                lists, households: households,
                selection: PersistenceSelection(householdID: local.householdID, listID: local.listID)
            )?.household)
            XCTAssertTrue(GroceryRowScope.validCategories(
                categories,
                canonicalList: GroceryRowScope.canonicalList(
                    lists, households: households,
                    selection: PersistenceSelection(householdID: local.householdID, listID: local.listID)
                )
            ).isEmpty)

            let canonicalList = CatalogScope.canonicalList(
                lists: lists, households: households,
                selection: PersistenceSelection(
                    householdID: local.householdID, listID: local.listID
                )
            )
            XCTAssertNil(canonicalList)
            XCTAssertTrue(CatalogScope.categories(
                categories, household: canonicalList?.household
            ).isEmpty)
            XCTAssertTrue(CatalogScope.items(items, household: canonicalList?.household).isEmpty)
        }
    }

    func testGroupingPreservesUrgencyThenGlobalCategoryOrderWithUncategorizedLast() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let bakery = try service.createCategory(name: "Bakery", householdID: selection.householdID, displayOrder: 1)
        let produce = try service.createCategory(name: "Produce", householdID: selection.householdID, displayOrder: 0)
        let produceItem = try service.createItem(name: "Apples", categoryID: produce, householdID: selection.householdID)
        let bakeryItem = try service.createItem(name: "Bread", categoryID: bakery, householdID: selection.householdID)
        let urgentProduce = try service.addRememberedNeed(itemID: produceItem, listID: selection.listID, urgency: .urgent)
        let urgentNone = try service.addOneTimeNeed(title: "Ice", urgency: .urgent, listID: selection.listID)
        let normalProduce = try service.addOneTimeNeed(title: "Carrots", categoryID: produce, listID: selection.listID)
        let normalBakery = try service.addRememberedNeed(itemID: bakeryItem, listID: selection.listID)
        let normalNone = try service.addOneTimeNeed(title: "Napkins", listID: selection.listID)

        let context = persistence.simulationContext()
        try context.performAndWait {
            let householdRequest = Household.fetchRequest()
            householdRequest.predicate = NSPredicate(format: "id == %@", selection.householdID as CVarArg)
            let household = try XCTUnwrap(context.fetch(householdRequest).first)
            let groups = CategoryGrouping.groups(
                needs: try context.fetch(Need.fetchRequest()),
                categories: try context.fetch(Shopping.Category.fetchRequest()),
                household: household
            )
            XCTAssertEqual(groups.map(\.urgency), [.urgent, .normal])
            XCTAssertEqual(groups[0].categories.map(\.title), ["Produce", "Uncategorized"])
            XCTAssertEqual(groups[0].categories.flatMap { $0.needs }.map(\.id), [urgentProduce, urgentNone])
            XCTAssertEqual(groups[1].categories.map(\.title), ["Produce", "Bakery", "Uncategorized"])
            XCTAssertEqual(groups[1].categories.flatMap { $0.needs }.map(\.id), [normalProduce, normalBakery, normalNone])
        }
    }

    func testListGroupingUsesSettingsOrderThenArchivedAndUncategorized() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        _ = try service.createCategory(name: "Produce", householdID: selection.householdID, displayOrder: 0)
        let bakery = try service.createCategory(name: "Bakery", householdID: selection.householdID, displayOrder: 1)
        let dairy = try service.createCategory(name: "Dairy", householdID: selection.householdID, displayOrder: 2)
        let normalItem = try service.createItem(name: "Apples", categoryID: bakery, householdID: selection.householdID)
        let urgentItem = try service.createItem(name: "Zucchini", categoryID: bakery, householdID: selection.householdID)
        let archivedItem = try service.createItem(name: "Milk", categoryID: dairy, householdID: selection.householdID)
        try service.setCategoryArchived(
            true, categoryID: dairy, householdID: selection.householdID, listID: selection.listID
        )
        let normal = try service.addRememberedNeed(itemID: normalItem, listID: selection.listID)
        let urgent = try service.addRememberedNeed(itemID: urgentItem, listID: selection.listID, urgency: .urgent)
        let archived = try service.addRememberedNeed(itemID: archivedItem, listID: selection.listID)
        let unavailable = try service.addOneTimeNeed(title: "Mystery", listID: selection.listID)
        let uncategorized = try service.addOneTimeNeed(title: "Ice", listID: selection.listID)

        let context = persistence.simulationContext()
        try context.performAndWait {
            let householdRequest = Household.fetchRequest()
            householdRequest.predicate = NSPredicate(format: "id == %@", selection.householdID as CVarArg)
            let household = try XCTUnwrap(context.fetch(householdRequest).first)
            let unresolved = NSEntityDescription.insertNewObject(
                forEntityName: "Category", into: context
            ) as! Shopping.Category
            unresolved.id = PersistenceModel.unsetID
            unresolved.name = "Imported category"
            unresolved.displayOrder = 0
            unresolved.isArchived = false
            unresolved.revision = 0
            unresolved.household = household
            let unavailableNeed = try XCTUnwrap(
                context.fetch(Need.fetchRequest()).first { $0.id == unavailable }
            )
            unavailableNeed.oneTimeCategory = unresolved
            let groups = CategoryGrouping.listGroups(
                needs: try context.fetch(Need.fetchRequest()),
                categories: try context.fetch(Shopping.Category.fetchRequest()),
                household: household
            )

            XCTAssertEqual(
                groups.map(\.title),
                ["Bakery", "Dairy", "Unavailable category", "Uncategorized"]
            )
            XCTAssertEqual(
                groups.map(\.id),
                [.category(bakery), .category(dairy), .unavailable, .uncategorized]
            )
            XCTAssertEqual(groups[0].needs.map(\.id), [urgent, normal])
            XCTAssertEqual(groups[1].needs.map(\.id), [archived])
            XCTAssertEqual(groups[2].needs.map(\.id), [unavailable])
            XCTAssertEqual(groups[3].needs.map(\.id), [uncategorized])
        }
    }

    func testCategoryMergeMovesCatalogAndOneTimeReferencesAndUndoRestoresExactSource() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let drinks = try service.createCategory(
            name: "Drinks", householdID: selection.householdID, displayOrder: 2
        )
        let beverages = try service.createCategory(
            name: "Beverages", householdID: selection.householdID, displayOrder: 7
        )
        try service.setCategoryArchived(
            true, categoryID: beverages,
            householdID: selection.householdID, listID: selection.listID
        )
        let itemID = try service.createItem(
            name: "Tea", categoryID: drinks, householdID: selection.householdID
        )
        let needID = try service.addOneTimeNeed(
            title: "Ice", categoryID: drinks, listID: selection.listID
        )

        let preview = try service.captureCategoryMerge(
            sourceCategoryID: drinks, destinationCategoryID: beverages,
            householdID: selection.householdID, listID: selection.listID
        )
        XCTAssertEqual(preview.catalogItemCount, 1)
        XCTAssertEqual(preview.oneTimeNeedCount, 1)
        XCTAssertEqual(
            try service.applyCategoryMerge(preview.token),
            CategoryMergeResult(catalogItemCount: 1, oneTimeNeedCount: 1)
        )
        try assertCategoryAssignments(
            itemID: itemID, needID: needID, categoryID: beverages,
            missingCategoryID: drinks, persistence: persistence
        )

        let undo = try service.undoCategoryMerge(preview.token)
        XCTAssertEqual(
            undo,
            CategoryMergeUndoResult(
                restoredCatalogItemCount: 1, restoredOneTimeNeedCount: 1,
                changedCount: 0, missingCount: 0
            )
        )
        try assertCategoryAssignments(
            itemID: itemID, needID: needID, categoryID: drinks,
            missingCategoryID: nil, persistence: persistence
        )
        let restored = try categoryStates(selection.householdID, persistence: persistence)
            .first { $0.id == drinks }
        XCTAssertEqual(restored, CategoryState(id: drinks, name: "Drinks", order: 2))
    }

    func testUnusedCategoryDeleteUndoRestoresIdentityMetadataAndRejectsConflict() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let source = try service.createCategory(
            name: "Drinks", householdID: selection.householdID, displayOrder: 6
        )
        try service.setCategoryArchived(
            true, categoryID: source,
            householdID: selection.householdID, listID: selection.listID
        )
        let preview = try service.captureCategoryMerge(
            sourceCategoryID: source, destinationCategoryID: nil,
            householdID: selection.householdID, listID: selection.listID
        )
        XCTAssertEqual(preview.referenceCount, 0)

        _ = try service.applyCategoryMerge(preview.token)
        XCTAssertFalse(try categoryStates(selection.householdID, persistence: persistence).contains { $0.id == source })
        _ = try service.undoCategoryMerge(preview.token)

        let context = persistence.simulationContext()
        try context.performAndWait {
            let restored = try fetch(Shopping.Category.self, entity: "Category", id: source, in: context)
            XCTAssertEqual(restored.name, "Drinks")
            XCTAssertEqual(restored.displayOrder, 6)
            XCTAssertTrue(restored.isArchived)
        }

        let conflictingPreview = try service.captureCategoryMerge(
            sourceCategoryID: source, destinationCategoryID: nil,
            householdID: selection.householdID, listID: selection.listID
        )
        _ = try service.applyCategoryMerge(conflictingPreview.token)
        try insertCategory(
            id: source, name: "Newer imported category", order: 2,
            householdID: selection.householdID, persistence: persistence
        )
        XCTAssertThrowsError(try service.undoCategoryMerge(conflictingPreview.token)) {
            XCTAssertEqual($0 as? NeedServiceError, .scopeChanged)
        }
        XCTAssertEqual(try categoryName(source, persistence: persistence), "Newer imported category")
    }

    func testUnusedCategoryUndoPreservesNewerRelativeOrderWithoutDuplicatePositions() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let bakery = try service.createCategory(
            name: "Bakery", householdID: selection.householdID, displayOrder: 0
        )
        let drinks = try service.createCategory(
            name: "Drinks", householdID: selection.householdID, displayOrder: 1
        )
        let produce = try service.createCategory(
            name: "Produce", householdID: selection.householdID, displayOrder: 2
        )
        let preview = try service.captureCategoryMerge(
            sourceCategoryID: drinks, destinationCategoryID: nil,
            householdID: selection.householdID, listID: selection.listID
        )
        _ = try service.applyCategoryMerge(preview.token)
        try service.reorderCategories(
            [produce, bakery], householdID: selection.householdID, listID: selection.listID
        )

        _ = try service.undoCategoryMerge(preview.token)

        let states = try categoryStates(selection.householdID, persistence: persistence)
        XCTAssertEqual(states.map(\.name), ["Produce", "Drinks", "Bakery"])
        XCTAssertEqual(states.map(\.order), [0, 1, 2])
    }

    func testCategoryMergeRejectsChangedReferencesAndForeignDestinationAtomically() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let local = try service.createHousehold()
        let foreign = try service.createHousehold()
        let source = try service.createCategory(name: "Drinks", householdID: local.householdID)
        let destination = try service.createCategory(name: "Beverages", householdID: local.householdID)
        let foreignDestination = try service.createCategory(name: "Other", householdID: foreign.householdID)
        let itemID = try service.createItem(
            name: "Tea", categoryID: source, householdID: local.householdID
        )
        let preview = try service.captureCategoryMerge(
            sourceCategoryID: source, destinationCategoryID: destination,
            householdID: local.householdID, listID: local.listID
        )
        try service.saveCatalogCategory(destination, itemID: itemID, householdID: local.householdID, persistence: persistence)

        XCTAssertThrowsError(try service.applyCategoryMerge(preview.token)) {
            XCTAssertEqual($0 as? NeedServiceError, .scopeChanged)
        }
        XCTAssertThrowsError(try service.captureCategoryMerge(
            sourceCategoryID: source, destinationCategoryID: foreignDestination,
            householdID: local.householdID, listID: local.listID
        )) { XCTAssertEqual($0 as? NeedServiceError, .scopeChanged) }
        XCTAssertNotNil(try categoryStates(local.householdID, persistence: persistence).first { $0.id == source })
    }

    func testCategoryMergeUndoSkipsNewerReferenceChangesWithoutOverwritingThem() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let source = try service.createCategory(name: "Drinks", householdID: selection.householdID)
        let destination = try service.createCategory(name: "Beverages", householdID: selection.householdID)
        let itemID = try service.createItem(
            name: "Tea", categoryID: source, householdID: selection.householdID
        )
        let needID = try service.addOneTimeNeed(
            title: "Ice", categoryID: source, listID: selection.listID
        )
        let preview = try service.captureCategoryMerge(
            sourceCategoryID: source, destinationCategoryID: destination,
            householdID: selection.householdID, listID: selection.listID
        )
        _ = try service.applyCategoryMerge(preview.token)
        try service.saveCatalogCategory(nil, itemID: itemID, householdID: selection.householdID, persistence: persistence)

        let undo = try service.undoCategoryMerge(preview.token)
        XCTAssertEqual(undo.restoredCatalogItemCount, 0)
        XCTAssertEqual(undo.restoredOneTimeNeedCount, 1)
        XCTAssertEqual(undo.changedCount, 1)
        let context = persistence.simulationContext()
        try context.performAndWait {
            XCTAssertNil(try fetch(Item.self, entity: "Item", id: itemID, in: context).category)
            XCTAssertEqual(
                try fetch(Need.self, entity: "Need", id: needID, in: context).oneTimeCategory?.id,
                source
            )
        }
    }

    func testCategoryMergePreservesClearedOneTimeRecoveryBeforeAndAfterMergeUndo() throws {
        for undoMergeFirst in [false, true] {
            let persistence = try makePersistence()
            let service = NeedService(persistence: persistence)
            let selection = try service.createHousehold()
            let source = try service.createCategory(
                name: "Drinks", householdID: selection.householdID
            )
            let destination = try service.createCategory(
                name: "Beverages", householdID: selection.householdID
            )
            let needID = try service.addOneTimeNeed(
                title: "Ice", categoryID: source, listID: selection.listID
            )
            try service.setCarted(true, needID: needID)
            let clearToken = try service.captureCarted(
                householdID: selection.householdID, listID: selection.listID
            )
            XCTAssertEqual(try service.clearCarted(using: clearToken), 1)
            let merge = try service.captureCategoryMerge(
                sourceCategoryID: source, destinationCategoryID: destination,
                householdID: selection.householdID, listID: selection.listID
            )
            _ = try service.applyCategoryMerge(merge.token)

            if undoMergeFirst {
                let result = try service.undoCategoryMerge(merge.token)
                XCTAssertEqual(result.restoredOneTimeNeedCount, 1)
                XCTAssertEqual(try service.undoClear(operationID: clearToken.id), 1)
                let context = persistence.simulationContext()
                try context.performAndWait {
                    XCTAssertEqual(
                        try fetch(Need.self, entity: "Need", id: needID, in: context)
                            .oneTimeCategory?.id,
                        source
                    )
                }
            } else {
                XCTAssertEqual(try service.undoClear(operationID: clearToken.id), 1)
                let result = try service.undoCategoryMerge(merge.token)
                XCTAssertEqual(result.restoredOneTimeNeedCount, 0)
                XCTAssertEqual(result.changedCount, 1)
                let context = persistence.simulationContext()
                try context.performAndWait {
                    XCTAssertEqual(
                        try fetch(Need.self, entity: "Need", id: needID, in: context)
                            .oneTimeCategory?.id,
                        destination
                    )
                }
            }
        }
    }

    private struct CategoryState: Equatable {
        let id: UUID
        let name: String
        let order: Int64
    }

    private func assertCategoryAssignments(
        itemID: UUID,
        needID: UUID,
        categoryID: UUID,
        missingCategoryID: UUID?,
        persistence: PersistenceController
    ) throws {
        let context = persistence.simulationContext()
        try context.performAndWait {
            XCTAssertEqual(
                try fetch(Item.self, entity: "Item", id: itemID, in: context).category?.id,
                categoryID
            )
            XCTAssertEqual(
                try fetch(Need.self, entity: "Need", id: needID, in: context).oneTimeCategory?.id,
                categoryID
            )
            if let missingCategoryID {
                XCTAssertFalse(try context.fetch(Shopping.Category.fetchRequest()).contains {
                    $0.id == missingCategoryID
                })
            }
        }
    }

    private func categoryStates(_ householdID: UUID, persistence: PersistenceController) throws -> [CategoryState] {
        let context = persistence.simulationContext()
        return try context.performAndWait {
            let request = Shopping.Category.fetchRequest()
            request.predicate = NSPredicate(format: "household.id == %@", householdID as CVarArg)
            return try context.fetch(request).map { CategoryState(id: $0.id, name: $0.name, order: $0.displayOrder) }
                .sorted { $0.order == $1.order ? $0.id.uuidString < $1.id.uuidString : $0.order < $1.order }
        }
    }

    private func categoryName(_ id: UUID, persistence: PersistenceController) throws -> String {
        let context = persistence.simulationContext()
        return try context.performAndWait { try fetch(Shopping.Category.self, entity: "Category", id: id, in: context).name }
    }

    private func insertCategory(
        id: UUID,
        name: String,
        order: Int64,
        householdID: UUID,
        persistence: PersistenceController
    ) throws {
        let context = persistence.simulationContext()
        try context.performAndWait {
            let household = try fetch(Household.self, entity: "Household", id: householdID, in: context)
            let category = NSEntityDescription.insertNewObject(forEntityName: "Category", into: context) as! Shopping.Category
            category.id = id
            category.name = name
            category.displayOrder = order
            category.household = household
            try context.save()
        }
    }

    private func insertSecondaryCategoryGraph(
        householdID: UUID,
        listID: UUID,
        categories: [(UUID, String)],
        persistence: PersistenceController
    ) throws {
        let secondary = try XCTUnwrap(persistence.container.persistentStoreCoordinator.persistentStores.last)
        let context = persistence.simulationContext()
        try context.performAndWait {
            let household = NSEntityDescription.insertNewObject(forEntityName: "Household", into: context) as! Household
            household.id = householdID
            household.name = "Imported duplicate"
            context.assign(household, to: secondary)
            let list = NSEntityDescription.insertNewObject(forEntityName: "GroceryList", into: context) as! GroceryList
            list.id = listID
            context.assign(list, to: secondary)
            list.household = household
            for (id, name) in categories {
                let category = NSEntityDescription.insertNewObject(forEntityName: "Category", into: context) as! Shopping.Category
                category.id = id
                category.name = name
                category.displayOrder = 0
                context.assign(category, to: secondary)
                category.household = household
            }
            try context.save()
        }
    }

    private func insertCategoryInSecondaryHousehold(
        id: UUID,
        name: String,
        householdID: UUID,
        persistence: PersistenceController
    ) throws {
        let secondary = try XCTUnwrap(persistence.container.persistentStoreCoordinator.persistentStores.last)
        let context = persistence.simulationContext()
        try context.performAndWait {
            let request = Household.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", householdID as CVarArg)
            let household = try XCTUnwrap(
                context.fetch(request).first(where: { $0.objectID.persistentStore == secondary })
            )
            let category = NSEntityDescription.insertNewObject(forEntityName: "Category", into: context) as! Shopping.Category
            category.id = id
            category.name = name
            category.displayOrder = 1
            context.assign(category, to: secondary)
            category.household = household
            try context.save()
        }
    }

    private func scopedCategoryIDs(
        householdID: UUID,
        listID: UUID,
        persistence: PersistenceController
    ) throws -> [UUID] {
        let context = persistence.simulationContext()
        return try context.performAndWait {
            GroceryRowScope.validCategories(
                try context.fetch(Shopping.Category.fetchRequest()),
                canonicalList: GroceryRowScope.canonicalList(
                    try context.fetch(GroceryList.fetchRequest()),
                    households: try context.fetch(Household.fetchRequest()),
                    selection: PersistenceSelection(householdID: householdID, listID: listID)
                )
            ).map(\.id)
        }
    }

    private func fetch<T: NSManagedObject>(
        _ type: T.Type,
        entity: String,
        id: UUID,
        in context: NSManagedObjectContext
    ) throws -> T {
        let request = NSFetchRequest<T>(entityName: entity)
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        return try XCTUnwrap(context.fetch(request).first)
    }

    private func makePersistence() throws -> PersistenceController {
        try PersistenceController(storeURL: temporaryStoreURL())
    }

    private func temporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoppingCategoryTests-\(UUID().uuidString).sqlite")
    }
}

extension NeedService {
    /// The Categories screen's delete of a category: move its items to Uncategorized, then delete it.
    func deleteCategoryMovingItemsToUncategorized(categoryID: UUID, householdID: UUID, listID: UUID) throws {
        let preview = try captureCategoryMerge(
            sourceCategoryID: categoryID, destinationCategoryID: nil,
            householdID: householdID, listID: listID)
        _ = try applyCategoryMerge(preview.token)
    }

    /// The Catalog editor's save with only the category changed.
    func saveCatalogCategory(
        _ categoryID: UUID?, itemID: UUID, householdID: UUID, persistence: PersistenceController
    ) throws {
        let context = persistence.simulationContext()
        let values = try context.performAndWait { () throws -> CatalogItemValues in
            let request = Item.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", itemID as CVarArg)
            guard let item = try context.fetch(request).first else { throw NeedServiceError.itemNotFound }
            return CatalogItemValues(
                name: item.name, notes: item.notes, categoryID: categoryID,
                anyStore: item.anyStore, storeIDs: Set((item.stores ?? []).map(\.id)))
        }
        try saveCatalogItem(itemID: itemID, householdID: householdID, values: values)
    }
}
