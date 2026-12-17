import CoreData
import XCTest
@testable import Shopping

final class PersonalCartServiceTests: XCTestCase {
    private let fixtureLifetime = SQLiteTestFixtureLifetime()

    override func setUp() {
        super.setUp()
        let lifetime = fixtureLifetime
        addTeardownBlock { try lifetime.cleanup() }
    }

    struct FixedSession: ShopperSessionProviding {
        let session: ShopperSession
        func currentSession() throws -> ShopperSession { session }
    }

    struct Fixture {
        let persistence: PersistenceController
        let service: NeedService
        let cart: PersonalCartService
        let householdID: UUID
        let listID: UUID
        let needID: UUID
        let itemID: UUID
        let directory: URL
    }

    private func session(_ name: String = "alice") throws -> FixedSession {
        FixedSession(session: try ShopperSession.authenticated(containerIdentifier: "iCloud.shopping.tests",
            environment: "Development", accountRecordName: name))
    }

    private func makeFixture(permissionPolicy: PersistencePermissionPolicy? = nil) throws -> Fixture {
        let directory = try fixtureLifetime.makeDirectory()
        let persistence = try fixtureLifetime.own(PersistenceController(configuration: .local(storeURL: directory.appendingPathComponent("store.sqlite")), permissionPolicy: permissionPolicy))
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let itemID = try service.createItem(name: "Milk", householdID: selection.householdID)
        let needID = try service.addRememberedNeed(itemID: itemID, listID: selection.listID,
                                                  householdID: selection.householdID, quantity: nil)
        let cart = PersonalCartService(persistence: persistence, sessionProvider: try session())
        return Fixture(persistence: persistence, service: service, cart: cart, householdID: selection.householdID,
                       listID: selection.listID, needID: needID, itemID: itemID, directory: directory)
    }

    /// Legacy cart flags and Clear carted are pre-activation data; seed them as the legacy build
    /// wrote them, since NeedService refuses legacy cart commands once personal carts are on.
    private func beforeActivation<T>(_ fixture: Fixture, _ body: () throws -> T) rethrows -> T {
        fixture.persistence.personalCartsEnabled = false
        defer { fixture.persistence.personalCartsEnabled = true }
        return try body()
    }

    private func seedLegacyCart(_ fixture: Fixture, needID: UUID) throws {
        try beforeActivation(fixture) {
            try fixture.service.setNeedCarted(needID: needID, householdID: fixture.householdID,
                listID: fixture.listID, carted: true)
        }
    }

    private func add(_ fixture: Fixture, cart: PersonalCartService? = nil) throws -> PersonalCartEntrySnapshot {
        let cart = cart ?? fixture.cart
        try cart.cart(needID: fixture.needID, householdID: fixture.householdID, listID: fixture.listID)
        return try XCTUnwrap(cart.entries(householdID: fixture.householdID, listID: fixture.listID).first)
    }

    private func presenceEvents(_ cart: PersonalCartService, householdID: UUID) throws -> [UUID: HouseholdPresenceEvent] {
        try cart.transact(save: false) { repository in
            try PersonalCartRepository.sharedValues(HouseholdPresenceEvent.self, kind: "presence",
                householdID: householdID, in: repository.context)
        }
    }

    func testDeferredCartEditsSurviveRelaunchBeforePresencePublication() throws {
        let f = try makeFixture()
        let otherItem = try f.service.createItem(name: "Bananas", householdID: f.householdID)
        let otherNeed = try f.service.addRememberedNeed(itemID: otherItem, listID: f.listID,
            householdID: f.householdID, quantity: nil)
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID,
            initialQuantity: 2, presencePolicy: .deferred)
        try f.cart.cart(needID: otherNeed, householdID: f.householdID, listID: f.listID,
            presencePolicy: .deferred)
        let initial = try f.cart.entries(householdID: f.householdID, listID: f.listID)
        let milk = try XCTUnwrap(initial.first { $0.needID == f.needID })
        let bananas = try XCTUnwrap(initial.first { $0.needID == otherNeed })
        try f.cart.setQuantity(7, token: milk.token, presencePolicy: .deferred)
        try f.cart.uncart(bananas.token, presencePolicy: .deferred)
        let saved = try f.cart.entries(householdID: f.householdID, listID: f.listID)
        XCTAssertEqual(saved.map(\.needID), [f.needID])
        XCTAssertEqual(saved.first?.quantity, 7)
        XCTAssertTrue(try presenceEvents(f.cart, householdID: f.householdID).isEmpty)

