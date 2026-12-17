import CoreData
import XCTest
@testable import Shopping

/// A participant home whose native verification hasn't answered, as on a cached
/// offline session. Going online models a verified session that CloudKit lets write.
final class OfflineParticipantShares: HomeNativeShareSource {
    static let share = HomeEffectShare(recordName: "share", zoneName: "zone", zoneOwnerName: "owner")
    var online = false

    func identity(for home: Household, in repository: PersonalCartRepository) throws -> HomeNativeAccessIdentity? {
        guard let list = home.groceryList else { throw PersonalCartError.unavailable }
        return HomeNativeAccessIdentity(scope: repository.homeEffectScope(householdID: home.id, listID: list.id),
            storeIdentifier: "participant-store", rootURI: home.objectID.uriRepresentation().absoluteString, share: Self.share)
    }

    func requiresVerification(_ home: Household, in repository: PersonalCartRepository) -> Bool { true }

    func mayPublish(_ home: Household, in repository: PersonalCartRepository) -> Bool { online }
}

/// SHOPPING-273: a participant's own checkout leaves the shopper's own groceries at
/// once, while the household rule still waits for verified publication.
final class ParticipantOwnCheckoutTests: XCTestCase {
    private struct Provider: ShopperSessionProviding {
        let session: ShopperSession
        func currentSession() throws -> ShopperSession { session }
    }
    private struct Fixture {
        let persistence: PersistenceController
        let shares: OfflineParticipantShares
        let service: NeedService
        let cart: PersonalCartService
        let session: ShopperSession
        let homeID: UUID
        let listID: UUID
        let needID: UUID
        let url: URL
    }

    private func close(_ persistence: PersistenceController) throws {
        persistence.writer.performAndWait { persistence.writer.reset() }
        persistence.container.viewContext.performAndWait { persistence.container.viewContext.reset() }
        for store in persistence.container.persistentStoreCoordinator.persistentStores {
            try persistence.container.persistentStoreCoordinator.remove(store)
        }
    }

    private func open(_ url: URL, session: ShopperSession) throws -> (PersistenceController, OfflineParticipantShares, PersonalCartService) {
        let persistence = try PersistenceController(storeURL: url)
        let shares = OfflineParticipantShares()
        persistence.homeNativeShares = shares
        let cart = PersonalCartService(persistence: persistence, sessionProvider: Provider(session: session))
        return (persistence, shares, cart)
    }

