import CoreData
import XCTest
@testable import Shopping

final class GroceryEditingTests: XCTestCase {
    /// SHOPPING-368: archiving a rule's only store must not block unrelated edits; changing the
    /// rule to only archived stores, or naming a deleted one, reports the store as unavailable.
    func testArchivedOnlyStoreRuleSavesUnchangedOnEveryPath() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let ids = try service.createHousehold()
        let costco = try service.createStore(name: "Costco", householdID: ids.householdID)
        let publix = try service.createStore(name: "Publix", householdID: ids.householdID)
        let created = try service.createRememberedGrocery(
            householdID: ids.householdID, listID: ids.listID,
            catalog: CatalogItemValues(name: "Paper towels", notes: "", categoryID: nil, anyStore: false, storeIDs: [costco]),
            need: RememberedNeedValues(quantity: 1))
        let oneTime = try service.addOneTimeNeed(title: "Party cups", storeIDs: [costco], anyStore: false,
            householdID: ids.householdID, listID: ids.listID)
        _ = try service.setStoreArchived(true, storeID: costco, householdID: ids.householdID)
        _ = try service.setStoreArchived(true, storeID: publix, householdID: ids.householdID)
        func catalog(_ name: String, _ stores: Set<UUID>) -> CatalogItemValues {
            CatalogItemValues(name: name, notes: "", categoryID: nil, anyStore: false, storeIDs: stores)
        }

        try await service.saveRememberedGrocery(needID: created.needID, householdID: ids.householdID,
            listID: ids.listID, catalog: catalog("Paper towels", [costco]), need: RememberedNeedValues(quantity: 2))
        try service.saveCatalogItem(itemID: created.itemID, householdID: ids.householdID,
            values: catalog("Kitchen towels", [costco]))
        try await service.saveOneTimeGrocery(needID: oneTime, householdID: ids.householdID, listID: ids.listID,
            title: "Paper cups", categoryID: nil, storeIDs: [costco], anyStore: false, need: RememberedNeedValues(quantity: 3))
        XCTAssertEqual(try service.storeEligibility(itemID: created.itemID), .needsStore)

