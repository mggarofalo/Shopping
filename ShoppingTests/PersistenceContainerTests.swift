import CoreData
import XCTest
import SwiftUI
import UIKit
@testable import Shopping

final class PersistenceContainerTests: XCTestCase {
    func testLocalDiskRelaunchPreservesNeedAndRecovery() throws {
        let url = temporaryURL("relaunch.sqlite")
        var householdID: UUID!, needID: UUID!, operationID: UUID!
        do {
            let persistence = try PersistenceController(storeURL: url)
            let service = NeedService(persistence: persistence)
            let ids = try service.createHousehold()
            householdID = ids.householdID
            let itemID = try service.createItem(name: "Milk", householdID: householdID)
            needID = try service.addRememberedNeed(itemID: itemID, listID: ids.listID, quantity: 3, notes: "Lactose free", urgency: .urgent)
            try service.setCarted(true, needID: needID)
            let token = try service.captureCarted(householdID: householdID, listID: ids.listID)
            operationID = token.id
            XCTAssertEqual(try service.clearCarted(using: token), 1)
        }
        let persistence = try PersistenceController(storeURL: url)
        let service = NeedService(persistence: persistence)
        XCTAssertEqual(try service.firstHouseholdSelection()?.householdID, householdID)
        XCTAssertEqual(try service.undoClear(operationID: operationID), 1)
        let context = persistence.simulationContext()
        try context.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", needID as CVarArg)
            let need = try XCTUnwrap(context.fetch(request).first)
            XCTAssertEqual(need.quantity, 3)
            XCTAssertEqual(need.notes, "Lactose free")
            XCTAssertEqual(need.urgency, NeedUrgency.urgent.rawValue)
            XCTAssertTrue(need.carted)
            XCTAssertFalse(need.archived)
        }
    }

    func testManagedDescriptorsUseDistinctPrivateAndSharedScopesWhileLocalHasNoCloudOptions() {
        let privateURL = temporaryURL("private.sqlite")
        let sharedURL = temporaryURL("shared.sqlite")
        let managed = PersistenceConfiguration.managed(
            privateURL: privateURL,
            sharedURL: sharedURL,
            containerIdentifier: "iCloud.com.example.shopping"
        ).makeDescriptions()
        XCTAssertEqual(managed.map(\.url), [privateURL, sharedURL])
        XCTAssertEqual(managed[0].cloudKitContainerOptions?.databaseScope, .private)
        XCTAssertEqual(managed[1].cloudKitContainerOptions?.databaseScope, .shared)
        XCTAssertTrue(managed.allSatisfy { $0.type == NSSQLiteStoreType })

        let local = PersistenceConfiguration.local(storeURL: privateURL).makeDescriptions()
        XCTAssertNil(local[0].cloudKitContainerOptions)
    }

    @MainActor
    func testBootstrapConsumesHistoryOnlyForManagedCloudKitStores() {
        let privateURL = temporaryURL("private-history.sqlite")
        XCTAssertFalse(PersistenceBootstrap.consumesPersistentHistory(
            for: .local(storeURL: privateURL)
        ))
        XCTAssertTrue(PersistenceBootstrap.consumesPersistentHistory(
            for: .managed(
                privateURL: privateURL,
                sharedURL: temporaryURL("shared-history.sqlite"),
                containerIdentifier: "iCloud.com.example.shopping"
            )
        ))
    }

    func testPermissionAndJournalFailuresRollbackWholeCommand() throws {
        let denied = try PersistenceController(
            configuration: .local(storeURL: temporaryURL("denied.sqlite")),
            permissionPolicy: DenyPersistencePermissionPolicy()
        )
        XCTAssertThrowsError(try NeedService(persistence: denied).createHousehold()) {
            XCTAssertEqual($0 as? PersistencePermissionError, .updateDenied)
        }
        XCTAssertEqual(try count(Household.fetchRequest(), in: denied.simulationContext()), 0)

        let journal = FailingJournal()
        let journalDenied = try PersistenceController(
            configuration: .local(storeURL: temporaryURL("journal.sqlite")),
            shareAssociationJournal: journal
        )
        XCTAssertThrowsError(try NeedService(persistence: journalDenied).createHousehold())
        XCTAssertEqual(try count(Household.fetchRequest(), in: journalDenied.simulationContext()), 0)
        XCTAssertEqual(journal.stageAttempts, 1)
    }

    func testMultipleLocalStoresKeepFirstPrimaryAndHistoryCheckpointsPerStore() async throws {
        let firstURL = temporaryURL("first.sqlite")
        let secondURL = temporaryURL("second.sqlite")
        let persistence = try PersistenceController(storeURL: firstURL, additionalStoreURLs: [secondURL])
        XCTAssertEqual(persistence.storeBindings.count, 2)
        XCTAssertEqual(persistence.primaryStore?.url, firstURL)
        _ = try NeedService(persistence: persistence).createHousehold()

        let secondStore = try XCTUnwrap(persistence.storeBindings.last?.store)
        let external = persistence.simulationContext()
        try external.performAndWait {
            let household = NSEntityDescription.insertNewObject(forEntityName: "Household", into: external) as! Household
            household.id = UUID()
            household.name = "Second store"
            external.assign(household, to: secondStore)
            try external.save()
        }

        let checkpoints = MemoryCheckpointStore()
        let consumer = PersistentHistoryConsumer(persistence: persistence, checkpoints: checkpoints)
        _ = try await consumer.consume()
        XCTAssertEqual(checkpoints.identifiers, Set(persistence.storeBindings.map { $0.store.identifier }))
    }

    func testOverlappingHistoryTriggersCoalesceAndCheckpointFailureRetries() async throws {
        let persistence = try PersistenceController(storeURL: temporaryURL("history.sqlite"))
        let service = NeedService(persistence: persistence)
        let ids = try service.createHousehold()
        let needID = try service.addOneTimeNeed(title: "Ice", listID: ids.listID)
        let external = persistence.simulationContext()
        try external.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", needID as CVarArg)
            let need = try XCTUnwrap(external.fetch(request).first)
            need.quantity = 2
            need.revision += 1
            try external.save()
        }

        let checkpoints = MemoryCheckpointStore(failFirstSave: true)
        let consumer = PersistentHistoryConsumer(persistence: persistence, checkpoints: checkpoints)
        async let first = consumer.consume()
        async let second = consumer.consume()
        do {
            _ = try await (first, second)
            XCTFail("Checkpoint failure must surface")
        } catch {}
        XCTAssertNil(checkpoints.latestToken)

        let consumed = try await consumer.consume()
        XCTAssertEqual(consumed, 1)
        XCTAssertNotNil(checkpoints.latestToken)
        XCTAssertEqual(checkpoints.successfulSaveCount, 1)
    }

    func testLoadFailurePreservesOriginalBytes() throws {
        let parent = temporaryURL("not-a-directory")
        let bytes = Data("keep me".utf8)
        try bytes.write(to: parent)
        XCTAssertThrowsError(try PersistenceController(storeURL: parent.appendingPathComponent("Shopping.sqlite")))
        XCTAssertEqual(try Data(contentsOf: parent), bytes)
    }

    func testShareJournalAcknowledgesCapturedURIsWithoutDroppingNewerEntries() throws {
        let url = temporaryURL("associations.json")
        let household = URL(string: "x-coredata://household")!
        let first = URL(string: "x-coredata://object-a")!
        let second = URL(string: "x-coredata://object-b")!
        try JSONEncoder().encode([
            PendingShareAssociation(householdURI: household, objectURIs: [first])
        ]).write(to: url)
        let journal = FileShareAssociationJournal(url: url)
        let captured = try XCTUnwrap(journal.pending().first)

        try JSONEncoder().encode([
            PendingShareAssociation(householdURI: household, objectURIs: [first, second])
        ]).write(to: url, options: .atomic)
        try journal.acknowledge(householdURI: household, objectURIs: captured.objectURIs)

        XCTAssertEqual(try journal.pending(), [
            PendingShareAssociation(householdURI: household, objectURIs: [second])
        ])
    }

    func testPostShareChildrenStayWithEachRootAndOnlyOwnerGraphEntersAssociationJournal() throws {
        let lifetime = SQLiteTestFixtureLifetime()
        addTeardownBlock { try lifetime.cleanup() }
        let directory = try lifetime.makeDirectory()
        let ownerURL = directory.appendingPathComponent("owner.sqlite")
        let participantURL = directory.appendingPathComponent("participant.sqlite")
        let journal = RoleMappedAssociationJournal(url: directory.appendingPathComponent("associations.json"),
            ownerURL: ownerURL, participantURL: participantURL)
        let persistence = lifetime.own(try PersistenceController(
            configuration: .local(storeURL: ownerURL, additionalStoreURLs: [participantURL]),
            shareAssociationJournal: journal))
        let ownerStore = try XCTUnwrap(persistence.primaryStore)
        let participantStore = try XCTUnwrap(persistence.storeBindings.first { $0.store.url == participantURL }?.store)
        let context = lifetime.own(persistence.simulationContext())
        let roots = try context.performAndWait { () -> [(UUID, UUID)] in
            try [ownerStore, participantStore].enumerated().map { index, store in
                let home = Household(context: context)
                home.id = UUID()
                home.name = index == 0 ? "Owner home" : "Participant home"
                context.assign(home, to: store)
                let list = GroceryList(context: context)
                list.id = UUID()
                list.household = home
                context.assign(list, to: store)
                try context.save()
                return (home.id, list.id)
            }
        }
        // The roots stand in for already imported/shared roots. All later child
        // commands and save-time association staging below are the real services.
        // Only the store-role lookup is simulated; no native share or ACL is proven.
        let service = NeedService(persistence: persistence)
        var childIDs: [Set<UUID>] = []
        var needIDs: [UUID] = []
        for (homeID, listID) in roots {
            let storeID = try service.createStore(name: "Shop", householdID: homeID)
            let categoryID = try service.createCategory(name: "Pantry", householdID: homeID)
            let personID = try service.createPerson(name: "Assignee", householdID: homeID, listID: listID)
            let itemID = try service.createItem(name: "Milk", householdID: homeID)
            try service.setCategory(itemID: itemID, categoryID: categoryID)
            let rememberedID = try service.addRememberedNeed(itemID: itemID, listID: listID)
            let oneTimeID = try service.addOneTimeNeed(title: "Ice", householdID: homeID, listID: listID)
            childIDs.append([storeID, categoryID, personID, itemID, rememberedID, oneTimeID])
            needIDs.append(oneTimeID)
        }
        let session = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.routing",
            environment: "Development", accountRecordName: "shopper")
        let cart = PersonalCartService(persistence: persistence, sessionProvider: RoutingSession(session: session))
        for (index, root) in roots.enumerated() {
            try cart.cart(needID: needIDs[index], householdID: root.0, listID: root.1)
        }
        let home = try XCTUnwrap(HomeDiscoveryService(persistence: persistence).discover().homes.first {
            $0.graph.householdID == roots[0].0
        })
        let removal = HomeMembershipRemoval(id: UUID(), origin: ActiveHomeScope(session: session, graph: home.graph),
            share: MembershipTransportDouble.share, ownerParticipantID: "owner", participantIDs: ["friend"],
            cancelledInvitationID: nil, purpose: .removeMember, confirmedAt: Date())
        try cart.retainHomeMemberRemoval(removal)
        try context.performAndWait {
            context.reset()
            var allChildren: [NSManagedObject] = try context.fetch(Store.fetchRequest())
            allChildren.append(contentsOf: try context.fetch(Category.fetchRequest()))
            allChildren.append(contentsOf: try context.fetch(Person.fetchRequest()))
            allChildren.append(contentsOf: try context.fetch(Item.fetchRequest()))
            allChildren.append(contentsOf: try context.fetch(Need.fetchRequest()))
            for (index, ids) in childIDs.enumerated() {
                let children = allChildren.filter { object in
                    (object.value(forKey: "id") as? UUID).map(ids.contains) ?? false
                }
                XCTAssertEqual(children.count, ids.count)
                XCTAssertTrue(children.allSatisfy { $0.objectID.persistentStore == (index == 0 ? ownerStore : participantStore) })
            }
            let entries = try journal.pending()
            XCTAssertEqual(entries.count, 1)
            let entry = try XCTUnwrap(entries.first)
            let ownerRoot = try XCTUnwrap(context.fetch(Household.fetchRequest()).first { $0.id == roots[0].0 })
            XCTAssertEqual(entry.householdURI, ownerRoot.objectID.uriRepresentation())
            let ownerChildren = allChildren.filter { $0.objectID.persistentStore == ownerStore }
            XCTAssertTrue(Set(ownerChildren.map { $0.objectID.uriRepresentation() }).isSubset(of: entry.objectURIs))
            let participantChildren = allChildren.filter { $0.objectID.persistentStore == participantStore }
            XCTAssertTrue(Set(participantChildren.map { $0.objectID.uriRepresentation() }).isDisjoint(with: entry.objectURIs))
            let records = try context.fetch(NSFetchRequest<PersonalCartRecord>(entityName: "PersonalCartRecord"))
            XCTAssertTrue(records.contains { $0.kind == "homeMemberRemoval" })
            XCTAssertGreaterThan(records.count, 1, "The fixture must include real cart records as well as lifecycle retention")
            XCTAssertTrue(records.allSatisfy { $0.objectID.persistentStore == ownerStore })
            XCTAssertTrue(records.allSatisfy { ShareAssociationScope.household(for: $0) == nil })
            XCTAssertTrue(Set(records.map { $0.objectID.uriRepresentation() }).isDisjoint(with: entry.objectURIs))
        }
    }

    func testPersonResolvesToHouseholdForManagedShareAssociation() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let personID = try service.createPerson(
            name: "Sam", householdID: selection.householdID, listID: selection.listID
        )
        let context = persistence.simulationContext()
        try context.performAndWait {
            let request = Person.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", personID as CVarArg)
            let person = try XCTUnwrap(context.fetch(request).first)
            XCTAssertEqual(ShareAssociationScope.household(for: person), person.household)
            XCTAssertEqual(ShareAssociationScope.household(for: person)?.id, selection.householdID)
        }
    }


    func testPartialImportedGraphDoesNotBecomeSelectionOrTriggerReplacementEligibility() throws {
        let persistence = try PersistenceController(storeURL: temporaryURL("partial-import.sqlite"))
        let context = persistence.simulationContext()
        try context.performAndWait {
            let household = NSEntityDescription.insertNewObject(forEntityName: "Household", into: context) as! Household
            household.id = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
            household.name = "Import pending"
            let list = NSEntityDescription.insertNewObject(forEntityName: "GroceryList", into: context) as! GroceryList
            list.id = UUID()
            list.household = household
            try context.save()
        }

        let service = NeedService(persistence: persistence)
        XCTAssertNil(try service.firstHouseholdSelection())
        XCTAssertFalse(try service.isPersistentStoreEmpty())
    }


    func testIncompleteItemAndStoreIdentitiesStayOutOfCatalogSuggestionsAndEligibility() throws {
        let persistence = try PersistenceController(storeURL: temporaryURL("incomplete-catalog.sqlite"))
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let storeID = try service.createStore(name: "Market", householdID: selection.householdID)
        let itemID = try service.createItem(
            name: "Milk",
            storeIDs: [storeID],
            householdID: selection.householdID,
            anyStore: false
        )
        let needID = try service.addRememberedNeed(itemID: itemID, listID: selection.listID)

        let context = persistence.simulationContext()
        try context.performAndWait {
            let householdRequest = Household.fetchRequest()
            householdRequest.predicate = NSPredicate(format: "id == %@", selection.householdID as CVarArg)
            let household = try XCTUnwrap(context.fetch(householdRequest).first)

            let incompleteStore = NSEntityDescription.insertNewObject(forEntityName: "Store", into: context) as! Store
            incompleteStore.setPrimitiveValue(nil, forKey: "id")
            incompleteStore.name = "Importing store"
            incompleteStore.isArchived = false
            incompleteStore.household = household

            let incompleteItem = NSEntityDescription.insertNewObject(forEntityName: "Item", into: context) as! Item
            incompleteItem.setPrimitiveValue(nil, forKey: "id")
            incompleteItem.name = "Importing item"
            incompleteItem.notes = ""
            incompleteItem.anyStore = true
            incompleteItem.isArchived = false
            incompleteItem.household = household
            try context.save()
        }

        XCTAssertEqual(try service.catalogSuggestionNames(householdID: selection.householdID), ["Milk"])
        XCTAssertEqual(try service.allCatalogItemIDs(householdID: selection.householdID), Set([itemID]))
        XCTAssertEqual(
            try service.filteredCatalogItemIDs(householdID: selection.householdID, filter: CatalogItemFilter()),
            [itemID]
        )
        XCTAssertEqual(try service.allActiveNeedIDs(householdID: selection.householdID), Set([needID]))
        let zeroStoreFilter = CatalogItemFilter(
            purchase: PurchaseFilter(selectedStoreID: PersistenceModel.unsetID)
        )
        XCTAssertTrue(
            try service.filteredCatalogItemIDs(householdID: selection.householdID, filter: zeroStoreFilter).isEmpty
        )
        XCTAssertEqual(
            try service.filteredActiveNeedIDs(householdID: selection.householdID, filter: GroceryNeedFilter()),
            [needID]
        )
        XCTAssertTrue(
            try service.filteredActiveNeedIDs(
                householdID: selection.householdID,
                filter: GroceryNeedFilter(purchase: PurchaseFilter(selectedStoreID: PersistenceModel.unsetID))
            ).isEmpty
        )
    }

    func testDuplicateCatalogAndStoreIdentitiesFailWithTypedErrors() throws {
        let persistence = try PersistenceController(storeURL: temporaryURL("duplicate-catalog.sqlite"))
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let storeID = try service.createStore(name: "Market", householdID: selection.householdID)
        let itemID = try service.createItem(name: "Milk", householdID: selection.householdID)
        let context = persistence.simulationContext()
        try context.performAndWait {
            let householdRequest = Household.fetchRequest()
            householdRequest.predicate = NSPredicate(format: "id == %@", selection.householdID as CVarArg)
            let household = try XCTUnwrap(context.fetch(householdRequest).first)

            let duplicateStore = NSEntityDescription.insertNewObject(forEntityName: "Store", into: context) as! Store
            duplicateStore.id = storeID
            duplicateStore.name = "Duplicate market"
            duplicateStore.isArchived = true
            duplicateStore.household = household

            let duplicateItem = NSEntityDescription.insertNewObject(forEntityName: "Item", into: context) as! Item
            duplicateItem.id = itemID
            duplicateItem.name = "Duplicate milk"
            duplicateItem.notes = ""
            duplicateItem.anyStore = true
            duplicateItem.isArchived = true
            duplicateItem.household = household
            try context.save()
        }

        XCTAssertThrowsError(
            try service.filteredCatalogItemIDs(householdID: selection.householdID, filter: CatalogItemFilter())
        ) { XCTAssertEqual($0 as? NeedServiceError, .invalidStoreIdentity) }
        XCTAssertThrowsError(try service.allCatalogItemIDs(householdID: selection.householdID)) {
            XCTAssertEqual($0 as? NeedServiceError, .invalidCatalogIdentity)
        }
        XCTAssertThrowsError(try service.updateItemMetadata(
            itemID: itemID, householdID: selection.householdID,
            name: "Changed", notes: "", categoryID: nil, isArchived: true
        )) { XCTAssertEqual($0 as? NeedServiceError, .invalidCatalogIdentity) }
        XCTAssertThrowsError(try service.setStoreArchived(true, storeID: storeID, householdID: selection.householdID)) {
            XCTAssertEqual($0 as? NeedServiceError, .invalidStoreIdentity)
        }
        let verify = persistence.simulationContext()
        try verify.performAndWait {
            let items = try verify.fetch(Item.fetchRequest())
            XCTAssertEqual(Set(items.map(\.name)), ["Milk", "Duplicate milk"])
            XCTAssertEqual(items.filter { !$0.isArchived }.count, 1)
            let stores = try verify.fetch(Store.fetchRequest())
            XCTAssertEqual(stores.filter { !$0.isArchived }.count, 1)
        }
    }




    func testClearRetryRejectsSingleOtherScopeOrDifferentPayloadOperation() throws {
        do {
            let persistence = try PersistenceController(storeURL: temporaryURL("clear-other-scope.sqlite"))
            let service = NeedService(persistence: persistence)
            let first = try service.createHousehold(name: "First")
            let second = try service.createHousehold(name: "Second")
            let needID = try service.addOneTimeNeed(title: "Ice", listID: first.listID)
            try service.setCarted(true, needID: needID)
            let token = try service.captureCarted(householdID: first.householdID, listID: first.listID)
            let imported = persistence.simulationContext()
            try imported.performAndWait {
                let householdRequest = Household.fetchRequest()
                householdRequest.predicate = NSPredicate(format: "id == %@", second.householdID as CVarArg)
                let household = try XCTUnwrap(imported.fetch(householdRequest).first)
                let listRequest = GroceryList.fetchRequest()
                listRequest.predicate = NSPredicate(format: "id == %@", second.listID as CVarArg)
                let list = try XCTUnwrap(imported.fetch(listRequest).first)
                let operation = NSEntityDescription.insertNewObject(forEntityName: "ClearOperation", into: imported) as! ClearOperation
                operation.id = token.id
                operation.createdAt = Date()
                operation.snapshot = try JSONEncoder().encode(ClearCartedToken(
                    id: token.id,
                    householdID: second.householdID,
                    listID: second.listID,
                    revisionsByNeedID: [:]
                ))
                operation.household = household
                operation.list = list
                try imported.save()
            }

            XCTAssertThrowsError(try service.clearCarted(using: token)) {
                XCTAssertEqual($0 as? NeedServiceError, .scopeChanged)
            }
            XCTAssertFalse(try isArchived(needID, in: persistence))
            XCTAssertEqual(try service.allActiveNeedIDs(householdID: first.householdID), [needID])
        }

        do {
            let persistence = try PersistenceController(storeURL: temporaryURL("clear-payload.sqlite"))
            let service = NeedService(persistence: persistence)
            let selection = try service.createHousehold()
            let needID = try service.addOneTimeNeed(title: "Ice", listID: selection.listID)
            try service.setCarted(true, needID: needID)
            let token = try service.captureCarted(householdID: selection.householdID, listID: selection.listID)
            let imported = persistence.simulationContext()
            try imported.performAndWait {
                let householdRequest = Household.fetchRequest()
                householdRequest.predicate = NSPredicate(format: "id == %@", selection.householdID as CVarArg)
                let household = try XCTUnwrap(imported.fetch(householdRequest).first)
                let listRequest = GroceryList.fetchRequest()
                listRequest.predicate = NSPredicate(format: "id == %@", selection.listID as CVarArg)
                let list = try XCTUnwrap(imported.fetch(listRequest).first)
                let operation = NSEntityDescription.insertNewObject(forEntityName: "ClearOperation", into: imported) as! ClearOperation
                operation.id = token.id
                operation.createdAt = Date()
                operation.snapshot = try JSONEncoder().encode(ClearCartedToken(
                    id: token.id,
                    householdID: selection.householdID,
                    listID: selection.listID,
                    revisionsByNeedID: [needID: token.revisionsByNeedID[needID, default: 0] + 1]
                ))
                operation.household = household
                operation.list = list
                try imported.save()
            }

            XCTAssertThrowsError(try service.clearCarted(using: token)) {
                XCTAssertEqual($0 as? NeedServiceError, .scopeChanged)
            }
            XCTAssertFalse(try isArchived(needID, in: persistence))
        }
    }

    func testCartedRowScopeRejectsForeignHouseholdWithDuplicateListID() throws {
        let persistence = try PersistenceController(storeURL: temporaryURL("carted-scope.sqlite"))
        let service = NeedService(persistence: persistence)
        let first = try service.createHousehold(name: "First")
        let second = try service.createHousehold(name: "Second")
        let firstNeedID = try service.addOneTimeNeed(title: "First", listID: first.listID)
        let secondNeedID = try service.addOneTimeNeed(title: "Second", listID: second.listID)
        try service.setCarted(true, needID: firstNeedID)
        try service.setCarted(true, needID: secondNeedID)
        let context = persistence.simulationContext()
        try context.performAndWait {
            let secondListRequest = GroceryList.fetchRequest()
            secondListRequest.predicate = NSPredicate(format: "id == %@", second.listID as CVarArg)
            try XCTUnwrap(context.fetch(secondListRequest).first).id = first.listID
            try context.save()

            let needs = try context.fetch(Need.fetchRequest())
            let selection = PersistenceSelection(householdID: first.householdID, listID: first.listID)
            let canonicalList = GroceryRowScope.canonicalList(
                try context.fetch(GroceryList.fetchRequest()),
                households: try context.fetch(Household.fetchRequest()),
                selection: selection
            )
            XCTAssertNil(canonicalList, "A globally duplicated list identity cannot select a writable graph")
            let visible = needs.filter { GroceryRowScope.matches($0, canonicalList: canonicalList) && $0.carted }
            XCTAssertTrue(visible.isEmpty)
        }
    }

    func testClearRecoveryRejectsWrongExpectedScopeAndDuplicateOperationIdentityWithoutMutation() throws {
        let persistence = try PersistenceController(storeURL: temporaryURL("ambiguous-clear.sqlite"))
        let service = NeedService(persistence: persistence)
        let first = try service.createHousehold(name: "First")
        let second = try service.createHousehold(name: "Second")
        let firstNeed = try service.addOneTimeNeed(title: "First ice", listID: first.listID)
        let secondNeed = try service.addOneTimeNeed(title: "Second ice", listID: second.listID)
        try service.setCarted(true, needID: firstNeed)
        try service.setCarted(true, needID: secondNeed)
        let firstToken = try service.captureCarted(householdID: first.householdID, listID: first.listID)
        let secondToken = try service.captureCarted(householdID: second.householdID, listID: second.listID)
        XCTAssertEqual(try service.clearCarted(using: firstToken), 1)
        XCTAssertEqual(try service.clearCarted(using: secondToken), 1)

        XCTAssertThrowsError(try service.undoClear(
            operationID: firstToken.id,
            expectedHouseholdID: second.householdID,
            expectedListID: second.listID
        )) { XCTAssertEqual($0 as? NeedServiceError, .scopeChanged) }
        XCTAssertTrue(try isArchived(firstNeed, in: persistence))
        XCTAssertTrue(try isArchived(secondNeed, in: persistence))

        let imported = persistence.simulationContext()
        try imported.performAndWait {
            let operationRequest = ClearOperation.fetchRequest()
            operationRequest.predicate = NSPredicate(format: "id == %@", secondToken.id as CVarArg)
            let secondOperation = try XCTUnwrap(imported.fetch(operationRequest).first)
            secondOperation.id = firstToken.id
            let needRequest = Need.fetchRequest()
            needRequest.predicate = NSPredicate(format: "id == %@", secondNeed as CVarArg)
            try XCTUnwrap(imported.fetch(needRequest).first).clearOperationID = firstToken.id
            try imported.save()
        }

        XCTAssertThrowsError(try service.undoClear(
            operationID: firstToken.id,
            expectedHouseholdID: first.householdID,
            expectedListID: first.listID
        )) { XCTAssertEqual($0 as? NeedServiceError, .invalidClearOperationIdentity) }
        XCTAssertThrowsError(try service.clearCarted(using: firstToken)) {
            XCTAssertEqual($0 as? NeedServiceError, .invalidClearOperationIdentity)
        }
        XCTAssertTrue(try isArchived(firstNeed, in: persistence))
        XCTAssertTrue(try isArchived(secondNeed, in: persistence))
    }

    func testMissingImportedClearSnapshotLeavesArchivedOccurrenceRetryable() throws {
        let persistence = try PersistenceController(storeURL: temporaryURL("missing-snapshot.sqlite"))
        let service = NeedService(persistence: persistence)
        let ids = try service.createHousehold()
        let needID = try service.addOneTimeNeed(title: "Ice", listID: ids.listID)
        try service.setCarted(true, needID: needID)
        let token = try service.captureCarted(householdID: ids.householdID, listID: ids.listID)
        XCTAssertEqual(try service.clearCarted(using: token), 1)
        let imported = persistence.simulationContext()
        try imported.performAndWait {
            let request = ClearOperation.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", token.id as CVarArg)
            try XCTUnwrap(imported.fetch(request).first).snapshot = nil
            try imported.save()
        }

        XCTAssertThrowsError(try service.undoClear(operationID: token.id)) {
            XCTAssertEqual($0 as? NeedServiceError, .incompleteRecoveryData)
        }
        let verify = persistence.simulationContext()
        try verify.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", needID as CVarArg)
            let need = try XCTUnwrap(verify.fetch(request).first)
            XCTAssertTrue(need.archived)
            XCTAssertEqual(need.clearOperationID, token.id)
        }
    }

    private func isArchived(_ needID: UUID, in persistence: PersistenceController) throws -> Bool {
        let context = persistence.simulationContext()
        return try context.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", needID as CVarArg)
            return try XCTUnwrap(context.fetch(request).first).archived
        }
    }

    private func count<T>(_ request: NSFetchRequest<T>, in context: NSManagedObjectContext) throws -> Int {
        try context.performAndWait { try context.count(for: request) }
    }

    private func temporaryURL(_ name: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoppingContainerTests-\(UUID().uuidString)-\(name)")
    }
}