    /// Milk is in the participant's cart, and nothing has been verified natively.
    private func fixture(remembered: Bool = false) throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Participant.sqlite")
        let session = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.participant",
            environment: "Development", accountRecordName: "participant")
        let (persistence, shares, cart) = try open(url, session: session)
        addTeardownBlock { try self.close(persistence) }
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold(name: "Shared home")
        let need = remembered
            ? try service.addRememberedNeed(itemID: service.createItem(name: "Milk", householdID: home.householdID),
                                            listID: home.listID, quantity: 2)
            : try service.addOneTimeNeed(title: "Milk", quantity: 2, householdID: home.householdID, listID: home.listID)
        try cart.cart(needID: need, householdID: home.householdID, listID: home.listID)
        return Fixture(persistence: persistence, shares: shares, service: service, cart: cart, session: session,
            homeID: home.householdID, listID: home.listID, needID: need, url: url)
    }

    private func checkout(_ f: Fixture) throws -> PersonalCheckoutOutcome {
        try f.cart.checkout(f.cart.prepareCheckout(tokens: f.cart.entries(householdID: f.homeID, listID: f.listID).map(\.token)))
    }

    private func verify(_ persistence: PersistenceController, _ shares: OfflineParticipantShares, cart: PersonalCartService,
                        homeID: UUID, listID: UUID) throws {
        shares.online = true
        let identity = try cart.transact(save: false) { repository in
            try XCTUnwrap(repository.nativeAccessIdentity(for: repository.household(homeID)))
        }
        XCTAssertTrue(persistence.homeNativeAccess.finish(persistence.homeNativeAccess.begin(identity), access: .writable))
        try cart.resumePending()
    }

    private func purchases(_ cart: PersonalCartService) throws -> Int {
        try cart.transact(save: false) { repository in
            let request = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
            request.predicate = NSPredicate(format: "kind == %@", "purchase")
            return try repository.context.count(for: request)
        }
    }

    private func householdFulfilled(_ cart: PersonalCartService, homeID: UUID) throws -> Set<UUID> {
        try cart.transact(save: false) { repository in
            try PersonalDemandProjection.fulfilledNeedIDs(householdID: homeID, persistence: cart.persistence,
                in: repository.context, session: repository.session)
        }
    }

    private func groceries(_ f: Fixture) throws -> [UUID] {
        try f.service.groceryNeedProjection(householdID: f.homeID, listID: f.listID, filter: GroceryNeedFilter()).matchingNeedIDs
    }

    /// SHOPPING-372: category fill uses the add paths' rule, so a bought item is offered again.
    func testCategoryFillOffersAnItemAgainAfterItsCheckout() throws {
        let f = try fixture()
        let dairy = try f.service.createCategory(name: "Dairy", householdID: f.homeID)
        let butter = try f.service.createItem(name: "Butter", categoryID: dairy, householdID: f.homeID)
        let butterNeed = try f.service.addRememberedNeed(itemID: butter, listID: f.listID)
        try f.cart.cart(needID: butterNeed, householdID: f.homeID, listID: f.listID)
        _ = try checkout(f)

        let context = f.persistence.container.viewContext
        context.reset()
        let selection = PersistenceSelection(householdID: f.homeID, listID: f.listID)
        let outstanding = try f.cart.outstandingNeedIDs(householdID: f.homeID, listID: f.listID)
        XCTAssertFalse(outstanding.contains(butterNeed))
        let candidates = try CategoryFillCandidateLoader().load(
            from: context, selection: selection, categoryID: dairy,
            purchaseFilter: PurchaseFilter(), outstandingNeedIDs: outstanding
        ).candidates
        XCTAssertEqual(candidates.map(\.itemID), [butter], "The checked-out Butter is suggested again")
    }

    func testOfflineCheckoutLeavesOwnGroceriesAcrossRelaunchThenPublishesOnce() throws {
        let f = try fixture()
        XCTAssertEqual(try groceries(f), [f.needID])
        let result = try checkout(f)
        XCTAssertTrue(result.pendingPublication)
        XCTAssertEqual(try purchases(f.cart), 0)
        XCTAssertTrue(try f.cart.entries(householdID: f.homeID, listID: f.listID).isEmpty)
        XCTAssertFalse(try f.cart.outstandingNeedIDs(householdID: f.homeID, listID: f.listID).contains(f.needID))
        XCTAssertEqual(try groceries(f), [])
        XCTAssertFalse(try householdFulfilled(f.cart, homeID: f.homeID).contains(f.needID),
            "The household rule still waits for verified publication")

        try close(f.persistence)
        let (persistence, shares, cart) = try open(f.url, session: f.session)
        addTeardownBlock { try self.close(persistence) }
        XCTAssertFalse(try cart.outstandingNeedIDs(householdID: f.homeID, listID: f.listID).contains(f.needID))
        XCTAssertEqual(try NeedService(persistence: persistence).groceryNeedProjection(householdID: f.homeID,
            listID: f.listID, filter: GroceryNeedFilter()).matchingNeedIDs, [])
        try cart.resumePending()
        XCTAssertEqual(try purchases(cart), 0, "Unverified sessions never publish")
        XCTAssertTrue(try XCTUnwrap(cart.history(householdID: f.homeID, listID: f.listID).first).pendingPublication)

        try verify(persistence, shares, cart: cart, homeID: f.homeID, listID: f.listID)
        try cart.resumePending()
        XCTAssertEqual(try purchases(cart), 1)
        XCTAssertTrue(try householdFulfilled(cart, homeID: f.homeID).contains(f.needID))
        XCTAssertFalse(try cart.outstandingNeedIDs(householdID: f.homeID, listID: f.listID).contains(f.needID))
        XCTAssertEqual(try cart.history(householdID: f.homeID, listID: f.listID).map(\.pendingPublication), [false])
    }

    func testRevocationBeforeVerificationReturnsTheNeedAndKeepsThePrivatePurchase() throws {
        let f = try fixture()
        let result = try checkout(f)
        XCTAssertEqual(try groceries(f), [])
        try f.cart.blockHomeEffects(householdID: f.homeID, listID: f.listID, share: OfflineParticipantShares.share,
            reason: .revoked, operationID: UUID())
        XCTAssertTrue(try f.cart.outstandingNeedIDs(householdID: f.homeID, listID: f.listID).contains(f.needID),
            "The household never learned of the purchase, so the need is outstanding again")
        XCTAssertEqual(try groceries(f), [f.needID])
        let history = try XCTUnwrap(f.cart.history(householdID: f.homeID, listID: f.listID).first)
        XCTAssertEqual(history.id, result.operationID)
        XCTAssertEqual(history.entries.map(\.needID), [f.needID])
        XCTAssertTrue(history.pendingPublication, "The purchase record is retained, unpublished")

        try verify(f.persistence, f.shares, cart: f.cart, homeID: f.homeID, listID: f.listID)
        try f.cart.grantHomeEffects(householdID: f.homeID, listID: f.listID, share: OfflineParticipantShares.share,
            observedBlockIDs: f.cart.homeEffectBoundary(householdID: f.homeID, listID: f.listID), operationID: UUID())
        try f.cart.resumePending()
        XCTAssertEqual(try purchases(f.cart), 0, "A later rejoin never authorizes the earlier checkout")
        XCTAssertEqual(try groceries(f), [f.needID])
        XCTAssertEqual(try XCTUnwrap(f.cart.history(householdID: f.homeID, listID: f.listID).first).publication,
            .notSent(.lostAccess), "SHOPPING-365: My purchases says it will not be sent")
        XCTAssertEqual(PersonalPurchaseHistoryView.publicationStatus(.notSent(.lostAccess)),
            "Not sent: you lost access to this Home after this purchase. Your purchase is kept on this device.",
            "A removed shopper is not told they left (SHOPPING-484)")
    }

    func testLeaveAfterPurchaseSaysTheShopperLeft() throws {
        let f = try fixture()
        _ = try checkout(f)
        try f.cart.blockHomeEffects(householdID: f.homeID, listID: f.listID, share: OfflineParticipantShares.share,
            reason: .left, operationID: UUID())
        let publication = try XCTUnwrap(f.cart.history(householdID: f.homeID, listID: f.listID).first).publication
        XCTAssertEqual(publication, .notSent(.leftHome))
        XCTAssertEqual(PersonalPurchaseHistoryView.publicationStatus(publication),
            "Not sent: you left this Home after this purchase. Your purchase is kept on this device.")
    }

    /// SHOPPING-494: a checkout saved with no grant after a loss never publishes, so
    /// My purchases says so instead of awaiting processing, even after a rejoin.
    func testCheckoutSavedWithoutAccessIsNotSentEvenAfterRejoin() throws {
        let f = try fixture()
        try f.cart.blockHomeEffects(householdID: f.homeID, listID: f.listID, share: OfflineParticipantShares.share,
            reason: .revoked, operationID: UUID())
        _ = try checkout(f)
        try verify(f.persistence, f.shares, cart: f.cart, homeID: f.homeID, listID: f.listID)
        try f.cart.grantHomeEffects(householdID: f.homeID, listID: f.listID, share: OfflineParticipantShares.share,
            observedBlockIDs: f.cart.homeEffectBoundary(householdID: f.homeID, listID: f.listID), operationID: UUID())
        try f.cart.resumePending()
        XCTAssertEqual(try purchases(f.cart), 0, "A later rejoin never authorizes the earlier checkout")
        let publication = try XCTUnwrap(f.cart.history(householdID: f.homeID, listID: f.listID).first).publication
        XCTAssertEqual(publication, .notSent(.savedWithoutAccess))
        XCTAssertEqual(PersonalPurchaseHistoryView.publicationStatus(publication),
            "Not sent: this purchase was saved while you had no access to this Home. Your purchase is kept on this device.")
    }

    func testOnlyTheUndoIsReportedUnsentWhenThePurchaseWasPublished() throws {
        let f = try fixture()
        let purchase = try checkout(f)
        try verify(f.persistence, f.shares, cart: f.cart, homeID: f.homeID, listID: f.listID)
        XCTAssertEqual(try purchases(f.cart), 1)
        f.shares.online = false
        _ = try f.cart.restore(checkoutID: purchase.operationID)
        try f.cart.blockHomeEffects(householdID: f.homeID, listID: f.listID, share: OfflineParticipantShares.share,
            reason: .revoked, operationID: UUID())
        let publication = try XCTUnwrap(f.cart.history(householdID: f.homeID, listID: f.listID).first).publication
        XCTAssertEqual(publication, .notSent(.lostAccess, undoOnly: true))
        XCTAssertEqual(PersonalPurchaseHistoryView.publicationStatus(publication),
            "Undo not sent: you lost access to this Home after this undo. Your undo is kept on this device.")
    }

    func testReadOnlyBeforeVerificationReturnsTheNeedUntilWritableThenPublishesOnce() throws {
        let f = try fixture()
        _ = try checkout(f)
        try f.cart.recordReadOnlyHome(householdID: f.homeID, listID: f.listID, share: OfflineParticipantShares.share,
            operationID: UUID())
        XCTAssertEqual(try groceries(f), [f.needID])
        XCTAssertEqual(try XCTUnwrap(f.cart.history(householdID: f.homeID, listID: f.listID).first).publication, .held,
            "A read-only home can become writable again, so the checkout still awaits processing")
        try f.cart.recordWritableHome(householdID: f.homeID, listID: f.listID, share: OfflineParticipantShares.share,
            observedRestrictionIDs: f.cart.homePermissionBoundary(householdID: f.homeID, listID: f.listID), operationID: UUID())
        XCTAssertEqual(try groceries(f), [])
        try verify(f.persistence, f.shares, cart: f.cart, homeID: f.homeID, listID: f.listID)
        try f.cart.resumePending()
        XCTAssertEqual(try purchases(f.cart), 1)
        XCTAssertEqual(try groceries(f), [])
        XCTAssertTrue(try householdFulfilled(f.cart, homeID: f.homeID).contains(f.needID))
    }

    private func presence(_ f: Fixture) throws -> [HouseholdPresenceEvent] {
        try f.cart.transact(save: false) { repository in
            Array(try PersonalCartRepository.sharedValues(HouseholdPresenceEvent.self, kind: "presence",
                householdID: f.homeID, in: repository.context).values)
        }
    }

    /// SHOPPING-457: a removal made while the home is read-only is held, counts as settled and
    /// leaves the dirty set; only the next resumePending() after access returns publishes it.
    func testRemovalWhileReadOnlyRepublishesPresenceOnceWritableAgain() throws {
        let f = try fixture()
        try verify(f.persistence, f.shares, cart: f.cart, homeID: f.homeID, listID: f.listID)
        XCTAssertEqual(try presence(f).map(\.removed), [false])
        try f.cart.recordReadOnlyHome(householdID: f.homeID, listID: f.listID, share: OfflineParticipantShares.share,
            operationID: UUID())
        let entry = try XCTUnwrap(f.cart.entries(householdID: f.homeID, listID: f.listID).first)
        XCTAssertEqual(f.cart.republishPresence(each: [f.needID]), [f.needID],
            "Held presence counts as settled, so the coalescer drops it")
        try f.cart.uncart(entry.token, presencePolicy: .deferred)
        XCTAssertEqual(f.cart.republishPresence(each: [f.needID]), [f.needID])
        XCTAssertFalse(try presence(f).contains(where: \.removed), "The removal is held while read-only")

        try f.cart.recordWritableHome(householdID: f.homeID, listID: f.listID, share: OfflineParticipantShares.share,
            observedRestrictionIDs: f.cart.homePermissionBoundary(householdID: f.homeID, listID: f.listID), operationID: UUID())
        XCTAssertFalse(try presence(f).contains(where: \.removed), "Nothing republishes it until resumePending()")
        try f.cart.resumePending()
        XCTAssertTrue(try presence(f).contains { $0.removed && $0.needID == f.needID },
            "Access returned, so resumePending() publishes the held removal")
    }

    func testReAddAfterOfflineCheckoutRenewsTheSameNeedAndNeverDuplicates() throws {
        let f = try fixture(remembered: true)
        _ = try checkout(f)
        XCTAssertEqual(try groceries(f), [])
        let catalogItemID = try f.cart.transact(save: false) { repository in
            try XCTUnwrap(repository.need(f.needID, householdID: f.homeID, listID: f.listID)?.item?.id)
        }
        // Dedupe follows the household rule, so the re-add renews the same
        // occurrence, and its new demand evidence returns it to groceries.
        XCTAssertEqual(try f.service.addRememberedNeed(itemID: catalogItemID, listID: f.listID), f.needID)
        XCTAssertEqual(try groceries(f), [f.needID])
        try verify(f.persistence, f.shares, cart: f.cart, homeID: f.homeID, listID: f.listID)
        XCTAssertEqual(try purchases(f.cart), 1)
        XCTAssertFalse(try householdFulfilled(f.cart, homeID: f.homeID).contains(f.needID),
            "The receipt predates the re-add, so it doesn't fulfill the renewed need")
        XCTAssertEqual(try groceries(f), [f.needID])
    }

    private func catalogItemID(_ f: Fixture) throws -> UUID {
        try f.cart.transact(save: false) { repository in
            try XCTUnwrap(repository.need(f.needID, householdID: f.homeID, listID: f.listID)?.item?.id)
        }
    }

    /// SHOPPING-356: Siri, Catalog and Add to Groceries add through the catalog add.
    /// A grocery hidden only by the shopper's own held checkout is renewed, not reported
    /// as already on the list.
    func testCatalogAddAfterHeldCheckoutRenewsTheHiddenGrocery() throws {
        let f = try fixture(remembered: true)
        _ = try checkout(f)
        XCTAssertEqual(try groceries(f), [])
        let itemID = try catalogItemID(f)
        let preview = try f.service.captureCatalogAdd(itemIDs: [itemID], householdID: f.homeID,
            listID: f.listID, selectedStoreID: nil)
        XCTAssertEqual(preview.addCount, 1)
        XCTAssertEqual(preview.existingCount, 0, "Not 'Already on the grocery list'")
        let result = try f.service.applyCatalogAdd(preview.token, renewCarted: false)
        XCTAssertEqual(result.addedNeedIDs, [f.needID], "The same grocery is renewed")
        XCTAssertEqual(result.changedCount, 0)
        XCTAssertEqual(try groceries(f), [f.needID])
        XCTAssertEqual(try f.service.groceryActionNeeds(ids: [f.needID], householdID: f.homeID,
            listID: f.listID).map(\.id), [f.needID], "The voice add can return it")

        let again = try f.service.captureCatalogAdd(itemIDs: [itemID], householdID: f.homeID,
            listID: f.listID, selectedStoreID: nil)
        XCTAssertEqual(again.existingCount, 1, "A visible grocery is already on the list")
        try verify(f.persistence, f.shares, cart: f.cart, homeID: f.homeID, listID: f.listID)
        XCTAssertEqual(try purchases(f.cart), 1)
        XCTAssertFalse(try householdFulfilled(f.cart, homeID: f.homeID).contains(f.needID))
        XCTAssertEqual(try groceries(f), [f.needID])
    }

    func testSuggestionAfterHeldCheckoutRenewsTheHiddenGrocery() throws {
        let f = try fixture(remembered: true)
        _ = try checkout(f)
        let itemID = try catalogItemID(f)
        let revision = try f.cart.transact(save: false) { repository in
            try XCTUnwrap(repository.need(f.needID, householdID: f.homeID, listID: f.listID)?.item?.revision)
        }
        let result = try f.service.applyCatalogSuggestion(
            itemID: itemID, itemRevision: revision, expectedNeedID: nil, expectedNeedRevision: nil,
            listID: f.listID, householdID: f.homeID, purchaseFilter: PurchaseFilter(), categoryID: nil,
            textFilter: "", urgentOnly: false, renewCarted: false)
        XCTAssertEqual(result, .added(f.needID))
        XCTAssertEqual(try groceries(f), [f.needID])
    }
}