        for stores: Set<UUID> in [[publix], [UUID()]] {
            do {
                try await service.saveRememberedGrocery(needID: created.needID, householdID: ids.householdID,
                    listID: ids.listID, catalog: catalog("Kitchen towels", stores), need: RememberedNeedValues())
                XCTFail("Remembered save must refuse \(stores)")
            } catch { XCTAssertEqual(error as? NeedServiceError, .storeNotFound) }
            XCTAssertThrowsError(try service.saveCatalogItem(itemID: created.itemID, householdID: ids.householdID,
                values: catalog("Kitchen towels", stores))) { XCTAssertEqual($0 as? NeedServiceError, .storeNotFound) }
            do {
                try await service.saveOneTimeGrocery(needID: oneTime, householdID: ids.householdID, listID: ids.listID,
                    title: "Paper cups", categoryID: nil, storeIDs: stores, anyStore: false, need: RememberedNeedValues())
                XCTFail("One-time save must refuse \(stores)")
            } catch { XCTAssertEqual(error as? NeedServiceError, .storeNotFound) }
        }
    }

    func testLocalCompositeEditCompletesPromptlyAndSurvivesReopen() async throws {
        let url = temporaryStoreURL()
        var selection: (householdID: UUID, listID: UUID)!
        var created: CreatedRememberedGrocery!
        let elapsed: Duration
        do {
            let persistence = try PersistenceController(storeURL: url)
            let service = NeedService(persistence: persistence)
            selection = try service.createHousehold()
            created = try service.createRememberedGrocery(
                householdID: selection.householdID,
                listID: selection.listID,
                catalog: CatalogItemValues(
                    name: "Oats", notes: "Old catalog note", categoryID: nil,
                    anyStore: true, storeIDs: []
                ),
                need: RememberedNeedValues(quantity: 1, purchaseNotes: "Old need note")
            )

            let clock = ContinuousClock()
            let start = clock.now
            try await service.saveRememberedGrocery(
                needID: created.needID,
                householdID: selection.householdID,
                listID: selection.listID,
                catalog: CatalogItemValues(
                    name: "Oats", notes: "Steel cut", categoryID: nil,
                    anyStore: true, storeIDs: []
                ),
                need: RememberedNeedValues(quantity: 4, purchaseNotes: "Updated offline")
            )
            elapsed = start.duration(to: clock.now)
        }

        XCTAssertLessThan(elapsed, .seconds(1))
        let reopened = try PersistenceController(storeURL: url)
        let saved = try snapshot(created.needID, persistence: reopened)
        XCTAssertEqual(saved.quantity, 4)
        XCTAssertEqual(saved.notes, "Updated offline")
        XCTAssertEqual(saved.itemNotes, "Steel cut")
    }

    func testCompositeEditYieldsMainActorWhileWriterQueueIsUnavailable() async throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let created = try service.createRememberedGrocery(
            householdID: selection.householdID,
            listID: selection.listID,
            catalog: CatalogItemValues(
                name: "Milk", notes: "", categoryID: nil, anyStore: true, storeIDs: []
            )
        )
        let writerEntered = expectation(description: "Writer queue occupied")
        let saveStarted = expectation(description: "Main-actor save started")
        let mainActorAdvanced = expectation(description: "Main actor stayed responsive")
        let releaseWriter = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            persistence.writer.performAndWait {
                writerEntered.fulfill()
                releaseWriter.wait()
            }
        }
        await fulfillment(of: [writerEntered], timeout: 1)

        let saveTask = Task { @MainActor in
            saveStarted.fulfill()
            try await service.saveRememberedGrocery(
                needID: created.needID,
                householdID: selection.householdID,
                listID: selection.listID,
                catalog: CatalogItemValues(
                    name: "Milk", notes: "", categoryID: nil, anyStore: true, storeIDs: []
                ),
                need: RememberedNeedValues(quantity: 2)
            )
        }
        await fulfillment(of: [saveStarted], timeout: 1)
        Task { @MainActor in mainActorAdvanced.fulfill() }
        await fulfillment(of: [mainActorAdvanced], timeout: 0.5)
        releaseWriter.signal()
        try await saveTask.value

        XCTAssertEqual(try snapshot(created.needID, persistence: persistence).quantity, 2)
    }

    func testCreateRememberedGrocerySavesCatalogAndNeedTogetherThenCompositeEditPreservesCarted() async throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let costco = try service.createStore(name: "Costco", householdID: selection.householdID)
        let category = try service.createCategory(name: "Pantry", householdID: selection.householdID)
        let created = try service.createRememberedGrocery(
            householdID: selection.householdID,
            listID: selection.listID,
            catalog: CatalogItemValues(
                name: " Rice ", notes: "Long grain", categoryID: category,
                anyStore: false, storeIDs: [costco]
            ),
            need: RememberedNeedValues(quantity: 3, purchaseNotes: "Two bags", urgency: .urgent)
        )
        try service.setCarted(true, needID: created.needID)
        try await service.saveRememberedGrocery(
            needID: created.needID,
            householdID: selection.householdID,
            listID: selection.listID,
            catalog: CatalogItemValues(
                name: "  Brown rice \n", notes: " \n Whole grain \t", categoryID: nil,
                anyStore: true, storeIDs: [costco]
            ),
            need: RememberedNeedValues(quantity: 4, purchaseNotes: " \n One bag \t", urgency: .normal)
        )

        let state = try snapshot(created.needID, persistence: persistence)
        XCTAssertEqual(state.itemID, created.itemID)
        XCTAssertEqual(state.title, "Brown rice")
        XCTAssertEqual(state.quantity, 4)
        XCTAssertEqual(state.notes, "One bag")
        XCTAssertEqual(state.urgency, .normal)
        XCTAssertTrue(state.carted)
        XCTAssertEqual(state.itemName, "Brown rice")
        XCTAssertEqual(state.itemNotes, "Whole grain")
        XCTAssertTrue(state.itemAnyStore)
        XCTAssertEqual(state.itemStoreIDs, [costco])
    }

    func testRejectedRememberedCreationLeavesNoPartialCatalogOrNeed() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let existing = try service.createItem(name: "Milk", householdID: selection.householdID)
        XCTAssertThrowsError(try service.createRememberedGrocery(
            householdID: selection.householdID,
            listID: selection.listID,
            catalog: CatalogItemValues(
                name: " milk ", notes: "", categoryID: nil, anyStore: true, storeIDs: []
            )
        )) { XCTAssertEqual($0 as? NeedServiceError, .catalogNameCollision([existing])) }
        XCTAssertEqual(try service.allCatalogItemIDs(householdID: selection.householdID), [existing])
        XCTAssertTrue(try service.allActiveNeedIDs(householdID: selection.householdID).isEmpty)

        XCTAssertThrowsError(try service.createRememberedGrocery(
            householdID: selection.householdID,
            listID: selection.listID,
            catalog: CatalogItemValues(
                name: "Bread", notes: "", categoryID: nil, anyStore: true, storeIDs: []
            ),
            need: RememberedNeedValues(quantity: 100)
        )) { XCTAssertEqual($0 as? NeedServiceError, .invalidQuantity) }
        XCTAssertEqual(try service.allCatalogItemIDs(householdID: selection.householdID), [existing])
    }

    func testRememberedCreationPermissionAndPreSaveFailuresLeaveNoPairAfterReopen() throws {
        for failure in CreationSaveFailure.allCases {
            let url = temporaryStoreURL()
            var selection: (householdID: UUID, listID: UUID)!
            do {
                let persistence = try PersistenceController(storeURL: url)
                selection = try NeedService(persistence: persistence).createHousehold()
            }

            do {
                let failingPersistence: PersistenceController
                switch failure {
                case .permission:
                    failingPersistence = try PersistenceController(
                        configuration: .local(storeURL: url),
                        permissionPolicy: DenyPersistencePermissionPolicy()
                    )
                case .preSave:
                    failingPersistence = try PersistenceController(
                        configuration: .local(storeURL: url),
                        shareAssociationJournal: GroceryCreationThrowingJournal()
                    )
                }
                XCTAssertThrowsError(try NeedService(persistence: failingPersistence).createRememberedGrocery(
                    householdID: selection.householdID,
                    listID: selection.listID,
                    catalog: CatalogItemValues(
                        name: "Tea", notes: "Loose leaf", categoryID: nil,
                        anyStore: true, storeIDs: []
                    ),
                    need: RememberedNeedValues(quantity: 2, purchaseNotes: "Green", urgency: .urgent)
                ), "\(failure) must fail after the command stages its pair")
            }

            let reopened = try PersistenceController(storeURL: url)
            let reopenedService = NeedService(persistence: reopened)
            XCTAssertTrue(
                try reopenedService.allCatalogItemIDs(householdID: selection.householdID).isEmpty,
                "\(failure) must not persist the staged catalog item"
            )
            XCTAssertTrue(
                try reopenedService.allActiveNeedIDs(householdID: selection.householdID).isEmpty,
                "\(failure) must not persist the staged need"
            )
        }
    }

    func testExplicitNormalizedNameVariantCreatesSeparateLinkedCatalogAndNeed() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let original = try service.createItem(name: "Sparkling Water", householdID: selection.householdID)

        let created = try service.createRememberedGrocery(
            householdID: selection.householdID,
            listID: selection.listID,
            catalog: CatalogItemValues(
                name: "  sparkling   water ", notes: "Lime", categoryID: nil,
                anyStore: true, storeIDs: []
            ),
            allowingCatalogNameCollision: true
        )

        XCTAssertNotEqual(created.itemID, original)
        XCTAssertEqual(try service.allCatalogItemIDs(householdID: selection.householdID), [original, created.itemID])
        XCTAssertEqual(try snapshot(created.needID, persistence: persistence).itemID, created.itemID)
    }

    func testOneTimeCompositeEditChangesOwnValuesWithoutCreatingCatalogItem() async throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let store = try service.createStore(name: "Publix", householdID: selection.householdID)
        let category = try service.createCategory(name: "Party", householdID: selection.householdID)
        let needID = try service.addOneTimeNeed(title: "Ice", listID: selection.listID)
        try service.setCarted(true, needID: needID)

        try await service.saveOneTimeGrocery(
            needID: needID,
            householdID: selection.householdID,
            listID: selection.listID,
            title: "Party ice",
            categoryID: category,
            storeIDs: [store],
            anyStore: false,
            need: RememberedNeedValues(quantity: 2, purchaseNotes: "Two bags", urgency: .urgent)
        )
        let state = try snapshot(needID, persistence: persistence)
        XCTAssertNil(state.itemID)
        XCTAssertEqual(state.title, "Party ice")
        XCTAssertEqual(state.quantity, 2)
        XCTAssertEqual(state.notes, "Two bags")
        XCTAssertEqual(state.urgency, .urgent)
        XCTAssertTrue(state.carted)
        XCTAssertEqual(state.oneTimeCategoryID, category)
        XCTAssertEqual(state.oneTimeStoreIDs, [store])
        XCTAssertTrue(try service.allCatalogItemIDs(householdID: selection.householdID).isEmpty)
    }

    func testDeniedCompositeSaveRollsBackCatalogAndNeedTogether() async throws {
        let url = temporaryStoreURL()
        var selection: (householdID: UUID, listID: UUID)!
        var created: CreatedRememberedGrocery!
        var before: NeedSnapshot!
        do {
            let persistence = try PersistenceController(storeURL: url)
            let service = NeedService(persistence: persistence)
            selection = try service.createHousehold()
            created = try service.createRememberedGrocery(
                householdID: selection.householdID,
                listID: selection.listID,
                catalog: CatalogItemValues(
                    name: "Coffee", notes: "Whole bean", categoryID: nil,
                    anyStore: true, storeIDs: []
                ),
                need: RememberedNeedValues(quantity: 2, purchaseNotes: "Dark roast", urgency: .urgent)
            )
            before = try snapshot(created.needID, persistence: persistence)
        }

        let denied = try PersistenceController(
            configuration: .local(storeURL: url),
            permissionPolicy: DenyPersistencePermissionPolicy()
        )
        let deniedService = NeedService(persistence: denied)
        do {
            try await deniedService.saveRememberedGrocery(
                needID: created.needID,
                householdID: selection.householdID,
                listID: selection.listID,
                catalog: CatalogItemValues(
                    name: "Espresso", notes: "Fine grind", categoryID: nil,
                    anyStore: true, storeIDs: []
                ),
                need: RememberedNeedValues(quantity: 5, purchaseNotes: "Changed", urgency: .normal)
            )
            XCTFail("A denied composite save must throw")
        } catch {}

        let reopened = try PersistenceController(storeURL: url)
        XCTAssertEqual(try snapshot(created.needID, persistence: reopened), before)
    }

    func testCompositeEditRejectsForeignPurchaseRulesWithoutChangingNeed() async throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selected = try service.createHousehold()
        let foreign = try service.createHousehold()
        let foreignStore = try service.createStore(name: "Foreign store", householdID: foreign.householdID)
        let needID = try service.addOneTimeNeed(
            title: "Flowers",
            householdID: selected.householdID,
            listID: selected.listID
        )
        let before = try snapshot(needID, persistence: persistence)

        do {
            try await service.saveOneTimeGrocery(
                needID: needID,
                householdID: selected.householdID,
                listID: selected.listID,
                title: "Bouquet",
                categoryID: nil,
                storeIDs: [foreignStore],
                anyStore: false,
                need: RememberedNeedValues(quantity: 2, purchaseNotes: "Red", urgency: .urgent)
            )
            XCTFail("Foreign purchase rules must be rejected")
        } catch {
            XCTAssertEqual(error as? NeedServiceError, .scopeChanged)
        }
        XCTAssertEqual(try snapshot(needID, persistence: persistence), before)
    }

    func testRememberedEditRejectsZeroAndDuplicateCatalogIdentityWithoutMutation() async throws {
        for malformedIdentity in ["zero", "duplicate"] {
            let persistence = try makePersistence()
            let service = NeedService(persistence: persistence)
            let selection = try service.createHousehold()
            let itemID = try service.createItem(name: "Original", householdID: selection.householdID)
            let needID = try service.addRememberedNeed(itemID: itemID, listID: selection.listID)
            let otherID = try service.createItem(name: "Other", householdID: selection.householdID)
            let context = persistence.simulationContext()
            try context.performAndWait {
                let request = Item.fetchRequest()
                request.predicate = NSPredicate(format: "id == %@", (malformedIdentity == "zero" ? itemID : otherID) as CVarArg)
                let item = try XCTUnwrap(context.fetch(request).first)
                item.id = malformedIdentity == "zero" ? PersistenceModel.unsetID : itemID
                try context.save()
            }
            let before = try snapshot(needID, persistence: persistence)

            do {
                try await service.saveRememberedGrocery(
                    needID: needID,
                    householdID: selection.householdID,
                    listID: selection.listID,
                    catalog: CatalogItemValues(
                        name: "Changed", notes: "Changed", categoryID: nil,
                        anyStore: true, storeIDs: []
                    ),
                    need: RememberedNeedValues(quantity: 4, purchaseNotes: "Changed", urgency: .urgent)
                )
                XCTFail("Malformed catalog identity must be rejected")
            } catch {
                XCTAssertEqual(error as? NeedServiceError, .invalidCatalogIdentity)
            }
            XCTAssertEqual(try snapshot(needID, persistence: persistence), before)
        }
    }

    func testRevisionExhaustionRejectsEditAndRemovalWithoutPartialRecoveryData() async throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let needID = try service.addOneTimeNeed(
            title: "Matches", householdID: selection.householdID, listID: selection.listID
        )
        try setRevision(Int64.max, needID: needID, persistence: persistence)
        let beforeEdit = try snapshot(needID, persistence: persistence)
        do {
            try await service.saveOneTimeGrocery(
                needID: needID,
                householdID: selection.householdID,
                listID: selection.listID,
                title: "Changed",
                categoryID: nil,
                storeIDs: [],
                anyStore: true,
                need: RememberedNeedValues(quantity: 2)
            )
            XCTFail("Revision exhaustion must reject the edit")
        } catch {
            XCTAssertEqual(error as? NeedServiceError, .scopeChanged)
        }
        XCTAssertEqual(try snapshot(needID, persistence: persistence), beforeEdit)

        try setRevision(Int64.max - 1, needID: needID, persistence: persistence)
        let operationsBefore = try clearOperationCount(persistence: persistence)
        XCTAssertThrowsError(try service.removeNeed(
            needID: needID,
            householdID: selection.householdID,
            listID: selection.listID,
            expectedRevision: Int64.max - 1
        )) { XCTAssertEqual($0 as? NeedServiceError, .scopeChanged) }
        XCTAssertFalse(try snapshot(needID, persistence: persistence).archived)
        XCTAssertEqual(try clearOperationCount(persistence: persistence), operationsBefore)
    }

    func testRememberedNeedAgainRejectsRevisionOverflowBeforeResettingValues() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let itemID = try service.createItem(name: "Oats", householdID: selection.householdID)
        let needID = try service.addRememberedNeed(
            itemID: itemID, listID: selection.listID, quantity: 3, notes: "Old note", urgency: .urgent
        )
        try service.setCarted(true, needID: needID)
        try setRevision(Int64.max, needID: needID, persistence: persistence)
        let before = try snapshot(needID, persistence: persistence)

        XCTAssertThrowsError(try service.addRememberedNeed(
            itemID: itemID,
            listID: selection.listID,
            householdID: selection.householdID,
            quantity: 1,
            notes: "Changed",
            urgency: .normal
        )) { XCTAssertEqual($0 as? NeedServiceError, .scopeChanged) }
        XCTAssertEqual(try snapshot(needID, persistence: persistence), before)
    }

    func testScopedOneTimeUncartPreservesDraftValuesAndCatalogIsolation() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selected = try service.createHousehold()
        let foreign = try service.createHousehold()
        let storeID = try service.createStore(name: "Costco", householdID: selected.householdID)
        let needID = try service.addOneTimeNeed(
            title: "Napkins",
            notes: "Blue",
            storeIDs: [storeID],
            anyStore: false,
            quantity: 4,
            urgency: .urgent,
            householdID: selected.householdID,
            listID: selected.listID
        )
        try service.setCarted(true, needID: needID)
        let before = try snapshot(needID, persistence: persistence)

        XCTAssertThrowsError(try service.uncartNeed(
            needID: needID, householdID: foreign.householdID, listID: foreign.listID
        )) { XCTAssertEqual($0 as? NeedServiceError, .scopeChanged) }
        XCTAssertEqual(try snapshot(needID, persistence: persistence), before)

        try service.uncartNeed(
            needID: needID, householdID: selected.householdID, listID: selected.listID
        )
        let after = try snapshot(needID, persistence: persistence)
        XCTAssertFalse(after.carted)
        XCTAssertEqual(after.title, before.title)
        XCTAssertEqual(after.quantity, before.quantity)
        XCTAssertEqual(after.notes, before.notes)
        XCTAssertEqual(after.urgency, before.urgency)
        XCTAssertEqual(after.oneTimeStoreIDs, before.oneTimeStoreIDs)
        XCTAssertEqual(after.revision, before.revision + 1)
        XCTAssertTrue(try service.allCatalogItemIDs(householdID: selected.householdID).isEmpty)
    }

    func testUndoSafelySkipsImportedRevisionThatCannotAdvance() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let needID = try service.addOneTimeNeed(
            title: "Imported", householdID: selection.householdID, listID: selection.listID
        )
        let operationID = try service.removeNeed(
            needID: needID,
            householdID: selection.householdID,
            listID: selection.listID,
            expectedRevision: try snapshot(needID, persistence: persistence).revision
        )
        let context = persistence.simulationContext()
        try context.performAndWait {
            let needRequest = Need.fetchRequest()
            needRequest.predicate = NSPredicate(format: "id == %@", needID as CVarArg)
            let importedNeed = try XCTUnwrap(context.fetch(needRequest).first)
            importedNeed.revision = Int64.max
            let operationRequest = ClearOperation.fetchRequest()
            operationRequest.predicate = NSPredicate(format: "id == %@", operationID as CVarArg)
            let operation = try XCTUnwrap(context.fetch(operationRequest).first)
            operation.snapshot = try JSONEncoder().encode(ClearCartedToken(
                id: operationID,
                householdID: selection.householdID,
                listID: selection.listID,
                revisionsByNeedID: [needID: Int64.max]
            ))
            try context.save()
        }

        XCTAssertEqual(try service.undoClear(operationID: operationID), 0)
        let unchanged = try snapshot(needID, persistence: persistence)
        XCTAssertTrue(unchanged.archived)
        XCTAssertEqual(unchanged.revision, Int64.max)
    }

    func testIndividualRemovalSurvivesRelaunchAndUndoPreservesCartedValue() throws {
        let url = temporaryStoreURL()
        var selection: (householdID: UUID, listID: UUID)!
        var needID: UUID!, operationID: UUID!
        do {
            let persistence = try PersistenceController(storeURL: url)
            let service = NeedService(persistence: persistence)
            selection = try service.createHousehold()
            needID = try service.addOneTimeNeed(title: "Batteries", quantity: 2, listID: selection.listID)
            let revision = try snapshot(needID, persistence: persistence).revision
            operationID = try service.removeNeed(
                needID: needID,
                householdID: selection.householdID,
                listID: selection.listID,
                expectedRevision: revision
            )
            XCTAssertTrue(try snapshot(needID, persistence: persistence).archived)
        }

        let reopened = try PersistenceController(storeURL: url)
        let service = NeedService(persistence: reopened)
        XCTAssertEqual(try service.undoClear(
            operationID: operationID,
            expectedHouseholdID: selection.householdID,
            expectedListID: selection.listID
        ), 1)
        let restored = try snapshot(needID, persistence: reopened)
        XCTAssertFalse(restored.archived)
        XCTAssertFalse(restored.carted)
        XCTAssertEqual(restored.quantity, 2)
        XCTAssertNil(restored.itemID)
        XCTAssertTrue(try service.allCatalogItemIDs(householdID: selection.householdID).isEmpty)
    }

    func testStaleRemovalRejectsWithoutOperationAndRenewedRememberedNeedBlocksUndoDuplicate() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let item = try service.createItem(name: "Bread", householdID: selection.householdID)
        let original = try service.addRememberedNeed(itemID: item, listID: selection.listID)
        let captured = try snapshot(original, persistence: persistence).revision
        try service.setQuantity(2, needID: original)
        XCTAssertThrowsError(try service.removeNeed(
            needID: original,
            householdID: selection.householdID,
            listID: selection.listID,
            expectedRevision: captured
        )) { XCTAssertEqual($0 as? NeedServiceError, .scopeChanged) }
        XCTAssertFalse(try snapshot(original, persistence: persistence).archived)

        let revision = try snapshot(original, persistence: persistence).revision
        let operation = try service.removeNeed(
            needID: original,
            householdID: selection.householdID,
            listID: selection.listID,
            expectedRevision: revision
        )
        let renewed = try service.addRememberedNeed(itemID: item, listID: selection.listID)
        XCTAssertNotEqual(renewed, original)
        XCTAssertEqual(try service.undoClear(operationID: operation), 0)
        XCTAssertTrue(try snapshot(original, persistence: persistence).archived)
        XCTAssertFalse(try snapshot(renewed, persistence: persistence).archived)
    }

    func testPersonAssignmentIsTemporaryAndSurvivesClearUndoAndReopen() throws {
        let url = temporaryStoreURL()
        var selection: (householdID: UUID, listID: UUID)!
        var needID: UUID!
        var personID: UUID!
        do {
            let persistence = try PersistenceController(storeURL: url)
            let service = NeedService(persistence: persistence)
            selection = try service.createHousehold()
            personID = try service.createPerson(
                name: "Michael", householdID: selection.householdID, listID: selection.listID
            )
            needID = try service.createRememberedGrocery(
                householdID: selection.householdID, listID: selection.listID,
                catalog: CatalogItemValues(
                    name: "Coffee", notes: "", categoryID: nil, anyStore: true, storeIDs: []
                ),
                personID: personID
            ).needID
            try service.setNeedCarted(
                needID: needID, householdID: selection.householdID,
                listID: selection.listID, carted: true
            )
            let token = try service.captureCarted(
                householdID: selection.householdID, listID: selection.listID
            )
            XCTAssertEqual(try service.clearCarted(using: token), 1)
            XCTAssertEqual(try service.undoClear(operationID: token.id), 1)
            XCTAssertEqual(try snapshot(needID, persistence: persistence).personID, personID)
        }

        let reopened = try PersistenceController(storeURL: url)
        let saved = try snapshot(needID, persistence: reopened)
        XCTAssertEqual(saved.personID, personID)
        XCTAssertEqual(saved.personName, "Michael")
        XCTAssertFalse(saved.itemHasPersonRelationship)
    }

    func testUnassignedPeopleAndTheirOrderSurviveReopen() throws {
        let url = temporaryStoreURL()
        var householdID: UUID!
        do {
            let persistence = try PersistenceController(storeURL: url)
            let service = NeedService(persistence: persistence)
            let selection = try service.createHousehold()
            householdID = selection.householdID
            let michael = try service.createPerson(
                name: "Michael", householdID: householdID, listID: selection.listID
            )
            let beka = try service.createPerson(
                name: "Beka", householdID: householdID, listID: selection.listID
            )
            try service.reorderPeople(
                [beka, michael], householdID: householdID, listID: selection.listID
            )
        }

        let reopened = try PersistenceController(storeURL: url)
        XCTAssertEqual(
            try orderedPersonNames(householdID, persistence: reopened), ["Beka", "Michael"]
        )
        let context = reopened.simulationContext()
        let visibleNames = try context.performAndWait {
            let people = try context.fetch(NavigationFetchRequests.people())
            let households = try context.fetch(NavigationFetchRequests.households())
            return GroceryRowScope.validPeople(
                people,
                households: households,
                selection: PersistenceSelection(householdID: householdID, listID: nil)
            ).map(\.name)
        }
        XCTAssertEqual(visibleNames, ["Beka", "Michael"])
    }

    func testReferencedPersonArchivesAndNewOccurrenceDoesNotRememberAssignment() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let personID = try service.createPerson(
            name: "Alex", householdID: selection.householdID, listID: selection.listID
        )
        let created = try service.createRememberedGrocery(
            householdID: selection.householdID, listID: selection.listID,
            catalog: CatalogItemValues(
                name: "Rice", notes: "", categoryID: nil, anyStore: true, storeIDs: []
            ),
            personID: personID
        )
        XCTAssertEqual(
            try service.personRemovalAction(
                personID: personID, householdID: selection.householdID, listID: selection.listID
            ),
            .archive
        )
        XCTAssertEqual(
            try service.removePerson(
                personID: personID, householdID: selection.householdID,
                listID: selection.listID, confirmedAction: .archive
            ),
            .archive
        )
        XCTAssertTrue(try personArchived(personID, persistence: persistence))
        XCTAssertEqual(try snapshot(created.needID, persistence: persistence).personID, personID)
        XCTAssertEqual(
            try service.personRemovalAction(
                personID: personID, householdID: selection.householdID, listID: selection.listID
            ),
            .keepArchived, "An archived, assigned person can only stay archived"
        )

        _ = try service.removeNeed(
            needID: created.needID, householdID: selection.householdID,
            listID: selection.listID, expectedRevision: 0
        )
        let newNeedID = try service.addRememberedNeed(itemID: created.itemID, listID: selection.listID)
        XCTAssertNil(try snapshot(newNeedID, persistence: persistence).personID)
    }

    func testPeopleManagementAndOneTimeAssignmentRespectHouseholdScope() async throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let local = try service.createHousehold()
        let foreign = try service.createHousehold()
        let first = try service.createPerson(
            name: "  Sam  ", householdID: local.householdID, listID: local.listID
        )
        let second = try service.createPerson(
            name: "Taylor", householdID: local.householdID, listID: local.listID
        )
        let foreignPerson = try service.createPerson(
            name: "Foreign", householdID: foreign.householdID, listID: foreign.listID
        )
        XCTAssertEqual(try orderedPersonNames(local.householdID, persistence: persistence), ["Sam", "Taylor"])
        try service.renamePerson(
            name: "  Morgan  ", personID: first,
            householdID: local.householdID, listID: local.listID
        )
        try service.reorderPeople(
            [second, first], householdID: local.householdID, listID: local.listID
        )
        XCTAssertEqual(try orderedPersonNames(local.householdID, persistence: persistence), ["Taylor", "Morgan"])

        let needID = try service.addOneTimeNeed(
            title: "Treat", personID: first,
            householdID: local.householdID, listID: local.listID
        )
        XCTAssertEqual(try snapshot(needID, persistence: persistence).personID, first)
        try await service.saveOneTimeGrocery(
            needID: needID, householdID: local.householdID, listID: local.listID,
            title: "Treat", categoryID: nil, storeIDs: [], anyStore: true,
            need: RememberedNeedValues(), personID: nil
        )
        XCTAssertNil(try snapshot(needID, persistence: persistence).personID)
        XCTAssertThrowsError(try service.addOneTimeNeed(
            title: "Wrong", personID: foreignPerson,
            householdID: local.householdID, listID: local.listID
        )) { XCTAssertEqual($0 as? NeedServiceError, .scopeChanged) }

        try service.setPersonArchived(
            true, personID: second, householdID: local.householdID, listID: local.listID
        )
        try service.setPersonArchived(
            false, personID: second, householdID: local.householdID, listID: local.listID
        )
        XCTAssertEqual(try orderedPersonNames(local.householdID, persistence: persistence), ["Morgan", "Taylor"])
    }

    func testPersonLabelMakesDuplicateIdentityExplicit() throws {
        let persistence = try makePersistence()
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let personID = try service.createPerson(
            name: "Alex", householdID: selection.householdID, listID: selection.listID
        )
        let needID = try service.addOneTimeNeed(
            title: "Snack", personID: personID,
            householdID: selection.householdID, listID: selection.listID
        )
        let context = persistence.simulationContext()
        try context.performAndWait {
            let needRequest = Need.fetchRequest()
            needRequest.predicate = NSPredicate(format: "id == %@", needID as CVarArg)
            let need = try XCTUnwrap(context.fetch(needRequest).first)
            let person = try XCTUnwrap(need.person)
            let household = try XCTUnwrap(need.list?.household)
            XCTAssertEqual(
                GroceryPersonLabel.text(for: person, people: [person], household: household),
                "Alex"
            )

            let duplicate = NSEntityDescription.insertNewObject(forEntityName: "Person", into: context) as! Person
            duplicate.id = personID
            duplicate.name = "Conflicting Alex"
            duplicate.household = household
            if let store = household.objectID.persistentStore { context.assign(duplicate, to: store) }
            try context.save()
            let people = try context.fetch(Person.fetchRequest())
            XCTAssertEqual(
                GroceryPersonLabel.text(for: person, people: people, household: household),
                "Person unavailable"
            )
        }
    }

    private struct NeedSnapshot: Equatable {
        let itemID: UUID?
        let title: String
        let quantity: Int64?
        let notes: String
        let urgency: NeedUrgency
        let carted: Bool
        let archived: Bool
        let revision: Int64
        let itemName: String?
        let itemNotes: String?
        let itemAnyStore: Bool
        let itemStoreIDs: Set<UUID>
        let oneTimeCategoryID: UUID?
        let oneTimeStoreIDs: Set<UUID>
        let personID: UUID?
        let personName: String?
        let itemHasPersonRelationship: Bool
    }

    private func snapshot(_ id: UUID, persistence: PersistenceController) throws -> NeedSnapshot {
        let context = persistence.simulationContext()
        return try context.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
            let need = try XCTUnwrap(context.fetch(request).first)
            return NeedSnapshot(
                itemID: need.item?.id,
                title: need.title,
                quantity: need.quantity,
                notes: need.notes,
                urgency: NeedUrgency(rawValue: need.urgency) ?? .normal,
                carted: need.carted,
                archived: need.archived,
                revision: need.revision,
                itemName: need.item?.name,
                itemNotes: need.item?.notes,
                itemAnyStore: need.item?.anyStore ?? false,
                itemStoreIDs: Set(need.item?.stores?.map(\.id) ?? []),
                oneTimeCategoryID: need.oneTimeCategory?.id,
                oneTimeStoreIDs: Set(need.oneTimeStores?.map(\.id) ?? []),
                personID: need.person?.id,
                personName: need.person?.name,
                itemHasPersonRelationship: need.item?.entity.relationshipsByName["person"] != nil
            )
        }
    }

    private func personArchived(_ id: UUID, persistence: PersistenceController) throws -> Bool {
        let context = persistence.simulationContext()
        return try context.performAndWait {
            let request = Person.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
            return try XCTUnwrap(context.fetch(request).first).isArchived
        }
    }

    private func orderedPersonNames(
        _ householdID: UUID, persistence: PersistenceController
    ) throws -> [String] {
        let context = persistence.simulationContext()
        return try context.performAndWait {
            let request = Person.fetchRequest()
            request.predicate = NSPredicate(format: "household.id == %@ AND isArchived == NO", householdID as CVarArg)
            request.sortDescriptors = [NSSortDescriptor(key: "displayOrder", ascending: true)]
            return try context.fetch(request).map(\.name)
        }
    }

    private func setRevision(_ revision: Int64, needID: UUID, persistence: PersistenceController) throws {
        let context = persistence.simulationContext()
        try context.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", needID as CVarArg)
            let need = try XCTUnwrap(context.fetch(request).first)
            need.revision = revision
            try context.save()
        }
    }

    private func clearOperationCount(persistence: PersistenceController) throws -> Int {
        let context = persistence.simulationContext()
        return try context.performAndWait {
            try context.count(for: NSFetchRequest<NSFetchRequestResult>(entityName: "ClearOperation"))
        }
    }

    private func makePersistence() throws -> PersistenceController {
        try PersistenceController(storeURL: temporaryStoreURL())
    }

    private func temporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoppingGroceryEditingTests-\(UUID().uuidString).sqlite")
    }
}

