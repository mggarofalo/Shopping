import CoreData
import Foundation
import os
@testable import Shopping

/// A participant home with personal carts on and a purchase history grown through
/// the real commands, for tests that gate how reads scale with that history.
///
/// Each trip adds `itemsPerTrip` catalog items (re-adding ones bought two trips
/// earlier), edits every third grocery twice, carts and checks out all but one,
/// and lets a second shopper buy that one. Around the trips it also leaves:
/// - standing groceries that are never bought, some with a stale receipt from the
///   second shopper and one with a retracted receipt;
/// - the last trip's checkout restored, so its groceries are back in the cart;
/// - one checkout made offline, whose household receipt is still held.
///
/// Cart presence is deferred and never published, and receipts are published by one
/// outbox pass per trip, so building costs little more than the commands themselves.
/// The home starts verified and ends offline; `setOnline(true)` models the verified
/// session without publishing the held checkout.
final class PurchaseHistoryFixture {
    struct Options {
        var restoresLastTrip = true
        var holdsOfflineCheckout = true
        var addsSecondShopperReceipts = true
    }

    /// How many records the build left, by kind.
    struct RecordCounts: Equatable, CustomStringConvertible {
        var needs = 0
        var household: [String: Int] = [:]
        var personal: [String: Int] = [:]

        var description: String {
            func list(_ counts: [String: Int]) -> String {
                counts.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
            }
            return "needs=\(needs) household[\(list(household))] personal[\(list(personal))]"
        }
    }

    private struct Provider: ShopperSessionProviding {
        let session: ShopperSession
        func currentSession() throws -> ShopperSession { session }
    }

    /// SplitMix64: the same seed gives the same history shape on every toolchain.
    struct Generator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    enum BuildError: Error { case unexpected(String) }

    let trips: Int
    let itemsPerTrip: Int
    let directory: URL
    let persistence: PersistenceController
    let shares: OfflineParticipantShares
    let service: NeedService
    let cart: PersonalCartService
    let session: ShopperSession
    let householdID: UUID
    let listID: UUID
    /// Every catalog item: the trip pool first, then the standing items.
    private(set) var itemIDs: [UUID] = []
    /// Catalog items the trips buy and re-add, in catalog order.
    private(set) var tripItemIDs: [UUID] = []
    /// Groceries added once and never bought by this shopper.
    private(set) var standingNeedIDs: [UUID] = []
    /// This shopper's checkouts in trip order, without the held one.
    private(set) var checkoutIDs: [UUID] = []
    /// The checkout saved offline, if the options asked for one.
    private(set) var heldCheckoutID: UUID?
    private(set) var buildSeconds: TimeInterval = 0

    /// Purchases the trips attempted: the nominal history size tests scale by.
    var purchases: Int { trips * itemsPerTrip }

    private let secondShopper: ShopperSession