private final class FailingJournal: ShareAssociationJournal {
    private(set) var stageAttempts = 0
    func stagePrivateInserts(_ objects: Set<NSManagedObject>, controller: PersistenceController) throws {
        stageAttempts += 1
        throw CocoaError(.fileWriteUnknown)
    }
    func pending() throws -> [PendingShareAssociation] { [] }
    func acknowledge(householdURI: URL, objectURIs: Set<URL>) throws {}
}

private final class MemoryCheckpointStore: HistoryCheckpointStore {
    private let lock = NSLock()
    private var tokens: [String: NSPersistentHistoryToken] = [:]
    private var shouldFail: Bool
    private(set) var successfulSaveCount = 0

    init(failFirstSave: Bool = false) { shouldFail = failFirstSave }

    var identifiers: Set<String> { lock.withLock { Set(tokens.keys) } }
    var latestToken: NSPersistentHistoryToken? { lock.withLock { tokens.values.first } }

    func load(for storeIdentifier: String) throws -> NSPersistentHistoryToken? {
        lock.withLock { tokens[storeIdentifier] }
    }

    func save(_ token: NSPersistentHistoryToken, for storeIdentifier: String) throws {
        try lock.withLock {
            if shouldFail {
                shouldFail = false
                throw CocoaError(.fileWriteUnknown)
            }
            tokens[storeIdentifier] = token
            successfulSaveCount += 1
        }
    }
}