private enum CreationSaveFailure: CaseIterable, CustomStringConvertible {
    case permission
    case preSave

    var description: String {
        switch self {
        case .permission: return "permission denial"
        case .preSave: return "pre-save journal failure"
        }
    }
}

private final class GroceryCreationThrowingJournal: ShareAssociationJournal {
    func stagePrivateInserts(_ objects: Set<NSManagedObject>, controller: PersistenceController) throws {
        throw CocoaError(.fileWriteUnknown)
    }

    func pending() throws -> [PendingShareAssociation] { [] }

    func acknowledge(householdURI: URL, objectURIs: Set<URL>) throws {}

    /// SHOPPING-405: copy names only controls that are shown; there is no `All` control.
    func testGroceriesCopyNamesOnlyShownControls() {
        let lead = "A remembered item already has this name."
        XCTAssertEqual(GroceryEditorView.collisionMessage(shownMatches: .above),
                       "\(lead) Choose an existing match above or explicitly create a distinct item.")
        XCTAssertEqual(GroceryEditorView.collisionMessage(shownMatches: .below),
                       "\(lead) Use an existing item below or explicitly create a distinct item.")
        XCTAssertEqual(GroceryEditorView.collisionMessage(shownMatches: .none),
                       "\(lead) Change the name or explicitly create a distinct item.")
        XCTAssertEqual(GroceriesView.filteredEmptyHint(storeSelected: true),
            "Clear the selected store, or try another store, search, or filters. Your shared grocery list is unchanged.")
        XCTAssertEqual(GroceriesView.filteredEmptyHint(storeSelected: false),
            "Try another search or filters. Your shared grocery list is unchanged.")
        for hint in [true, false].map(GroceriesView.filteredEmptyHint(storeSelected:)) {
            XCTAssertFalse(hint.contains("All"), hint)
        }
    }