        f.persistence.writer.performAndWait { f.persistence.writer.reset() }
        f.persistence.container.viewContext.performAndWait { f.persistence.container.viewContext.reset() }
        for store in f.persistence.container.persistentStoreCoordinator.persistentStores {
            try f.persistence.container.persistentStoreCoordinator.remove(store)
        }
        let reopened = try fixtureLifetime.own(PersistenceController(storeURL: f.directory.appendingPathComponent("store.sqlite")))
        let cart = PersonalCartService(persistence: reopened, sessionProvider: try session())
        XCTAssertEqual(try cart.entries(householdID: f.householdID, listID: f.listID), saved)
        XCTAssertTrue(try presenceEvents(cart, householdID: f.householdID).isEmpty)
        try cart.resumePending()
        let published = try presenceEvents(cart, householdID: f.householdID)
        XCTAssertEqual(published.count, 2)
        XCTAssertEqual(published.values.first { $0.needID == f.needID }?.quantity, 7)
        XCTAssertEqual(published.values.first { $0.needID == f.needID }?.removed, false)
        XCTAssertEqual(published.values.first { $0.needID == otherNeed }?.removed, true)
        try cart.resumePending()
        XCTAssertEqual(try presenceEvents(cart, householdID: f.householdID), published)
    }

    func testChangedNeedPresencePublishesOnlyLatestStateAndRetainsFailedWork() throws {
        let policy = SharedWritePolicy()
        let f = try makeFixture(permissionPolicy: policy)
        let otherItem = try f.service.createItem(name: "Bananas", householdID: f.householdID)
        let otherNeed = try f.service.addRememberedNeed(itemID: otherItem, listID: f.listID,
            householdID: f.householdID, quantity: nil)
        for need in [f.needID, otherNeed] {
            try f.cart.cart(needID: need, householdID: f.householdID, listID: f.listID,
                presencePolicy: .deferred)
        }
        try f.cart.republishPresence(needIDs: [f.needID])
        let first = try presenceEvents(f.cart, householdID: f.householdID)
        XCTAssertEqual(first.count, 1)
        XCTAssertEqual(first.values.first?.needID, f.needID)
        let milk = try XCTUnwrap(f.cart.entries(householdID: f.householdID, listID: f.listID)
            .first { $0.needID == f.needID })
        policy.denied = true
        try f.cart.setQuantity(5, token: milk.token, presencePolicy: .deferred)
        XCTAssertThrowsError(try f.cart.republishPresence(needIDs: [f.needID])) {
            XCTAssertEqual($0 as? PersistencePermissionError, .updateDenied)
        }
        XCTAssertEqual(try presenceEvents(f.cart, householdID: f.householdID), first)
        let changed = try XCTUnwrap(f.cart.entries(householdID: f.householdID, listID: f.listID)
            .first { $0.needID == f.needID })
        XCTAssertEqual(changed.quantity, 5)
        try f.cart.uncart(changed.token, presencePolicy: .deferred)
        policy.denied = false
        try f.cart.republishPresence(needIDs: [f.needID])
        let final = try presenceEvents(f.cart, householdID: f.householdID)
        XCTAssertEqual(final.count, 2)
        XCTAssertTrue(final.values.allSatisfy { $0.needID == f.needID })
        let tombstone = try XCTUnwrap(final.values.first(where: \.removed))
        XCTAssertTrue(try XCTUnwrap(first.values.first).evidence.isStrictSubset(of: tombstone.evidence))
        // Retrying an older dirty ID reads current state; it cannot re-add Milk
        // or publish the other need that has not been requested by this batch.
        try f.cart.republishPresence(needIDs: [f.needID])
        XCTAssertEqual(try presenceEvents(f.cart, householdID: f.householdID), final)
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).map(\.needID), [otherNeed])
        try f.cart.resumePending()
        XCTAssertEqual(try presenceEvents(f.cart, householdID: f.householdID).values
            .filter { $0.needID == otherNeed }.count, 1)
    }

    func testSavedCartHomeDisplayUsesExactGraphAndFallsBackForMissingOrAmbiguousHome() async throws {
        let f = try makeFixture()
        let original = PersonalCartScopeSnapshot(householdID: f.householdID, listID: f.listID)
        let missing = PersonalCartScopeSnapshot(householdID: UUID(), listID: UUID())
        let other = try f.service.createHousehold(name: "Other home")
        let otherScope = PersonalCartScopeSnapshot(householdID: other.householdID, listID: other.listID)
        let names = try await f.cart.savedCartHomeDisplays(for: [original, otherScope, missing])
        XCTAssertEqual(names.map(\.name), ["Household", "Other home", "Saved Home"])
        XCTAssertEqual(names.map(\.scope), [original, otherScope, missing])

        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let second = try XCTUnwrap(context.fetch(Household.fetchRequest()).first { $0.id == other.householdID })
            second.id = f.householdID
            try context.save()
        }
        let ambiguous = try await f.cart.savedCartHomeDisplays(for: [original])
        XCTAssertEqual(ambiguous, [.unknown(original)])
    }

    func testSavedCartHomeDisplayRejectsAnotherAccount() async throws {
        let f = try makeFixture()
        let provider = MutableSession(try session().session)
        let cart = PersonalCartService(persistence: f.persistence, sessionProvider: provider)
        provider.value = try session("bob").session
        do {
            _ = try await cart.savedCartHomeDisplays(for: [PersonalCartScopeSnapshot(
                householdID: f.householdID, listID: f.listID)])
            XCTFail("An old account's home name must not be displayed")
        } catch {
            XCTAssertEqual(error as? PersonalCartError, .accountChanged)
        }
    }

    func testCartEntriesAndSavedCartRowsKeepAStableOrder() async throws {
        let f = try makeFixture()
        for name in ["Tea", "eggs", "Bread"] {
            let itemID = try f.service.createItem(name: name, householdID: f.householdID)
            let needID = try f.service.addRememberedNeed(itemID: itemID, listID: f.listID,
                householdID: f.householdID, quantity: nil)
            try f.cart.cart(needID: needID, householdID: f.householdID, listID: f.listID)
        }
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).map(\.title),
            ["Bread", "eggs", "Milk", "Tea"])

        let other = try f.service.createHousehold(name: "Apartment")
        let otherItem = try f.service.createItem(name: "Soap", householdID: other.householdID)
        let otherNeed = try f.service.addRememberedNeed(itemID: otherItem, listID: other.listID,
            householdID: other.householdID, quantity: nil)
        try f.cart.cart(needID: otherNeed, householdID: other.householdID, listID: other.listID)
        let rows = try await f.cart.savedCartRows()
        XCTAssertEqual(rows.map(\.home.name), ["Apartment", "Household"])
        XCTAssertEqual(rows.map(\.summary), ["Soap", "Bread, eggs, Milk"])
    }

    private func cartRows(_ f: Fixture, selectedStoreID: UUID? = nil) throws -> [PersonalCartRow] {
        let context = f.persistence.container.viewContext
        let needs = try context.fetch(Need.fetchRequest())
        let stores = try context.fetch(Store.fetchRequest())
        let rowContext = GroceryRowContext(commandScope: nil, people: try context.fetch(Person.fetchRequest()),
            selectedStoreID: selectedStoreID, activeStores: stores)
        return try f.cart.entries(householdID: f.householdID, listID: f.listID).map { entry in
            PersonalCartRow(entry: entry, model: rowContext.model(forCartEntry: entry,
                need: needs.first { $0.id == entry.needID }, otherCartCount: 0,
                storeNames: Dictionary(uniqueKeysWithValues: stores.map { ($0.id, $0.name) })))
        }
    }

    func testCheckoutCapturesEntriesInMyCartDisplayOrder() throws {
        let f = try makeFixture()
        let produce = try f.service.createCategory(name: "Produce", householdID: f.householdID)
        let dairy = try f.service.createCategory(name: "Dairy", householdID: f.householdID)
        for (name, category, urgency) in [("Bananas", Optional(produce), NeedUrgency.urgent), ("Yogurt", dairy, .normal),
                                          ("Apples", produce, .normal), ("Batteries", nil, .normal)] {
            let itemID = try f.service.createItem(name: name, categoryID: category, householdID: f.householdID)
            let needID = try f.service.addRememberedNeed(itemID: itemID, listID: f.listID,
                householdID: f.householdID, quantity: nil, urgency: urgency)
            try f.cart.cart(needID: needID, householdID: f.householdID, listID: f.listID)
        }
        let sections = PersonalCartView.sections(try cartRows(f).shuffled(),
            categories: [(id: produce, name: "Produce"), (id: dairy, name: "Dairy")])
        let displayed = sections.flatMap(\.items).map(\.entry)
        XCTAssertEqual(sections.map(\.title), ["Produce", "Dairy", "Uncategorized"])
        XCTAssertEqual(displayed.map(\.title), ["Bananas", "Apples", "Yogurt", "Batteries"],
            "Urgent first within a category, like Groceries")
        let token = try f.cart.prepareCheckout(tokens: displayed.map(\.token))
        XCTAssertEqual(token.captures.map(\.entry.title), displayed.map(\.title))
    }

    func testMyCartRowShowsTheGroceriesRowContentWithTheCartQuantity() throws {
        let f = try makeFixture()
        let costco = try f.service.createStore(name: "Costco", householdID: f.householdID)
        let personID = try f.service.createPerson(name: "Sam", householdID: f.householdID)
        let itemID = try f.service.createItem(name: "Granola", storeIDs: [costco], householdID: f.householdID,
            anyStore: false)
        let needID = try f.service.addRememberedNeed(itemID: itemID, listID: f.listID, householdID: f.householdID,
            quantity: 4, notes: "Low sugar", urgency: .urgent)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let need = try XCTUnwrap(context.fetch(Need.fetchRequest()).first { $0.id == needID })
            need.person = try XCTUnwrap(context.fetch(Person.fetchRequest()).first { $0.id == personID })
            try context.save()
        }
        try f.cart.cart(needID: needID, householdID: f.householdID, listID: f.listID, initialQuantity: 2)
        let row = try XCTUnwrap(cartRows(f, selectedStoreID: costco).first { $0.entry.needID == needID })
        XCTAssertEqual(row.model.title, "Granola")
        XCTAssertEqual(row.model.personLabel, "Sam")
        XCTAssertTrue(row.model.isUrgent)
        XCTAssertEqual(row.model.quantity, 2, "My cart shows the cart's quantity, not the request's")
        XCTAssertEqual(row.model.notes, "Low sugar")
        XCTAssertEqual(row.model.storeLabels, ["Costco"])
        XCTAssertEqual(row.model.storeIndicator, .onlyBuyHere)

        // Once the grocery is gone from this home, the row falls back to the entry's saved details.
        try context.performAndWait {
            for need in try context.fetch(Need.fetchRequest()) where need.id == needID { context.delete(need) }
            try context.save()
        }
        let saved = try XCTUnwrap(cartRows(f, selectedStoreID: costco).first { $0.entry.needID == needID })
        XCTAssertEqual(saved.model.title, "Granola")
        XCTAssertNil(saved.model.personLabel)
        XCTAssertEqual(saved.model.quantity, 2)
        XCTAssertNil(saved.model.storeIndicator)
    }

    func testSavedCartsListOnlyHomesWithEntriesOrHistory() async throws {
        let f = try makeFixture()
        let entry = try add(f)
        let other = try f.service.createHousehold(name: "Apartment")
        let otherItem = try f.service.createItem(name: "Soap", householdID: other.householdID)
        let otherNeed = try f.service.addRememberedNeed(itemID: otherItem, listID: other.listID,
            householdID: other.householdID, quantity: nil)
        try f.cart.cart(needID: otherNeed, householdID: other.householdID, listID: other.listID)
        let removed = try XCTUnwrap(f.cart.entries(householdID: other.householdID, listID: other.listID).first)
        try f.cart.uncart(removed.token)

        XCTAssertEqual(try f.cart.retainedScopes().count, 2, "The removed edit is still saved")
        let rows = try await f.cart.savedCartRows()
        XCTAssertEqual(rows.map(\.home.name), ["Household"])
        XCTAssertEqual(rows.map(\.summary), [entry.title])
        let recovery = try f.cart.recoverySnapshot(householdID: f.householdID, listID: f.listID)
        XCTAssertTrue(recovery.otherSavedScopes.isEmpty)
    }

    func testEntryReadWithoutTheHouseholdProjectionHasUnknownAvailability() throws {
        let f = try makeFixture()
        let entry = try add(f)
        XCTAssertFalse(entry.demandUnknown)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let household = try XCTUnwrap(context.fetch(Household.fetchRequest()).first { $0.id == f.householdID })
            let record = HouseholdCartRecord(context: context)
            record.id = UUID(); record.kind = "demand"; record.payload = Data("not a record".utf8)
            record.household = household
            try context.save()
        }
        let unread = try XCTUnwrap(f.cart.entries(householdID: f.householdID, listID: f.listID).first)
        XCTAssertEqual(unread.token, entry.token)
        XCTAssertFalse(unread.demandAvailable)
        XCTAssertTrue(unread.demandUnknown)
        let encoded = try JSONEncoder().encode(unread)
        XCTAssertEqual(try JSONDecoder().decode(PersonalCartEntrySnapshot.self, from: encoded).demandUnknown, false,
            "The flag is display-only and never stored")
    }

    func testSavedCartNameUsesWholeHomeRosterWhenOnlyOneCartScopeIsRequested() async throws {
        let f = try makeFixture()
        let original = PersonalCartScopeSnapshot(householdID: f.householdID, listID: f.listID)
        let other = try f.service.createHousehold(name: "Household")
        let second = PersonalCartScopeSnapshot(householdID: other.householdID, listID: other.listID)

        let firstOnly = try await f.cart.savedCartHomeDisplays(for: [original])
        let both = try await f.cart.savedCartHomeDisplays(for: [second, original])
        XCTAssertEqual(firstOnly[0].displayName, both[1].displayName)
        XCTAssertNotEqual(both[0].displayName, both[1].displayName)
        XCTAssertEqual(both.map(\.name), ["Household", "Household"])
        XCTAssertTrue(both.allSatisfy { $0.displayName.hasPrefix("Household · ") })
    }

    func testCatalogMembershipIsolatesDuplicateNeedsAndKeepsUnrelatedItemsAvailable() throws {
        let f = try makeFixture()
        let otherID = try f.service.createItem(name: "Beans", householdID: f.householdID)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let original = try XCTUnwrap(context.fetch(Need.fetchRequest()).first)
            let duplicate = Need(context: context)
            duplicate.id = UUID()
            duplicate.kind = NeedKind.remembered.rawValue
            duplicate.title = original.title
            duplicate.notes = "Replica edit"
            duplicate.revision = 1
            duplicate.list = original.list
            duplicate.item = original.item
            try context.save()
        }
        let memberships = try f.service.catalogListMembership(itemIDs: [f.itemID, otherID],
            householdID: f.householdID, listID: f.listID)
        XCTAssertEqual(memberships[f.itemID], .ambiguous)
        XCTAssertEqual(memberships[otherID], .absent)
        let otherNeedID = try f.service.addRememberedNeed(itemID: otherID, listID: f.listID)
        guard case .present(let id, _) = try f.service.catalogListMembership(itemIDs: [f.itemID, otherID],
            householdID: f.householdID, listID: f.listID)[otherID] else {
            return XCTFail("Healthy item must retain a usable membership action")
        }
        XCTAssertEqual(id, otherNeedID)
    }

    /// SHOPPING-470: B replaces removed A, so restoring A must not report it restored while it stays hidden.
    func testRestoringRemovalOfReplacedNeedSkipsIt() throws {
        let f = try makeFixture()
        func revision(_ needID: UUID) throws -> Int64 {
            let context = f.persistence.simulationContext()
            return try context.performAndWait {
                let request = Need.fetchRequest()
                request.predicate = NSPredicate(format: "id == %@", needID as CVarArg)
                return try XCTUnwrap(context.fetch(request).first).revision
            }
        }
        let removeA = try f.service.removeNeed(needID: f.needID, householdID: f.householdID,
            listID: f.listID, expectedRevision: try revision(f.needID))
        let replacement = try f.service.addRememberedNeed(itemID: f.itemID, listID: f.listID, householdID: f.householdID)
        XCTAssertNotEqual(replacement, f.needID)
        _ = try f.service.removeNeed(needID: replacement, householdID: f.householdID,
            listID: f.listID, expectedRevision: try revision(replacement))

        XCTAssertEqual(try f.service.undoClear(operationID: removeA,
            expectedHouseholdID: f.householdID, expectedListID: f.listID), 0)
        XCTAssertTrue(try f.cart.outstandingNeedIDs(householdID: f.householdID, listID: f.listID).isEmpty)
        XCTAssertTrue(try f.service.allActiveNeedIDs(householdID: f.householdID).isEmpty)
    }

    func testCatalogRemovalRetainsPersonalCartAndOffersAddAfterRelaunch() throws {
        let f = try makeFixture()
        let cartEntry = try add(f)
        let preview = try f.service.captureCatalogAdd(itemIDs: [f.itemID],
            householdID: f.householdID, listID: f.listID, selectedStoreID: nil)
        let target = try XCTUnwrap(preview.token.entries.first)
        XCTAssertEqual(target.needID, f.needID)
        XCTAssertEqual(try f.service.catalogListMembership(itemIDs: [f.itemID],
            householdID: f.householdID, listID: f.listID)[f.itemID],
            .present(needID: f.needID, revision: try XCTUnwrap(target.needRevision)))
        let operationID = try f.service.removeNeed(needID: f.needID,
            householdID: f.householdID, listID: f.listID,
            expectedRevision: try XCTUnwrap(target.needRevision))
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).first?.token,
                       cartEntry.token)
        let reopened = try fixtureLifetime.own(PersistenceController(storeURL: f.directory.appendingPathComponent("store.sqlite")))
        let service = NeedService(persistence: reopened)
        let cart = PersonalCartService(persistence: reopened, sessionProvider: try session())
        let after = try service.captureCatalogAdd(itemIDs: [f.itemID],
            householdID: f.householdID, listID: f.listID, selectedStoreID: nil)
        XCTAssertEqual(after.token.entries.first?.disposition, .add)
        XCTAssertNil(after.token.entries.first?.needID)
        XCTAssertEqual(try service.catalogListMembership(itemIDs: [f.itemID],
            householdID: f.householdID, listID: f.listID)[f.itemID], .absent)
        XCTAssertEqual(try cart.entries(householdID: f.householdID, listID: f.listID).first?.token,
                       cartEntry.token)
        XCTAssertEqual(try service.undoClear(operationID: operationID,
            expectedHouseholdID: f.householdID, expectedListID: f.listID), 1)
        XCTAssertEqual(try service.captureCatalogAdd(itemIDs: [f.itemID],
            householdID: f.householdID, listID: f.listID, selectedStoreID: nil).token.entries.first?.needID,
                       f.needID)
    }

    func testSuspendedShareAssociationCannotAcknowledgeAfterAccountOrStoreDetaches() throws {
        let f = try makeFixture()
        let provider = MutableSession(try session().session)
        _ = PersonalCartService(persistence: f.persistence, sessionProvider: provider)
        let store = try XCTUnwrap(f.persistence.primaryStore)
        XCTAssertNoThrow(try ManagedShareAssociationWorker.validateAuthority(persistence: f.persistence, store: store))
        provider.value = try session("bob").session
        XCTAssertThrowsError(try ManagedShareAssociationWorker.validateAuthority(persistence: f.persistence, store: store))
        provider.value = try session().session
        try f.persistence.container.persistentStoreCoordinator.remove(store)
        XCTAssertThrowsError(try ManagedShareAssociationWorker.validateAuthority(persistence: f.persistence, store: store))
    }

    func testMalformedSharedPurchaseCannotBlockPrivateQuantityOrRemovalAfterRelaunch() throws {
        let f = try makeFixture()
        let entry = try add(f)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let record = HouseholdCartRecord(context: context)
            record.id = UUID()
            record.kind = "purchase"
            record.household = try context.fetch(Household.fetchRequest()).first
            record.payload = nil
            try context.save()
        }
        // The purchase names no need until its payload arrives, so it holds back no checkout (SHOPPING-285).
        XCTAssertNoThrow(try f.cart.prepareCheckout(tokens: [entry.token]))
        try f.cart.setQuantity(9, token: entry.token)
        let reopened = try fixtureLifetime.own(PersistenceController(storeURL: f.directory.appendingPathComponent("store.sqlite")))
        let cart = PersonalCartService(persistence: reopened, sessionProvider: try session())
        let retained = try XCTUnwrap(cart.entries(householdID: f.householdID, listID: f.listID).first)
        XCTAssertEqual(retained.quantity, 9)
        try cart.uncart(retained.token)
        XCTAssertTrue(try cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
    }

    func testRememberedReaddAfterPrivateIntentBeforePublicationUsesNewOccurrence() throws {
        enum Injected: Error { case stopped }
        let f = try makeFixture()
        let entry = try add(f)
        let capture = try f.cart.prepareCheckout(tokens: [entry.token])
        let operationID = UUID()
        XCTAssertEqual(try f.service.groceryActionNeeds(ids: [f.needID], householdID: f.householdID,
            listID: f.listID).map(\.id), [f.needID])
        f.cart.failurePoint = { if $0 == "afterIntent" { throw Injected.stopped } }
        XCTAssertThrowsError(try f.cart.checkout(capture, operationID: operationID))
        f.cart.failurePoint = nil
        XCTAssertTrue(try f.service.groceryActionNeeds(ids: [f.needID], householdID: f.householdID,
            listID: f.listID).isEmpty)
        let replacement = try f.service.addRememberedNeed(itemID: f.itemID, listID: f.listID,
            householdID: f.householdID, quantity: 3)
        XCTAssertNotEqual(replacement, f.needID)
        _ = try f.cart.restore(checkoutID: operationID)
        let outstanding = try f.cart.outstandingNeedIDs(householdID: f.householdID, listID: f.listID)
        XCTAssertTrue(outstanding.contains(replacement))
        XCTAssertFalse(outstanding.contains(f.needID))
        XCTAssertEqual(try f.service.groceryActionNeeds(ids: [f.needID, replacement], householdID: f.householdID,
            listID: f.listID).map(\.id), [replacement])
    }

    final class PrivateWritePolicy: PersistencePermissionPolicy {
        var denied = false
        func validateChanges(in context: NSManagedObjectContext, controller: PersistenceController) throws {
            if denied && context.insertedObjects.contains(where: { $0 is PersonalCartRecord }) {
                throw PersistencePermissionError.updateDenied
            }
        }
    }

    func testAtomicInitialQuantityRollsBackWholeAdditionAndSurvivesRelaunch() throws {
        let policy = PrivateWritePolicy()
        let f = try makeFixture(permissionPolicy: policy)
        policy.denied = true
        XCTAssertThrowsError(try f.cart.cart(needID: f.needID, householdID: f.householdID,
            listID: f.listID, initialQuantity: 8))
        XCTAssertTrue(try f.cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
        policy.denied = false
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID, initialQuantity: 8)
        let reopened = try fixtureLifetime.own(PersistenceController(storeURL: f.directory.appendingPathComponent("store.sqlite")))
        let cart = PersonalCartService(persistence: reopened, sessionProvider: try session())
        XCTAssertEqual(try cart.entries(householdID: f.householdID, listID: f.listID).first?.quantity, 8)
        let context = fixtureLifetime.own(reopened.simulationContext())
        try context.performAndWait { XCTAssertNil(try context.fetch(Need.fetchRequest()).first?.quantity) }
    }

    func testGroceryStoreCountsExcludeOnlyMyCartAndFulfilledDemand() throws {
        let f = try makeFixture()
        let store = try f.service.createStore(name: "Market", householdID: f.householdID)
        let bob = PersonalCartService(persistence: f.persistence, sessionProvider: try session("bob"))
        try bob.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let need = try XCTUnwrap(context.fetch(Need.fetchRequest()).first { $0.id == f.needID })
            need.carted = true
            try context.save()
        }
        func counts() throws -> StorePurchaseCounts? {
            let mine = Set(try f.cart.entries(householdID: f.householdID, listID: f.listID).map(\.needID))
            return try f.service.groceryNeedProjection(householdID: f.householdID, listID: f.listID,
                filter: GroceryNeedFilter(text: "no matches")).storeCounts(excluding: mine)[store]
        }
        XCTAssertEqual(try counts(), StorePurchaseCounts(canBuyCount: 1),
            "Another shopper's cart and unattributed legacy flags do not hide my remaining grocery")
        let mine = try add(f)
        XCTAssertEqual(try counts(), StorePurchaseCounts())
        try f.cart.uncart(mine.token)
        XCTAssertEqual(try counts(), StorePurchaseCounts(canBuyCount: 1))
        let other = try bob.entries(householdID: f.householdID, listID: f.listID)
        _ = try bob.checkout(bob.prepareCheckout(tokens: other.map(\.token)))
        XCTAssertEqual(try counts(), StorePurchaseCounts())
    }

    func testOwnQuantityAndCleanupNeverMutateSharedDemandOrOtherOwner() throws {
        let f = try makeFixture()
        let alice = try add(f)
        let bob = PersonalCartService(persistence: f.persistence, sessionProvider: try session("bob"))
        let bobsEntry = try add(f, cart: bob)
        try f.cart.setQuantity(7, token: alice.token)
        XCTAssertEqual(try bob.entries(householdID: f.householdID, listID: f.listID), [bobsEntry])
        XCTAssertThrowsError(try bob.uncart(alice.token))
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", f.needID as CVarArg)
            let need = try XCTUnwrap(context.fetch(request).first)
            XCTAssertNil(need.quantity)
            XCTAssertFalse(need.carted)
        }
        let updated = try XCTUnwrap(f.cart.entries(householdID: f.householdID, listID: f.listID).first)
        try f.cart.uncart(updated.token)
        XCTAssertEqual(try bob.entries(householdID: f.householdID, listID: f.listID), [bobsEntry])
    }

    func testOtherShopperPurchaseNoticeBuyAnywayAndOneUndoPreservesOtherPurchase() throws {
        let f = try makeFixture()
        let alice = try add(f)
        let bob = PersonalCartService(persistence: f.persistence, sessionProvider: try session("bob"))
        let originalBob = try add(f, cart: bob)
        let token = try f.cart.prepareCheckout(tokens: [alice.token])
        let purchase = try f.cart.checkout(token)
        let bobAfter = try XCTUnwrap(bob.entries(householdID: f.householdID, listID: f.listID).first)
        XCTAssertEqual(bobAfter.token, originalBob.token)
        XCTAssertEqual(bobAfter.quantity, originalBob.quantity)
        XCTAssertEqual(bobAfter.purchaseNotices.count, 1)
        let bobToken = try bob.prepareCheckout(tokens: [bobAfter.token])
        let denied = try bob.checkout(bobToken)
        XCTAssertEqual(denied.skippedNeedIDs, [f.needID])
        let bobPurchase = try bob.checkout(bobToken, buyAnywayReceiptIDs: Set(bobAfter.purchaseNotices.map(\.receiptID)))
        XCTAssertEqual(bobPurchase.purchasedNeedIDs, [f.needID])
        _ = try f.cart.restore(checkoutID: purchase.operationID)
        XCTAssertFalse(try f.cart.outstandingNeedIDs(householdID: f.householdID, listID: f.listID).contains(f.needID))
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).first?.purchaseNotices.count, 1)
        XCTAssertThrowsError(try f.cart.restore(checkoutID: bobPurchase.operationID))
    }

    func testDurableIdempotencyAndChangedPayloadRejectionAcrossReopen() throws {
        let f = try makeFixture()
        let entry = try add(f)
        let token = try f.cart.prepareCheckout(tokens: [entry.token])
        let operationID = UUID()
        let first = try f.cart.checkout(token, operationID: operationID)
        let reopened = try fixtureLifetime.own(PersistenceController(storeURL: f.directory.appendingPathComponent("store.sqlite")))
        let cart = PersonalCartService(persistence: reopened, sessionProvider: try session())
        XCTAssertEqual(try cart.checkout(token, operationID: operationID), first)
        XCTAssertThrowsError(try cart.checkout(token, buyAnywayReceiptIDs: [UUID()], operationID: operationID))
        let restoreID = UUID()
        let restored = try cart.restore(checkoutID: operationID, operationID: restoreID)
        XCTAssertEqual(try cart.restore(checkoutID: operationID, operationID: restoreID), restored)
        XCTAssertEqual(try cart.entries(householdID: f.householdID, listID: f.listID).count, 1)
        XCTAssertEqual(try cart.history(householdID: f.householdID, listID: f.listID).count, 1)
    }

    func testEveryDurableCheckoutCrashBoundaryResumesWithoutDuplicateEffects() throws {
        enum Injected: Error { case crash }
        for point in ["beforeIntent", "afterIntent", "afterShared", "afterCompletion"] {
            let f = try makeFixture()
            let entry = try add(f)
            let token = try f.cart.prepareCheckout(tokens: [entry.token])
            let id = UUID()
            f.cart.failurePoint = { if $0 == point { throw Injected.crash } }
            XCTAssertThrowsError(try f.cart.checkout(token, operationID: id))
            let reopened = try fixtureLifetime.own(PersistenceController(storeURL: f.directory.appendingPathComponent("store.sqlite")))
            let cart = PersonalCartService(persistence: reopened, sessionProvider: try session())
            try cart.resumePending()
            let history = try cart.history(householdID: f.householdID, listID: f.listID)
            if point == "beforeIntent" {
                XCTAssertTrue(history.isEmpty)
                XCTAssertEqual(try cart.entries(householdID: f.householdID, listID: f.listID).count, 1)
            } else {
                XCTAssertEqual(history.count, 1)
                XCTAssertFalse(history[0].pendingPublication)
                XCTAssertTrue(try cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
                _ = try cart.restore(checkoutID: id)
                XCTAssertEqual(try cart.entries(householdID: f.householdID, listID: f.listID).count, 1)
            }
        }
    }

    func testReplacementOccurrencePreventsOldRecoveryAndDoesNotInheritCart() throws {
        let f = try makeFixture()
        let entry = try add(f)
        let purchase = try f.cart.checkout(f.cart.prepareCheckout(tokens: [entry.token]))
        let replacement = try f.service.addRememberedNeed(itemID: f.itemID, listID: f.listID, householdID: f.householdID, quantity: 2)
        XCTAssertNotEqual(replacement, f.needID)
        let restore = try f.cart.restore(checkoutID: purchase.operationID)
        XCTAssertTrue(restore.purchasedNeedIDs.isEmpty)
        XCTAssertEqual(restore.skippedNeedIDs, [f.needID])
        XCTAssertEqual(try f.cart.outstandingNeedIDs(householdID: f.householdID, listID: f.listID), [replacement])
        XCTAssertTrue(try f.cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
    }

    /// SHOPPING-362: an entry that can't be bought is skipped at preparation and stays in the cart.
    func testUnavailableEntryIsSkippedAtPreparationAndStaysInCart() throws {
        let f = try makeFixture()
        let breadItemID = try f.service.createItem(name: "Bread", householdID: f.householdID)
        let breadID = try f.service.addRememberedNeed(itemID: breadItemID, listID: f.listID,
            householdID: f.householdID, quantity: nil)
        _ = try add(f)
        try f.cart.cart(needID: breadID, householdID: f.householdID, listID: f.listID)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            for need in try context.fetch(Need.fetchRequest()) where need.id == breadID { context.delete(need) }
            try context.save()
        }
        let entries = try f.cart.entries(householdID: f.householdID, listID: f.listID)
        XCTAssertEqual(entries.count, 2)
        let token = try f.cart.prepareCheckout(tokens: entries.map(\.token))
        XCTAssertEqual(token.captures.map(\.entry.needID), [f.needID])
        XCTAssertEqual(token.skipped, [PersonalCheckoutSkip(title: "Bread", reason: .unavailable)])
        XCTAssertEqual(try f.cart.checkout(token).purchasedNeedIDs, [f.needID])
        let remaining = try f.cart.entries(householdID: f.householdID, listID: f.listID)
        XCTAssertEqual(remaining.map(\.needID), [breadID])
        XCTAssertThrowsError(try f.cart.prepareCheckout(tokens: remaining.map(\.token))) {
            XCTAssertEqual($0 as? PersonalCartError, .unavailable)
        }
    }

    /// SHOPPING-484: My cart prepares without a store, so an entry limited to another store is
    /// checked out, alone or mixed. Only a preparation for a store (the Watch) skips it, with
    /// its own reason rather than "This cart entry changed".
    func testStoreLimitedEntryIsCheckedOutWithoutAStoreAndSkippedOnlyForAnotherStore() throws {
        let f = try makeFixture()
        let costco = try f.service.createStore(name: "Costco", householdID: f.householdID)
        let publix = try f.service.createStore(name: "Publix", householdID: f.householdID)
        try f.service.setPurchaseRules(itemID: f.itemID, anyStore: false, storeIDs: [publix])
        let soapItemID = try f.service.createItem(name: "Soap", householdID: f.householdID)
        let soapID = try f.service.addRememberedNeed(itemID: soapItemID, listID: f.listID,
            householdID: f.householdID, quantity: nil)
        let milk = try add(f)
        try f.cart.cart(needID: soapID, householdID: f.householdID, listID: f.listID)
        let entries = try f.cart.entries(householdID: f.householdID, listID: f.listID)
        XCTAssertEqual(entries.count, 2)

        XCTAssertThrowsError(try f.cart.prepareCheckout(tokens: [milk.token], storeID: costco)) {
            XCTAssertEqual($0 as? PersonalCartError, .notSoldAtStore)
        }
        let atCostco = try f.cart.prepareCheckout(tokens: entries.map(\.token), storeID: costco)
        XCTAssertEqual(atCostco.captures.map(\.entry.needID), [soapID])
        XCTAssertEqual(atCostco.skipped, [PersonalCheckoutSkip(title: "Milk", reason: .notSoldAtStore)])

        XCTAssertEqual(try f.cart.prepareCheckout(tokens: [milk.token]).captures.map(\.entry.needID), [f.needID])
        let everything = try f.cart.prepareCheckout(tokens: entries.map(\.token))
        XCTAssertEqual(Set(everything.captures.map(\.entry.needID)), [f.needID, soapID])
        XCTAssertNil(everything.skipped)
        XCTAssertEqual(try f.cart.checkout(everything).purchasedNeedIDs, [f.needID, soapID])
        XCTAssertTrue(try f.cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
    }

    /// SHOPPING-484: an entry whose purchase rules can't be resolved is skipped with its own
    /// reason, alone and mixed, and stays in the cart.
    func testEntryWithUnresolvedPurchaseRulesIsSkippedWithItsOwnReason() throws {
        let f = try makeFixture()
        let other = try f.service.createHousehold()
        let foreign = try f.service.createStore(name: "Elsewhere", householdID: other.householdID)
        let breadItemID = try f.service.createItem(name: "Bread", householdID: f.householdID)
        let breadID = try f.service.addRememberedNeed(itemID: breadItemID, listID: f.listID,
            householdID: f.householdID, quantity: nil)
        let milk = try add(f)
        try f.cart.cart(needID: breadID, householdID: f.householdID, listID: f.listID)
        // Milk's rule names a store of another home, so this home can't resolve it.
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let item = try XCTUnwrap(context.fetch(Item.fetchRequest()).first { $0.id == f.itemID })
            let store = try XCTUnwrap(context.fetch(Store.fetchRequest()).first { $0.id == foreign })
            item.anyStore = false
            item.mutableSetValue(forKey: "stores").add(store)
            try context.save()
        }
        XCTAssertThrowsError(try f.cart.prepareCheckout(tokens: [milk.token])) {
            XCTAssertEqual($0 as? PersonalCartError, .purchaseRulesNeedReview)
        }
        let entries = try f.cart.entries(householdID: f.householdID, listID: f.listID)
        let token = try f.cart.prepareCheckout(tokens: entries.map(\.token))
        XCTAssertEqual(token.captures.map(\.entry.needID), [breadID])
        XCTAssertEqual(token.skipped, [PersonalCheckoutSkip(title: "Milk", reason: .purchaseRulesNeedReview)])
        XCTAssertEqual(try f.cart.checkout(token).purchasedNeedIDs, [breadID])
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).map(\.needID), [f.needID])
    }

    func testCheckoutSheetNamesEachSkipReasonOnItsOwnLine() {
        let lines = PersonalCheckoutView.skippedLines([
            PersonalCheckoutSkip(title: "Bread", reason: .unavailable),
            PersonalCheckoutSkip(title: "Milk", reason: .purchaseRulesNeedReview),
            PersonalCheckoutSkip(title: "Eggs", reason: .unavailable)
        ])
        XCTAssertEqual(lines, [
            "Not included: Bread, Eggs. They're no longer available and stay in your cart.",
            "Not included: Milk. Their purchase rules need review; they stay in your cart."
        ])
        XCTAssertTrue(PersonalCheckoutView.skippedLines([]).isEmpty)
    }

    /// SHOPPING-361: a checkout that accepted nothing is saved for replay but is not a purchase.
    func testAllSkippedCheckoutIsSavedButNotListedInHistory() throws {
        let f = try makeFixture()
        let entry = try add(f)
        let captured = try f.cart.prepareCheckout(tokens: [entry.token])
        try f.service.setNeedQuantity(needID: f.needID, householdID: f.householdID, listID: f.listID, quantity: 3)
        let operationID = UUID()
        let outcome = try f.cart.checkout(captured, operationID: operationID)
        XCTAssertEqual(outcome.purchasedCount, 0)
        XCTAssertTrue(try f.cart.history(householdID: f.householdID, listID: f.listID).isEmpty)
        XCTAssertEqual(try f.cart.checkout(captured, operationID: operationID), outcome)
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).map(\.needID), [f.needID])
    }

    func testChangedRequestedQuantityAndCatalogRuleSkipCapturedCheckout() throws {
        let f = try makeFixture()
        let entry = try add(f)
        let captured = try f.cart.prepareCheckout(tokens: [entry.token])
        try f.service.setNeedQuantity(needID: f.needID, householdID: f.householdID, listID: f.listID, quantity: 3)
        let changed = try f.cart.checkout(captured)
        XCTAssertEqual(changed.skippedNeedIDs, [f.needID])
        let second = try f.cart.prepareCheckout(tokens: [entry.token])
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let items = try context.fetch(Item.fetchRequest())
            let item = try XCTUnwrap(items.first { $0.id == f.itemID })
            item.revision += 1
            item.anyStore = false
            try context.save()
        }
        XCTAssertEqual(try f.cart.checkout(second).skippedNeedIDs, [f.needID])
    }

    func testLegacyPendingReviewExcludesManyEarlierPurchasesAndRetainsTheirRecovery() throws {
        let f = try makeFixture()
        var current = f.needID
        var firstOperation: UUID?
        for _ in 0..<12 {
            try seedLegacyCart(f, needID: current)
            let preview = try beforeActivation(f) {
                try f.service.prepareClearCarted(householdID: f.householdID, listID: f.listID, filter: GroceryNeedFilter(carted: true))
            }
            _ = try beforeActivation(f) { try f.service.clearCarted(using: preview.token) }
            firstOperation = firstOperation ?? preview.token.id
            current = try f.service.addRememberedNeed(itemID: f.itemID, listID: f.listID,
                householdID: f.householdID, quantity: nil)
        }
        try seedLegacyCart(f, needID: current)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        let originalPayloads = try context.performAndWait { () -> [UUID: Data] in
            let operations = try context.fetch(ClearOperation.fetchRequest())
            let payloads = Dictionary(uniqueKeysWithValues: operations.map { ($0.id, $0.snapshot!) })
            let older = LegacyCartReview(context: context)
            older.id = UUID(); older.decision = "keep"; older.claimedAccount = ""
            older.payload = try PersonalCartCoding.encode(LegacyCartReviewSnapshot(id: older.id,
                householdID: f.householdID, listID: f.listID, needID: f.needID, title: "Milk", quantity: nil,
                oneTime: false, archived: true, oldCartedAt: nil,
                oldRecoveryPayload: payloads[firstOperation!], decision: .keep))
            try context.save()
            return payloads
        }
        try f.cart.captureLegacyReview()
        let pending = try f.cart.pendingLegacyReview(householdID: f.householdID, listID: f.listID)
        XCTAssertEqual(pending.map(\.needID), [current])
        XCTAssertEqual(try f.cart.legacyReview().count, 2) // Existing build-13 audit row remains retained.
        try context.performAndWait {
            context.reset()
            let saved = try context.fetch(ClearOperation.fetchRequest())
            XCTAssertEqual(Dictionary(uniqueKeysWithValues: saved.map { ($0.id, $0.snapshot!) }), originalPayloads)
            XCTAssertEqual(try context.fetch(Need.fetchRequest()).filter(\.archived).count, 12)
        }
        XCTAssertTrue(try f.cart.history(householdID: f.householdID, listID: f.listID).isEmpty)
        XCTAssertTrue(try f.cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
    }

    func testLegacyDiscardStaysDismissedAcrossRelaunchAndDelayedDuplicateImport() throws {
        let f = try makeFixture()
        try seedLegacyCart(f, needID: f.needID)
        try f.cart.captureLegacyReview()
        let review = try XCTUnwrap(f.cart.legacyReview().first)
        try f.cart.decideLegacyReview(id: review.id, claim: false)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let request = NSFetchRequest<LegacyCartReview>(entityName: "LegacyCartReview")
            let original = try XCTUnwrap(context.fetch(request).first)
            original.decision = "keep" // A delayed mirrored scalar must not reverse the durable decision.
            let duplicate = LegacyCartReview(context: context)
            duplicate.id = original.id; duplicate.payload = original.payload
            duplicate.decision = "keep"; duplicate.claimedAccount = ""
            try context.save()
        }
        let reopened = try fixtureLifetime.own(PersistenceController(storeURL: f.directory.appendingPathComponent("store.sqlite")))
        let cart = PersonalCartService(persistence: reopened, sessionProvider: try session())
        try cart.captureLegacyReview()
        XCTAssertTrue(try cart.pendingLegacyReview(householdID: f.householdID, listID: f.listID).isEmpty)
        XCTAssertEqual(try cart.legacyReview().map(\.decision), [.discarded])
        XCTAssertNoThrow(try cart.decideLegacyReview(id: review.id, claim: false))
        try reopened.writer.performAndWait {
            let need = try XCTUnwrap(reopened.writer.fetch(Need.fetchRequest()).first)
            XCTAssertTrue(need.carted); XCTAssertFalse(need.archived)
            XCTAssertEqual(try reopened.writer.fetch(NSFetchRequest<LegacyCartReview>(entityName: "LegacyCartReview")).count, 2)
        }
    }

    func testExistingBuild13DiscardIsUpgradedWithoutReturningToPendingReview() throws {
        let f = try makeFixture()
        try seedLegacyCart(f, needID: f.needID)
        try f.cart.captureLegacyReview()
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let record = try XCTUnwrap(context.fetch(NSFetchRequest<LegacyCartReview>(entityName: "LegacyCartReview")).first)
            record.decision = "discarded" // Build 13 wrote only this scalar decision.
            try context.save()
        }
        try f.cart.captureLegacyReview()
        try context.performAndWait {
            context.reset()
            let record = try XCTUnwrap(context.fetch(NSFetchRequest<LegacyCartReview>(entityName: "LegacyCartReview")).first)
            record.decision = "keep"
            try context.save()
        }
        XCTAssertTrue(try f.cart.pendingLegacyReview(householdID: f.householdID, listID: f.listID).isEmpty)
        XCTAssertEqual(try f.cart.legacyReview().first?.decision, .discarded)
        XCTAssertTrue(try f.cart.retainedScopes().isEmpty)
    }

    func testCatalogReAddKeepsLegacyCartReviewPendingAfterActivation() throws {
        enum Path: CaseIterable { case catalogNeedAgain, catalogSuggestion, rememberedReAdd }
        for path in Path.allCases {
            let f = try makeFixture()
            try seedLegacyCart(f, needID: f.needID)
            try f.cart.captureLegacyReview()
            XCTAssertEqual(try f.cart.pendingLegacyReview(householdID: f.householdID, listID: f.listID).map(\.needID), [f.needID])
            let preview = try f.service.captureCatalogAdd(itemIDs: [f.itemID], householdID: f.householdID,
                listID: f.listID, selectedStoreID: nil)
            let entry = try XCTUnwrap(preview.token.entries.first)
            switch path {
            case .catalogNeedAgain:
                _ = try f.service.applyCatalogAdd(preview.token, renewCarted: true)
            case .catalogSuggestion:
                _ = try f.service.applyCatalogSuggestion(itemID: f.itemID, itemRevision: entry.itemRevision,
                    expectedNeedID: entry.needID, expectedNeedRevision: entry.needRevision,
                    listID: f.listID, householdID: f.householdID, purchaseFilter: PurchaseFilter(),
                    categoryID: nil, textFilter: "", urgentOnly: false, renewCarted: true)
            case .rememberedReAdd:
                _ = try f.service.addRememberedNeed(itemID: f.itemID, listID: f.listID, householdID: f.householdID)
            }
            // Legacy flags are review evidence after activation; a catalog add must not resolve the review.
            XCTAssertEqual(try f.cart.pendingLegacyReview(householdID: f.householdID, listID: f.listID).map(\.needID),
                [f.needID], "\(path)")
        }
    }

    func testCatalogAddFocusesLegacyCartedNeedAfterActivationWithoutRenewing() throws {
        let f = try makeFixture()
        let personID = try f.service.createPerson(name: "Sam", householdID: f.householdID)
        try seedLegacyCart(f, needID: f.needID)
        try f.service.setUrgency(.urgent, needID: f.needID)
        try f.persistence.writer.performAndWait {
            let need = try XCTUnwrap(f.persistence.writer.fetch(Need.fetchRequest()).first { $0.id == f.needID })
            need.person = try XCTUnwrap(f.persistence.writer.fetch(Person.fetchRequest()).first { $0.id == personID })
            try f.persistence.writer.save()
        }
        try f.cart.captureLegacyReview()
        let preview = try f.service.captureCatalogAdd(itemIDs: [f.itemID], householdID: f.householdID,
            listID: f.listID, selectedStoreID: nil)
        // The legacy flag is review evidence after activation; the need is already outstanding.
        XCTAssertEqual(preview.token.entries.map(\.disposition), [.focusExisting])
        XCTAssertEqual(preview.needAgainCount, 0)
        let result = try f.service.applyCatalogAdd(preview.token, renewCarted: true)
        XCTAssertEqual(result.existingNeedIDs, [f.needID])
        XCTAssertTrue(result.renewedNeedIDs.isEmpty)
        XCTAssertEqual(result.changedCount, 0)
        try f.persistence.writer.performAndWait {
            let need = try XCTUnwrap(f.persistence.writer.fetch(Need.fetchRequest()).first { $0.id == f.needID })
            XCTAssertEqual(need.urgency, NeedUrgency.urgent.rawValue)
            XCTAssertEqual(need.person?.id, personID)
            XCTAssertTrue(need.carted)
        }
        XCTAssertEqual(try f.cart.pendingLegacyReview(householdID: f.householdID, listID: f.listID).map(\.needID), [f.needID])
    }

    // SHOPPING-302: after activation no NeedService path reads or writes the legacy cart flag.
    func testLegacyCartCommandsAreRetiredAfterActivation() throws {
        let f = try makeFixture()
        let ice = try f.service.addOneTimeNeed(title: "Ice", householdID: f.householdID, listID: f.listID)
        try seedLegacyCart(f, needID: f.needID)
        try seedLegacyCart(f, needID: ice)
        let preActivationToken = try beforeActivation(f) {
            try f.service.captureCarted(householdID: f.householdID, listID: f.listID)
        }
        let commands: [(String, () throws -> Void)] = [
            ("setCarted", { try f.service.setCarted(false, needID: f.needID) }),
            ("setNeedCarted", { try f.service.setNeedCarted(needID: f.needID, householdID: f.householdID,
                listID: f.listID, carted: false) }),
            ("captureCarted", { _ = try f.service.captureCarted(householdID: f.householdID, listID: f.listID) }),
            ("prepareCheckout", { _ = try f.service.prepareCheckout(householdID: f.householdID, listID: f.listID) }),
            ("clearCarted", { _ = try f.service.clearCarted(using: preActivationToken) }),
            ("cartedProjection", { _ = try f.service.groceryNeedProjection(householdID: f.householdID,
                listID: f.listID, filter: GroceryNeedFilter(carted: true)) }),
        ]
        for (name, command) in commands {
            XCTAssertThrowsError(try command(), name) {
                XCTAssertEqual($0 as? NeedServiceError, .legacyCartRetired, name)
            }
        }
        try f.persistence.writer.performAndWait {
            let needs = try f.persistence.writer.fetch(Need.fetchRequest())
            for id in [f.needID, ice] {
                let need = try XCTUnwrap(needs.first { $0.id == id })
                XCTAssertTrue(need.carted, "The legacy flag stays as review evidence")
                XCTAssertNotNil(need.cartedAt)
                XCTAssertFalse(need.archived)
            }
        }
        XCTAssertEqual(Set(try f.service.groceryNeedProjection(householdID: f.householdID, listID: f.listID,
            filter: GroceryNeedFilter()).matchingNeedIDs), [f.needID, ice])
    }

    func testCatalogSuggestionFocusesLegacyCartedNeedAfterActivationWithoutRenewing() throws {
        let f = try makeFixture()
        try seedLegacyCart(f, needID: f.needID)
        try f.service.setUrgency(.urgent, needID: f.needID)
        let preview = try f.service.captureCatalogAdd(itemIDs: [f.itemID], householdID: f.householdID,
            listID: f.listID, selectedStoreID: nil)
        let entry = try XCTUnwrap(preview.token.entries.first)
        let result = try f.service.applyCatalogSuggestion(itemID: f.itemID, itemRevision: entry.itemRevision,
            expectedNeedID: entry.needID, expectedNeedRevision: entry.needRevision,
            listID: f.listID, householdID: f.householdID, purchaseFilter: PurchaseFilter(),
            categoryID: nil, textFilter: "", urgentOnly: false, renewCarted: true)
        XCTAssertEqual(result, .focusExisting(f.needID))
        try f.persistence.writer.performAndWait {
            let need = try XCTUnwrap(f.persistence.writer.fetch(Need.fetchRequest()).first { $0.id == f.needID })
            XCTAssertEqual(need.urgency, NeedUrgency.urgent.rawValue)
            XCTAssertEqual(need.revision, entry.needRevision)
            XCTAssertTrue(need.carted)
        }
    }

    func testLegacyReviewDecisionResolvesWithOneDocumentedPrecedence() throws {
        XCTAssertEqual(LegacyReviewDecision.resolve(claimed: false, discarded: false), .keep)
        XCTAssertEqual(LegacyReviewDecision.resolve(claimed: false, discarded: true), .discarded)
        XCTAssertEqual(LegacyReviewDecision.resolve(claimed: true, discarded: false), .claimed)
        XCTAssertEqual(LegacyReviewDecision.resolve(claimed: true, discarded: true), .claimed)
        for next in [LegacyReviewDecision.claimed, .discarded] {
            XCTAssertTrue(LegacyReviewDecision.keep.canBecome(next))
            XCTAssertTrue(next.canBecome(next), "Repeating a decision is an idempotent retry")
        }
        XCTAssertFalse(LegacyReviewDecision.discarded.canBecome(.claimed))
        XCTAssertFalse(LegacyReviewDecision.claimed.canBecome(.discarded))
        for decision in [LegacyReviewDecision.keep, .claimed, .discarded] {
            XCTAssertFalse(decision.canBecome(.keep))
        }
        // Stored scalars and snapshot JSON keep their pre-enum spellings.
        XCTAssertEqual([LegacyReviewDecision.keep, .claimed, .discarded].map(\.rawValue), ["keep", "claimed", "discarded"])
        let snapshot = LegacyCartReviewSnapshot(id: UUID(), householdID: UUID(), listID: UUID(), needID: UUID(),
            title: "Milk", quantity: nil, oneTime: false, archived: false, oldCartedAt: nil,
            oldRecoveryPayload: nil, decision: .keep)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot)) as? [String: Any])
        XCTAssertEqual(json["decision"] as? String, "keep")
    }

    func testConcurrentClaimAndDiscardFromTwoReplicasResolveToTheClaim() throws {
        let f = try makeFixture()
        try seedLegacyCart(f, needID: f.needID)
        try f.cart.captureLegacyReview()
        let review = try XCTUnwrap(f.cart.legacyReview().first)
        try f.cart.decideLegacyReview(id: review.id, claim: false)
        XCTAssertEqual(try f.cart.legacyReview().first?.decision, .discarded)
        XCTAssertThrowsError(try f.cart.decideLegacyReview(id: review.id, claim: true),
            "A discard is final for later local decisions") {
            XCTAssertEqual($0 as? PersonalCartError, .legacyAlreadyDiscarded)
            XCTAssertEqual($0.localizedDescription, "This entry's old cart status was already discarded.")
        }
        // Another device claimed before it saw this discard; its decision record syncs in afterwards.
        try f.cart.transact { repository in
            try repository.insert(id: PersonalCartCoding.stableID("legacy-claim", review.id.uuidString),
                kind: "legacyClaim", command: review.id, value: review.id)
        }
        XCTAssertEqual(try f.cart.legacyReview().first?.decision, .claimed)
        XCTAssertTrue(try f.cart.pendingLegacyReview(householdID: f.householdID, listID: f.listID).isEmpty)
        XCTAssertNoThrow(try f.cart.decideLegacyReview(id: review.id, claim: true))
        XCTAssertThrowsError(try f.cart.decideLegacyReview(id: review.id, claim: false)) {
            XCTAssertEqual($0 as? PersonalCartError, .legacyAlreadyClaimed)
            XCTAssertEqual($0.localizedDescription, "This entry was already claimed.")
        }
        XCTAssertEqual(try f.cart.legacyReview().first?.decision, .claimed)
    }

    func testClaimAsMineNeedsTheHomeAccessAddToCartNeeds() throws {
        let f = try makeFixture()
        try seedLegacyCart(f, needID: f.needID)
        try f.cart.captureLegacyReview()
        let review = try XCTUnwrap(f.cart.legacyReview().first)
        let share = HomeEffectShare(recordName: "share", zoneName: "zone", zoneOwnerName: "owner")
        try f.cart.blockHomeEffects(householdID: f.householdID, listID: f.listID, share: share,
            reason: .left, operationID: UUID())
        XCTAssertThrowsError(try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)) {
            XCTAssertEqual($0 as? PersonalCartError, .quarantined)
        }
        XCTAssertThrowsError(try f.cart.decideLegacyReview(id: review.id, claim: true)) {
            XCTAssertEqual($0 as? PersonalCartError, .quarantined)
        }
        XCTAssertTrue(try f.cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
        XCTAssertEqual(try f.cart.pendingLegacyReview(householdID: f.householdID, listID: f.listID).map(\.id), [review.id])

        try f.cart.grantHomeEffects(householdID: f.householdID, listID: f.listID, share: share,
            observedBlockIDs: f.cart.homeEffectBoundary(householdID: f.householdID, listID: f.listID),
            operationID: UUID())
        try f.cart.decideLegacyReview(id: review.id, claim: true)
        let claimed = try XCTUnwrap(f.cart.entries(householdID: f.householdID, listID: f.listID).first)
        XCTAssertEqual(claimed.needID, f.needID)
        XCTAssertNotNil(claimed.token.homeEffectAuthority, "A claim records the authority it was added under")
    }

    func testOldCartEntryClaimedByAnotherShopperSaysSo() throws {
        let f = try makeFixture()
        try seedLegacyCart(f, needID: f.needID)
        try f.cart.captureLegacyReview()
        let review = try XCTUnwrap(f.cart.legacyReview().first)
        try f.cart.transact { repository in
            let request = NSFetchRequest<LegacyCartReview>(entityName: "LegacyCartReview")
            for record in try repository.context.fetch(request) {
                record.decision = "claimed"; record.claimedAccount = "another-shopper"
            }
        }
        for claim in [true, false] {
            XCTAssertThrowsError(try f.cart.decideLegacyReview(id: review.id, claim: claim)) {
                XCTAssertEqual($0 as? PersonalCartError, .legacyClaimedByAnotherShopper)
                XCTAssertEqual($0.localizedDescription, "Another shopper already claimed this entry.")
            }
        }
        XCTAssertTrue(try f.cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
    }

    func testEquivalentLegacyReviewCopiesClaimOnceWithoutDuplicateOwnership() throws {
        let f = try makeFixture()
        try seedLegacyCart(f, needID: f.needID)
        try f.cart.captureLegacyReview()
        let review = try XCTUnwrap(f.cart.legacyReview().first)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let duplicate = LegacyCartReview(context: context)
            duplicate.id = review.id; duplicate.payload = try PersonalCartCoding.encode(review)
            duplicate.decision = "keep"; duplicate.claimedAccount = ""
            try context.save()
        }
        XCTAssertEqual(try f.cart.pendingLegacyReview(householdID: f.householdID, listID: f.listID).count, 1)
        try f.cart.decideLegacyReview(id: review.id, claim: true)
        try f.cart.decideLegacyReview(id: review.id, claim: true)
        XCTAssertTrue(try f.cart.pendingLegacyReview(householdID: f.householdID, listID: f.listID).isEmpty)
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).count, 1)
    }

    func testEarlierClearRecoveryRestoresDemandWithoutPersonalOwnershipAndPreservesReplacement() throws {
        for readded in [false, true] {
            let f = try makeFixture()
            try seedLegacyCart(f, needID: f.needID)
            let preview = try beforeActivation(f) {
                try f.service.prepareClearCarted(householdID: f.householdID, listID: f.listID, filter: GroceryNeedFilter(carted: true))
            }
            _ = try beforeActivation(f) { try f.service.clearCarted(using: preview.token) }
            let replacement = readded ? try f.service.addRememberedNeed(itemID: f.itemID, listID: f.listID,
                householdID: f.householdID, quantity: 5) : nil
            // Activation/import can remap local store identities; recovery is qualified by captured logical IDs.
            let copiedURL = f.directory.appendingPathComponent("copied.sqlite")
            let coordinator = NSPersistentStoreCoordinator(managedObjectModel: NSManagedObjectModel())
            try coordinator.replacePersistentStore(at: copiedURL, destinationOptions: nil,
                withPersistentStoreFrom: f.directory.appendingPathComponent("store.sqlite"), sourceOptions: nil,
                ofType: NSSQLiteStoreType)
            var metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType,
                at: copiedURL, options: nil)
            metadata[NSStoreUUIDKey] = UUID().uuidString
            try NSPersistentStoreCoordinator.setMetadata(metadata, forPersistentStoreOfType: NSSQLiteStoreType,
                at: copiedURL, options: nil)
            let copied = try fixtureLifetime.own(PersistenceController(storeURL: copiedURL))
            let cart = PersonalCartService(persistence: copied, sessionProvider: try session())
            let service = NeedService(persistence: copied)
            let recovered = try service.undoClear(operationID: preview.token.id,
                expectedHouseholdID: f.householdID, expectedListID: f.listID)
            XCTAssertEqual(recovered, readded ? 0 : 1)
            let outstanding = try cart.outstandingNeedIDs(householdID: f.householdID, listID: f.listID)
            XCTAssertEqual(outstanding, [replacement ?? f.needID])
            XCTAssertTrue(try cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
            XCTAssertTrue(try cart.history(householdID: f.householdID, listID: f.listID).isEmpty)
        }
    }

    func testUnknownLegacyOwnershipRequiresExplicitClaimAndIsRestartSafe() throws {
        let f = try makeFixture()
        try seedLegacyCart(f, needID: f.needID)
        try f.cart.captureLegacyReview()
        try f.cart.captureLegacyReview()
        let reviews = try f.cart.legacyReview()
        XCTAssertEqual(reviews.count, 1)
        XCTAssertTrue(try f.cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
        try f.cart.decideLegacyReview(id: reviews[0].id, claim: true)
        try f.cart.decideLegacyReview(id: reviews[0].id, claim: true)
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).count, 1)
        XCTAssertNil(try f.cart.entries(householdID: f.householdID, listID: f.listID).first?.quantity)
        let bob = PersonalCartService(persistence: f.persistence, sessionProvider: try session("bob"))
        XCTAssertThrowsError(try bob.decideLegacyReview(id: reviews[0].id, claim: true))
    }

    func testPrivateRecordsNeverJoinHouseholdGraphAndUnauthorizedContextCannotWriteThem() throws {
        let f = try makeFixture()
        _ = try add(f)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let request = NSFetchRequest<PersonalCartRecord>(entityName: "PersonalCartRecord")
            let record = try XCTUnwrap(context.fetch(request).first)
            XCTAssertNil(ShareAssociationScope.household(for: record))
            XCTAssertTrue(record.entity.relationshipsByName.isEmpty)
            record.payload = Data()
            XCTAssertThrowsError(try f.persistence.prepareForSave(context))
            context.rollback()
        }
    }

    func testStaleOwnTokenOutcomeCannotLaterApplyAndGenerationChangesAfterRecart() throws {
        let f = try makeFixture()
        let first = try add(f)
        try f.cart.setQuantity(2, token: first.token)
        let id = UUID()
        XCTAssertThrowsError(try f.cart.uncart(first.token, operationID: id))
        let current = try XCTUnwrap(f.cart.entries(householdID: f.householdID, listID: f.listID).first)
        try f.cart.uncart(current.token)
        let recarted = try add(f)
        XCTAssertNotEqual(first.id, recarted.id)
        XCTAssertThrowsError(try f.cart.uncart(first.token, operationID: id))
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).first?.id, recarted.id)
    }
    private func replica(of f: Fixture) throws -> PersonalCartService {
        let directory = try fixtureLifetime.makeDirectory()
        let target = directory.appendingPathComponent("replica.sqlite")
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: f.persistence.container.managedObjectModel)
        try coordinator.replacePersistentStore(at: target, destinationOptions: nil,
            withPersistentStoreFrom: f.directory.appendingPathComponent("store.sqlite"), sourceOptions: nil, ofType: NSSQLiteStoreType)
        let persistence = try fixtureLifetime.own(PersistenceController(storeURL: target))
        return PersonalCartService(persistence: persistence, sessionProvider: try session())
    }

    private func deliver(_ source: PersonalCartService, to target: PersonalCartService) throws {
        let values = try source.transact(save: false) { repository in
            let privateRows = try repository.privateRecords().map { ($0.id, $0.kind, $0.accountBinding, $0.command, $0.payload) }
            let request = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
            let sharedRows = try repository.context.fetch(request).map { ($0.id, $0.kind, $0.payload, $0.household?.id) }
            return (privateRows, sharedRows)
        }
        try target.transact { repository in
            let known = Set(try repository.privateRecords().map(\.id))
            for row in values.0 where !known.contains(row.0) {
                let record = PersonalCartRecord(context: repository.context)
                repository.context.assign(record, to: try XCTUnwrap(repository.persistence.primaryStore))
                record.id = row.0; record.kind = row.1; record.accountBinding = row.2
                record.command = row.3; record.payload = row.4
            }
            let request = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
            let knownShared = Set(try repository.context.fetch(request).map(\.id))
            for row in values.1 where !knownShared.contains(row.0) {
                let household = try repository.household(XCTUnwrap(row.3))
                let record = HouseholdCartRecord(context: repository.context)
                repository.context.assign(record, to: try XCTUnwrap(household.objectID.persistentStore))
                record.id = row.0; record.kind = row.1; record.payload = row.2; record.household = household
            }
        }
    }

    func testOfflineOwnQuantityVersusCheckoutConvergesInBothSQLiteDeliveryOrders() throws {
        let f = try makeFixture()
        let original = try add(f)
        let offline = try replica(of: f)
        let firstOrder = try replica(of: f)
        let secondOrder = try replica(of: f)
        let checkout = try f.cart.prepareCheckout(tokens: [original.token])
        try offline.setQuantity(6, token: original.token)
        _ = try f.cart.checkout(checkout)
        try deliver(f.cart, to: firstOrder)
        try deliver(offline, to: firstOrder)
        try deliver(offline, to: secondOrder)
        try deliver(f.cart, to: secondOrder)
        for target in [firstOrder, secondOrder] {
            let entry = try XCTUnwrap(target.entries(householdID: f.householdID, listID: f.listID).first)
            XCTAssertEqual(entry.quantity, 6)
            XCTAssertEqual(entry.id, original.id)
            XCTAssertEqual(entry.purchaseNotices.count, 1)
            try target.resumePending()
            XCTAssertEqual(try target.entries(householdID: f.householdID, listID: f.listID).first?.quantity, 6)
        }
    }

    func testOfflineRemoveReaddAndSharedDemandEditSurviveDelayedCheckout() throws {
        let f = try makeFixture()
        let original = try add(f)
        let offline = try replica(of: f)
        let firstOrder = try replica(of: f)
        let secondOrder = try replica(of: f)
        let checkout = try f.cart.prepareCheckout(tokens: [original.token])
        try offline.uncart(original.token)
        try offline.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        try NeedService(persistence: offline.persistence).setNeedQuantity(needID: f.needID,
            householdID: f.householdID, listID: f.listID, quantity: 9)
        _ = try f.cart.checkout(checkout)
        try deliver(f.cart, to: firstOrder); try deliver(offline, to: firstOrder)
        try deliver(offline, to: secondOrder); try deliver(f.cart, to: secondOrder)
        for target in [firstOrder, secondOrder] {
            let entry = try XCTUnwrap(target.entries(householdID: f.householdID, listID: f.listID).first)
            XCTAssertNotEqual(entry.id, original.id)
            XCTAssertEqual(try target.outstandingNeedIDs(householdID: f.householdID, listID: f.listID), [f.needID])
        }
    }

    func testSharedRetractionCannotRestorePrivateCartAndMissingPresenceCannotUncartIt() throws {
        let f = try makeFixture()
        let entry = try add(f)
        let purchase = try f.cart.checkout(f.cart.prepareCheckout(tokens: [entry.token]))
        try f.cart.transact { repository in
            let receiptID = PersonalCartCoding.stableID("purchase", purchase.operationID.uuidString, f.needID.uuidString)
            let forged = HouseholdRetractionEvent(id: UUID(), receiptIDs: [receiptID])
            try repository.publish(forged, id: forged.id, kind: "retraction", householdID: f.householdID,
                listID: f.listID, effectKind: .checkout, effectID: purchase.operationID)
        }
        XCTAssertTrue(try f.cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
        _ = try f.cart.restore(checkoutID: purchase.operationID)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let request = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
            request.predicate = NSPredicate(format: "kind == %@", "presence")
            try context.fetch(request).forEach(context.delete)
            try context.save()
        }
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).count, 1)
        XCTAssertEqual(f.cart.republishPresence(each: [f.needID]), [f.needID])
        let before = try f.cart.transact(save: false) { repository in
            try repository.context.count(for: NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord"))
        }
        XCTAssertEqual(f.cart.republishPresence(each: [f.needID]), [f.needID])
        let after = try f.cart.transact(save: false) { repository in
            try repository.context.count(for: NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord"))
        }
        XCTAssertEqual(before, after)
    }

    func testPrivateCartRetainsSnapshotAfterHouseholdGraphDisappearsAndCanBeRemoved() throws {
        let f = try makeFixture()
        let entry = try add(f)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            for need in try context.fetch(Need.fetchRequest()) { context.delete(need) }
            for item in try context.fetch(Item.fetchRequest()) { context.delete(item) }
            for household in try context.fetch(Household.fetchRequest()) { context.delete(household) }
            try context.save()
        }
        let retained = try XCTUnwrap(f.cart.entries(householdID: f.householdID, listID: f.listID).first)
        XCTAssertEqual(retained.title, "Milk")
        XCTAssertFalse(retained.demandAvailable)
        XCTAssertFalse(retained.demandUnknown, "A grocery known to be gone is not unknown")
        XCTAssertEqual(retained.token, entry.token)
        try f.cart.uncart(retained.token)
        XCTAssertTrue(try f.cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
    }

    private func makePresenceUpgradeFixture(rejoin: Bool = false) throws -> (Fixture, HouseholdPresenceEvent, UUID) {
        let f = try makeFixture()
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID,
            operationID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
        let first = try XCTUnwrap(f.cart.entries(householdID: f.householdID, listID: f.listID).first)
        if rejoin {
            let share = HomeEffectShare(recordName: "share", zoneName: "zone", zoneOwnerName: "owner")
            try f.cart.blockHomeEffects(householdID: f.householdID, listID: f.listID,
                share: share, reason: .left, operationID: UUID())
            try f.cart.grantHomeEffects(householdID: f.householdID, listID: f.listID,
                share: share, observedBlockIDs: f.cart.homeEffectBoundary(householdID: f.householdID, listID: f.listID),
                operationID: UUID())
        }
        try f.cart.uncart(first.token, operationID: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!)
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID,
            operationID: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!)
        let current = try XCTUnwrap(f.cart.entries(householdID: f.householdID, listID: f.listID).first)
        XCTAssertNotEqual(first.id, current.id)
        _ = try f.cart.checkout(f.cart.prepareCheckout(tokens: [current.token]))
        let event = try f.cart.transact(save: false) { repository in
            try XCTUnwrap(PersonalCartRepository.sharedValues(HouseholdPresenceEvent.self, kind: "presence",
                householdID: f.householdID, in: repository.context).values.first {
                    $0.removed && $0.generation == current.id && $0.evidence.count == 4
                })
        }
        return (f, event, first.id)
    }

    private func replacePresence(_ event: HouseholdPresenceEvent, in f: Fixture) throws {
        // Import a historical immutable payload without calling the current producer.
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let request = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
            request.predicate = NSPredicate(format: "id == %@", event.id as CVarArg)
            let record = try XCTUnwrap(context.fetch(request).first)
            record.payload = try PersonalCartCoding.encode(event)
            try context.save()
        }
    }

    private func assertPresenceReplayUnchanged(_ f: Fixture) throws {
        let before = try f.cart.transact(save: false) { repository in
            try PersonalCartRepository.sharedValues(HouseholdPresenceEvent.self, kind: "presence",
                householdID: f.householdID, in: repository.context)
        }
        try f.cart.resumePending()
        try f.cart.resumePending()
        // Detach before reopening the same SQLite fixture, then observe recovery again.
        f.persistence.writer.performAndWait { f.persistence.writer.reset() }
        f.persistence.container.viewContext.performAndWait { f.persistence.container.viewContext.reset() }
        for store in f.persistence.container.persistentStoreCoordinator.persistentStores {
            try f.persistence.container.persistentStoreCoordinator.remove(store)
        }
        let reopened = try fixtureLifetime.own(PersistenceController(storeURL: f.directory.appendingPathComponent("store.sqlite")))
        let cart = PersonalCartService(persistence: reopened, sessionProvider: try session())
        try cart.resumePending()
        let after = try cart.transact(save: false) { repository in
            try PersonalCartRepository.sharedValues(HouseholdPresenceEvent.self, kind: "presence",
                householdID: f.householdID, in: repository.context)
        }
        XCTAssertEqual(before, after)
        XCTAssertTrue(try cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
        XCTAssertFalse(try XCTUnwrap(cart.history(householdID: f.householdID, listID: f.listID).first).pendingPublication)
    }

    func testLegacyPresenceGenerationSurvivesUpgradeReplayAndRelaunch() throws {
        let (f, event, legacyGeneration) = try makePresenceUpgradeFixture()
        let legacy = HouseholdPresenceEvent(id: event.id, shopperID: event.shopperID,
            householdID: event.householdID, listID: event.listID, needID: event.needID,
            quantity: event.quantity, generation: legacyGeneration, evidence: event.evidence, removed: event.removed)
        try replacePresence(legacy, in: f)
        try assertPresenceReplayUnchanged(f)
    }

    func testCurrentPresenceGenerationSurvivesReplayAndRelaunch() throws {
        let (f, _, _) = try makePresenceUpgradeFixture()
        try assertPresenceReplayUnchanged(f)
    }

    func testLegacyPresencePayloadUsesCurrentGenerationAuthorityAfterRejoin() throws {
        let (f, event, legacyGeneration) = try makePresenceUpgradeFixture(rejoin: true)
        try f.cart.transact(save: false) { repository in
            XCTAssertFalse(try repository.homeEffectMayPublish(kind: .cartGeneration, subjectID: legacyGeneration,
                householdID: f.householdID, listID: f.listID))
            XCTAssertTrue(try repository.homeEffectMayPublish(kind: .cartGeneration, subjectID: event.generation,
                householdID: f.householdID, listID: f.listID))
        }
        let legacy = HouseholdPresenceEvent(id: event.id, shopperID: event.shopperID,
            householdID: event.householdID, listID: event.listID, needID: event.needID,
            quantity: event.quantity, generation: legacyGeneration, evidence: event.evidence, removed: event.removed)
        try replacePresence(legacy, in: f)
        // Presence is republished directly: quarantining the old generation must
        // not masquerade as successful recovery of the currently authorized one.
        XCTAssertEqual(f.cart.republishPresence(each: [f.needID]), [f.needID])
        try assertPresenceReplayUnchanged(f)
    }

    func testPresenceCompatibilityRejectsEveryOtherPayloadDifference() throws {
        let f = try makeFixture()
        let reference = try add(f)
        let publication = PersonalCartPresencePublication(session: try session().session, reference: reference,
            entry: nil, generation: UUID(), evidence: reference.token.evidence)
        let original = publication.event
        XCTAssertEqual(try publication.retaining(nil), original)
        XCTAssertEqual(try publication.retaining(original), original)
        var legacyJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: PersonalCartCoding.encode(original)) as? [String: Any])
        legacyJSON["generation"] = reference.id.uuidString
        let legacy = try PersonalCartCoding.decode(HouseholdPresenceEvent.self, JSONSerialization.data(withJSONObject: legacyJSON))
        XCTAssertEqual(try publication.retaining(legacy), legacy)
        XCTAssertNotEqual(publication.authorityGeneration, legacy.generation)
        let mutations: [(String, Any)] = [
            ("id", UUID().uuidString), ("shopperID", UUID().uuidString),
            ("householdID", UUID().uuidString), ("listID", UUID().uuidString),
            ("needID", UUID().uuidString), ("quantity", 2), ("generation", UUID().uuidString),
            ("evidence", [UUID().uuidString]), ("removed", false)
        ]
        for (key, value) in mutations {
            var changed = legacyJSON
            changed[key] = value
            let conflict = try PersonalCartCoding.decode(HouseholdPresenceEvent.self,
                JSONSerialization.data(withJSONObject: changed))
            XCTAssertThrowsError(try publication.retaining(conflict), "Conflicting \(key) must fail") {
                XCTAssertEqual($0 as? PersonalCartError, .corruptRecord)
            }
        }
    }

    func testPresenceReplayRetainsRealConflictsAndPrivateData() throws {
        let (f, event, _) = try makePresenceUpgradeFixture()
        let corrupt = HouseholdPresenceEvent(id: event.id, shopperID: event.shopperID,
            householdID: event.householdID, listID: event.listID, needID: event.needID,
            quantity: 9, generation: event.generation, evidence: event.evidence, removed: event.removed)
        try replacePresence(corrupt, in: f)
        let privateBefore = try f.cart.transact(save: false) { repository in
            try repository.privateRecords().map { ($0.id.uuidString, $0.payload) }.sorted { $0.0 < $1.0 }
        }
        XCTAssertThrowsError(try f.cart.resumePending()) { XCTAssertEqual($0 as? PersonalCartError, .corruptRecord) }
        let privateAfter = try f.cart.transact(save: false) { repository in
            try repository.privateRecords().map { ($0.id.uuidString, $0.payload) }.sorted { $0.0 < $1.0 }
        }
        XCTAssertEqual(privateBefore.map { $0.0 }, privateAfter.map { $0.0 })
        XCTAssertEqual(privateBefore.map { $0.1 }, privateAfter.map { $0.1 })
        XCTAssertEqual(try f.cart.transact(save: false) { repository in
            try PersonalCartRepository.sharedValues(HouseholdPresenceEvent.self, kind: "presence",
                householdID: f.householdID, id: event.id, in: repository.context)[event.id]
        }, corrupt)
    }

    final class MutableSession: ShopperSessionProviding, @unchecked Sendable {
        var value: ShopperSession
        init(_ value: ShopperSession) { self.value = value }
        func currentSession() throws -> ShopperSession { value }
    }

    func testOldServiceAndSharedCommandsRefuseNewAccountBeforeBootstrapDetachesStore() throws {
        let f = try makeFixture()
        let provider = MutableSession(try session().session)
        let cart = PersonalCartService(persistence: f.persistence, sessionProvider: provider)
        provider.value = try session("bob").session
        XCTAssertThrowsError(try cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID))
        XCTAssertThrowsError(try cart.captureLegacyReview())
        XCTAssertThrowsError(try f.service.setQuantity(4, needID: f.needID))
        provider.value = try session().session
        XCTAssertTrue(try cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
    }

    func testUnavailableHouseholdQuarantinesOutboxButRetainsPrivateHistoryAndCleanup() throws {
        enum Injected: Error { case stop }
        let f = try makeFixture()
        let entry = try add(f)
        let token = try f.cart.prepareCheckout(tokens: [entry.token])
        f.cart.failurePoint = { if $0 == "afterIntent" { throw Injected.stop } }
        XCTAssertThrowsError(try f.cart.checkout(token))
        f.cart.failurePoint = nil
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            for household in try context.fetch(Household.fetchRequest()) { context.delete(household) }
            try context.save()
        }
        XCTAssertNoThrow(try f.cart.resumePending())
        let history = try f.cart.history(householdID: f.householdID, listID: f.listID)
        XCTAssertEqual(history.count, 1)
        XCTAssertTrue(history[0].pendingPublication)
    }

    final class SharedWritePolicy: PersistencePermissionPolicy {
        var denied = false
        func validateChanges(in context: NSManagedObjectContext, controller: PersistenceController) throws {
            if denied && context.insertedObjects.union(context.updatedObjects).contains(where: { $0 is HouseholdCartRecord }) {
                throw PersistencePermissionError.updateDenied
            }
        }
    }

    func testReadOnlyHouseholdLeavesCheckoutPendingAndDoesNotBlockPrivateRecoveryOrRemoval() throws {
        let policy = SharedWritePolicy()
        let f = try makeFixture(permissionPolicy: policy)
        let entry = try add(f)
        let token = try f.cart.prepareCheckout(tokens: [entry.token])
        policy.denied = true
        let purchase = try f.cart.checkout(token)
        XCTAssertTrue(purchase.pendingPublication)
        XCTAssertNoThrow(try f.cart.resumePending())
        XCTAssertEqual(try f.cart.history(householdID: f.householdID, listID: f.listID).count, 1)
        let restore = try f.cart.restore(checkoutID: purchase.operationID)
        XCTAssertTrue(restore.pendingPublication)
        let restored = try XCTUnwrap(f.cart.entries(householdID: f.householdID, listID: f.listID).first)
        try f.cart.uncart(restored.token)
        XCTAssertTrue(try f.cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
    }

    func testPartialAndZeroRecoveryNeverReportWholePurchaseUndone() throws {
        let f = try makeFixture()
        let milk = try add(f)
        let eggsID = try f.service.addOneTimeNeed(title: "Eggs", householdID: f.householdID, listID: f.listID)
        try f.cart.cart(needID: eggsID, householdID: f.householdID, listID: f.listID)
        let entries = try f.cart.entries(householdID: f.householdID, listID: f.listID)
        let purchase = try f.cart.checkout(f.cart.prepareCheckout(tokens: entries.map(\.token)))
        try f.service.setNeedQuantity(needID: milk.needID, householdID: f.householdID, listID: f.listID, quantity: 5)
        let partial = try f.cart.restore(checkoutID: purchase.operationID)
        XCTAssertEqual(partial.purchasedNeedIDs, [eggsID])
        XCTAssertEqual(partial.skippedNeedIDs, [milk.needID])
        let history = try XCTUnwrap(f.cart.history(householdID: f.householdID, listID: f.listID).first)
        XCTAssertFalse(history.restored)
        XCTAssertEqual(history.restoredNeedIDs, [eggsID])
        let zero = try f.cart.restore(checkoutID: purchase.operationID)
        XCTAssertTrue(zero.purchasedNeedIDs.isEmpty)
        XCTAssertEqual(zero.skippedNeedIDs, [milk.needID], "Eggs was already restored, so it was not left unchanged")
        XCTAssertFalse(try XCTUnwrap(f.cart.history(householdID: f.householdID, listID: f.listID).first).restored)
    }

    func testLatePurchaseRuleImportReexposesDemandInBothReceiptDeliveryOrders() throws {
        let f = try makeFixture()
        let storeID = try f.service.createStore(name: "Only here", householdID: f.householdID)
        let entry = try add(f)
        let beforeReceipt = try replica(of: f)
        let afterReceipt = try replica(of: f)
        let capture = try f.cart.prepareCheckout(tokens: [entry.token])
        _ = try f.cart.checkout(capture)
        func changeRules(_ target: PersonalCartService) throws {
            let context = fixtureLifetime.own(target.persistence.simulationContext())
            try context.performAndWait {
                let item = try XCTUnwrap(context.fetch(Item.fetchRequest()).first { $0.id == f.itemID })
                let store = try XCTUnwrap(context.fetch(Store.fetchRequest()).first { $0.id == storeID })
                item.anyStore = false
                item.stores = [store]
                try context.save() // Deliberately no Need or Item revision bump: relationship evidence owns safety.
            }
        }
        try changeRules(beforeReceipt)
        try deliver(f.cart, to: beforeReceipt)
        try deliver(f.cart, to: afterReceipt)
        XCTAssertFalse(try afterReceipt.outstandingNeedIDs(householdID: f.householdID, listID: f.listID).contains(f.needID))
        try changeRules(afterReceipt)
        for target in [beforeReceipt, afterReceipt] {
            XCTAssertEqual(try target.outstandingNeedIDs(householdID: f.householdID, listID: f.listID), [f.needID])
            XCTAssertEqual(try target.history(householdID: f.householdID, listID: f.listID).count, 1)
        }
    }

    func testCyclicImportedCausalityIsPreservedAndRejectedInsteadOfEmptyCart() throws {
        let f = try makeFixture()
        let entry = try add(f)
        let first = UUID(), second = UUID()
        try f.cart.transact { repository in
            for (id, parent) in [(first, second), (second, first)] {
                let edit = PersonalCartEdit(id: id, action: .quantity, snapshot: entry,
                    ancestors: entry.token.evidence.union([parent]))
                try repository.insert(id: id, kind: "cart", command: PersonalCartCommand.quantity(entry.token, 2),
                    value: PersonalCartCommandResult(edit: edit, skipped: false))
            }
        }
        XCTAssertThrowsError(try f.cart.entries(householdID: f.householdID, listID: f.listID)) { error in
            XCTAssertEqual(error as? PersonalCartError, .corruptRecord)
        }
        let count = try f.cart.transact(save: false) { try $0.privateRecords(kind: "cart").count }
        XCTAssertEqual(count, 3, "Conflicting evidence is retained for diagnosis, not erased")
    }

    func testBuild13ScalarClaimRetryCannotResurrectLaterRemovedMembership() throws {
        for upgradeBeforeRetry in [false, true] {
            let f = try makeFixture()
            try seedLegacyCart(f, needID: f.needID)
            try f.cart.captureLegacyReview()
            let review = try XCTUnwrap(f.cart.legacyReview().first)
            let entry = try add(f)
            try f.cart.transact { repository in
                let request = NSFetchRequest<LegacyCartReview>(entityName: "LegacyCartReview")
                let record = try XCTUnwrap(repository.context.fetch(request).first)
                record.decision = "claimed"
                record.claimedAccount = repository.session.accountBinding
            }
            try f.cart.uncart(entry.token)
            if upgradeBeforeRetry { try f.cart.captureLegacyReview() }
            try f.cart.decideLegacyReview(id: review.id, claim: true)
            XCTAssertTrue(try f.cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
            XCTAssertEqual(try f.cart.transact(save: false) {
                Set(try $0.values(UUID.self, kind: "legacyClaim").values)
            }, [review.id])
            let reopened = try replica(of: f)
            try reopened.decideLegacyReview(id: review.id, claim: true)
            XCTAssertTrue(try reopened.entries(householdID: f.householdID, listID: f.listID).isEmpty)
            XCTAssertEqual(try reopened.legacyReview().first?.decision, .claimed)
        }
    }

    func testOfflineLegacyClaimsWithDifferentPriorCartStatesMergeWithoutConflictingReceipts() throws {
        for manuallyCarted in [false, true] {
            let f = try makeFixture()
            try seedLegacyCart(f, needID: f.needID)
            try f.cart.captureLegacyReview()
            let review = try XCTUnwrap(f.cart.legacyReview().first)
            let offline = try replica(of: f)
            if manuallyCarted { _ = try add(f) }
            try f.cart.decideLegacyReview(id: review.id, claim: true)
            try offline.decideLegacyReview(id: review.id, claim: true)

            // Import physical duplicates too: CloudKit can deliver distinct records with the
            // same application ID. Deduplicating by ID here would conceal unequal receipts.
            func importPrivateRows(_ source: PersonalCartService, into target: PersonalCartService) throws {
                let rows = try source.transact(save: false) { repository in
                    try repository.privateRecords().map { ($0.id, $0.kind, $0.accountBinding, $0.command, $0.payload) }
                }
                try target.transact { repository in
                    for row in rows {
                        let record = PersonalCartRecord(context: repository.context)
                        repository.context.assign(record, to: try XCTUnwrap(repository.persistence.primaryStore))
                        record.id = row.0; record.kind = row.1; record.accountBinding = row.2
                        record.command = row.3; record.payload = row.4
                    }
                }
            }
            try importPrivateRows(f.cart, into: offline)
            try importPrivateRows(offline, into: f.cart)
            let first = try f.cart.entries(householdID: f.householdID, listID: f.listID)
            let second = try offline.entries(householdID: f.householdID, listID: f.listID)
            XCTAssertEqual(first.count, 1)
            XCTAssertEqual(first.map(\.id), second.map(\.id))
            for cart in [f.cart, offline] {
                XCTAssertEqual(try cart.legacyReview().first?.decision, .claimed)
                XCTAssertTrue(try cart.pendingLegacyReview(householdID: f.householdID, listID: f.listID).isEmpty)
                XCTAssertNoThrow(try cart.decideLegacyReview(id: review.id, claim: true))
                XCTAssertEqual(try cart.entries(householdID: f.householdID, listID: f.listID).count, 1)
            }
            let reopened = try replica(of: f)
            XCTAssertEqual(try reopened.entries(householdID: f.householdID, listID: f.listID).map(\.id), first.map(\.id))
            XCTAssertEqual(try reopened.legacyReview().first?.decision, .claimed)
        }
    }

    func testImportedLegacyDiscardCannotHideImmutableSuccessfulClaim() throws {
        let f = try makeFixture()
        try seedLegacyCart(f, needID: f.needID)
        try f.cart.captureLegacyReview()
        let review = try XCTUnwrap(f.cart.legacyReview().first)
        try f.cart.decideLegacyReview(id: review.id, claim: true)
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let request = NSFetchRequest<LegacyCartReview>(entityName: "LegacyCartReview")
            let record = try XCTUnwrap(context.fetch(request).first)
            record.decision = "discarded" // Simulate a delayed same-account legacy decision merge.
            try context.save()
        }
        XCTAssertEqual(try f.cart.legacyReview().first?.decision, .claimed)
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).count, 1)
        XCTAssertNoThrow(try f.cart.decideLegacyReview(id: review.id, claim: true))
        XCTAssertThrowsError(try f.cart.decideLegacyReview(id: review.id, claim: false))
    }

    // SHOPPING-295: store order, store names, catalog category, category bookkeeping and
    // archive no-ops are neither demand nor purchase-rule changes, so they never reopen a purchase.
    private struct PurchasedRules {
        let f: Fixture
        let oneTimeID: UUID
        let market: UUID
        let corner: UUID
        let dairy: UUID
        let cold: UUID
        let bob: PersonalCartService
    }

    private func makePurchasedRules() throws -> PurchasedRules {
        let f = try makeFixture()
        let market = try f.service.createStore(name: "Market", householdID: f.householdID)
        let corner = try f.service.createStore(name: "Corner", householdID: f.householdID)
        let dairy = try f.service.createCategory(name: "Dairy", householdID: f.householdID)
        let cold = try f.service.createCategory(name: "Cold", householdID: f.householdID)
        try f.service.saveCatalogItem(itemID: f.itemID, householdID: f.householdID, values: CatalogItemValues(
            name: "Milk", notes: "", categoryID: dairy, anyStore: false, storeIDs: [market]))
        let oneTimeID = try f.service.addOneTimeNeed(title: "Ice", categoryID: dairy, storeIDs: [market],
                                                     anyStore: false, listID: f.listID)
        for id in [f.needID, oneTimeID] {
            try f.cart.cart(needID: id, householdID: f.householdID, listID: f.listID)
        }
        let entries = try f.cart.entries(householdID: f.householdID, listID: f.listID)
        let outcome = try f.cart.checkout(f.cart.prepareCheckout(tokens: entries.map(\.token)))
        XCTAssertEqual(outcome.purchasedNeedIDs, [f.needID, oneTimeID])
        let bob = PersonalCartService(persistence: f.persistence, sessionProvider: try session("bob"))
        return PurchasedRules(f: f, oneTimeID: oneTimeID, market: market, corner: corner,
                              dairy: dairy, cold: cold, bob: bob)
    }

    private func outstanding(_ r: PurchasedRules) throws -> (own: Set<UUID>, household: Set<UUID>) {
        (try r.f.cart.outstandingNeedIDs(householdID: r.f.householdID, listID: r.f.listID),
         try r.bob.outstandingNeedIDs(householdID: r.f.householdID, listID: r.f.listID))
    }

    func testUnrelatedStoreCatalogAndCategoryEditsKeepPurchasedNeedsFulfilled() throws {
        let r = try makePurchasedRules()
        let f = r.f
        let purchased: Set<UUID> = [f.needID, r.oneTimeID]
        func assertFulfilled(_ step: String, file: StaticString = #filePath, line: UInt = #line) throws {
            let (own, household) = try outstanding(r)
            XCTAssertTrue(own.isDisjoint(with: purchased), "Own view after \(step)", file: file, line: line)
            XCTAssertTrue(household.isDisjoint(with: purchased), "Household view after \(step)", file: file, line: line)
        }
        try assertFulfilled("checkout")
        try f.service.reorderStores([r.corner, r.market], householdID: f.householdID)
        try assertFulfilled("store reorder")
        try f.service.renameStore(name: "Supermarket", storeID: r.market, householdID: f.householdID)
        try assertFulfilled("store rename")
        try f.service.saveCatalogCategory(r.cold, itemID: f.itemID, householdID: f.householdID, persistence: f.persistence)
        try assertFulfilled("item category change")
        try f.service.saveCatalogItem(itemID: f.itemID, householdID: f.householdID, values: CatalogItemValues(
            name: "Whole milk", notes: "Glass", categoryID: r.cold, anyStore: false, storeIDs: [r.market]))
        try assertFulfilled("catalog rename with unchanged rules")
        try f.service.setCatalogItemArchived(itemID: f.itemID, householdID: f.householdID, archived: false)
        try assertFulfilled("archive no-op")
        let merge = try f.service.captureCategoryMerge(sourceCategoryID: r.dairy, destinationCategoryID: r.cold,
                                                       householdID: f.householdID, listID: f.listID)
        _ = try f.service.applyCategoryMerge(merge.token)
        try assertFulfilled("category merge")
        try f.service.deleteCategoryMovingItemsToUncategorized(
            categoryID: r.cold, householdID: f.householdID, listID: f.listID)
        try assertFulfilled("category removal")
    }

    func testUnrelatedEditsBetweenPrepareAndCheckoutDoNotSkipCapturedEntries() throws {
        let f = try makeFixture()
        let market = try f.service.createStore(name: "Market", householdID: f.householdID)
        let corner = try f.service.createStore(name: "Corner", householdID: f.householdID)
        let dairy = try f.service.createCategory(name: "Dairy", householdID: f.householdID)
        try f.service.saveCatalogItem(itemID: f.itemID, householdID: f.householdID, values: CatalogItemValues(
            name: "Milk", notes: "", categoryID: nil, anyStore: false, storeIDs: [market]))
        let oneTimeID = try f.service.addOneTimeNeed(title: "Ice", categoryID: dairy, listID: f.listID)
        for id in [f.needID, oneTimeID] {
            try f.cart.cart(needID: id, householdID: f.householdID, listID: f.listID)
        }
        let token = try f.cart.prepareCheckout(tokens: f.cart.entries(householdID: f.householdID, listID: f.listID).map(\.token))
        try f.service.reorderStores([corner, market], householdID: f.householdID)
        try f.service.renameStore(name: "Supermarket", storeID: market, householdID: f.householdID)
        try f.service.saveCatalogCategory(dairy, itemID: f.itemID, householdID: f.householdID, persistence: f.persistence)
        try f.service.deleteCategoryMovingItemsToUncategorized(
            categoryID: dairy, householdID: f.householdID, listID: f.listID)
        XCTAssertEqual(try f.cart.checkout(token).purchasedNeedIDs, [f.needID, oneTimeID])
    }

    func testPurchaseRuleAndDemandChangesStillReopenPurchasedNeeds() throws {
        let r = try makePurchasedRules()
        let f = r.f
        try f.service.saveCatalogItem(itemID: f.itemID, householdID: f.householdID, values: CatalogItemValues(
            name: "Milk", notes: "", categoryID: r.dairy, anyStore: false, storeIDs: [r.market, r.corner]))
        var (own, household) = try outstanding(r)
        XCTAssertEqual(own, [f.needID], "Adding a store is a purchase-rule change")
        XCTAssertEqual(household, [f.needID])
        try f.service.setNeedQuantity(needID: r.oneTimeID, householdID: f.householdID, listID: f.listID, quantity: 2)
        (own, household) = try outstanding(r)
        XCTAssertEqual(own, [f.needID, r.oneTimeID], "A quantity edit is a demand change")
        XCTAssertEqual(household, [f.needID, r.oneTimeID])
    }

    func testArchivingAPurchaseRuleStoreStillReopensPurchasedNeeds() throws {
        let r = try makePurchasedRules()
        try r.f.service.setStoreArchived(true, storeID: r.market, householdID: r.f.householdID)
        let (own, household) = try outstanding(r)
        XCTAssertEqual(own, [r.f.needID, r.oneTimeID])
        XCTAssertEqual(household, [r.f.needID, r.oneTimeID])
    }

    func testRevertedPurchaseRuleChangesKeepReopenedNeedsOutstanding() throws {
        let r = try makePurchasedRules()
        let f = r.f
        let purchased: Set<UUID> = [f.needID, r.oneTimeID]
        func rules(_ stores: Set<UUID>) throws {
            try f.service.saveCatalogItem(itemID: f.itemID, householdID: f.householdID, values: CatalogItemValues(
                name: "Milk", notes: "", categoryID: r.dairy, anyStore: false, storeIDs: stores))
        }
        try rules([r.market, r.corner])
        try rules([r.market])
        var (own, household) = try outstanding(r)
        XCTAssertTrue(own.contains(f.needID), "Removing the added store again does not revive the old receipt")
        XCTAssertTrue(household.contains(f.needID))
        try r.f.service.setStoreArchived(true, storeID: r.market, householdID: f.householdID)
        try r.f.service.setStoreArchived(false, storeID: r.market, householdID: f.householdID)
        (own, household) = try outstanding(r)
        XCTAssertEqual(own, purchased, "Restoring an archived store does not revive old receipts")
        XCTAssertEqual(household, purchased)
    }

    func testRuleEvidenceCapturedBeforeUpgradeIgnoresRevisionCountersOnly() {
        let item = UUID().uuidString, store = UUID().uuidString, other = UUID().uuidString
        let captured = "remembered|\(item)|3|false|\(store):false:2"
        XCTAssertTrue(PersonalCartSnapshotBuilder.rulesMatch(captured: captured,
            current: "remembered|\(item)|9|false|\(store):false:7"))
        XCTAssertFalse(PersonalCartSnapshotBuilder.rulesMatch(captured: captured,
            current: "remembered|\(item)|3|false|\(store):true:2"), "Archived store")
        XCTAssertFalse(PersonalCartSnapshotBuilder.rulesMatch(captured: captured,
            current: "remembered|\(item)|3|true|\(store):false:2"), "Any store")
        XCTAssertFalse(PersonalCartSnapshotBuilder.rulesMatch(captured: captured,
            current: "remembered|\(item)|3|false|\(other):false:2,\(store):false:2"), "Store membership")
        XCTAssertFalse(PersonalCartSnapshotBuilder.rulesMatch(captured: captured,
            current: "remembered|\(other)|3|false|\(store):false:2"), "Item identity")
        XCTAssertTrue(PersonalCartSnapshotBuilder.rulesMatch(captured: "retained", current: "retained"))
        XCTAssertFalse(PersonalCartSnapshotBuilder.rulesMatch(captured: "retained", current: captured))
    }

    // MARK: Outbox isolation (SHOPPING-297)

    private struct OutboxScenario {
        let fixture: Fixture
        let corruptCheckoutID: UUID
        let validCheckoutID: UUID
        let restoreID: UUID
        let validReceiptID: UUID
    }

    /// Two checkouts and one restore are left pending while home writes are
    /// denied. The checkout that sorts first then meets a conflicting shared
    /// receipt, so publishing it fails with corruptRecord on every retry.
    private func makeOutboxWithCorruptIntent() throws -> OutboxScenario {
        let policy = SharedWritePolicy()
        let f = try makeFixture(permissionPolicy: policy)
        let bananasItem = try f.service.createItem(name: "Bananas", householdID: f.householdID)
        let bananasNeed = try f.service.addRememberedNeed(itemID: bananasItem, listID: f.listID,
            householdID: f.householdID, quantity: nil)
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        try f.cart.cart(needID: bananasNeed, householdID: f.householdID, listID: f.listID)
        let entries = try f.cart.entries(householdID: f.householdID, listID: f.listID)
        let milk = try XCTUnwrap(entries.first { $0.needID == f.needID })
        let bananas = try XCTUnwrap(entries.first { $0.needID == bananasNeed })
        let corruptID = try XCTUnwrap(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let validID = try XCTUnwrap(UUID(uuidString: "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF"))
        policy.denied = true
        let milkToken = try f.cart.prepareCheckout(tokens: [milk.token])
        XCTAssertTrue(try f.cart.checkout(milkToken, operationID: corruptID).pendingPublication)
        let bananasToken = try f.cart.prepareCheckout(tokens: [bananas.token])
        XCTAssertTrue(try f.cart.checkout(bananasToken, operationID: validID).pendingPublication)
        let restore = try f.cart.restore(checkoutID: validID)
        XCTAssertTrue(restore.pendingPublication)
        policy.denied = false

        let receiptID = PersonalCartCoding.stableID("purchase", corruptID.uuidString, f.needID.uuidString)
        let conflicting = HouseholdPurchaseEvent(id: receiptID, checkoutID: corruptID, shopperID: UUID(),
            householdID: f.householdID, listID: f.listID, capture: try XCTUnwrap(milkToken.captures.first))
        let context = fixtureLifetime.own(f.persistence.simulationContext())
        try context.performAndWait {
            let record = HouseholdCartRecord(context: context)
            record.id = receiptID
            record.kind = "purchase"
            record.household = try XCTUnwrap(context.fetch(Household.fetchRequest()).first)
            record.payload = try PersonalCartCoding.encode(conflicting)
            try context.save()
        }
        return OutboxScenario(fixture: f, corruptCheckoutID: corruptID, validCheckoutID: validID,
            restoreID: restore.operationID,
            validReceiptID: PersonalCartCoding.stableID("purchase", validID.uuidString, bananasNeed.uuidString))
    }

    private func assertValidIntentsPublished(_ scenario: OutboxScenario,
                                             file: StaticString = #filePath, line: UInt = #line) throws {
        let f = scenario.fixture
        let published = try f.cart.transact(save: false) { try $0.publishedEffects() }
        XCTAssertEqual(published.checkouts, [scenario.validCheckoutID], file: file, line: line)
        XCTAssertEqual(published.restores, [scenario.restoreID], file: file, line: line)
        let shared = try f.cart.transact(save: false) { repository in
            (try PersonalCartRepository.sharedValues(HouseholdPurchaseEvent.self, kind: "purchase",
                householdID: f.householdID, in: repository.context),
             try PersonalCartRepository.sharedValues(HouseholdRetractionEvent.self, kind: "retraction",
                householdID: f.householdID, in: repository.context))
        }
        XCTAssertEqual(shared.0[scenario.validReceiptID]?.checkoutID, scenario.validCheckoutID, file: file, line: line)
        XCTAssertEqual(shared.1[scenario.restoreID]?.receiptIDs, [scenario.validReceiptID], file: file, line: line)
    }

    func testResumePendingPublishesValidIntentsPastACorruptCheckoutAndReportsIt() throws {
        let scenario = try makeOutboxWithCorruptIntent()
        XCTAssertThrowsError(try scenario.fixture.cart.resumePending()) {
            XCTAssertEqual($0 as? PersonalCartError, .corruptRecord)
        }
        try assertValidIntentsPublished(scenario)
    }

    func testUnreadableOutboxReportsTheScanInsteadOfSucceeding() throws {
        let f = try makeFixture()
        try f.cart.transact { repository in
            // A private checkout still arriving: its payload hasn't been imported yet.
            let record = PersonalCartRecord(context: repository.context)
            repository.context.assign(record, to: try XCTUnwrap(repository.persistence.primaryStore))
            record.id = UUID(); record.kind = "checkout"; record.accountBinding = repository.session.accountBinding
        }
        XCTAssertThrowsError(try f.cart.resumePending()) {
            XCTAssertEqual($0 as? PersonalCartError, .incompleteImport)
        }
        let failures = f.cart.publishUnpublishedReceipts()
        XCTAssertEqual(failures.map(\.step), [.scan])
        XCTAssertNil(failures.first?.subjectID)
        XCTAssertEqual(failures.first?.error as? PersonalCartError, .incompleteImport)
    }

    func testDeferredPublicationPassPublishesValidIntentsPastACorruptCheckoutAndReturnsTheFailure() throws {
        let scenario = try makeOutboxWithCorruptIntent()
        let failures = scenario.fixture.cart.publishUnpublishedReceipts()
        XCTAssertEqual(failures.map(\.step), [.checkout])
        XCTAssertEqual(failures.first?.subjectID, scenario.corruptCheckoutID)
        XCTAssertEqual(failures.first?.error as? PersonalCartError, .corruptRecord)
        try assertValidIntentsPublished(scenario)
        // The failing checkout stays in the outbox and fails the same way again.
        XCTAssertEqual(scenario.fixture.cart.publishUnpublishedReceipts().map(\.subjectID), [scenario.corruptCheckoutID])
        try assertValidIntentsPublished(scenario)
    }

}
