import CoreData
import XCTest
@testable import ShoppingWatch

private actor HeldWatchAccessRefresh {
    private var continuation: CheckedContinuation<String?, Never>?
    private var released = false
    var isWaiting: Bool { continuation != nil }

    func wait(started: @Sendable () -> Void) async -> String? {
        guard !released else { return nil }
        return await withCheckedContinuation {
            continuation = $0
            started()
        }
    }

    func release() {
        released = true
        continuation?.resume(returning: nil)
        continuation = nil
    }
}

/// Forwards to the real adapter. Once held, session refresh reads suspend, as when a
/// projection read queues behind CloudKit import/export on a slow Watch.
@MainActor
private final class HeldReadWatchService: WatchShoppingService {
    let base: PersistentWatchShoppingService
    private var held = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private(set) var heldReads = 0
    private(set) var completedReads = 0
    private(set) var isReading = false

    init(_ base: PersistentWatchShoppingService) { self.base = base }

    var onChange: (@MainActor (WatchServiceChange) -> Void)? {
        get { base.onChange }
        set { base.onChange = newValue }
    }

    func holdReads() { held = true }

    func releaseReads() {
        held = false
        let resumed = waiters
        waiters.removeAll()
        for waiter in resumed { waiter.resume() }
    }

    func load(storeID: UUID?) async throws -> WatchShoppingSnapshot {
        if held {
            heldReads += 1
            await withCheckedContinuation { waiters.append($0) }
        }
        isReading = true
        defer { completedReads += 1; isReading = false }
        return try await base.load(storeID: storeID)
    }

    func commit(_ command: WatchShoppingCommand) async throws -> WatchShoppingCommit { try await base.commit(command) }
    func execute(_ command: WatchShoppingCommand) async throws -> WatchShoppingSnapshot { try await base.execute(command) }
    func captureCheckout(storeID: UUID) async throws -> WatchCheckoutPreview { try await base.captureCheckout(storeID: storeID) }
    func checkout(token: String) async throws -> WatchActionResult { try await base.checkout(token: token) }
    func restore(token: String) async throws -> WatchActionResult { try await base.restore(token: token) }
}

@MainActor
private final class TaskCompletion { var done = false }

/// A participant home whose native verification hasn't answered, as on a cached
/// offline session. Going online models a verified session that CloudKit lets write.
private final class OfflineParticipantShares: HomeNativeShareSource {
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

/// A participant home whose share metadata never imported: no native identity.
private final class UnimportedShares: HomeNativeShareSource {
    func identity(for home: Household, in repository: PersonalCartRepository) throws -> HomeNativeAccessIdentity? {
        throw PersonalCartError.unavailable
    }

    func requiresVerification(_ home: Household, in repository: PersonalCartRepository) -> Bool { true }

    func mayPublish(_ home: Household, in repository: PersonalCartRepository) -> Bool { false }
}

@MainActor
final class PersistentWatchShoppingServiceTests: XCTestCase {
    struct Provider: ShopperSessionProviding {
        let session: ShopperSession
        func currentSession() throws -> ShopperSession { session }
    }
    struct Fixture {
        let directory: URL
        let persistence: PersistenceController
        let provider: Provider
        let cart: PersonalCartService
        let householdID: UUID
        let listID: UUID
        let storeID: UUID
        let otherStoreID: UUID
        let needID: UUID
    }

    private func fixture() throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let persistence = try PersistenceController(storeURL: directory.appendingPathComponent("store.sqlite"))
        addTeardownBlock {
            persistence.writer.performAndWait { persistence.writer.reset() }
            persistence.container.viewContext.performAndWait { persistence.container.viewContext.reset() }
            for store in persistence.container.persistentStoreCoordinator.persistentStores {
                try persistence.container.persistentStoreCoordinator.remove(store)
            }
        }
        let provider = Provider(session: try ShopperSession.authenticated(containerIdentifier: "iCloud.shopping.watch-unit",
            environment: "Development", accountRecordName: "alice"))
        let householdID = UUID(), listID = UUID(), storeID = UUID(), otherStoreID = UUID(), needID = UUID()
        let context = persistence.container.viewContext
        try context.performAndWait {
            let household = Household(context: context); household.id = householdID; household.name = "Home"
            let list = GroceryList(context: context); list.id = listID; list.household = household
            for (id, name) in [(storeID, "Market"), (otherStoreID, "Other")] {
                let store = Store(context: context); store.id = id; store.name = name; store.household = household
            }
            let category = Category(context: context); category.id = UUID(); category.name = "Dairy"; category.household = household
            let item = Item(context: context); item.id = UUID(); item.name = "Milk"; item.notes = ""; item.anyStore = true
            item.household = household; item.category = category
            let need = Need(context: context); need.id = needID; need.title = "Milk"; need.notes = ""; need.quantity = 2
            need.kind = NeedKind.remembered.rawValue; need.urgency = NeedUrgency.normal.rawValue; need.item = item; need.list = list
            try persistence.prepareForSave(context); try context.save()
        }
        return Fixture(directory: directory, persistence: persistence, provider: provider,
            cart: PersonalCartService(persistence: persistence, sessionProvider: provider), householdID: householdID,
            listID: listID, storeID: storeID, otherStoreID: otherStoreID, needID: needID)
    }

    private func adapter(_ f: Fixture) -> PersistentWatchShoppingService {
        PersistentWatchShoppingService(persistence: f.persistence, sessionProvider: f.provider,
            selectionURL: f.directory.appendingPathComponent("selection.json"), cartService: f.cart)
    }

    func testLocalCommitReturnsDurableReceiptBeforeAdvisoryPublication() async throws {
        let f = try fixture()
        let service = PersistentWatchShoppingService(persistence: f.persistence, sessionProvider: f.provider,
            cartService: f.cart, loadRecoveryPolicy: .verifiedBackgroundReplay, presenceDelay: .seconds(60))
        let initial = try await service.load(storeID: f.storeID)
        let grocery = try XCTUnwrap(initial.grocerySections.first?.items.first)
        let receipt = try await service.commit(.add(token: grocery.commandToken, quantity: 7))
        guard case .item(let occurrence, let item, let mayRebase) = receipt else { return XCTFail("Expected local receipt") }
        let row = try XCTUnwrap(item)
        XCTAssertEqual(occurrence, f.needID.uuidString)
        XCTAssertEqual(row.quantity, 7)
        XCTAssertTrue(mayRebase)
        XCTAssertFalse(row.isSavePending)
        let persisted = try await Task.detached {
            try f.cart.transact(save: false) { repository in
                (try f.cart.entries(householdID: f.householdID, listID: f.listID, repository: repository),
                 try PersonalCartRepository.sharedValues(HouseholdPresenceEvent.self, kind: "presence",
                    householdID: f.householdID, in: repository.context).count)
            }
        }.value
        XCTAssertEqual(persisted.0.first?.quantity, 7)
        XCTAssertEqual(persisted.1, 0, "Durability must not wait for advisory publication")
        let changed = try await service.commit(.setQuantity(token: row.commandToken, quantity: 8))
        guard case .item(_, let changedItem, let canChain) = changed else { return XCTFail("Expected quantity receipt") }
        XCTAssertTrue(canChain)
        let changedRow = try XCTUnwrap(changedItem)
        XCTAssertEqual(changedRow.quantity, 8)
        let removed = try await service.commit(.remove(token: changedRow.commandToken))
        guard case .item(_, let removedItem, let removalConfirmed) = removed else { return XCTFail("Expected removal receipt") }
        let restored = try XCTUnwrap(removedItem, "A removal receipt returns the grocery row")
        XCTAssertFalse(restored.isInOwnCart)
        XCTAssertTrue(restored.canAdd)
        XCTAssertEqual(restored.occurrenceID, f.needID.uuidString)
        XCTAssertTrue(removalConfirmed)
        let relaunched = PersistentWatchShoppingService(persistence: f.persistence, sessionProvider: f.provider)
        let recovered = try await relaunched.load(storeID: f.storeID)
        XCTAssertEqual(recovered.cartCount, 0)
        XCTAssertEqual(recovered.grocerySections.first?.items.first?.occurrenceID, f.needID.uuidString)
    }