    /// SHOPPING-455: the `Where to buy` pills. No store chosen reads as Any store; Any store can be
    /// explicit beside chosen stores, and choosing the first or removing the last store turns it off.
    func testPurchaseRuleChoicePillRules() {
        let costco = UUID(), publix = UUID()
        var choice = PurchaseRuleChoice(storeIDs: [], anyStore: false)
        XCTAssertTrue(choice.isAnyStoreSelected)
        choice.toggleAnyStore()
        XCTAssertEqual(choice, PurchaseRuleChoice(storeIDs: [], anyStore: false), "Any store stays implicit")

        choice.toggle(costco)
        XCTAssertEqual(choice, PurchaseRuleChoice(storeIDs: [costco], anyStore: false))
        XCTAssertFalse(choice.isAnyStoreSelected)
        choice.toggleAnyStore()
        XCTAssertEqual(choice, PurchaseRuleChoice(storeIDs: [costco], anyStore: true))
        XCTAssertTrue(choice.isAnyStoreSelected, "Any store pill with stores chosen")
        choice.toggle(publix)
        XCTAssertEqual(choice, PurchaseRuleChoice(storeIDs: [costco, publix], anyStore: true))
        choice.toggle(costco)
        choice.toggle(publix)
        XCTAssertEqual(choice, PurchaseRuleChoice(storeIDs: [], anyStore: false), "removing the last store")

        var explicit = PurchaseRuleChoice(storeIDs: [], anyStore: true)
        explicit.toggle(costco)
        XCTAssertEqual(explicit, PurchaseRuleChoice(storeIDs: [costco], anyStore: false), "choosing the first store")
    }

