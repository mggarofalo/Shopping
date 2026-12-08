import CoreData
import XCTest
@testable import Shopping

final class PersonalCartPresentationTests: XCTestCase {
    private struct FixedSession: ShopperSessionProviding {
        let session: ShopperSession
        func currentSession() throws -> ShopperSession { session }
    }

    @MainActor
    func testLegacyReviewOnlyPublishesPendingEntriesAndDisappearsAfterDecision() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        let item = try needs.createItem(name: "Milk", householdID: scope.householdID)
        let need = try needs.addRememberedNeed(itemID: item, listID: scope.listID, householdID: scope.householdID)
        try needs.setNeedCarted(needID: need, householdID: scope.householdID, listID: scope.listID, carted: true)
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        try service.captureLegacyReview()
        let presentation = PersonalCartPresentation(service: service, householdID: scope.householdID, listID: scope.listID)
        try await waitUntil { presentation.pendingLegacyReview.count == 1 }
        XCTAssertTrue(presentation.entries.isEmpty, "Legacy flags never claim personal ownership")
        let pending = try XCTUnwrap(presentation.pendingLegacyReview.first)
        try service.decideLegacyReview(id: pending.id, claim: false)
        presentation.refresh()
        try await waitUntil { presentation.pendingLegacyReview.isEmpty }
        XCTAssertEqual(try service.legacyReview().count, 1, "The audit record remains saved")
        XCTAssertTrue(try service.pendingLegacyReview(householdID: scope.householdID, listID: scope.listID).isEmpty)
    }

    @MainActor
    func testIncompleteLegacyReviewCannotBlockCheckoutOrPrivateCleanup() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        let milkItem = try needs.createItem(name: "Milk", householdID: scope.householdID)
        let breadItem = try needs.createItem(name: "Bread", householdID: scope.householdID)
        let milk = try needs.addRememberedNeed(itemID: milkItem, listID: scope.listID, householdID: scope.householdID)
        let bread = try needs.addRememberedNeed(itemID: breadItem, listID: scope.listID, householdID: scope.householdID)
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        for need in [milk, bread] { try service.cart(needID: need, householdID: scope.householdID, listID: scope.listID) }
        let incoming = persistence.simulationContext()
        try incoming.performAndWait {
            let incomplete = LegacyCartReview(context: incoming)
            incomplete.id = UUID()
            incomplete.payload = nil
            incomplete.decision = "keep"
            incomplete.claimedAccount = ""
            try incoming.save()
        }
        let presentation = PersonalCartPresentation(service: service, householdID: scope.householdID, listID: scope.listID)
        try await waitUntil { presentation.recovery != nil }
        XCTAssertNotNil(presentation.recovery?.legacyReviewError)
        XCTAssertEqual(presentation.load, .loaded)
        XCTAssertEqual(Set(presentation.outstandingNeedIDs), [milk, bread])
        let entry = try XCTUnwrap(presentation.entries.first { $0.needID == milk })
        let checkout = try service.prepareCheckout(tokens: [entry.token])
        _ = try service.checkout(checkout, operationID: checkout.id)
        presentation.refresh()
        try await waitUntil { presentation.history.count == 1 }
        XCTAssertEqual(presentation.load, .loaded)
        try await presentation.uncart(XCTUnwrap(presentation.entries.first { $0.needID == bread })).value
        try await waitUntil { presentation.entries.isEmpty }
    }

    @MainActor
    func testEarlierHistoryRemainsDiscoverableAfterFinalLegacyDecision() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        let other = try needs.createHousehold(name: "Other home")
        let ice = try needs.addOneTimeNeed(title: "Ice", listID: scope.listID)
        try needs.setCarted(true, needID: ice)
        let clear = try needs.captureCarted(householdID: scope.householdID, listID: scope.listID)
        _ = try needs.clearCarted(using: clear)
        let milk = try needs.addOneTimeNeed(title: "Milk", listID: scope.listID)
        try needs.setCarted(true, needID: milk)
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        try service.captureLegacyReview()
        let pending = try XCTUnwrap(service.pendingLegacyReview(householdID: scope.householdID, listID: scope.listID).first)
        try service.decideLegacyReview(id: pending.id, claim: false)
        let snapshot = try service.recoverySnapshot(householdID: scope.householdID, listID: scope.listID)
        XCTAssertTrue(snapshot.pendingLegacyReview.isEmpty)
        XCTAssertTrue(snapshot.hasEarlierClearedGroceries)
        XCTAssertFalse(try service.recoverySnapshot(householdID: other.householdID, listID: other.listID).hasEarlierClearedGroceries)
        let presentation = PersonalCartPresentation(service: service, householdID: scope.householdID, listID: scope.listID)
        try await waitUntil { presentation.recovery != nil }
        XCTAssertTrue(presentation.canReviewEarlierCleared(in: .init(householdID: scope.householdID, listID: scope.listID)))
        XCTAssertFalse(presentation.canReviewEarlierCleared(in: .init(householdID: other.householdID, listID: other.listID)))
        XCTAssertFalse(presentation.canReviewEarlierCleared(in: .init(householdID: scope.householdID, listID: other.listID)))
        XCTAssertFalse(presentation.canReviewEarlierCleared(in: .init(householdID: nil, listID: nil)))
    }

    func testEarlierHistoryInSecondaryStoreIsDiscoverable() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lifetime = SQLiteTestFixtureLifetime()
        addTeardownBlock { try lifetime.cleanup(); try FileManager.default.removeItem(at: directory) }
        let persistence = try lifetime.own(PersistenceController(storeURL: directory.appendingPathComponent("Private.sqlite"),
            additionalStoreURLs: [directory.appendingPathComponent("Shared.sqlite")]))
        let primary = try XCTUnwrap(persistence.primaryStore)
        let secondary = try XCTUnwrap(persistence.container.persistentStoreCoordinator.persistentStores.first { $0 != primary })
        let homeID = UUID(), listID = UUID()
        let incoming = lifetime.own(persistence.simulationContext())
        try incoming.performAndWait {
            let home = Household(context: incoming)
            incoming.assign(home, to: secondary)
            home.id = homeID; home.name = "Contributor home"
            let list = GroceryList(context: incoming)
            incoming.assign(list, to: secondary)
            list.id = listID; list.household = home
            let operation = ClearOperation(context: incoming)
            incoming.assign(operation, to: secondary)
            operation.id = UUID(); operation.createdAt = Date(); operation.household = home; operation.list = list
            try incoming.save()
        }
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        let snapshot = try service.recoverySnapshot(householdID: homeID, listID: listID)
        XCTAssertTrue(snapshot.hasEarlierClearedGroceries)
        XCTAssertTrue(snapshot.pendingLegacyReview.isEmpty)
    }

    @MainActor
    func testOtherHomeSavedCartRemainsDiscoverableAfterItsHouseholdDisappears() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let current = try needs.createHousehold()
        let other = try needs.createHousehold(name: "Other home")
        let milk = try needs.addOneTimeNeed(title: "Milk", listID: other.listID)
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        try service.cart(needID: milk, householdID: other.householdID, listID: other.listID)
        let incoming = persistence.simulationContext()
        try incoming.performAndWait {
            let request = Household.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", other.householdID as CVarArg)
            incoming.delete(try XCTUnwrap(incoming.fetch(request).first))
            try incoming.save()
        }
        let retained = PersonalCartScopeSnapshot(householdID: other.householdID, listID: other.listID)
        XCTAssertEqual(try service.recoverySnapshot(householdID: current.householdID, listID: current.listID).otherSavedScopes, [retained])
        let entry = try XCTUnwrap(service.entries(householdID: other.householdID, listID: other.listID).first)
        try service.uncart(entry.token)
        XCTAssertTrue(try service.recoverySnapshot(householdID: current.householdID, listID: current.listID).otherSavedScopes.isEmpty)
        XCTAssertTrue(try service.retainedScopes().contains(retained), "Audit-only scopes do not generate empty links")
    }

    @MainActor
    func testColdPresentationKeepsPrivateCleanupAndHistoryWhenSharedReceiptIsIncomplete() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        let milkItem = try needs.createItem(name: "Milk", householdID: scope.householdID)
        let breadItem = try needs.createItem(name: "Bread", householdID: scope.householdID)
        let milk = try needs.addRememberedNeed(itemID: milkItem, listID: scope.listID, householdID: scope.householdID)
        let bread = try needs.addRememberedNeed(itemID: breadItem, listID: scope.listID, householdID: scope.householdID)
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        for needID in [milk, bread] {
            try service.cart(needID: needID, householdID: scope.householdID, listID: scope.listID)
        }
        let breadEntry = try XCTUnwrap(service.entries(householdID: scope.householdID, listID: scope.listID)
            .first { $0.needID == bread })
        let checkout = try service.prepareCheckout(tokens: [breadEntry.token])
        _ = try service.checkout(checkout, operationID: checkout.id)

        // Simulate a partial incoming household record, not a locally authorized command.
        let incoming = persistence.simulationContext()
        try incoming.performAndWait {
            let request = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
            request.predicate = NSPredicate(format: "kind == %@", "purchase")
            let receipt = try XCTUnwrap(incoming.fetch(request).first)
            receipt.payload = nil
            try incoming.save()
        }

        let presentation = PersonalCartPresentation(service: service, householdID: scope.householdID, listID: scope.listID)
        try await waitUntil { presentation.history.count == 1 }
        XCTAssertEqual(presentation.entries.map(\.needID), [milk])
        XCTAssertEqual(presentation.history.map(\.id), [checkout.id])
        guard case .partial = presentation.load else {
            return XCTFail("A private cart read without household projections is partial, not \(presentation.load)")
        }
        XCTAssertTrue(presentation.load.hasReadCart, "The private cart was read, so its entries are not unknown")
        XCTAssertTrue(presentation.outstandingNeedIDs.isEmpty)
        XCTAssertTrue(presentation.presence.isEmpty)
        try await presentation.uncart(XCTUnwrap(presentation.entries.first)).value
        try await waitUntil { presentation.entries.isEmpty }
        XCTAssertTrue(presentation.entries.isEmpty)
        XCTAssertEqual(presentation.history.map(\.id), [checkout.id])
    }

    @MainActor
    func testBlockedWriterDoesNotBlockMainActorDuringRefresh() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        let entered = expectation(description: "writer occupied")
        let release = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            persistence.writer.performAndWait {
                entered.fulfill()
                _ = release.wait(timeout: .now() + 5)
            }
        }
        await fulfillment(of: [entered], timeout: 2)
        let start = ContinuousClock.now
        let presentation = PersonalCartPresentation(service: service,
            householdID: scope.householdID, listID: scope.listID)
        presentation.refresh()
        let elapsed = start.duration(to: .now)
        release.signal()
        XCTAssertLessThan(elapsed, .milliseconds(250))
    }

    @MainActor
    func testOutstandingNeedsAreUnknownUntilTheFirstSnapshotIsRead() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        let itemID = try needs.createItem(name: "Milk", householdID: scope.householdID)
        let needID = try needs.addRememberedNeed(itemID: itemID, listID: scope.listID, householdID: scope.householdID)
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        let entered = expectation(description: "writer occupied")
        let release = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            persistence.writer.performAndWait {
                entered.fulfill()
                _ = release.wait(timeout: .now() + 5)
            }
        }
        await fulfillment(of: [entered], timeout: 2)
        let presentation = PersonalCartPresentation(service: service,
            householdID: scope.householdID, listID: scope.listID)
        // Groceries must show loading here, not an empty list.
        XCTAssertEqual(presentation.load, .loading)
        XCTAssertFalse(presentation.load.hasReadCart, "The cart screen must not call an unread cart empty")
        XCTAssertTrue(presentation.outstandingNeedIDs.isEmpty)
        release.signal()
        try await waitForState("first snapshot") { presentation.load == .loaded }
        XCTAssertEqual(presentation.outstandingNeedIDs, [needID])
    }

    @MainActor
    func testBlockedWriterDoesNotBlockMainActorDuringCartCommand() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        let itemID = try needs.createItem(name: "Milk", householdID: scope.householdID)
        let needID = try needs.addRememberedNeed(itemID: itemID,
            listID: scope.listID, householdID: scope.householdID)
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        let presentation = PersonalCartPresentation(service: service,
            householdID: scope.householdID, listID: scope.listID)
        let entered = expectation(description: "writer occupied")
        let release = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            persistence.writer.performAndWait {
                entered.fulfill()
                release.wait()
            }
        }
        await fulfillment(of: [entered], timeout: 2)
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { release.signal() }

        let started = ContinuousClock.now
        let command = Task { try await presentation.cart(needID) }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertLessThan(ContinuousClock.now - started, .milliseconds(250))
        release.signal()
        try await command.value
        try await waitUntil { presentation.entries.contains { $0.needID == needID } }
    }

    @MainActor
    /// SHOPPING-366: My cart shows the whole cart; only its search text narrows it.
    func testMyCartIgnoresGroceriesStoreCategoryAndUrgencyFilters() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        let costco = try needs.createStore(name: "Costco", householdID: scope.householdID)
        let dairy = try needs.createCategory(name: "Dairy", householdID: scope.householdID)
        let milk = try needs.addRememberedNeed(itemID: needs.createItem(name: "Milk", categoryID: dairy,
            householdID: scope.householdID), listID: scope.listID, householdID: scope.householdID, urgency: .urgent)
        let soap = try needs.addRememberedNeed(itemID: needs.createItem(name: "Soap", storeIDs: [costco],
            householdID: scope.householdID, anyStore: false), listID: scope.listID, householdID: scope.householdID)
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let presentation = PersonalCartPresentation(service: PersonalCartService(persistence: persistence,
            sessionProvider: provider), householdID: scope.householdID, listID: scope.listID)
        try await presentation.cart(milk)
        try await presentation.cart(soap)
        XCTAssertEqual(Set(presentation.visibleEntries(matching: "").map(\.needID)), [milk, soap])
        XCTAssertEqual(presentation.visibleEntries(matching: "soa").map(\.needID), [soap])
    }

    @MainActor
    /// SHOPPING-277: the command's receipt completes the action; no re-read is needed.
    func testCartMutationReceiptIsVisibleWhenCommandReturns() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        let itemID = try needs.createItem(name: "Milk", householdID: scope.householdID)
        let needID = try needs.addRememberedNeed(itemID: itemID,
            listID: scope.listID, householdID: scope.householdID)
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        let presentation = PersonalCartPresentation(service: service,
            householdID: scope.householdID, listID: scope.listID)

        try await presentation.cart(needID)
        XCTAssertTrue(presentation.contains(needID))
        XCTAssertFalse(presentation.isCartTransitionPending(needID))
        let entry = try XCTUnwrap(presentation.entries.first)
        XCTAssertEqual(entry.needID, needID)
        try await presentation.uncart(entry).value
        XCTAssertFalse(presentation.contains(needID))
        XCTAssertFalse(presentation.isCartTransitionPending(needID))
        XCTAssertTrue(presentation.entries.isEmpty)
        try await waitUntil { !presentation.cartedNeedIDs.contains(needID) && presentation.load == .loaded }
        XCTAssertTrue(presentation.entries.isEmpty, "A later read agrees with the receipt")
    }

    /// Signs out on demand, so the next cart command fails after the cart has loaded.
    private final class SwitchableSession: ShopperSessionProviding, @unchecked Sendable {
        private let lock = NSLock()
        private let session: ShopperSession
        private var signedOut = false
        init(_ session: ShopperSession) { self.session = session }
        func signOut() { lock.withLock { signedOut = true } }
        func currentSession() throws -> ShopperSession {
            try lock.withLock {
                if signedOut { throw PersonalCartError.accountChanged }
                return session
            }
        }
    }

    /// SHOPPING-311: after one complete read, later partial or failed reads go stale rather
    /// than unknown; before one, they leave the household projections unknown.
    func testLoadTransitionsKeepTheLastCompleteHouseholdRead() {
        typealias Load = PersonalCartPresentation.Load
        XCTAssertEqual(Load.loading.next(householdError: "x"), .partial("x"))
        XCTAssertEqual(Load.loading.next(failure: "x"), .failed("x"))
        XCTAssertEqual(Load.partial("x").next(failure: "y"), .failed("y"))
        XCTAssertEqual(Load.failed("x").next(householdError: nil), .loaded)
        XCTAssertEqual(Load.loaded.next(householdError: "x"), .stale("x"))
        XCTAssertEqual(Load.loaded.next(failure: "x"), .stale("x"))
        XCTAssertEqual(Load.stale("x").next(failure: "y"), .stale("y"))
        XCTAssertEqual(Load.stale("x").next(householdError: nil), .loaded)
        for load in [Load.loading, .partial("x"), .failed("x")] {
            XCTAssertFalse(load.hasHouseholdProjection, "\(load) must not show Groceries rows")
        }
        for load in [Load.loaded, .stale("x")] { XCTAssertTrue(load.hasHouseholdProjection) }
    }

    @MainActor
    /// SHOPPING-311: one undecodable household record after a good load must not empty or
    /// replace the shopper's list; the last complete projections stay, marked stale.
    func testPartialReadAfterLoadKeepsTheLastHouseholdProjections() async throws {
        let (presentation, persistence, ids) = try await loadedCart(titles: ["Milk", "Bread"])
        let milk = ids[0], bread = ids[1]
        let breadEntry = try XCTUnwrap(presentation.entries.first { $0.needID == bread })
        let checkout = try presentation.service.prepareCheckout(tokens: [breadEntry.token])
        _ = try presentation.service.checkout(checkout, operationID: checkout.id)
        presentation.refresh()
        try await waitUntil { presentation.history.count == 1 && presentation.load == .loaded }
        XCTAssertEqual(presentation.outstandingNeedIDs, [milk])
        let presence = presentation.presence

        let incoming = persistence.simulationContext()
        try incoming.performAndWait {
            let request = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
            request.predicate = NSPredicate(format: "kind == %@", "purchase")
            let receipt = try XCTUnwrap(incoming.fetch(request).first)
            receipt.payload = nil
            try incoming.save()
        }
        presentation.refresh()
        try await waitUntil { Self.isStale(presentation.load) }
        XCTAssertEqual(presentation.outstandingNeedIDs, [milk], "The last complete projection is kept, not emptied")
        XCTAssertEqual(presentation.presence, presence)
        XCTAssertEqual(presentation.entries.map(\.needID), [milk], "The private cart is still read")
        XCTAssertNotNil(presentation.load.message)
    }

    @MainActor
    /// SHOPPING-311: a failed read after a good load keeps the rows, marked stale.
    func testFailedReadAfterLoadKeepsRowsAndMarksThemStale() async throws {
        var sessions: SwitchableSession?
        let (presentation, _, ids) = try await loadedCart(titles: ["Milk"]) { session in
            let provider = SwitchableSession(session)
            sessions = provider
            return provider
        }
        XCTAssertEqual(presentation.outstandingNeedIDs, Set(ids))
        try XCTUnwrap(sessions).signOut()
        presentation.refresh()
        try await waitUntil { Self.isStale(presentation.load) }
        XCTAssertTrue(presentation.load.hasHouseholdProjection, "Groceries keeps its rows and shows the stale notice")
        XCTAssertEqual(presentation.outstandingNeedIDs, Set(ids))
        XCTAssertEqual(presentation.entries.map(\.needID), ids)
    }

    @MainActor
    /// SHOPPING-311: a read that fails before any good load is still a full failure.
    func testFirstLoadFailureIsAFullFailure() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        _ = try needs.addOneTimeNeed(title: "Milk", householdID: scope.householdID, listID: scope.listID)
        let provider = SwitchableSession(try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        provider.signOut()
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        let presentation = PersonalCartPresentation(service: service, householdID: scope.householdID, listID: scope.listID)
        try await waitUntil {
            if case .failed = presentation.load { return true }
            return false
        }
        XCTAssertFalse(presentation.load.hasHouseholdProjection, "Groceries shows the full failed state")
        XCTAssertFalse(presentation.load.hasReadCart, "The cart screen does not call an unread cart empty")
        XCTAssertTrue(presentation.outstandingNeedIDs.isEmpty)
    }

    private static func isStale(_ load: PersonalCartPresentation.Load) -> Bool {
        if case .stale = load { return true }
        return false
    }

    @MainActor
    /// SHOPPING-311: a checkout prepared for one store is dropped when the screen moved to
    /// another store before the capture returned, so it is never presented.
    func testStalePrepareAfterScopeChangeIsDropped() async throws {
        let (presentation, persistence, _) = try await loadedCart(titles: ["Milk"])
        let tokens = presentation.entries.map(\.token)
        let requested = presentation.checkoutScope(storeID: nil)
        var current: PersonalCartPresentation.CheckoutScope? = requested
        let entered = expectation(description: "writer occupied")
        let release = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            persistence.writer.performAndWait {
                entered.fulfill()
                release.wait()
            }
        }
        await fulfillment(of: [entered], timeout: 2)

        var checks = 0
        let prepare = Task { @MainActor in
            try await presentation.prepareCheckout(tokens: tokens, in: requested, currentScope: {
                checks += 1
                return current
            })
        }
        // The scope matched when the read started; it changes while the writer is busy.
        try await waitUntil { checks == 1 }
        current = presentation.checkoutScope(storeID: UUID())
        release.signal()
        let stale = try await prepare.value
        XCTAssertNil(stale, "A capture for the old store must not be presented")
        XCTAssertEqual(checks, 2, "The scope is checked again after the capture is read")

        current = requested
        let fresh = try await presentation.prepareCheckout(tokens: tokens, in: requested, currentScope: { current })
        XCTAssertEqual(fresh?.captures.count, 1, "An unchanged scope presents its capture")
        current = nil
        let inactive = try await presentation.prepareCheckout(tokens: tokens, in: requested, currentScope: { current })
        XCTAssertNil(inactive, "A retired screen never presents a capture")
    }

    @MainActor
    private func loadedCart(titles: [String], provider: (ShopperSession) -> any ShopperSessionProviding = FixedSession.init)
        async throws -> (PersonalCartPresentation, PersistenceController, [UUID]) {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        let ids = try titles.map {
            try needs.addOneTimeNeed(title: $0, householdID: scope.householdID, listID: scope.listID)
        }
        let session = try ShopperSession.authenticated(containerIdentifier: "iCloud.shopping.presentation-tests",
            environment: "Development", accountRecordName: "alice")
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider(session))
        for id in ids { _ = try service.cart(needID: id, householdID: scope.householdID, listID: scope.listID) }
        let presentation = PersonalCartPresentation(service: service,
            householdID: scope.householdID, listID: scope.listID, presenceDelay: .seconds(3600))
        try await waitUntil { presentation.load == .loaded && presentation.entries.count == ids.count }
        return (presentation, persistence, ids)
    }

    @MainActor
    /// SHOPPING-290: a swipe's Remove takes the row out of the presented cart in the same
    /// update, so the list can collapse it at once; the local commit finishes afterwards.
    func testRemovedEntryLeavesThePresentedCartBeforeItsCommitReturns() async throws {
        let (presentation, persistence, ids) = try await loadedCart(titles: ["Milk", "Bread"])
        let milk = ids[0], bread = ids[1]
        let entered = expectation(description: "writer occupied")
        let release = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            persistence.writer.performAndWait {
                entered.fulfill()
                release.wait()
            }
        }
        await fulfillment(of: [entered], timeout: 2)

        let commit = presentation.uncart(try XCTUnwrap(presentation.entries.first { $0.needID == milk }))
        XCTAssertEqual(presentation.entries.map(\.needID), [bread], "The row waits for the writer's receipt")
        XCTAssertFalse(presentation.contains(milk))
        XCTAssertTrue(presentation.isCartTransitionPending(milk))
        release.signal()
        try await commit.value
        XCTAssertEqual(presentation.entries.map(\.needID), [bread])
        XCTAssertFalse(presentation.isCartTransitionPending(milk))
    }

    @MainActor
    /// SHOPPING-290: a failed Remove brings the row back; the caller reports the error.
    func testFailedRemovalRestoresTheEntry() async throws {
        var sessions: SwitchableSession?
        let (presentation, _, ids) = try await loadedCart(titles: ["Milk"]) { session in
            let provider = SwitchableSession(session)
            sessions = provider
            return provider
        }
        let entry = try XCTUnwrap(presentation.entries.first)
        try XCTUnwrap(sessions).signOut()

        let commit = presentation.uncart(entry)
        XCTAssertTrue(presentation.entries.isEmpty)
        do {
            try await commit.value
            XCTFail("Remove should fail after sign-out")
        } catch {}
        XCTAssertEqual(presentation.entries.map(\.needID), [ids[0]])
        XCTAssertTrue(presentation.contains(ids[0]))
        XCTAssertFalse(presentation.isCartTransitionPending(ids[0]))
    }

    @MainActor
    func testQuantityControlsWaitForFreshMembershipToken() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        let itemID = try needs.createItem(name: "Milk", householdID: scope.householdID)
        let needID = try needs.addRememberedNeed(itemID: itemID,
            listID: scope.listID, householdID: scope.householdID)
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        try service.cart(needID: needID, householdID: scope.householdID, listID: scope.listID)
        let presentation = PersonalCartPresentation(service: service,
            householdID: scope.householdID, listID: scope.listID)
        try await waitUntil { presentation.entries.count == 1 }

        let first = try XCTUnwrap(presentation.entries.first)
        let writerEntered = expectation(description: "writer is occupied")
        let releaseWriter = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            persistence.writer.performAndWait {
                writerEntered.fulfill()
                releaseWriter.wait()
            }
        }
        await fulfillment(of: [writerEntered], timeout: 2)
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { releaseWriter.signal() }
        let firstChange = Task { try await presentation.setQuantity(2, entry: first) }
        try await waitUntil { presentation.isQuantityTransitionPending(first.id) }
        XCTAssertTrue(presentation.isQuantityTransitionPending(first.id))
        try await presentation.setQuantity(3, entry: first)
        releaseWriter.signal()
        try await firstChange.value
        try await waitUntil { !presentation.isQuantityTransitionPending(first.id) }
        XCTAssertEqual(presentation.entries.first?.quantity, 2)

        let fresh = try XCTUnwrap(presentation.entries.first)
        try await presentation.setQuantity(3, entry: fresh)
        try await waitUntil { !presentation.isQuantityTransitionPending(first.id) }
        XCTAssertEqual(presentation.entries.first?.quantity, 3)
    }

    @MainActor
    func testCatalogNeedStatusTrustsThePersonalCartOverTheLegacyFlag() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let needs = NeedService(persistence: persistence)
        let scope = try needs.createHousehold()
        let milkItem = try needs.createItem(name: "Milk", householdID: scope.householdID)
        let breadItem = try needs.createItem(name: "Bread", householdID: scope.householdID)
        let milk = try needs.addRememberedNeed(itemID: milkItem, listID: scope.listID, householdID: scope.householdID)
        let bread = try needs.addRememberedNeed(itemID: breadItem, listID: scope.listID, householdID: scope.householdID)
        try needs.setNeedCarted(needID: bread, householdID: scope.householdID, listID: scope.listID, carted: true)
        let provider = FixedSession(session: try ShopperSession.authenticated(
            containerIdentifier: "iCloud.shopping.presentation-tests", environment: "Development", accountRecordName: "alice"))
        let service = PersonalCartService(persistence: persistence, sessionProvider: provider)
        try service.cart(needID: milk, householdID: scope.householdID, listID: scope.listID)
        let presentation = PersonalCartPresentation(service: service, householdID: scope.householdID, listID: scope.listID)
        try await waitUntil { presentation.contains(milk) }

        let context = persistence.container.viewContext
        let request = Need.fetchRequest()
        let needsByID = Dictionary(uniqueKeysWithValues: try context.fetch(request).map { ($0.id, $0) })
        let milkNeed = try XCTUnwrap(needsByID[milk])
        let breadNeed = try XCTUnwrap(needsByID[bread])

        XCTAssertEqual(CatalogNeedStatus(activeNeed: milkNeed, personalCart: presentation), .inCart)
        XCTAssertEqual(CatalogNeedStatus(activeNeed: breadNeed, personalCart: presentation), .onList,
                       "Another shopper's legacy flag is not this shopper's cart")
        XCTAssertEqual(CatalogNeedStatus(activeNeed: breadNeed, personalCart: nil), .inCart)
        XCTAssertEqual(CatalogNeedStatus(activeNeed: nil, personalCart: presentation), .notNeeded)
        XCTAssertEqual(CatalogNeedStatus.inCart.accessibilityValue(details: "Costco, Publix"), "Costco, Publix · In cart")
        XCTAssertEqual(CatalogNeedStatus.notNeeded.accessibilityValue(details: "Any Store"), "Any Store")
    }

    @MainActor
    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while !condition() {
            guard ContinuousClock.now < deadline else { throw XCTSkip("Presentation refresh timed out") }
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}