    func testAddReceiptCannotChainOntoMembershipAlreadyAddedByPhone() async throws {
        let f = try fixture(), service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        let grocery = try XCTUnwrap(initial.grocerySections.first?.items.first)
        _ = try await Task.detached {
            try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID,
                initialQuantity: 4, presencePolicy: .deferred)
        }.value
        let receipt = try await service.commit(.add(token: grocery.commandToken, quantity: 9))
        guard case .item(_, let item, let mayRebase) = receipt else { return XCTFail("Expected local receipt") }
        XCTAssertEqual(item?.quantity, 4, "Keep the concurrently created membership")
        XCTAssertFalse(mayRebase, "A queued edit must not adopt the phone membership as its own successor")
    }

    func testOrdinaryReloadDoesNotRewriteUnchangedSelection() async throws {
        let f = try fixture(), service = adapter(f)
        _ = try await service.load(storeID: f.storeID)
        let url = f.directory.appendingPathComponent("selection.json")
        let date = Date(timeIntervalSince1970: 1_000)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        _ = try await service.load(storeID: f.storeID)
        let modified = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
        XCTAssertEqual(modified, date)
    }

    func testSessionPublishesPendingCartBeforeBlockedWriterCompletes() async throws {
        let f = try fixture(), service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(initial.grocerySections.first?.items.first)
        let session = WatchShoppingSession(service: service, initialSnapshot: initial)
        let entered = expectation(description: "Writer held")
        let release = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            f.persistence.writer.performAndWait { entered.fulfill(); release.wait() }
        }
        await fulfillment(of: [entered], timeout: 2)
        let reserved = expectation(description: "Add reserved")
        let adding = Task { reserved.fulfill(); return await session.perform(.add(token: row.commandToken, quantity: nil)) }
        await fulfillment(of: [reserved], timeout: 2)
        XCTAssertEqual(session.snapshot.cartCount, 1)
        XCTAssertTrue(session.snapshot.grocerySections.isEmpty)
        XCTAssertTrue(session.snapshot.item(id: row.id)?.isSavePending ?? false)
        XCTAssertNil(session.snapshot.item(id: row.id)?.quantity)
        release.signal()
        let success = await adding.value
        XCTAssertTrue(success)
        let saved = try XCTUnwrap(session.snapshot.item(id: row.id))
        XCTAssertNotEqual(saved.id, row.id)
        XCTAssertEqual(saved.occurrenceID, row.id)
        XCTAssertFalse(saved.isSavePending)
        XCTAssertNil(saved.quantity)
        let entries = try await Task.detached { try f.cart.entries(householdID: f.householdID, listID: f.listID) }.value
        XCTAssertEqual(entries.count, 1)
        XCTAssertNil(entries.first?.quantity)
    }

    func testLocalCartCommitIsConfirmedEvenWhenLaterSelectionRefreshFails() async throws {
        let f = try fixture()
        let selectionDirectory = f.directory.appendingPathComponent("selection")
        let service = PersistentWatchShoppingService(persistence: f.persistence, sessionProvider: f.provider,
            selectionURL: selectionDirectory.appendingPathComponent("store.json"), cartService: f.cart)
        let initial = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(initial.grocerySections.first?.items.first)
        let session = WatchShoppingSession(service: service, initialSnapshot: initial)
        // Break selection persistence after the initial read. Cart durability must
        // remain independent of a later complete projection/selection refresh.
        try FileManager.default.removeItem(at: selectionDirectory)
        try Data("not a directory".utf8).write(to: selectionDirectory)
        let success = await session.perform(.add(token: row.commandToken, quantity: 8))
        XCTAssertTrue(success)
        XCTAssertFalse(session.hasUnconfirmedEdits)
        XCTAssertFalse(session.snapshot.item(id: row.id)?.isUnconfirmed ?? true)
        // The saved store choice is best effort; it never fails the read (SHOPPING-462).
        let unsaved = try await service.load(storeID: f.storeID)
        XCTAssertEqual(unsaved.availability, .ready)
        XCTAssertEqual(unsaved.selectedStoreID, f.storeID)
        let entries = try await Task.detached { try f.cart.entries(householdID: f.householdID, listID: f.listID) }.value
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.quantity, 8)
        try FileManager.default.removeItem(at: selectionDirectory)
        await session.reload()
        XCTAssertTrue(FileManager.default.fileExists(atPath: selectionDirectory.appendingPathComponent("store.json").path),
                      "The next read saves the choice once it can")
        XCTAssertFalse(session.hasUnconfirmedEdits)
        XCTAssertEqual(session.snapshot.cartCount, 1)
        XCTAssertEqual(session.snapshot.item(id: row.id)?.quantity, 8)
        XCTAssertNotEqual(session.snapshot.item(id: row.id)?.id, row.id)
        XCTAssertNil(session.notice?.message)
    }

    func testHomeNameFollowsWatchSelectionAndRefreshesAfterRename() async throws {
        let f = try fixture()
        let otherHomeID = UUID()
        try await Task.detached(priority: .userInitiated) {
            try f.persistence.writer.performAndWait {
                let home = Household(context: f.persistence.writer)
                home.id = otherHomeID
                home.name = "Lake House"
                let list = GroceryList(context: f.persistence.writer)
                list.id = UUID()
                list.household = home
                try f.persistence.prepareForSave(f.persistence.writer)
                try f.persistence.writer.save()
            }
        }.value
        let first = PersistentWatchShoppingService(persistence: f.persistence,
            sessionProvider: f.provider, preferredHouseholdID: f.householdID, cartService: f.cart)
        let second = PersistentWatchShoppingService(persistence: f.persistence,
            sessionProvider: f.provider, preferredHouseholdID: otherHomeID, cartService: f.cart)
        let initial = try await first.load(storeID: f.storeID)
        XCTAssertEqual(initial.homeName, "Home")
        let selected = try await second.load(storeID: nil)
        XCTAssertEqual(selected.homeName, "Lake House")
        XCTAssertNotEqual(selected.authorityID, initial.authorityID)
        try await Task.detached(priority: .userInitiated) {
            try f.persistence.writer.performAndWait {
                let request = Household.fetchRequest()
                request.predicate = NSPredicate(format: "id == %@", otherHomeID as NSUUID)
                let home = try XCTUnwrap(f.persistence.writer.fetch(request).first)
                home.name = "Family Cabin"
                try f.persistence.prepareForSave(f.persistence.writer)
                try f.persistence.writer.save()
            }
        }.value
        let renamed = try await second.load(storeID: nil)
        XCTAssertEqual(renamed.homeName, "Family Cabin")
        XCTAssertEqual(renamed.authorityID, selected.authorityID)
        let unchanged = try await first.load(storeID: f.storeID)
        XCTAssertEqual(unchanged.homeName, "Home")
    }

    func testDuplicateHomeNamesRemainDistinctOnWatchAcrossSelectionAndReload() async throws {
        let f = try fixture()
        let secondID = UUID(), secondListID = UUID()
        try await Task.detached(priority: .userInitiated) {
            try f.persistence.writer.performAndWait {
                let home = Household(context: f.persistence.writer)
                home.id = secondID
                home.name = "Home"
                let list = GroceryList(context: f.persistence.writer)
                list.id = secondListID
                list.household = home
                try f.persistence.prepareForSave(f.persistence.writer)
                try f.persistence.writer.save()
            }
        }.value
        let first = PersistentWatchShoppingService(persistence: f.persistence,
            sessionProvider: f.provider, preferredHouseholdID: f.householdID, cartService: f.cart)
        let second = PersistentWatchShoppingService(persistence: f.persistence,
            sessionProvider: f.provider, preferredHouseholdID: secondID, cartService: f.cart)
        let firstSnapshot = try await first.load(storeID: nil)
        let secondSnapshot = try await second.load(storeID: nil)
        let firstName = try XCTUnwrap(firstSnapshot.homeName)
        let secondName = try XCTUnwrap(secondSnapshot.homeName)
        XCTAssertTrue(firstName.hasPrefix("Home · "))
        XCTAssertTrue(secondName.hasPrefix("Home · "))
        XCTAssertNotEqual(firstName, secondName)
        let reloadedFirst = try await first.load(storeID: nil)
        let reloadedSecond = try await second.load(storeID: nil)
        XCTAssertEqual(reloadedFirst.homeName, firstName)
        XCTAssertEqual(reloadedSecond.homeName, secondName)
    }

    func testVerifiedBackgroundReplayDoesNotBlockLocalLoadsOrPrivateCleanup() async throws {
        let f = try fixture()
        let service = PersistentWatchShoppingService(persistence: f.persistence, sessionProvider: f.provider,
            cartService: f.cart, loadRecoveryPolicy: .verifiedBackgroundReplay)
        let initial = try await service.load(storeID: f.storeID)
        let grocery = try XCTUnwrap(initial.grocerySections.first?.items.first)
        _ = try await service.execute(.add(token: grocery.commandToken, quantity: 2))
        let held = HeldWatchAccessRefresh()
        let started = expectation(description: "Native verification remains in flight")
        let refresh = Task {
            await f.persistence.homeAccessRefreshQueue.run(recheckIfRunning: false) {
                await held.wait { started.fulfill() }
            }
        }
        await fulfillment(of: [started], timeout: 2)
        let localCompleted = expectation(description: "Cached reads and private commands complete before verification")
        let localWork = Task {
            do {
                let loaded = try await service.load(storeID: f.storeID)
                XCTAssertEqual(loaded.cartCount, 1)
                let switched = try await service.load(storeID: f.otherStoreID)
                XCTAssertEqual(switched.selectedStoreID, f.otherStoreID)
                let saved = try XCTUnwrap(switched.cartSections.first?.items.first)
                let changed = try await service.execute(.setQuantity(token: saved.commandToken, quantity: 4))
                XCTAssertEqual(changed.cartSections.first?.items.first?.quantity, 4)
                let updated = try XCTUnwrap(changed.cartSections.first?.items.first)
                let removed = try await service.execute(.remove(token: updated.commandToken))
                XCTAssertEqual(removed.cartCount, 0)
            } catch { XCTFail("Local work failed while verification was held: \(error)") }
            localCompleted.fulfill()
        }
        await fulfillment(of: [localCompleted], timeout: 5)
        let stillWaiting = await held.isWaiting
        XCTAssertTrue(stillWaiting, "Local work must finish before the native response is released")
        // Release even when the bounded expectation fails, then drain both tasks
        // before fixture teardown. A regression remains a test failure.
        await held.release()
        _ = await refresh.value
        await localWork.value
    }

    func testImportedReadOnlyLedgerInvalidatesCheckoutButRetainsPrivateQuantityAndRemoval() async throws {
        let f = try fixture(), service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        let grocery = try XCTUnwrap(initial.grocerySections.first?.items.first)
        _ = try await service.execute(.add(token: grocery.commandToken, quantity: 2))
        let captured = try await service.captureCheckout(storeID: f.storeID)
        try f.cart.recordReadOnlyHome(householdID: f.householdID, listID: f.listID,
            share: HomeEffectShare(recordName: "share", zoneName: "zone", zoneOwnerName: "owner"), operationID: UUID())
        let restricted = try await service.load(storeID: f.storeID)
        XCTAssertNotEqual(restricted.authorityID, initial.authorityID)
        XCTAssertFalse(restricted.canCheckout)
        do { _ = try await service.checkout(token: captured.token); XCTFail("An old permission capture cannot commit") }
        catch { XCTAssertEqual(error as? PersonalCartError, .scopeChanged) }
        let saved = try XCTUnwrap(restricted.cartSections.first?.items.first)
        let changed = try await service.execute(.setQuantity(token: saved.commandToken, quantity: 4))
        XCTAssertEqual(changed.cartSections.first?.items.first?.quantity, 4)
        let updated = try XCTUnwrap(changed.cartSections.first?.items.first)
        let removed = try await service.execute(.remove(token: updated.commandToken))
        XCTAssertEqual(removed.cartCount, 0)
    }

    func testImportedLocalGroceryAppearsOnNextWatchRefresh() async throws {
        let f = try fixture(), service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        XCTAssertEqual(initial.grocerySections.flatMap(\.items).map(\.name), ["Milk"])

        // A second context simulates Core Data import into the Watch's local store.
        let context = f.persistence.simulationContext()
        try context.performAndWait {
            let household = try XCTUnwrap(context.fetch(Household.fetchRequest()).first)
            let list = try XCTUnwrap(household.groceryList)
            let category = try XCTUnwrap(context.fetch(Category.fetchRequest()).first)
            let item = Item(context: context); item.id = UUID(); item.name = "Bread"; item.notes = ""
            item.anyStore = true; item.household = household; item.category = category
            let need = Need(context: context); need.id = UUID(); need.title = "Bread"; need.notes = ""
            need.quantity = 1; need.kind = NeedKind.remembered.rawValue
            need.urgency = NeedUrgency.normal.rawValue; need.item = item; need.list = list
            try context.save()
        }

        let refreshed = try await service.load(storeID: nil)
        XCTAssertEqual(Set(refreshed.grocerySections.flatMap(\.items).map(\.name)), ["Milk", "Bread"])
        XCTAssertEqual(refreshed.authorityID, initial.authorityID)
    }

    func testBlockedPersistenceWriterDoesNotBlockMainActorDuringLoad() async throws {
        let f = try fixture()
        let writerEntered = expectation(description: "writer is occupied")
        let releaseWriter = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            f.persistence.writer.performAndWait {
                writerEntered.fulfill()
                releaseWriter.wait()
            }
        }
        await fulfillment(of: [writerEntered], timeout: 2)
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { releaseWriter.signal() }

        let service = adapter(f)
        let started = ContinuousClock.now
        let loading = Task { try await service.load(storeID: f.storeID) }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertLessThan(ContinuousClock.now - started, .seconds(1),
            "A blocked Core Data writer must not prevent the Watch UI actor from running")
        _ = try await loading.value
    }

    func testBlockedPersistenceWriterDoesNotBlockMainActorDuringCartCommand() async throws {
        let f = try fixture(), service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(initial.grocerySections.first?.items.first)
        let writerEntered = expectation(description: "writer is occupied")
        let releaseWriter = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            f.persistence.writer.performAndWait {
                writerEntered.fulfill()
                releaseWriter.wait()
            }
        }
        await fulfillment(of: [writerEntered], timeout: 2)
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { releaseWriter.signal() }

        let started = ContinuousClock.now
        let command = Task { try await service.execute(.add(token: row.commandToken, quantity: 1)) }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertLessThan(ContinuousClock.now - started, .seconds(1),
            "A blocked cart writer must not freeze the Watch UI actor")
        _ = try await command.value
    }

    func testStoreRetirementDoesNotBlockMainActorBehindWriter() async throws {
        let f = try fixture()
        let writerEntered = expectation(description: "writer is occupied")
        let releaseWriter = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            f.persistence.writer.performAndWait {
                writerEntered.fulfill()
                releaseWriter.wait()
            }
        }
        await fulfillment(of: [writerEntered], timeout: 2)
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { releaseWriter.signal() }

        let started = ContinuousClock.now
        let retirement = WatchPersistenceBootstrap.retireStore(f.persistence)
        XCTAssertLessThan(ContinuousClock.now - started, .milliseconds(250),
            "Closing an old account store must not wait for the writer on the UI actor")
        // Retirement runs at utility priority, so probe that cooperative-pool bucket.
        try await Task.detached(priority: .utility) { try await Task.sleep(for: .milliseconds(100)) }.value
        XCTAssertLessThan(ContinuousClock.now - started, .seconds(1),
            "Retirement waiting for the writer must not hold a cooperative-pool thread")
        try await retirement.value
    }

    func testOfflineDraftQuantityAndCheckoutIntentRecoverAfterSQLiteRelaunch() async throws {
        enum Injected: Error { case stop }
        let f = try fixture(), service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(initial.grocerySections.first?.items.first)
        let added = try await service.execute(.add(token: row.commandToken, quantity: 7))
        XCTAssertEqual(added.cartSections.first?.items.first?.quantity, 7)
        let preview = try await service.captureCheckout(storeID: f.storeID)
        f.cart.failurePoint = { if $0 == "afterIntent" { throw Injected.stop } }
        do { _ = try await service.checkout(token: preview.token); XCTFail("Expected interruption") } catch {}
        f.cart.failurePoint = nil
        let retry = try await service.checkout(token: preview.token)
        XCTAssertEqual(retry.id, preview.id)
        let persistence = try PersistenceController(storeURL: f.directory.appendingPathComponent("store.sqlite"))
        let reopened = PersistentWatchShoppingService(persistence: persistence, sessionProvider: f.provider,
            selectionURL: f.directory.appendingPathComponent("selection.json"))
        let snapshot = try await reopened.load(storeID: nil)
        XCTAssertEqual(snapshot.selectedStoreID, f.storeID)
        XCTAssertEqual(snapshot.recentCheckouts.map(\.id), [preview.id])
        XCTAssertEqual(snapshot.recentCheckouts.first?.storeName, "Market")
        XCTAssertTrue(snapshot.cartSections.isEmpty)
        let context = persistence.simulationContext()
        try context.performAndWait { XCTAssertEqual(try context.fetch(Need.fetchRequest()).first?.quantity, 2) }
    }

    /// SHOPPING-361: a checkout that purchased nothing does not join Recently cleared.
    func testAllSkippedCheckoutIsNotRecentlyCleared() async throws {
        let f = try fixture(), service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(initial.grocerySections.first?.items.first)
        _ = try await service.execute(.add(token: row.commandToken, quantity: nil))
        let preview = try await service.captureCheckout(storeID: f.storeID)
        let context = f.persistence.simulationContext()
        try context.performAndWait {
            let need = try XCTUnwrap(context.fetch(Need.fetchRequest()).first { $0.id == f.needID })
            need.quantity = 5
            need.revision += 1
            try context.save()
        }
        let result = try await service.checkout(token: preview.token)
        XCTAssertEqual(result.skippedNames.count, 1)
        XCTAssertTrue(result.snapshot.recentCheckouts.isEmpty)
        let reread = try await service.load(storeID: f.storeID)
        XCTAssertTrue(reread.recentCheckouts.isEmpty)
    }

    func testStaleAddCannotIgnoreChangedStoreRule() async throws {
        let f = try fixture(), service = adapter(f)
        let before = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(before.grocerySections.first?.items.first)
        let context = f.persistence.simulationContext()
        try context.performAndWait {
            let item = try XCTUnwrap(context.fetch(Item.fetchRequest()).first)
            item.anyStore = false
            item.stores = Set(try context.fetch(Store.fetchRequest()).filter { $0.id == f.otherStoreID })
            item.revision += 1
            try context.save()
        }
        do { _ = try await service.execute(.add(token: row.commandToken, quantity: 4)); XCTFail("Stale add must fail") } catch {}
        XCTAssertTrue(try f.cart.entries(householdID: f.householdID, listID: f.listID).isEmpty)
    }

    func testArchivedOnlyStoreEntryRemainsRemovableInAnotherStore() async throws {
        let f = try fixture(), service = adapter(f)
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        let context = f.persistence.simulationContext()
        try context.performAndWait {
            let item = try XCTUnwrap(context.fetch(Item.fetchRequest()).first)
            let store = try XCTUnwrap(context.fetch(Store.fetchRequest()).first { $0.id == f.storeID })
            item.anyStore = false; item.stores = [store]; store.isArchived = true
            try context.save()
        }
        let snapshot = try await service.load(storeID: f.otherStoreID)
        let row = try XCTUnwrap(snapshot.cartSections.first?.items.first)
        XCTAssertTrue(row.canRemove)
        XCTAssertNotNil(row.unavailableReason)
        XCTAssertFalse(snapshot.canCheckout)
        let removed = try await service.execute(.remove(token: row.commandToken))
        XCTAssertTrue(removed.cartSections.isEmpty)
    }

    func testUnresolvedRulesSayWaitForSyncNotNoEligibleStore() async throws {
        let f = try fixture(), service = adapter(f)
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        let context = f.persistence.simulationContext()
        try context.performAndWait {
            // A catalog identity that hasn't arrived: no item, so no Any store flag and no stores.
            let need = try XCTUnwrap(context.fetch(Need.fetchRequest()).first { $0.id == f.needID })
            need.item = nil
            try context.save()
        }
        let snapshot = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(snapshot.cartSections.flatMap(\.items).first)
        XCTAssertEqual(row.unavailableReason,
            "Purchase rules are unavailable. Remove this saved entry or wait for synchronization.")
        XCTAssertTrue(row.canRemove)
        XCTAssertFalse(snapshot.canCheckout)
    }

    func testUnreadableHouseholdListDoesNotSayTheItemIsGone() async throws {
        let f = try fixture(), service = adapter(f)
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        let context = f.persistence.simulationContext()
        try context.performAndWait {
            // An unreadable shared demand record makes the household projection unknown.
            let household = try XCTUnwrap(context.fetch(Household.fetchRequest()).first { $0.id == f.householdID })
            let record = HouseholdCartRecord(context: context)
            record.id = UUID(); record.kind = "demand"; record.payload = Data("not a record".utf8)
            record.household = household
            try context.save()
        }
        let snapshot = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(snapshot.cartSections.flatMap(\.items).first)
        XCTAssertEqual(row.unavailableReason, "The household list could not be read. Your saved cart entry is retained.")
        XCTAssertTrue(row.canRemove)
        XCTAssertFalse(snapshot.canCheckout)
    }

    func testBuyAnywayRetriesExactCaptureAndAcknowledgesOnlyDisplayedReceipts() async throws {
        enum Injected: Error { case stop }
        let f = try fixture()
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        let bob = Provider(session: try ShopperSession.authenticated(containerIdentifier: "iCloud.shopping.watch-unit",
            environment: "Development", accountRecordName: "bob"))
        let other = PersonalCartService(persistence: f.persistence, sessionProvider: bob)
        try other.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        let theirs = try other.entries(householdID: f.householdID, listID: f.listID)
        _ = try other.checkout(other.prepareCheckout(tokens: theirs.map(\.token)))
        let service = adapter(f)
        let snapshot = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(snapshot.cartSections.first?.items.first)
        XCTAssertTrue(row.canBuyAnyway)
        f.cart.failurePoint = { if $0 == "afterIntent" { throw Injected.stop } }
        do { _ = try await service.execute(.buyAnyway(token: row.commandToken)); XCTFail("Expected interruption") } catch {}
        f.cart.failurePoint = nil
        let recovered = try await service.execute(.buyAnyway(token: row.commandToken))
        XCTAssertTrue(recovered.cartSections.isEmpty)
        XCTAssertEqual(recovered.recentCheckouts.count, 1)
    }
    func testNewPurchaseAfterNoticeCaptureIsNotImplicitlyAcknowledged() async throws {
        let f = try fixture()
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        func purchase(_ name: String) throws {
            let provider = Provider(session: try ShopperSession.authenticated(containerIdentifier: "iCloud.shopping.watch-unit",
                environment: "Development", accountRecordName: name))
            let cart = PersonalCartService(persistence: f.persistence, sessionProvider: provider)
            try cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
            let entries = try cart.entries(householdID: f.householdID, listID: f.listID)
            let notices = Set(entries.flatMap(\.purchaseNotices).map(\.receiptID))
            _ = try cart.checkout(cart.prepareCheckout(tokens: entries.map(\.token)), buyAnywayReceiptIDs: notices)
        }
        try purchase("bob")
        let service = adapter(f)
        let snapshot = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(snapshot.cartSections.first?.items.first)
        XCTAssertEqual(row.purchasedNotice, "Already purchased.", "SHOPPING-359: no purchaser is named")
        try purchase("charlie")
        do { _ = try await service.execute(.buyAnyway(token: row.commandToken)); XCTFail("New receipt requires new acknowledgement") }
        catch { XCTAssertEqual(error as? PersonalCartError, .purchasedNoticeRequired) }
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).count, 1)
    }

    func testBuyAnywaySkippedForAChangedNeedSaysChangedNotPurchased() async throws {
        let f = try fixture()
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        let bob = Provider(session: try ShopperSession.authenticated(containerIdentifier: "iCloud.shopping.watch-unit",
            environment: "Development", accountRecordName: "bob"))
        let other = PersonalCartService(persistence: f.persistence, sessionProvider: bob)
        try other.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        _ = try other.checkout(other.prepareCheckout(tokens: other.entries(householdID: f.householdID, listID: f.listID).map(\.token)))
        let service = adapter(f)
        let snapshot = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(snapshot.cartSections.first?.items.first)
        XCTAssertTrue(row.canBuyAnyway)
        let context = f.persistence.simulationContext()
        try context.performAndWait {
            let need = try XCTUnwrap(context.fetch(Need.fetchRequest()).first { $0.id == f.needID })
            need.revision += 1
            try context.save()
        }
        do { _ = try await service.execute(.buyAnyway(token: row.commandToken)); XCTFail("A changed need is skipped") }
        catch { XCTAssertEqual(error as? PersonalCartError, .staleEntry, "No new purchase arrived, so the entry changed") }
        // A reread mints a fresh operation; the same tap would only replay the skip.
        let reread = try await service.load(storeID: f.storeID)
        let fresh = try XCTUnwrap(reread.cartSections.first?.items.first)
        let bought = try await service.execute(.buyAnyway(token: fresh.commandToken))
        XCTAssertTrue(bought.cartSections.isEmpty)
    }

    func testSavedHouseholdDoesNotSwitchWhenAnotherHouseholdImports() async throws {
        let f = try fixture(), service = adapter(f)
        _ = try await service.load(storeID: f.storeID)
        let context = f.persistence.simulationContext()
        try context.performAndWait {
            let household = Household(context: context)
            household.id = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
            household.name = "Other household"
            let list = GroceryList(context: context); list.id = UUID(); list.household = household
            try context.save()
        }
        let reopened = adapter(f)
        let snapshot = try await reopened.load(storeID: nil)
        XCTAssertEqual(snapshot.selectedStoreID, f.storeID)
        let row = try XCTUnwrap(snapshot.grocerySections.first?.items.first)
        let result = try await reopened.execute(.add(token: row.commandToken, quantity: 3))
        XCTAssertEqual(result.cartCount, 1)
    }

    private func addHome(_ f: Fixture, named name: String) async throws -> UUID {
        let homeID = UUID()
        try await Task.detached(priority: .userInitiated) {
            try f.persistence.writer.performAndWait {
                let home = Household(context: f.persistence.writer)
                home.id = homeID
                home.name = name
                let list = GroceryList(context: f.persistence.writer)
                list.id = UUID()
                list.household = home
                try f.persistence.prepareForSave(f.persistence.writer)
                try f.persistence.writer.save()
            }
        }.value
        return homeID
    }

    func testDeletedSavedHomeMovesToAnotherHomeAndSavesIt() async throws {
        let f = try fixture(), service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        XCTAssertEqual(initial.homeName, "Home")
        _ = try await addHome(f, named: "Lake House")
        let graph = try XCTUnwrap(HomeDiscoveryService(persistence: f.persistence).discover().homes
            .first { $0.graph.householdID == f.householdID }?.graph)
        let storeURL = f.directory.appendingPathComponent("store.sqlite")
        try LocalHomeDeletionJournal(storeURL: storeURL).retain(HomeDeletionCommand(id: UUID(),
            target: .local(graph: graph, storeURL: storeURL), homeName: "Home", preparedAt: Date(),
            objectURIs: [graph.rootURI]))
        let moved = try await service.load(storeID: nil)
        XCTAssertEqual(moved.homeName, "Lake House", "A deleted home is never kept")
        XCTAssertEqual(moved.availability, .ready)
        let relaunched = adapter(f)
        let reopened = try await relaunched.load(storeID: nil)
        XCTAssertEqual(reopened.homeName, "Lake House", "The move is saved as the Watch's choice")
    }

    func testLostSavedHomeMovesButReadOnlyHomeIsKept() async throws {
        let f = try fixture()
        f.persistence.homeNativeShares = OfflineParticipantShares()
        let service = adapter(f)
        _ = try await service.load(storeID: f.storeID)
        _ = try await addHome(f, named: "Lake House")
        let identity = try f.cart.transact(save: false) { repository in
            try XCTUnwrap(repository.nativeAccessIdentity(for: repository.household(f.householdID)))
        }
        let access = f.persistence.homeNativeAccess
        XCTAssertTrue(access.finish(access.begin(identity), access: .readOnly))
        let readOnly = try await service.load(storeID: nil)
        XCTAssertEqual(readOnly.homeName, "Home", "Read-only access keeps the home")
        XCTAssertTrue(access.finish(access.begin(identity), access: .lost))
        let lost = try await service.load(storeID: nil)
        XCTAssertEqual(lost.homeName, "Lake House", "A left or lost home is not kept")
    }

    func testMissingSavedHomeWithNothingRetainedMovesToAnotherHome() async throws {
        let f = try fixture(), service = adapter(f)
        _ = try await service.load(storeID: f.storeID)
        _ = try await addHome(f, named: "Lake House")
        try await Task.detached(priority: .userInitiated) {
            try f.persistence.writer.performAndWait {
                let request = Household.fetchRequest()
                request.predicate = NSPredicate(format: "id == %@", f.householdID as NSUUID)
                for home in try f.persistence.writer.fetch(request) {
                    if let list = home.groceryList { f.persistence.writer.delete(list) }
                    f.persistence.writer.delete(home)
                }
                try f.persistence.writer.save()
            }
        }.value
        let moved = try await service.load(storeID: nil)
        XCTAssertEqual(moved.homeName, "Lake House", "Previously this showed Set up Shopping forever")
    }

    func testMissingSavedHomeWithNothingRetainedAndNoOtherHomeShowsSetup() async throws {
        let f = try fixture(), service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        XCTAssertEqual(initial.availability, .ready)
        try await Task.detached(priority: .userInitiated) {
            try f.persistence.writer.performAndWait {
                let request = Household.fetchRequest()
                request.predicate = NSPredicate(format: "id == %@", f.householdID as NSUUID)
                for home in try f.persistence.writer.fetch(request) {
                    if let list = home.groceryList { f.persistence.writer.delete(list) }
                    f.persistence.writer.delete(home)
                }
                try f.persistence.writer.save()
            }
        }.value
        let gone = try await service.load(storeID: nil)
        XCTAssertEqual(gone.availability, .setupRequired("Waiting for your household to sync from iCloud. "
            + "Accept a household invitation or finish setup on your iPhone."),
            "With no usable home and nothing retained, the Watch shows Set up Shopping, not Saved Home")
    }

    /// A confirmation opened before another device restored the checkout names the real reason.
    func testStaleRestoreOfAnAlreadyRestoredCheckoutSaysSoNotHomeAccess() async throws {
        let f = try fixture()
        let service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(initial.grocerySections.first?.items.first)
        _ = try await service.execute(.add(token: row.commandToken, quantity: 2))
        let preview = try await service.captureCheckout(storeID: f.storeID)
        let result = try await service.checkout(token: preview.token)
        let confirming = try XCTUnwrap(result.snapshot.recentCheckouts.first)
        XCTAssertTrue(confirming.canRestore)
        let restored = try await service.restore(token: confirming.token)
        XCTAssertFalse(try XCTUnwrap(restored.snapshot.recentCheckouts.first).canRestore)
        do { _ = try await service.restore(token: confirming.token); XCTFail("A second restore must fail") }
        catch { XCTAssertEqual(error as? PersonalCartError, .alreadyRestored) }
        XCTAssertEqual(PersonalCartError.alreadyRestored.localizedDescription, "This purchase was already restored.")
    }

    /// SHOPPING-493: a checkout that will never be sent is not "Sync pending".
    func testRecentlyClearedSaysNotSentAfterLeavingTheHome() async throws {
        let f = try fixture()
        f.persistence.homeNativeShares = OfflineParticipantShares()
        let service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        _ = try await service.execute(.add(token: groceryRow(initial, "Milk").commandToken, quantity: 2))
        let preview = try await service.captureCheckout(storeID: f.storeID)
        let result = try await service.checkout(token: preview.token)
        XCTAssertEqual(result.snapshot.recentCheckouts.first?.summary, "1 purchased · Sync pending")
        try f.cart.blockHomeEffects(householdID: f.householdID, listID: f.listID, share: OfflineParticipantShares.share,
            reason: .left, operationID: UUID())
        let snapshot = try await service.load(storeID: f.storeID)
        XCTAssertEqual(snapshot.recentCheckouts.first?.summary, "1 purchased · Not sent: you left this Home")
    }

    func testRecentlyClearedSummaries() {
        XCTAssertEqual(WatchRecoveryOperation.summary(purchasedCount: 2, restored: false, publication: .published), "2 purchased")
        XCTAssertEqual(WatchRecoveryOperation.summary(purchasedCount: 2, restored: false, publication: .held),
            "2 purchased · Sync pending")
        XCTAssertEqual(WatchRecoveryOperation.summary(purchasedCount: 2, restored: true, publication: .pending), "Purchase restored")
        XCTAssertEqual(WatchRecoveryOperation.summary(purchasedCount: 2, restored: false, publication: .notSent(.homeDeleted)),
            "2 purchased · Not sent: Home deleted")
        XCTAssertEqual(WatchRecoveryOperation.summary(purchasedCount: 1, restored: true,
            publication: .notSent(.lostAccess, undoOnly: true)), "Purchase restored · Undo not sent: access lost")
    }

    /// A durable observation that finishes after the snapshot still blocks Restore.
    func testObservedPermissionLossBlocksCapturedRestoreButAllowsOwnRemoval() async throws {
        let f = try fixture()
        let service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(initial.grocerySections.first?.items.first)
        _ = try await service.execute(.add(token: row.commandToken, quantity: 2))
        let preview = try await service.captureCheckout(storeID: f.storeID)
        let result = try await service.checkout(token: preview.token)
        let recovery = try XCTUnwrap(result.snapshot.recentCheckouts.first)
        XCTAssertTrue(recovery.canRestore)
        try f.cart.recordReadOnlyHome(householdID: f.householdID, listID: f.listID,
            share: OfflineParticipantShares.share, operationID: UUID())
        do { _ = try await service.restore(token: recovery.token); XCTFail("Revoked restore must fail") }
        catch { XCTAssertEqual(error as? PersonalCartError, .permissionDenied) }
        XCTAssertFalse(try XCTUnwrap(f.cart.history(householdID: f.householdID, listID: f.listID).first).restored)
    }

    final class MutableProvider: ShopperSessionProviding, @unchecked Sendable {
        var value: ShopperSession
        init(_ value: ShopperSession) { self.value = value }
        func currentSession() throws -> ShopperSession { value }
    }

    func testAccountSwitchInvalidatesOldPartitionOnceAndNeverExposesItsCart() async throws {
        let f = try fixture()
        let provider = MutableProvider(f.provider.session)
        let service = PersistentWatchShoppingService(persistence: f.persistence, sessionProvider: provider)
        let initial = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(initial.grocerySections.first?.items.first)
        _ = try await service.execute(.add(token: row.commandToken, quantity: 4))
        var invalidations = 0
        service.onChange = { if $0 == .authorityInvalidated { invalidations += 1 } }
        provider.value = try ShopperSession.authenticated(containerIdentifier: "iCloud.shopping.watch-unit",
            environment: "Development", accountRecordName: "bob")
        let switched = try await service.load(storeID: f.storeID)
        guard case .setupRequired = switched.availability else { return XCTFail("Old partition must require account setup") }
        XCTAssertTrue(switched.cartSections.isEmpty)
        _ = try await service.load(storeID: f.storeID)
        XCTAssertEqual(invalidations, 1)
        XCTAssertEqual(try f.cart.entries(householdID: f.householdID, listID: f.listID).count, 1)
    }

    func testRapidAddsWhileWriterIsHeldAreAcceptedAndEachSavedOnce() async throws {
        let f = try fixture()
        let context = f.persistence.container.viewContext
        try context.performAndWait {
            let household = try XCTUnwrap(context.fetch(Household.fetchRequest()).first)
            let list = try XCTUnwrap(household.groceryList)
            for name in ["Bread", "Eggs", "Rice"] {
                let item = Item(context: context); item.id = UUID(); item.name = name; item.notes = ""; item.anyStore = true
                item.household = household
                let need = Need(context: context); need.id = UUID(); need.title = name; need.notes = ""
                need.kind = NeedKind.remembered.rawValue; need.urgency = NeedUrgency.normal.rawValue; need.item = item; need.list = list
            }
            try f.persistence.prepareForSave(context); try context.save()
        }
        let service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        let rows = initial.grocerySections.flatMap(\.items)
        XCTAssertEqual(rows.count, 4)
        let session = WatchShoppingSession(service: service, initialSnapshot: initial)
        let entered = expectation(description: "Writer held")
        let release = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            f.persistence.writer.performAndWait { entered.fulfill(); release.wait() }
        }
        await fulfillment(of: [entered], timeout: 2)
        for row in rows { XCTAssertTrue(session.add(row, quantity: nil), "\(row.name) accepted") }
        XCTAssertEqual(session.snapshot.cartCount, 4)
        XCTAssertTrue(session.snapshot.grocerySections.isEmpty)
        XCTAssertTrue(session.snapshot.cartSections.flatMap(\.items).allSatisfy(\.isSavePending), "No receipt while the writer is held")
        release.signal()
        let clock = ContinuousClock(), deadline = clock.now + .seconds(5)
        while session.snapshot.cartSections.flatMap(\.items).contains(where: \.isSavePending), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertFalse(session.snapshot.cartSections.flatMap(\.items).contains(where: \.isSavePending))
        let entries = try await Task.detached { try f.cart.entries(householdID: f.householdID, listID: f.listID) }.value
        XCTAssertEqual(Set(entries.map(\.needID.uuidString)), Set(rows.map(\.occurrenceID)))
        XCTAssertEqual(entries.count, 4, "Each Add is saved once")
        XCTAssertNil(session.notice?.message)
    }

    private func addGroceries(_ f: Fixture, _ names: [String]) throws {
        let context = f.persistence.container.viewContext
        try context.performAndWait {
            let household = try XCTUnwrap(context.fetch(Household.fetchRequest()).first)
            let list = try XCTUnwrap(household.groceryList)
            for name in names {
                let item = Item(context: context); item.id = UUID(); item.name = name; item.notes = ""; item.anyStore = true
                item.household = household
                let need = Need(context: context); need.id = UUID(); need.title = name; need.notes = ""
                need.kind = NeedKind.remembered.rawValue; need.urgency = NeedUrgency.normal.rawValue; need.item = item; need.list = list
            }
            try f.persistence.prepareForSave(context); try context.save()
        }
    }

    private func holdWriter(_ f: Fixture) async -> DispatchSemaphore {
        let entered = expectation(description: "Writer held")
        let release = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            f.persistence.writer.performAndWait { entered.fulfill(); release.wait() }
        }
        await fulfillment(of: [entered], timeout: 2)
        return release
    }

    private func settle(_ session: WatchShoppingSession, file: StaticString = #filePath, line: UInt = #line,
                        until done: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = clock.now + .seconds(5)
        while !done(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(done(), "Session settled", file: file, line: line)
    }

    func testRapidRemovesOfPendingAddsLeaveNoProblemAndNoEntries() async throws {
        let f = try fixture()
        try addGroceries(f, ["Bread", "Eggs", "Rice"])
        let service = adapter(f)
        let session = WatchShoppingSession(service: service, initialSnapshot: try await service.load(storeID: f.storeID))
        let rows = session.snapshot.grocerySections.flatMap(\.items)
        let release = await holdWriter(f)
        defer { release.signal() }
        for row in rows { XCTAssertTrue(session.add(row, quantity: nil)) }
        for row in rows {
            let pending = try XCTUnwrap(session.snapshot.item(id: row.occurrenceID))
            XCTAssertTrue(pending.isSavePending && pending.canRemove)
            XCTAssertTrue(session.remove(pending), "\(row.name) Remove accepted")
        }
        XCTAssertEqual(session.snapshot.cartCount, 0)
        release.signal()
        try await settle(session) { self.groceriesSaved(session, count: rows.count) }
        let entries = try await Task.detached { try f.cart.entries(householdID: f.householdID, listID: f.listID) }.value
        XCTAssertTrue(entries.isEmpty)
        XCTAssertNil(session.notice?.message)
    }

    func testRemoveFromPendingRowRenderedBeforeAddReceiptLeavesNoProblem() async throws {
        let f = try fixture()
        try addGroceries(f, ["Bread", "Eggs", "Rice"])
        let service = adapter(f)
        let session = WatchShoppingSession(service: service, initialSnapshot: try await service.load(storeID: f.storeID))
        let rows = session.snapshot.grocerySections.flatMap(\.items)
        let release = await holdWriter(f)
        defer { release.signal() }
        for row in rows { XCTAssertTrue(session.add(row, quantity: nil)) }
        // Rows rendered while the adds were saving; the receipts land before the taps.
        let rendered = try rows.map { try XCTUnwrap(session.snapshot.item(id: $0.occurrenceID)) }
        release.signal()
        try await settle(session) { !session.snapshot.cartSections.flatMap(\.items).contains(where: \.isSavePending) }
        for row in rendered {
            XCTAssertTrue(session.remove(row), "\(row.name) Remove accepted")
            XCTAssertFalse(session.snapshot.item(id: row.occurrenceID)?.isInOwnCart ?? false, "Removal is shown at once")
        }
        try await settle(session) { self.groceriesSaved(session, count: rows.count) }
        let entries = try await Task.detached { try f.cart.entries(householdID: f.householdID, listID: f.listID) }.value
        XCTAssertTrue(entries.isEmpty)
        XCTAssertNil(session.notice?.message)
    }

    func testRemoveFromConfirmedRowRenderedBeforeRefreshReadLeavesNoProblem() async throws {
        let f = try fixture()
        try addGroceries(f, ["Bread", "Eggs", "Rice"])
        let service = adapter(f)
        let session = WatchShoppingSession(service: service, initialSnapshot: try await service.load(storeID: f.storeID))
        let rows = session.snapshot.grocerySections.flatMap(\.items)
        for row in rows { XCTAssertTrue(session.add(row, quantity: nil)) }
        try await settle(session) { !session.snapshot.cartSections.flatMap(\.items).contains(where: \.isSavePending) }
        let rendered = try rows.map { try XCTUnwrap(session.snapshot.item(id: $0.occurrenceID)) }
        await session.reload()
        for row in rendered {
            XCTAssertNotEqual(session.snapshot.item(id: row.occurrenceID)?.commandToken, row.commandToken, "The read minted new tokens")
        }
        for row in rendered {
            XCTAssertTrue(session.remove(row), "\(row.name) Remove accepted")
            XCTAssertFalse(session.snapshot.item(id: row.occurrenceID)?.isInOwnCart ?? false, "Removal is shown at once")
        }
        try await settle(session) { self.groceriesSaved(session, count: rows.count) }
        let entries = try await Task.detached { try f.cart.entries(householdID: f.householdID, listID: f.listID) }.value
        XCTAssertTrue(entries.isEmpty)
        XCTAssertNil(session.notice?.message)
    }

    func testRemoveFromPendingRowAfterAnotherDeviceChangedMembershipStillReportsConflict() async throws {
        let f = try fixture()
        let service = adapter(f)
        let session = WatchShoppingSession(service: service, initialSnapshot: try await service.load(storeID: f.storeID))
        let row = try XCTUnwrap(session.snapshot.grocerySections.flatMap(\.items).first)
        let release = await holdWriter(f)
        defer { release.signal() }
        XCTAssertTrue(session.add(row, quantity: nil))
        let rendered = try XCTUnwrap(session.snapshot.item(id: row.occurrenceID))
        release.signal()
        try await settle(session) { !(session.snapshot.item(id: row.occurrenceID)?.isSavePending ?? true) }
        // The shopper's phone changes the same membership before the Watch tap arrives.
        let phoneEntry = try await Task.detached { try XCTUnwrap(f.cart.entries(householdID: f.householdID, listID: f.listID).first) }.value
        _ = try await Task.detached { try f.cart.setQuantity(4, token: phoneEntry.token) }.value
        XCTAssertTrue(session.remove(rendered))
        // The failed call stays uncertain until its reconciling read shows the phone's change.
        try await settle(session) { session.notice == .failure(PersonalCartError.staleEntry.localizedDescription) }
        try await settle(session) { session.snapshot.item(id: row.occurrenceID)?.quantity == 4 }
        let entries = try await Task.detached { try f.cart.entries(householdID: f.householdID, listID: f.listID) }.value
        XCTAssertEqual(entries.map(\.quantity), [4], "The phone's newer membership is kept")
    }

    func testAddFromRowRenderedBeforeRefreshReadIsShownAndSavedOnce() async throws {
        let f = try fixture()
        let context = f.persistence.container.viewContext
        try context.performAndWait {
            let household = try XCTUnwrap(context.fetch(Household.fetchRequest()).first)
            let list = try XCTUnwrap(household.groceryList)
            let item = Item(context: context); item.id = UUID(); item.name = "Bread"; item.notes = ""; item.anyStore = true
            item.household = household
            let need = Need(context: context); need.id = UUID(); need.title = "Bread"; need.notes = ""
            need.kind = NeedKind.remembered.rawValue; need.urgency = NeedUrgency.normal.rawValue; need.item = item; need.list = list
            try f.persistence.prepareForSave(context); try context.save()
        }
        let service = adapter(f)
        let session = WatchShoppingSession(service: service)
        await session.reload(storeID: f.storeID)
        let rendered = try XCTUnwrap(session.snapshot.grocerySections.flatMap(\.items).first { $0.name == "Bread" })
        // The read after a drained queue replaces every token before the next render.
        await session.reload()
        let current = try XCTUnwrap(session.snapshot.item(id: rendered.occurrenceID))
        XCTAssertNotEqual(current.commandToken, rendered.commandToken, "Each read mints a new token")
        XCTAssertTrue(session.add(rendered, quantity: 2))
        XCTAssertTrue(session.snapshot.item(id: rendered.occurrenceID)?.isSavePending ?? false, "The tap is shown at once")
        XCTAssertFalse(session.add(rendered, quantity: 2), "A repeat tap from the same row is idempotent")
        let clock = ContinuousClock(), deadline = clock.now + .seconds(5)
        while session.snapshot.item(id: rendered.occurrenceID)?.isSavePending ?? false, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        let saved = try XCTUnwrap(session.snapshot.item(id: rendered.occurrenceID))
        XCTAssertTrue(saved.isInOwnCart && !saved.isSavePending)
        XCTAssertEqual(saved.quantity, 2)
        let entries = try await Task.detached { try f.cart.entries(householdID: f.householdID, listID: f.listID) }.value
        XCTAssertEqual(entries.map(\.needID.uuidString), [rendered.occurrenceID], "Saved once")
        XCTAssertNil(session.notice?.message)
    }

    func testStoreCountsUseAllPendingOccurrencesAndCanonicalPurchaseRules() async throws {
        let f = try fixture(), service = adapter(f)
        let context = f.persistence.container.viewContext
        try context.performAndWait {
            let household = try XCTUnwrap(context.fetch(Household.fetchRequest()).first)
            let list = try XCTUnwrap(household.groceryList)
            let first = try XCTUnwrap(household.stores?.first { $0.id == f.storeID })
            let second = try XCTUnwrap(household.stores?.first { $0.id == f.otherStoreID })
            let archivedStore = Store(context: context)
            archivedStore.id = UUID(); archivedStore.name = "Archived"; archivedStore.household = household
            archivedStore.isArchived = true
            func add(_ name: String, stores: Set<Store> = [], anyStore: Bool = false,
                     archived: Bool = false, resolved: Bool = true) {
                let item = Item(context: context)
                item.id = resolved ? UUID() : PersistenceModel.unsetID
                item.name = name; item.household = household; item.anyStore = anyStore; item.stores = stores
                let need = Need(context: context)
                need.id = UUID(); need.title = name; need.kind = NeedKind.remembered.rawValue
                need.urgency = NeedUrgency.urgent.rawValue; need.item = item; need.list = list
                need.archived = archived
            }
            // Existing Milk is Any store. Two independent occurrences with the same title
            // must remain two, while multiple store memberships never double-count one.
            add("Same title", stores: [first])
            add("Same title", stores: [first])
            add("Multiple stores", stores: [first, second])
            add("Only second", stores: [second])
            add("Implicit Any store")
            add("Explicit Any store", stores: [first], anyStore: true)
            add("One active restriction", stores: [first, archivedStore])
            add("Archived-only restriction", stores: [archivedStore])
            add("Archived demand", stores: [first], archived: true)
            add("Unresolved explicit restriction", stores: [first], resolved: false)
            try f.persistence.prepareForSave(context)
            try context.save()
        }
        let initial = try await service.load(storeID: nil)
        let first = try XCTUnwrap(initial.stores.first { $0.id == f.storeID })
        let second = try XCTUnwrap(initial.stores.first { $0.id == f.otherStoreID })
        XCTAssertEqual(initial.stores.count, 2)
        XCTAssertEqual(first.mustBuyCount, 3)
        XCTAssertEqual(first.canBuyCount, 4)
        XCTAssertEqual(second.mustBuyCount, 1)
        XCTAssertEqual(second.canBuyCount, 4)
        let atFirst = try await service.load(storeID: f.storeID)
        let atSecond = try await service.load(storeID: f.otherStoreID)
        XCTAssertEqual(atFirst.stores, initial.stores)
        XCTAssertEqual(atSecond.stores, initial.stores)
        XCTAssertNotEqual(atFirst.grocerySections, atSecond.grocerySections)
    }

    func testStoreCountsExcludeOwnCartAndPurchasedDemandButNotAnotherShoppersCart() async throws {
        let f = try fixture(), service = adapter(f)
        let bob = Provider(session: try ShopperSession.authenticated(containerIdentifier: "iCloud.shopping.watch-unit",
            environment: "Development", accountRecordName: "bob"))
        let other = PersonalCartService(persistence: f.persistence, sessionProvider: bob)
        try other.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        let pending = try await service.load(storeID: f.storeID)
        XCTAssertEqual(pending.stores.map(\.canBuyCount), [1, 1])
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        let carted = try await service.load(storeID: f.storeID)
        XCTAssertEqual(carted.stores.map(\.canBuyCount), [0, 0])
        let row = try XCTUnwrap(carted.cartSections.first?.items.first)
        _ = try await service.execute(.remove(token: row.commandToken))
        let uncarted = try await service.load(storeID: f.storeID)
        XCTAssertEqual(uncarted.stores.map(\.canBuyCount), [1, 1])
        let theirs = try other.entries(householdID: f.householdID, listID: f.listID)
        _ = try other.checkout(other.prepareCheckout(tokens: theirs.map(\.token)))
        let purchased = try await service.load(storeID: f.otherStoreID)
        XCTAssertEqual(purchased.stores.map(\.mustBuyCount), [0, 0])
        XCTAssertEqual(purchased.stores.map(\.canBuyCount), [0, 0])
        XCTAssertTrue(purchased.grocerySections.isEmpty)
    }

    func testReadOnlyHomeCountsNothingAndSaysWhyGroceriesAreEmpty() async throws {
        let f = try fixture()
        f.persistence.homeNativeShares = OfflineParticipantShares()
        let service = adapter(f)
        let writable = try await service.load(storeID: f.storeID)
        XCTAssertEqual(writable.stores.map(\.canBuyCount), [1, 1])
        XCTAssertNil(writable.groceriesUnavailableReason)
        let identity = try f.cart.transact(save: false) { repository in
            try XCTUnwrap(repository.nativeAccessIdentity(for: repository.household(f.householdID)))
        }
        XCTAssertTrue(f.persistence.homeNativeAccess.finish(f.persistence.homeNativeAccess.begin(identity), access: .readOnly))
        let readOnly = try await service.load(storeID: f.storeID)
        XCTAssertTrue(readOnly.grocerySections.isEmpty)
        XCTAssertEqual(readOnly.stores.map(\.canBuyCount), [0, 0], "Counts follow the list's rule")
        XCTAssertEqual(readOnly.stores.map(\.mustBuyCount), [0, 0])
        XCTAssertEqual(readOnly.groceriesUnavailableReason,
                       "Household changes are unavailable. Your personal cart and purchases are saved.")
    }

    // SHOPPING-269: local-first. No refresh read completes in these tests, so every
    // visible result comes from the Watch's own durable receipts.

    /// Every grocery row's own save has returned, so each is addable again.
    private func groceriesSaved(_ session: WatchShoppingSession, count: Int) -> Bool {
        let rows = session.snapshot.grocerySections.flatMap(\.items)
        return rows.count == count && rows.allSatisfy { !$0.isSavePending && $0.canAdd }
    }

    private func groceryNames(_ session: WatchShoppingSession) -> [String] {
        session.snapshot.grocerySections.flatMap(\.items).map(\.name).sorted()
    }

    func testRapidAddsThenRemovesReturnToGroceriesWithoutARefreshRead() async throws {
        let f = try fixture()
        try addGroceries(f, ["Bread", "Eggs", "Rice"])
        let service = HeldReadWatchService(adapter(f))
        let session = WatchShoppingSession(service: service, initialSnapshot: try await service.load(storeID: f.storeID))
        let rows = session.snapshot.grocerySections.flatMap(\.items)
        let names = rows.map(\.name).sorted()
        XCTAssertEqual(names, ["Bread", "Eggs", "Milk", "Rice"])
        service.holdReads()
        defer { service.releaseReads() }
        for row in rows { XCTAssertTrue(session.add(row, quantity: nil), "\(row.name) Add accepted") }
        try await settle(session) {
            session.snapshot.cartCount == rows.count && !session.snapshot.cartSections.flatMap(\.items).contains(where: \.isSavePending)
        }
        // The read that follows the drained queue is now in flight and held.
        try await settle(session) { service.heldReads > 0 }
        for row in rows {
            let current = try XCTUnwrap(session.snapshot.item(id: row.occurrenceID))
            XCTAssertTrue(session.remove(current), "\(row.name) Remove accepted")
        }
        XCTAssertEqual(session.snapshot.cartCount, 0, "Removal is shown at once")
        XCTAssertEqual(groceryNames(session), names, "Removed rows are on the list at once")
        try await settle(session) { self.groceriesSaved(session, count: names.count) }
        XCTAssertEqual(service.completedReads, 1, "Only the initial read completed")
        XCTAssertNil(session.notice?.message)
        let entries = try await Task.detached { try f.cart.entries(householdID: f.householdID, listID: f.listID) }.value
        XCTAssertTrue(entries.isEmpty)
        // Each restored row is addable again from its own receipt token.
        let bread = try XCTUnwrap(session.snapshot.grocerySections.flatMap(\.items).first { $0.name == "Bread" })
        XCTAssertTrue(bread.canAdd && !bread.isInOwnCart)
        XCTAssertTrue(session.add(bread, quantity: 2))
        try await settle(session) { session.snapshot.item(id: bread.occurrenceID).map { $0.isInOwnCart && !$0.isSavePending } ?? false }
        XCTAssertEqual(session.snapshot.item(id: bread.occurrenceID)?.quantity, 2)
        XCTAssertNil(session.notice?.message)
        // A later read converges on the same state, with each item exactly once.
        let readsBefore = service.completedReads
        service.releaseReads()
        // The held read predates the receipts and is discarded; the read it requests is adopted.
        try await settle(session) { service.completedReads >= readsBefore + 2 && !service.isReading }
        XCTAssertEqual(groceryNames(session), ["Eggs", "Milk", "Rice"])
        XCTAssertEqual(session.snapshot.cartSections.flatMap(\.items).map(\.name), ["Bread"])
    }

    func testRapidQuantityAndRemovalWithoutReadsSurviveOfflineRelaunch() async throws {
        let f = try fixture()
        try addGroceries(f, ["Bread", "Eggs"])
        let service = HeldReadWatchService(adapter(f))
        let session = WatchShoppingSession(service: service, initialSnapshot: try await service.load(storeID: f.storeID))
        service.holdReads()
        defer { service.releaseReads() }
        func row(_ name: String) throws -> WatchShoppingItem {
            try XCTUnwrap((session.snapshot.cartSections + session.snapshot.grocerySections).flatMap(\.items).first { $0.name == name })
        }
        XCTAssertTrue(session.add(try row("Bread"), quantity: 2))
        XCTAssertTrue(session.add(try row("Eggs"), quantity: nil))
        XCTAssertTrue(session.setQuantity(try row("Bread"), quantity: 3))
        XCTAssertTrue(session.setQuantity(try row("Bread"), quantity: 4))
        XCTAssertTrue(session.remove(try row("Eggs")))
        XCTAssertEqual(try row("Bread").quantity, 4, "The latest quantity is shown at once")
        try await settle(session) {
            ((try? row("Bread")).map { !$0.isSavePending && $0.quantity == 4 } ?? false) && self.groceryNames(session) == ["Eggs", "Milk"]
        }
        XCTAssertEqual(service.completedReads, 1, "Only the initial read completed")
        XCTAssertNil(session.notice?.message)

        // Relaunch from the same SQLite file while native verification never answers.
        let persistence = try PersistenceController(storeURL: f.directory.appendingPathComponent("store.sqlite"))
        let held = HeldWatchAccessRefresh()
        let started = expectation(description: "Network verification held")
        let refresh = Task {
            await persistence.homeAccessRefreshQueue.run(recheckIfRunning: false) { await held.wait { started.fulfill() } }
        }
        await fulfillment(of: [started], timeout: 2)
        let relaunched = PersistentWatchShoppingService(persistence: persistence, sessionProvider: f.provider,
            selectionURL: f.directory.appendingPathComponent("selection.json"), loadRecoveryPolicy: .verifiedBackgroundReplay)
        let recovered = try await relaunched.load(storeID: nil)
        XCTAssertEqual(recovered.selectedStoreID, f.storeID)
        XCTAssertEqual(recovered.cartSections.flatMap(\.items).map(\.name), ["Bread"])
        XCTAssertEqual(recovered.cartSections.flatMap(\.items).first?.quantity, 4)
        XCTAssertEqual(recovered.grocerySections.flatMap(\.items).map(\.name).sorted(), ["Eggs", "Milk"])
        let stillWaiting = await held.isWaiting
        XCTAssertTrue(stillWaiting, "The relaunched read did not wait for the network")
        await held.release()
        _ = await refresh.value
    }

    private func purchaseCount(_ cart: PersonalCartService) throws -> Int {
        try cart.transact(save: false) { repository in
            let request = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
            request.predicate = NSPredicate(format: "kind == %@", "purchase")
            return try repository.context.count(for: request)
        }
    }

    /// SHOPPING-273: a participant's offline checkout keeps purchases out of that
    /// shopper's groceries, across a relaunch, until verified publication converges.
    func testParticipantOfflineCheckoutKeepsPurchasesOutOfGroceriesAcrossRelaunch() async throws {
        let f = try fixture()
        try addGroceries(f, ["Bread"])
        f.persistence.homeNativeShares = OfflineParticipantShares()
        let service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        let milk = try XCTUnwrap(initial.grocerySections.flatMap(\.items).first { $0.name == "Milk" })
        _ = try await service.execute(.add(token: milk.commandToken, quantity: 2))
        let preview = try await service.captureCheckout(storeID: f.storeID)
        let result = try await service.checkout(token: preview.token)
        XCTAssertEqual(result.snapshot.cartCount, 0)
        XCTAssertEqual(result.snapshot.grocerySections.flatMap(\.items).map(\.name), ["Bread"])
        let reloaded = try await service.load(storeID: f.storeID)
        XCTAssertEqual(reloaded.grocerySections.flatMap(\.items).map(\.name), ["Bread"])
        XCTAssertEqual(try purchaseCount(f.cart), 0, "An unverified session never publishes")
        XCTAssertTrue(try XCTUnwrap(f.cart.history(householdID: f.householdID, listID: f.listID).first).pendingPublication)

        // Relaunch from the same SQLite file while native verification never answers.
        let persistence = try PersistenceController(storeURL: f.directory.appendingPathComponent("store.sqlite"))
        let shares = OfflineParticipantShares()
        persistence.homeNativeShares = shares
        let held = HeldWatchAccessRefresh()
        let started = expectation(description: "Network verification held")
        let refresh = Task {
            await persistence.homeAccessRefreshQueue.run(recheckIfRunning: false) { await held.wait { started.fulfill() } }
        }
        await fulfillment(of: [started], timeout: 2)
        let relaunched = PersistentWatchShoppingService(persistence: persistence, sessionProvider: f.provider,
            selectionURL: f.directory.appendingPathComponent("selection.json"), loadRecoveryPolicy: .verifiedBackgroundReplay)
        let recovered = try await relaunched.load(storeID: nil)
        XCTAssertEqual(recovered.selectedStoreID, f.storeID)
        XCTAssertEqual(recovered.cartCount, 0)
        XCTAssertEqual(recovered.grocerySections.flatMap(\.items).map(\.name), ["Bread"])
        XCTAssertEqual(recovered.recentCheckouts.count, 1)
        await held.release()
        _ = await refresh.value

        // Back online and verified: the purchase publishes exactly once.
        let cart = PersonalCartService(persistence: persistence, sessionProvider: f.provider)
        shares.online = true
        let identity = try cart.transact(save: false) { repository in
            try XCTUnwrap(repository.nativeAccessIdentity(for: repository.household(f.householdID)))
        }
        XCTAssertTrue(persistence.homeNativeAccess.finish(persistence.homeNativeAccess.begin(identity), access: .writable))
        try cart.resumePending()
        try cart.resumePending()
        XCTAssertEqual(try purchaseCount(cart), 1)
        let converged = try await relaunched.load(storeID: f.storeID)
        XCTAssertEqual(converged.grocerySections.flatMap(\.items).map(\.name), ["Bread"])
        XCTAssertEqual(converged.cartCount, 0)
        XCTAssertFalse(try XCTUnwrap(cart.history(householdID: f.householdID, listID: f.listID).first).pendingPublication)
    }

    private func recordCount(_ cart: PersonalCartService, kind: String) throws -> Int {
        try cart.transact(save: false) { repository in
            let request = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
            request.predicate = NSPredicate(format: "kind == %@", kind)
            return try repository.context.count(for: request)
        }
    }

    /// A record another device wrote that hasn't finished importing: no identity or payload yet.
    private func importPartialRecord(_ f: Fixture, kind: String) throws {
        let context = f.persistence.container.viewContext
        try context.performAndWait {
            let record = HouseholdCartRecord(context: context)
            record.id = PersistenceModel.unsetID
            record.kind = kind
            record.household = try XCTUnwrap(context.fetch(Household.fetchRequest()).first { $0.id == f.householdID })
            try context.save()
        }
    }

    private func importPartialNeed(_ f: Fixture) throws {
        let context = f.persistence.container.viewContext
        try context.performAndWait {
            let list = try XCTUnwrap(context.fetch(GroceryList.fetchRequest()).first { $0.id == f.listID })
            let need = Need(context: context); need.id = PersistenceModel.unsetID; need.title = "Arriving"; need.notes = ""
            need.kind = NeedKind.oneTime.rawValue; need.urgency = NeedUrgency.normal.rawValue; need.list = list
            try context.save()
        }
    }

    private func groceryRow(_ snapshot: WatchShoppingSnapshot, _ name: String) throws -> WatchShoppingItem {
        try XCTUnwrap(snapshot.grocerySections.flatMap(\.items).first { $0.name == name }, "\(name) in groceries")
    }

    private func cartRow(_ snapshot: WatchShoppingSnapshot, _ name: String) throws -> WatchShoppingItem {
        try XCTUnwrap(snapshot.cartSections.flatMap(\.items).first { $0.name == name }, "\(name) in cart")
    }

    private enum OfflineRole { case owner, participant }

    private func relaunch(_ f: Fixture, shares: OfflineParticipantShares?) throws -> PersistenceController {
        let persistence = try PersistenceController(storeURL: f.directory.appendingPathComponent("store.sqlite"))
        if let shares { persistence.homeNativeShares = shares }
        return persistence
    }

    /// SHOPPING-279: with share verification never answering and another shopper's
    /// presence still importing, every Watch action works from local durable state
    /// across relaunches, and verification's later success publishes exactly once.
    private func assertOfflineShopping(as role: OfflineRole) async throws {
        let f = try fixture()
        try addGroceries(f, ["Bread"])
        try importPartialRecord(f, kind: "presence")
        if role == .participant { f.persistence.homeNativeShares = OfflineParticipantShares() }
        let service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        _ = try await service.execute(.add(token: groceryRow(initial, "Milk").commandToken, quantity: 2))
        var snapshot = try await service.execute(.add(token: groceryRow(initial, "Bread").commandToken, quantity: nil))
        snapshot = try await service.execute(.setQuantity(token: cartRow(snapshot, "Milk").commandToken, quantity: 3))
        snapshot = try await service.execute(.remove(token: cartRow(snapshot, "Bread").commandToken))
        XCTAssertEqual(snapshot.grocerySections.flatMap(\.items).map(\.name), ["Bread"])
        XCTAssertTrue(snapshot.canCheckout)
        let preview = try await service.captureCheckout(storeID: f.storeID)
        XCTAssertEqual(preview.rows.map(\.name), ["Milk"])
        let result = try await service.checkout(token: preview.token)
        XCTAssertEqual(result.snapshot.cartCount, 0)
        XCTAssertEqual(result.snapshot.grocerySections.flatMap(\.items).map(\.name), ["Bread"])
        // An owner home needs no native verification, so the outbox publishes its
        // purchase after checkout returns (SHOPPING-287); a participant's purchase
        // waits for verification.
        let deadline = ContinuousClock.now + .seconds(10)
        while role == .owner, try recordCount(f.cart, kind: "purchase") == 0, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(try recordCount(f.cart, kind: "purchase"), role == .owner ? 1 : 0)

        // Relaunch from the same SQLite file while native verification never answers.
        let shares = OfflineParticipantShares()
        let persistence = try relaunch(f, shares: role == .participant ? shares : nil)
        let held = HeldWatchAccessRefresh()
        let started = expectation(description: "Network verification held")
        let refresh = Task {
            await persistence.homeAccessRefreshQueue.run(recheckIfRunning: false) { await held.wait { started.fulfill() } }
        }
        await fulfillment(of: [started], timeout: 2)
        let relaunched = PersistentWatchShoppingService(persistence: persistence, sessionProvider: f.provider,
            selectionURL: f.directory.appendingPathComponent("selection.json"), loadRecoveryPolicy: .verifiedBackgroundReplay)
        let recovered = try await relaunched.load(storeID: nil)
        XCTAssertEqual(recovered.selectedStoreID, f.storeID)
        XCTAssertEqual(recovered.cartCount, 0)
        XCTAssertEqual(recovered.grocerySections.flatMap(\.items).map(\.name), ["Bread"])
        let operation = try XCTUnwrap(recovered.recentCheckouts.first)
        XCTAssertTrue(operation.canRestore)
        let restored = try await relaunched.restore(token: operation.token)
        XCTAssertEqual(try cartRow(restored.snapshot, "Milk").quantity, 3)

        // The restore is durable across another relaunch, still unverified.
        let again = PersistentWatchShoppingService(persistence: try relaunch(f, shares: role == .participant ? shares : nil), sessionProvider: f.provider,
            selectionURL: f.directory.appendingPathComponent("selection.json"), loadRecoveryPolicy: .verifiedBackgroundReplay)
        let reopened = try await again.load(storeID: nil)
        XCTAssertEqual(try cartRow(reopened, "Milk").quantity, 3)
        XCTAssertTrue(reopened.canCheckout)
        await held.release()
        _ = await refresh.value

        // Verification later succeeds: the purchase and its retraction publish exactly once.
        let cart = PersonalCartService(persistence: persistence, sessionProvider: f.provider)
        if role == .participant {
            shares.online = true
            let identity = try cart.transact(save: false) { repository in
                try XCTUnwrap(repository.nativeAccessIdentity(for: repository.household(f.householdID)))
            }
            XCTAssertTrue(persistence.homeNativeAccess.finish(persistence.homeNativeAccess.begin(identity), access: .writable))
        }
        try cart.resumePending()
        try cart.resumePending()
        XCTAssertEqual(try recordCount(cart, kind: "purchase"), 1)
        XCTAssertEqual(try recordCount(cart, kind: "retraction"), 1)
        XCTAssertFalse(try XCTUnwrap(cart.history(householdID: f.householdID, listID: f.listID).first).pendingPublication)
    }

    func testOfflineOwnerShopsChecksOutAndRestoresWithoutVerificationOrCompleteImport() async throws {
        try await assertOfflineShopping(as: .owner)
    }

    func testOfflineParticipantShopsChecksOutAndRestoresWithoutVerificationOrCompleteImport() async throws {
        try await assertOfflineShopping(as: .participant)
    }

    /// Share metadata that never imported leaves no native observation, which never blocks.
    func testParticipantWithoutImportedShareMetadataChecksOutAndRestores() async throws {
        let f = try fixture(), service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        _ = try await service.execute(.add(token: groceryRow(initial, "Milk").commandToken, quantity: 2))
        f.persistence.homeNativeShares = UnimportedShares()
        let snapshot = try await service.load(storeID: f.storeID)
        XCTAssertTrue(snapshot.canCheckout)
        let preview = try await service.captureCheckout(storeID: f.storeID)
        let result = try await service.checkout(token: preview.token)
        XCTAssertEqual(result.snapshot.cartCount, 0)
        XCTAssertEqual(try recordCount(f.cart, kind: "purchase"), 0)
        let operation = try XCTUnwrap(result.snapshot.recentCheckouts.first)
        XCTAssertTrue(operation.canRestore)
        let restored = try await service.restore(token: operation.token)
        let milk = try cartRow(restored.snapshot, "Milk")
        let removed = try await service.execute(.remove(token: milk.commandToken))
        XCTAssertEqual(removed.cartCount, 0)
    }

    /// Records still importing withhold only what they describe, never the whole cart.
    func testIncompleteImportsDegradeWhatTheyDescribeNeverTheWholeCart() async throws {
        let f = try fixture()
        try addGroceries(f, ["Bread"])
        let service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        _ = try await service.execute(.add(token: groceryRow(initial, "Milk").commandToken, quantity: 2))
        try importPartialNeed(f)
        var snapshot = try await service.load(storeID: f.storeID)
        XCTAssertEqual(snapshot.cartSections.flatMap(\.items).map(\.name), ["Milk"])
        XCTAssertEqual(snapshot.grocerySections.flatMap(\.items).map(\.name), ["Bread"])
        XCTAssertTrue(snapshot.canCheckout)
        try importPartialRecord(f, kind: "purchase")
        snapshot = try await service.load(storeID: f.storeID)
        XCTAssertEqual(snapshot.cartSections.flatMap(\.items).map(\.name), ["Milk"])
        XCTAssertTrue(snapshot.grocerySections.isEmpty)
        XCTAssertTrue(snapshot.syncStatus.details.contains("Some household items are still arriving. Your cart is saved."))
        let changed = try await service.execute(.setQuantity(token: cartRow(snapshot, "Milk").commandToken, quantity: 4))
        XCTAssertEqual(try cartRow(changed, "Milk").quantity, 4)
        let removed = try await service.execute(.remove(token: cartRow(changed, "Milk").commandToken))
        XCTAssertEqual(removed.cartCount, 0)
    }

    /// Checkout and Restore read only local durable state, so neither waits for a
    /// refresh read held behind CloudKit import or export.
    func testCheckoutAndRestoreNeverWaitForAHeldRefreshRead() async throws {
        let f = try fixture()
        let base = adapter(f)
        let service = HeldReadWatchService(base)
        let initial = try await base.load(storeID: f.storeID)
        let session = WatchShoppingSession(service: service, initialSnapshot: initial)
        service.holdReads()
        let added = await session.perform(.add(token: try groceryRow(initial, "Milk").commandToken, quantity: 2))
        XCTAssertTrue(added)
        try await settle(session) { service.heldReads == 1 }
        XCTAssertTrue(session.snapshot.canCheckout)
        let checkout = Task { await session.prepareCheckout() }
        try await settle(session) { session.checkoutPreview != nil }
        await checkout.value
        let preview = try XCTUnwrap(session.checkoutPreview)
        await session.confirmCheckout(preview)
        let result = try XCTUnwrap(session.result)
        XCTAssertEqual(session.snapshot.cartCount, 0)
        let operation = try XCTUnwrap(result.snapshot.recentCheckouts.first)
        XCTAssertEqual(service.completedReads, 0, "No refresh read completed")
        let restore = Task { await session.restore(operation) }
        try await settle(session) { session.result?.title == "Restore saved" }
        await restore.value
        XCTAssertEqual(session.snapshot.cartCount, 1)
        XCTAssertEqual(service.completedReads, 0, "No refresh read completed")
        // The held read began before both results, so it's discarded and reread.
        service.releaseReads()
        try await settle(session) { service.completedReads >= 2 && !session.isBusy }
        XCTAssertEqual(session.snapshot.cartCount, 1)
        XCTAssertEqual(try cartRow(session.snapshot, "Milk").quantity, 2)
    }

    /// SHOPPING-291: a cart remove moves each row to groceries from local state,
    /// before its own local save, a presence publication or an import.
    func testRemovingSeveralCartItemsShowsThemOnTheListBeforeTheirLocalSaves() async throws {
        let f = try fixture()
        try addGroceries(f, ["Bread", "Eggs", "Rice"])
        let needIDs = try await Task.detached {
            try f.cart.transact(save: false) { repository in
                try repository.context.fetch(Need.fetchRequest()).map(\.id)
            }
        }.value
        for needID in needIDs {
            _ = try await Task.detached {
                try f.cart.cart(needID: needID, householdID: f.householdID, listID: f.listID, presencePolicy: .deferred)
            }.value
        }
        let service = adapter(f)
        let session = WatchShoppingSession(service: service, initialSnapshot: try await service.load(storeID: f.storeID))
        let rows = session.snapshot.cartSections.flatMap(\.items)
        XCTAssertEqual(rows.map(\.name).sorted(), ["Bread", "Eggs", "Milk", "Rice"])
        XCTAssertTrue(session.snapshot.grocerySections.isEmpty)
        let release = await holdWriter(f)
        defer { release.signal() }
        let clock = ContinuousClock(), removed = clock.now
        for row in rows { XCTAssertTrue(session.remove(row), "\(row.name) Remove accepted") }
        XCTAssertEqual(session.snapshot.cartCount, 0)
        XCTAssertEqual(groceryNames(session), ["Bread", "Eggs", "Milk", "Rice"], "Removed rows are on the list at once")
        let returned = session.snapshot.grocerySections.flatMap(\.items)
        XCTAssertTrue(returned.allSatisfy { $0.isSavePending && !$0.canAdd }, "A per-item clock until its own save")
        XCTAssertEqual(returned.first { $0.name == "Milk" }?.quantity, 2, "The list shows the need's quantity")
        // Evidence only: how long the list waits once the writer is released after 1 s.
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { release.signal() }
        try await settle(session) { self.groceryNames(session) == ["Bread", "Eggs", "Milk", "Rice"] }
        print("SHOPPING-291 remove-to-list: \(removed.duration(to: clock.now))")
        try await settle(session) {
            session.snapshot.grocerySections.flatMap(\.items).allSatisfy { !$0.isSavePending && $0.canAdd }
        }
        XCTAssertEqual(groceryNames(session), ["Bread", "Eggs", "Milk", "Rice"])
        XCTAssertNil(session.notice?.message)
        let entries = try await Task.detached { try f.cart.entries(householdID: f.householdID, listID: f.listID) }.value
        XCTAssertTrue(entries.isEmpty)
    }

    /// Holds the writer from the moment a checkout intent is saved, as when CloudKit
    /// mirroring takes the coordinator. Only work that needs no writer can finish.
    private func holdWriterAfterIntent(_ f: Fixture) -> DispatchSemaphore {
        let release = DispatchSemaphore(value: 0)
        f.cart.failurePoint = { point in
            guard point == "afterIntent" else { return }
            let entered = DispatchSemaphore(value: 0)
            DispatchQueue.global().async {
                f.persistence.writer.performAndWait { entered.signal(); release.wait() }
            }
            entered.wait()
        }
        return release
    }

    private func finishes<T: Sendable>(_ task: Task<T, Error>, within duration: Duration) async -> Bool {
        let completion = TaskCompletion()
        Task { _ = try? await task.value; completion.done = true }
        let clock = ContinuousClock(), deadline = clock.now + duration
        while !completion.done, clock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        return completion.done
    }

    /// SHOPPING-291: Watch checkout returns once its intent is saved, like the iPhone,
    /// with no publication or full read behind it.
    func testWatchCheckoutReturnsBeforePublicationOrAnotherRead() async throws {
        let f = try fixture()
        try addGroceries(f, ["Bread"])
        let service = adapter(f)
        let session = WatchShoppingSession(service: service, initialSnapshot: try await service.load(storeID: f.storeID))
        let added = await session.perform(.add(token: try groceryRow(session.snapshot, "Milk").commandToken, quantity: nil))
        XCTAssertTrue(added)
        let preview = try await service.captureCheckout(storeID: f.storeID)
        let release = holdWriterAfterIntent(f)
        defer { release.signal() }
        let clock = ContinuousClock(), started = clock.now
        let checkout = Task { try await service.checkout(token: preview.token) }
        let returned = await finishes(checkout, within: .seconds(2))
        print("SHOPPING-291 checkout returned while writer held: \(returned) after \(started.duration(to: clock.now))")
        XCTAssertTrue(returned, "Checkout waits for no writer work after its intent")
        release.signal()
        f.cart.failurePoint = nil
        let result = try await checkout.value
        XCTAssertEqual(result.title, "Checkout saved")
        XCTAssertEqual(result.snapshot.cartCount, 0)
        XCTAssertEqual(result.snapshot.grocerySections.flatMap(\.items).map(\.name), ["Bread"])
        let operation = try XCTUnwrap(result.snapshot.recentCheckouts.first)
        XCTAssertEqual(operation.id, preview.id)
        XCTAssertTrue(operation.canRestore)
        // The patched result matches the next full read, and the outbox publishes once.
        let read = try await service.load(storeID: f.storeID)
        XCTAssertEqual(read.cartCount, 0)
        XCTAssertEqual(read.grocerySections.flatMap(\.items).map(\.name), ["Bread"])
        XCTAssertEqual(read.recentCheckouts.map(\.id), [preview.id])
        let deadline = clock.now + .seconds(10)
        while try purchaseCount(f.cart) == 0, clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(try purchaseCount(f.cart), 1)
        // Restore puts the row back in the cart from the restore's own read.
        let restored = try await service.restore(token: operation.token)
        XCTAssertEqual(restored.snapshot.cartSections.flatMap(\.items).map(\.name), ["Milk"])
        XCTAssertEqual(restored.snapshot.recentCheckouts.first?.summary, "Purchase restored")
        XCTAssertEqual(restored.snapshot.recentCheckouts.first?.canRestore, false)
        // A restored row removed before any read returns to groceries.
        let restoredRow = try cartRow(restored.snapshot, "Milk")
        XCTAssertEqual(restoredRow.returnedToList(unconfirmed: false)?.occurrenceID, restoredRow.occurrenceID)
        let removal = try await service.commit(.remove(token: restoredRow.commandToken))
        guard case .item(_, let groceryRow, _) = removal else { return XCTFail("Expected removal receipt") }
        XCTAssertTrue(groceryRow.map { !$0.isInOwnCart && $0.canAdd } ?? false, "Milk is back on the list")
        let reread = try await service.load(storeID: f.storeID)
        XCTAssertEqual(reread.grocerySections.flatMap(\.items).map(\.name).sorted(), ["Bread", "Milk"])
        XCTAssertEqual(reread.recentCheckouts.first?.summary, "Purchase restored")
    }

    /// SHOPPING-291: Buy anyway returns once its intent is saved.
    func testWatchBuyAnywayReturnsBeforePublicationOrAnotherRead() async throws {
        let f = try fixture()
        try f.cart.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        let bob = Provider(session: try ShopperSession.authenticated(containerIdentifier: "iCloud.shopping.watch-unit",
            environment: "Development", accountRecordName: "bob"))
        let other = PersonalCartService(persistence: f.persistence, sessionProvider: bob)
        try other.cart(needID: f.needID, householdID: f.householdID, listID: f.listID)
        _ = try other.checkout(other.prepareCheckout(tokens: other.entries(householdID: f.householdID, listID: f.listID).map(\.token)))
        let service = adapter(f)
        let initial = try await service.load(storeID: f.storeID)
        let row = try XCTUnwrap(initial.cartSections.first?.items.first)
        XCTAssertTrue(row.canBuyAnyway)
        let release = holdWriterAfterIntent(f)
        defer { release.signal() }
        let buying = Task { try await service.execute(.buyAnyway(token: row.commandToken)) }
        let returned = await finishes(buying, within: .seconds(2))
        XCTAssertTrue(returned, "Buy anyway waits for no writer work after its intent")
        release.signal()
        f.cart.failurePoint = nil
        let snapshot = try await buying.value
        XCTAssertTrue(snapshot.cartSections.isEmpty)
        XCTAssertEqual(snapshot.recentCheckouts.count, 1)
        let read = try await service.load(storeID: f.storeID)
        XCTAssertTrue(read.cartSections.isEmpty)
        XCTAssertEqual(read.recentCheckouts.count, 1)
    }

    func testLaterImportFromAnotherDeviceConvergesWithoutLosingOrDuplicatingItems() async throws {
        let f = try fixture()
        try addGroceries(f, ["Bread", "Eggs"])
        let service = HeldReadWatchService(adapter(f))
        let session = WatchShoppingSession(service: service, initialSnapshot: try await service.load(storeID: f.storeID))
        let rows = Dictionary(uniqueKeysWithValues: session.snapshot.grocerySections.flatMap(\.items).map { ($0.name, $0) })
        let bread = try XCTUnwrap(rows["Bread"]), eggs = try XCTUnwrap(rows["Eggs"]), milk = try XCTUnwrap(rows["Milk"])
        service.holdReads()
        XCTAssertTrue(session.add(bread, quantity: 2))
        XCTAssertTrue(session.add(milk, quantity: nil))
        try await settle(session) { session.snapshot.cartCount == 2 && !session.snapshot.cartSections.flatMap(\.items).contains(where: \.isSavePending) }
        XCTAssertTrue(session.remove(try XCTUnwrap(session.snapshot.item(id: milk.occurrenceID))))
        try await settle(session) { self.groceryNames(session) == ["Eggs", "Milk"] }

        // Records the same shopper wrote on the phone while the Watch was offline
        // arrive in the Watch store through a second context, as a managed import does.
        let phone = PersonalCartService(persistence: f.persistence, sessionProvider: f.provider)
        let eggsID = try XCTUnwrap(UUID(uuidString: eggs.occurrenceID))
        let riceID = UUID()
        _ = try await Task.detached {
            try phone.cart(needID: eggsID, householdID: f.householdID, listID: f.listID, initialQuantity: nil, presencePolicy: .deferred)
        }.value
        let context = f.persistence.simulationContext()
        try context.performAndWait {
            let household = try XCTUnwrap(context.fetch(Household.fetchRequest()).first)
            let item = Item(context: context); item.id = UUID(); item.name = "Rice"; item.notes = ""; item.anyStore = true
            item.household = household
            let need = Need(context: context); need.id = riceID; need.title = "Rice"; need.notes = ""
            need.kind = NeedKind.remembered.rawValue; need.urgency = NeedUrgency.normal.rawValue; need.item = item
            need.list = household.groceryList
            try f.persistence.prepareForSave(context); try context.save()
        }
        service.releaseReads()
        service.onChange?(.dataChanged)
        try await settle(session) { self.groceryNames(session) == ["Milk", "Rice"] }
        let cart = session.snapshot.cartSections.flatMap(\.items)
        XCTAssertEqual(cart.map(\.name).sorted(), ["Bread", "Eggs"], "Local and imported memberships each appear once")
        XCTAssertEqual(cart.first { $0.name == "Bread" }?.quantity, 2, "The offline quantity survives the import")
        let entries = try await Task.detached { try f.cart.entries(householdID: f.householdID, listID: f.listID) }.value
        XCTAssertEqual(Set(entries.map(\.needID.uuidString)), Set(cart.map(\.occurrenceID)), "The view matches the durable cart")
        XCTAssertNil(session.notice?.message)
        // The converged rows remain editable from their refreshed tokens.
        XCTAssertTrue(session.remove(try XCTUnwrap(cart.first { $0.name == "Eggs" })))
        try await settle(session) { self.groceryNames(session) == ["Eggs", "Milk", "Rice"] }
        XCTAssertNil(session.notice?.message)
    }
}