    /// A verified home with no catalog and no history, for a test that grows its own.
    init() throws {
        trips = 0
        itemsPerTrip = 0
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("purchase-history-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        persistence = try PersistenceController(storeURL: directory.appendingPathComponent("History.sqlite"))
        shares = OfflineParticipantShares()
        persistence.homeNativeShares = shares
        session = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.purchase-history",
            environment: "Development", accountRecordName: "shopper")
        secondShopper = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.purchase-history",
            environment: "Development", accountRecordName: "second-shopper")
        cart = PersonalCartService(persistence: persistence, sessionProvider: Provider(session: session))
        service = NeedService(persistence: persistence)
        let home = try service.createHousehold(name: "History home")
        householdID = home.householdID
        listID = home.listID
        try setOnline(true)
    }

    private init(trips: Int, itemsPerTrip: Int, home: PurchaseHistoryFixture) {
        self.trips = trips
        self.itemsPerTrip = itemsPerTrip
        directory = home.directory
        persistence = home.persistence
        shares = home.shares
        session = home.session
        secondShopper = home.secondShopper
        cart = home.cart
        service = home.service
        householdID = home.householdID
        listID = home.listID
    }

    convenience init(trips: Int, itemsPerTrip: Int, seed: UInt64, options: Options = Options()) throws {
        precondition(trips >= 2 && itemsPerTrip >= 3, "The history needs a re-add and every kind of grocery")
        self.init(trips: trips, itemsPerTrip: itemsPerTrip, home: try PurchaseHistoryFixture())
        let started = ProcessInfo.processInfo.systemUptime
        var generator = Generator(state: seed)
        try seedCatalog(using: &generator)
        try addStandingGroceries(retractingOne: options.addsSecondShopperReceipts)
        for trip in 0..<trips {
            try runTrip(trip, options: options, using: &generator)
        }
        if options.holdsOfflineCheckout { try holdOfflineCheckout() }
        drainPublicationQueue()
        buildSeconds = ProcessInfo.processInfo.systemUptime - started
    }

    /// Removes the stores and the files. Call from the test's teardown.
    func close() throws {
        drainPublicationQueue()
        persistence.writer.performAndWait { persistence.writer.reset() }
        persistence.container.viewContext.performAndWait { persistence.container.viewContext.reset() }
        for store in persistence.container.persistentStoreCoordinator.persistentStores {
            try persistence.container.persistentStoreCoordinator.remove(store)
        }
        try FileManager.default.removeItem(at: directory)
    }

    /// Online models a verified session that CloudKit lets write; offline holds every
    /// household publication. Neither runs the outbox.
    func setOnline(_ online: Bool) throws {
        shares.online = online
        guard online else { return }
        let identity = try cart.transact(save: false) { repository in
            try repository.nativeAccessIdentity(for: repository.household(self.householdID))
        }
        guard let identity, persistence.homeNativeAccess.finish(persistence.homeNativeAccess.begin(identity), access: .writable) else {
            throw BuildError.unexpected("The home could not be verified")
        }
    }

    /// Waits until no outbox pass requested by a deferred checkout or restore is
    /// queued or running, so later work counts include none of it.
    func drainPublicationQueue() {
        let finished = OSAllocatedUnfairLock(initialState: false)
        // A request made while another is queued is dropped, so ask until one of ours
        // runs. The queue is serial: when ours runs, every earlier pass has finished.
        // Polling, not a semaphore, keeps the main thread from waiting on a utility queue.
        while !finished.withLock({ $0 }) {
            cart.checkoutPublication.request { finished.withLock { $0 = true } }
            Thread.sleep(forTimeInterval: 0.005)
        }
    }

    func recordCounts() throws -> RecordCounts {
        try cart.transact(save: false) { repository in
            var counts = RecordCounts()
            counts.needs = try repository.context.count(for: Need.fetchRequest())
            let household = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
            for record in try repository.context.fetch(household) { counts.household[record.kind, default: 0] += 1 }
            for record in try repository.privateRecords() { counts.personal[record.kind, default: 0] += 1 }
            return counts
        }
    }

    // MARK: - Building

    private func seedCatalog(using generator: inout Generator) throws {
        let stores = try (0..<3).map { try service.createStore(name: "Store \($0)", householdID: householdID) }
        let categories = try (0..<4).map { try service.createCategory(name: "Category \($0)", householdID: householdID) }
        // Two trips' worth of items, so the third trip starts re-adding bought items.
        for index in 0..<(itemsPerTrip * 3) {
            let restricted = Int.random(in: 0..<3, using: &generator) == 0
            itemIDs.append(try service.createItem(name: "Item \(index)", categoryID: categories[index % categories.count],
                storeIDs: restricted ? [stores[index % stores.count]] : [], householdID: householdID, anyStore: !restricted))
        }
        tripItemIDs = Array(itemIDs.prefix(itemsPerTrip * 2))
    }

    private func add(_ items: [UUID]) throws -> [UUID] {
        let preview = try service.captureCatalogAdd(itemIDs: Set(items), householdID: householdID, listID: listID,
                                                    selectedStoreID: nil)
        let result = try service.applyCatalogAdd(preview.token, renewCarted: false)
        let needIDs = result.addedNeedIDs + result.existingNeedIDs + result.renewedNeedIDs
        guard needIDs.count == items.count else {
            throw BuildError.unexpected("Adding \(items.count) items gave \(needIDs.count) groceries: \(result)")
        }
        return needIDs
    }

    private func addStandingGroceries(retractingOne: Bool) throws {
        standingNeedIDs = try add(Array(itemIDs.suffix(itemsPerTrip)))
        guard retractingOne else { return }
        let receiptID = try importSecondShopperReceipt(needID: standingNeedIDs[0], stale: false)
        let retractionID = UUID()
        try importHouseholdRecord(id: retractionID, kind: "retraction",
                                  value: HouseholdRetractionEvent(id: retractionID, receiptIDs: [receiptID]))
    }

    private func runTrip(_ trip: Int, options: Options, using generator: inout Generator) throws {
        let start = (trip % 2) * itemsPerTrip
        let needIDs = try add(Array(tripItemIDs[start..<(start + itemsPerTrip)])).shuffled(using: &generator)
        for (index, needID) in needIDs.enumerated() where index % 3 == 0 {
            try service.setNeedQuantity(needID: needID, householdID: householdID, listID: listID, quantity: 2)
            try service.setNeedQuantity(needID: needID, householdID: householdID, listID: listID, quantity: 3)
        }
        var carted = needIDs
        if options.addsSecondShopperReceipts {
            try importSecondShopperReceipt(needID: carted.removeLast(), stale: false)
            if trip % 2 == 1 {
                try importSecondShopperReceipt(needID: standingNeedIDs[1 + (trip / 2) % (standingNeedIDs.count - 1)], stale: true)
            }
        }
        for (index, needID) in carted.enumerated() {
            let receipt = try cart.cart(needID: needID, householdID: householdID, listID: listID, presencePolicy: .deferred)
            guard index % 3 == 1 else { continue }
            guard let token = receipt.entry?.token else { throw BuildError.unexpected("A carted grocery has no entry") }
            try cart.setQuantity(4, token: token, presencePolicy: .deferred)
        }
        let tokens = try cart.entries(householdID: householdID, listID: listID)
            .filter { carted.contains($0.needID) }.map(\.token)
        let outcome = try cart.checkout(cart.prepareCheckout(tokens: tokens), effects: .deferred)
        guard outcome.purchasedNeedIDs == Set(carted) else {
            throw BuildError.unexpected("Trip \(trip) bought \(outcome.purchasedCount) of \(carted.count) groceries")
        }
        checkoutIDs.append(outcome.operationID)
        try publishReceipts()
        if options.restoresLastTrip && trip == trips - 1 {
            let restored = try cart.restore(checkoutID: outcome.operationID, effects: .deferred)
            guard restored.purchasedNeedIDs == Set(carted) else {
                throw BuildError.unexpected("The restore returned \(restored.purchasedCount) of \(carted.count) groceries")
            }
            try publishReceipts()
        }
    }

    private func holdOfflineCheckout() throws {
        let needID = try service.addOneTimeNeed(title: "Offline bread", householdID: householdID, listID: listID)
        let receipt = try cart.cart(needID: needID, householdID: householdID, listID: listID, presencePolicy: .deferred)
        guard let token = receipt.entry?.token else { throw BuildError.unexpected("The offline grocery has no entry") }
        try setOnline(false)
        let outcome = try cart.checkout(cart.prepareCheckout(tokens: [token]), effects: .deferred)
        guard outcome.purchasedNeedIDs == [needID] else { throw BuildError.unexpected("The offline checkout bought nothing") }
        heldCheckoutID = outcome.operationID
    }

    /// The deferred pass a checkout requests, run here so the receipts exist before the next command.
    private func publishReceipts() throws {
        if let failure = cart.publishUnpublishedReceipts().first { throw failure.error }
    }

    /// A receipt from the second shopper, written as an imported household record.
    /// A stale one cites no demand evidence, as if captured before the grocery changed.
    @discardableResult
    func importSecondShopperReceipt(needID: UUID, stale: Bool) throws -> UUID {
        let checkoutID = UUID()
        let receiptID = PersonalCartCoding.stableID("purchase", checkoutID.uuidString, needID.uuidString)
        let capture = try cart.transact(save: false) { repository -> PersonalCheckoutCapture in
            guard let need = try repository.need(needID, householdID: self.householdID, listID: self.listID) else {
                throw BuildError.unexpected("The second shopper's grocery is missing")
            }
            let demand = try PersonalCartRepository.sharedValues(HouseholdDemandEvent.self, kind: "demand",
                householdID: self.householdID, in: repository.context)
            return PersonalCheckoutCapture(
                entry: try PersonalCartSnapshotBuilder.make(need: need, session: self.secondShopper, generation: UUID(),
                                                            evidence: [], quantity: need.quantity),
                demandEvidence: stale ? [] : Set(demand.values.filter { $0.needID == needID }.map(\.id)),
                purchaseRuleEvidence: PersonalCartSnapshotBuilder.ruleEvidence(need), needRevision: need.revision)
        }
        try importHouseholdRecord(id: receiptID, kind: "purchase", value: HouseholdPurchaseEvent(id: receiptID,
            checkoutID: checkoutID, shopperID: secondShopper.shopperID, householdID: householdID, listID: listID,
            capture: capture))
        return receiptID
    }

    /// A household record as another device's import leaves it. A nil payload is a
    /// record still importing.
    @discardableResult
    func importHouseholdRecord(id: UUID, kind: String, payload: Data?) throws -> NSManagedObjectID {
        let context = persistence.container.newBackgroundContext()
        return try context.performAndWait {
            let request = Household.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", householdID as CVarArg)
            guard let household = try context.fetch(request).first else {
                throw BuildError.unexpected("The home is missing")
            }
            let record = HouseholdCartRecord(context: context)
            record.id = id
            record.kind = kind
            record.payload = payload
            record.household = household
            try context.save()
            return record.objectID
        }
    }

    @discardableResult
    func importHouseholdRecord<Value: Encodable>(id: UUID, kind: String, value: Value) throws -> NSManagedObjectID {
        try importHouseholdRecord(id: id, kind: kind, payload: PersonalCartCoding.encode(value))
    }

    /// A private record written past the commands and their guards, as a damaged or foreign import leaves it.
    func importPrivateRecord<Value: Encodable>(id: UUID, kind: String, value: Value) throws {
        let payload = try PersonalCartCoding.encode(value)
        try onPrivateStore { context, store in
            let record = PersonalCartRecord(context: context)
            context.assign(record, to: store)
            record.id = id
            record.accountBinding = self.session.accountBinding
            record.kind = kind
            record.command = payload
            record.payload = payload
        }
    }

    func removePrivateRecord(id: UUID) throws {
        try onPrivateStore { context, store in
            let request = NSFetchRequest<PersonalCartRecord>(entityName: "PersonalCartRecord")
            request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
            request.affectedStores = [store]
            try context.fetch(request).forEach(context.delete)
        }
    }

    private func onPrivateStore(_ change: @escaping (NSManagedObjectContext, NSPersistentStore) throws -> Void) throws {
        guard let store = persistence.primaryStore else { throw BuildError.unexpected("The private store is missing") }
        let context = persistence.container.newBackgroundContext()
        try context.performAndWait {
            try change(context, store)
            try context.save()
        }
    }

    /// Takes an imported record away again, as a test's way to end a broken import.
    func removeHouseholdRecord(_ objectID: NSManagedObjectID) throws {
        let context = persistence.container.newBackgroundContext()
        try context.performAndWait {
            context.delete(try context.existingObject(with: objectID))
            try context.save()
        }
    }
}