extension PersistenceContainerTests {
    @MainActor
    func testActivationRetiresMountedGroceriesBeforeInvalidatingFetchedObjects() async throws {
        enum Expected: Error { case stopBeforeCloudAccount }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("original.sqlite")
        let fixture = try ShoppingPreviewFixtures.make(.populated, storeURL: sourceURL)
        let suite = "Shopping.BootstrapTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let accountRequested = expectation(description: "Account opens after outgoing presentation retirement")
        var providerCalled = false
        let bootstrap = PersistenceBootstrap(configuration: { .local(storeURL: sourceURL) },
            preloadedPreviewEnvironment: fixture, defaults: defaults, makeAccountProvider: { base in
                providerCalled = true
                return try ShopperSessionProvider(containerIdentifier: "iCloud.test.retirement", environment: "Development",
                    cacheDirectory: base.appendingPathComponent("Bindings"), lookup: .init(
                        status: { .available }, recordName: { "account-A" }))
            }, accountStoreDirectory: { directory }, activateAccountStore: { _, _, _, _ in
                accountRequested.fulfill()
                throw Expected.stopBeforeCloudAccount
            })
        bootstrap.start()
        guard case .ready(let ready) = bootstrap.state else { return XCTFail("Missing isolated grocery fixture") }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previousWindow = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: PersistenceRootView(bootstrap: bootstrap))
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil; previousWindow?.makeKeyAndVisible() }
        try await waitForState("presentation mount") { bootstrap.isPresentationMounted(ready.presentation.id) }
        let context = ready.persistence.container.viewContext
        let stores = try context.fetch(Store.fetchRequest())
        XCTAssertFalse(stores.isEmpty)
        context.processPendingChanges()

        // This is the real setup command, with real mounted GroceriesView FRCs and notifications.
        let choice = try await bootstrap.prepareInvitationSetup()
        XCTAssertTrue(providerCalled)
        XCTAssertTrue(ready.presentation.isActive, "Account verification must precede retirement")
        try await bootstrap.confirmInvitationSetup(choice, copyLocal: true)
        XCTAssertFalse(ready.presentation.isActive)
        XCTAssertEqual(ready.persistence.container.persistentStoreCoordinator.persistentStores.count, 1)
        XCTAssertFalse(stores[0].name.isEmpty)
        // Already queued presentation callbacks must be harmless even before SwiftUI unmounts it.
        NotificationCenter.default.post(name: .NSManagedObjectContextObjectsDidChange, object: context)
        await fulfillment(of: [accountRequested], timeout: 5)
        // The injected provider fulfills before throwing. Wait for the bootstrap
        // to consume that failure, rather than treating provider entry as completion.
        try await waitForState("bootstrap failure") {
            if case .failed = bootstrap.state { return true }
            return false
        }
        XCTAssertFalse(bootstrap.isPresentationMounted(ready.presentation.id))
        XCTAssertTrue(ready.persistence.container.persistentStoreCoordinator.persistentStores.isEmpty)
        guard case .failed = bootstrap.state else { return XCTFail("Expected isolated provider failure") }
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.appendingPathComponent("HomeAdoption.json").path))
        XCTAssertFalse(defaults.string(forKey: DeviceHomeModeStore.legacyPendingImportKey) == sourceURL.path)
        let reopened = try PersistenceController(storeURL: sourceURL)
        defer {
            let coordinator = reopened.container.persistentStoreCoordinator
            for store in coordinator.persistentStores { try? coordinator.remove(store) }
        }
        XCTAssertEqual(try NeedService(persistence: reopened).firstHouseholdSelection()?.householdID, fixture.ids.householdID)
    }

    @MainActor
    func testAccountFailureUsesSamePresentationRetirementBoundary() async throws {
        let bootstrap = PersistenceBootstrap(configuration: { .local(storeURL: nil, inMemory: true) })
        bootstrap.start()
        try await waitForReady(bootstrap)
        guard case .ready(let ready) = bootstrap.state else { return XCTFail("Expected local state") }
        // A mounted presentation is an explicit gate; loading alone cannot detach its context.
        bootstrap.presentationDidAppear(ready.presentation.id)
        bootstrap.retireAndFail(ShopperSessionError.accountChanged)
        await bootstrap.runLoadingTransition()
        XCTAssertFalse(ready.presentation.isActive)
        XCTAssertFalse(ready.persistence.container.persistentStoreCoordinator.persistentStores.isEmpty)
        bootstrap.presentationDidDisappear(UUID())
        await bootstrap.runLoadingTransition()
        XCTAssertFalse(ready.persistence.container.persistentStoreCoordinator.persistentStores.isEmpty)
        bootstrap.presentationDidDisappear(ready.presentation.id)
        await bootstrap.runLoadingTransition()
        XCTAssertTrue(ready.persistence.container.persistentStoreCoordinator.persistentStores.isEmpty)
        guard case .failed(let error) = bootstrap.state else { return XCTFail("Expected account failure") }
        XCTAssertEqual(error as? ShopperSessionError, .accountChanged)
    }

    @MainActor
    func testAccountTransitionKeepsMainActorResponsiveWhileWriterIsBusy() async throws {
        let bootstrap = PersistenceBootstrap(configuration: { .local(storeURL: nil, inMemory: true) })
        bootstrap.start()
        try await waitForReady(bootstrap)
        guard case .ready(let ready) = bootstrap.state else { return XCTFail("Expected local state") }
        let occupied = expectation(description: "writer occupied")
        let release = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            ready.persistence.writer.performAndWait {
                occupied.fulfill()
                _ = release.wait(timeout: .now() + 5)
            }
        }
        await fulfillment(of: [occupied], timeout: 2)
        bootstrap.retireAndFail(ShopperSessionError.accountChanged)
        let start = ContinuousClock.now
        let transition = Task { await bootstrap.runLoadingTransition() }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertLessThan(start.duration(to: .now), .milliseconds(500))
        release.signal()
        await transition.value
        guard case .failed = bootstrap.state else { return XCTFail("Transition did not finish") }
    }

    @MainActor
    func testActivationRejectedDuringRetirementDoesNotBlockLaterRetry() async throws {
        let suite = "Shopping.BootstrapTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var providerAttempts = 0
        let bootstrap = PersistenceBootstrap(configuration: { .local(storeURL: nil, inMemory: true) },
            defaults: defaults, makeAccountProvider: { _ in
                providerAttempts += 1
                throw ShopperSessionError.temporarilyUnavailable
            })
        bootstrap.start()
        try await waitForReady(bootstrap)
        guard case .ready(let ready) = bootstrap.state else { return XCTFail("Expected local state") }
        bootstrap.presentationDidAppear(ready.presentation.id)
        bootstrap.retireAndFail(ShopperSessionError.accountChanged)
        bootstrap.activatePersonalCarts(importLegacy: false)
        XCTAssertNotEqual(DeviceHomeModeStore(defaults: defaults).load(), .account)
        bootstrap.presentationDidDisappear(ready.presentation.id)
        await bootstrap.runLoadingTransition()
        guard case .failed = bootstrap.state else { return XCTFail("Expected original retirement to complete") }
        bootstrap.activatePersonalCarts(importLegacy: false)
        await bootstrap.runLoadingTransition()
        try await waitForReady(bootstrap)
        XCTAssertEqual(providerAttempts, 1)
        bootstrap.activatePersonalCarts(importLegacy: false)
        await bootstrap.runLoadingTransition()
        try await waitForReady(bootstrap)
        XCTAssertEqual(providerAttempts, 2, "Rejected activation must not leave account loading latched")
    }

    @MainActor
    private func waitForReady(_ bootstrap: PersistenceBootstrap) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while case .loading = bootstrap.state {
            guard ContinuousClock.now < deadline else { throw CocoaError(.fileReadUnknown) }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    @MainActor
    func testRetiredMountedCartIgnoresContextInvalidationNotifications() async throws {
        let fixture = try ShoppingPreviewFixtures.make(.populated)
        let context = fixture.persistence.container.viewContext
        let presentation = PersistenceBootstrap.Presentation()
        let appeared = expectation(description: "Actual cart view mounted")
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previousWindow = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView:
            NavigationStack {
                CartedGroceriesView(navigation: GroceryNavigationState())
                    .onAppear { appeared.fulfill() }
            }
            .environment(\.managedObjectContext, context)
            .environment(\.needService, fixture.service)
            .environment(\.persistencePresentation, presentation)
            .environment(\.persistenceSelection, PersistenceSelection(
                householdID: fixture.ids.householdID, listID: fixture.ids.listID)))
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil; previousWindow?.makeKeyAndVisible() }
        await fulfillment(of: [appeared], timeout: 5)
        XCTAssertFalse(try context.fetch(Store.fetchRequest()).isEmpty)
        // The cart's projection read outlives its screen and reads this context, so it must
        // finish before the store is removed (SHOPPING-275).
        try await waitForState("cart projection read finished") { CoalescedRefresh.runningCount == 0 }
        presentation.retire()
        // Deliberately keep the old view mounted through reset, as a retained navigation
        // destination can outlive its parent. Its queued receiver must not touch old FRCs.
        context.reset()
        let coordinator = fixture.persistence.container.persistentStoreCoordinator
        for store in coordinator.persistentStores { try coordinator.remove(store) }
        NotificationCenter.default.post(name: .NSManagedObjectContextObjectsDidChange, object: context)
        XCTAssertTrue(coordinator.persistentStores.isEmpty)
    }

}

private struct RoutingSession: ShopperSessionProviding {
    let session: ShopperSession
    func currentSession() throws -> ShopperSession { session }
}

/// Local SQLite stores exercise real save-time staging with explicit simulated
/// managed roles. This does not configure CloudKit or prove server zone routing.
private final class RoleMappedAssociationJournal: ShareAssociationJournal {
    let journal: FileShareAssociationJournal
    let ownerURL: URL
    let participantURL: URL

    init(url: URL, ownerURL: URL, participantURL: URL) {
        journal = FileShareAssociationJournal(url: url)
        self.ownerURL = ownerURL
        self.participantURL = participantURL
    }

    func stagePrivateInserts(_ objects: Set<NSManagedObject>, controller: PersistenceController) throws {
        try journal.stagePrivateInserts(objects) { store in
            if store.url == self.ownerURL { return .ownerPrivate }
            if store.url == self.participantURL { return .participantShared }
            return nil
        }
    }
    func pending() throws -> [PendingShareAssociation] { try journal.pending() }
    func acknowledge(householdURI: URL, objectURIs: Set<URL>) throws {
        try journal.acknowledge(householdURI: householdURI, objectURIs: objectURIs)
    }
}