    /// SHOPPING-455: the hints under `Where to buy`.
    func testPurchaseRuleChoiceHints() {
        let active = UUID(), archived = UUID(), deleted = UUID()
        let valid: Set<UUID> = [active, archived], activeIDs: Set<UUID> = [active]
        func hints(_ storeIDs: Set<UUID>, anyStore: Bool) -> [PurchaseRuleChoice.Hint] {
            PurchaseRuleChoice(storeIDs: storeIDs, anyStore: anyStore).hints(validStoreIDs: valid, activeStoreIDs: activeIDs)
        }
        XCTAssertEqual(hints([], anyStore: false), [])
        XCTAssertEqual(hints([active], anyStore: false), [])
        XCTAssertEqual(hints([active], anyStore: true), [.anyStoreKeepsSavedStores])
        XCTAssertEqual(hints([archived], anyStore: false), [.chooseActiveStore])
        XCTAssertEqual(hints([archived], anyStore: true), [.anyStoreKeepsSavedStores])
        XCTAssertEqual(hints([deleted], anyStore: false), [.removeUnavailableStores, .chooseActiveStore])
        XCTAssertEqual(hints([active, deleted], anyStore: false), [.removeUnavailableStores])
        XCTAssertEqual(PurchaseRuleChoice.Hint.chooseActiveStore.text, "Choose an active store or turn on Any store.")
        XCTAssertEqual(PurchaseRuleChoice.Hint.removeUnavailableStores.text,
                       "Remove unavailable stores, then choose where to buy.")
        XCTAssertEqual(PurchaseRuleChoice.Hint.anyStoreKeepsSavedStores.text,
                       "Can buy at any store; the saved stores remain available if you turn this off.")

        var choice = PurchaseRuleChoice(storeIDs: [active, deleted], anyStore: false)
        choice.removeStores(notIn: valid)
        XCTAssertEqual(choice.storeIDs, [active])
    }

    /// SHOPPING-455: a row's store summary drops trailing stores into `+<n>`, noting archived ones.
    func testStoreSummaryTruncation() {
        let labels = ["Costco", "Publix", "Walmart (archived)"]
        func summary(_ count: Int, anyStore: Bool = false) -> String {
            ShoppingItemStoreSummary.summary(anyStore: anyStore, storeLabels: labels, showing: count)
        }
        XCTAssertEqual(summary(3), "Costco, Publix, Walmart (archived)")
        XCTAssertEqual(summary(2), "Costco, Publix, +1 (includes archived)")
        XCTAssertEqual(summary(1), "Costco, +2 (includes archived)")
        XCTAssertEqual(summary(0), "+3 (includes archived)")
        XCTAssertEqual(ShoppingItemStoreSummary.summary(anyStore: false, storeLabels: ["Costco", "Publix"], showing: 1),
                       "Costco, +1")
        XCTAssertEqual(summary(1, anyStore: true),
                       "\(CatalogSuggestionPurchaseSummary.anyStoreLabel), Costco, +2 (includes archived)")
    }
}
