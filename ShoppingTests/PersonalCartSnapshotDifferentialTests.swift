import CoreData
import XCTest
@testable import Shopping

/// The cart snapshot read in one transaction (SHOPPING-545) against the five
/// separate reads it replaced, on generated purchase histories and on each way
/// a read can fail.
final class PersonalCartSnapshotDifferentialTests: XCTestCase {
    private var histories: [PurchaseHistoryFixture] = []

    override func tearDownWithError() throws {
        for history in histories { try history.close() }
        histories = []
        try super.tearDownWithError()
    }

    func testGeneratedHistoriesReadTheSameOfflineOnlineAndPublished() throws {
        for seed in UInt64(1)...4 {
            var options = PurchaseHistoryFixture.Options()
            options.restoresLastTrip = seed % 2 == 1
            options.addsSecondShopperReceipts = seed != 4
            let f = try history(seed: seed, options: options)
            let online = try assertSame(f, "seed \(seed) online").get()
            XCTAssertNil(online.householdError)
            XCTAssertFalse(online.history.isEmpty)
            XCTAssertFalse(online.outstandingNeedIDs.isEmpty)
            try f.setOnline(false)
            try assertSame(f, "seed \(seed) offline")
            try f.setOnline(true)
            f.cart.replayOutbox()
            try assertSame(f, "seed \(seed) published")
        }
    }

    func testAnotherShoppersPresenceReadsTheSame() throws {
        let f = try history(seed: 5)
        let shopper = UUID()
        for (index, needID) in f.standingNeedIDs.enumerated() {
            let first = HouseholdPresenceEvent(id: UUID(), shopperID: shopper, householdID: f.householdID, listID: f.listID,
                needID: needID, quantity: 2, generation: UUID(), evidence: [UUID()], removed: false)
            try f.importHouseholdRecord(id: first.id, kind: "presence", value: first)
            guard index % 2 == 0 else { continue }
            let later = HouseholdPresenceEvent(id: UUID(), shopperID: shopper, householdID: f.householdID, listID: f.listID,
                needID: needID, quantity: nil, generation: first.generation, evidence: first.evidence.union([UUID()]),
                removed: index % 4 == 0)
            try f.importHouseholdRecord(id: later.id, kind: "presence", value: later)
        }
        XCTAssertFalse(try assertSame(f, "presence").get().presence.isEmpty)
    }

    /// Presence is read by shopper, then grocery. An unchanged home then reads the same
    /// array every time, so publishing it tells no observer that it changed (SHOPPING-547).
    func testPresenceIsReadInOneOrder() throws {
        let f = try history(seed: 6)
        let shoppers = (0..<3).map { _ in UUID() }, needIDs = (0..<4).map { _ in UUID() }
        for shopper in shoppers {
            for needID in needIDs {
                let event = HouseholdPresenceEvent(id: UUID(), shopperID: shopper, householdID: f.householdID,
                    listID: f.listID, needID: needID, quantity: 1, generation: UUID(), evidence: [UUID()], removed: false)
                try f.importHouseholdRecord(id: event.id, kind: "presence", value: event)
            }
        }
        let expected = shoppers.map(\.uuidString).sorted().flatMap { shopper in
            needIDs.map(\.uuidString).sorted().map { "\(shopper)/\($0)" }
        }
        func order(_ presence: [PersonalCartPresenceSnapshot]) -> [String] {
            presence.filter { shoppers.contains($0.shopperID) }.map { "\($0.shopperID.uuidString)/\($0.needID.uuidString)" }
        }
        for _ in 0..<3 {
            XCTAssertEqual(order(try f.cart.presence(householdID: f.householdID, listID: f.listID)), expected)
            XCTAssertEqual(order(try f.cart.cartSnapshot(householdID: f.householdID, listID: f.listID).presence), expected)
        }
    }

    func testAHouseholdRecordStillImportingGivesTheSamePartialSnapshot() throws {
        let f = try history(seed: 6)
        let whole = try assertSame(f, "before").get()
        for kind in ["purchase", "retraction", "demand", "presence"] {
            let record = try f.importHouseholdRecord(id: UUID(), kind: kind, payload: nil)
            let partial = try assertSame(f, "importing \(kind)").get()
            XCTAssertNotNil(partial.householdError, kind)
            XCTAssertEqual(partial.entries, whole.entries, kind)
            XCTAssertEqual(partial.history, whole.history, kind)
            try f.removeHouseholdRecord(record)
        }
        XCTAssertEqual(try assertSame(f, "after").get(), whole)
    }

    func testAnUnreadableHouseholdRecordGivesTheSamePartialSnapshot() throws {
        for kind in ["purchase", "retraction", "demand", "presence"] {
            let f = try history(seed: 7)
            try f.importHouseholdRecord(id: UUID(), kind: kind, payload: Data("{".utf8))
            let partial = try assertSame(f, "unreadable \(kind)").get()
            XCTAssertNotNil(partial.householdError, kind)
            XCTAssertFalse(partial.history.isEmpty, kind)
        }
    }

    func testAnUnreadablePrivateRecordFailsBothReadsAlike() throws {
        for kind in ["cart", "checkout", "restore", "published"] {
            let f = try history(seed: 8)
            try insertPersonal(f, kind: kind, payload: Data("{".utf8))
            guard case .failure = try assertSame(f, "unreadable \(kind)") else {
                XCTFail("An unreadable \(kind) record must fail the read"); continue
            }
        }
    }

    func testAnUnreadableAccessLedgerReadsTheSame() throws {
        let f = try history(seed: 9)
        try insertPersonal(f, kind: "homeAccess", payload: Data("{".utf8))
        try assertSame(f, "unreadable access")
        try f.setOnline(false)
        try assertSame(f, "unreadable access offline")
    }

    func testABlockedHomeReadsTheSame() throws {
        let f = try history(seed: 10)
        try f.cart.blockHomeEffects(householdID: f.householdID, listID: f.listID, share: OfflineParticipantShares.share,
            reason: .left, operationID: UUID())
        try assertSame(f, "blocked")
    }

    func testASavedCartInAnotherHomeReadsTheSame() throws {
        let f = try history(seed: 11)
        let other = try f.service.createHousehold(name: "Other home")
        let milk = try f.service.addOneTimeNeed(title: "Milk", householdID: other.householdID, listID: other.listID)
        try f.cart.cart(needID: milk, householdID: other.householdID, listID: other.listID, presencePolicy: .deferred)
        let home = try assertSame(f, "two homes").get()
        XCTAssertEqual(home.recovery?.otherSavedScopes,
                       [PersonalCartScopeSnapshot(householdID: other.householdID, listID: other.listID)])
        // Read from the other home, the history home is the saved one.
        let old = legacySnapshot(f.cart, householdID: other.householdID, listID: other.listID)
        let new = snapshot(f.cart, householdID: other.householdID, listID: other.listID)
        XCTAssertEqual(new, old)
        XCTAssertEqual(try new.get().entries.map(\.needID), [milk])
    }

    /// One transaction whatever the history holds, and work that grows with the
    /// history, not with its square.
    func testTheSnapshotIsOneTransactionOfLinearWork() throws {
        var work: [(new: PersonalCartWorkCounts, old: PersonalCartWorkCounts)] = []
        for trips in [4, 8] {
            let f = try history(seed: 12, trips: trips)
            f.cart.replayOutbox()
            f.drainPublicationQueue()
            let new = counting { _ = self.snapshot(f.cart, householdID: f.householdID, listID: f.listID) }
            let old = counting { _ = self.legacySnapshot(f.cart, householdID: f.householdID, listID: f.listID) }
            print("PersonalCartSnapshot purchases=\(trips * 5) one transaction \(new), five reads \(old)")
            XCTAssertEqual(new.transactions, 1)
            XCTAssertLessThan(new.decodes, old.decodes)
            work.append((new, old))
        }
        XCTAssertLessThanOrEqual(Double(work[1].new.decodes), 2.3 * Double(work[0].new.decodes))
    }

    // MARK: - Support

    private typealias Read = Result<PersonalCartSnapshot, ReadFailure>
    private struct ReadFailure: Error, Equatable { let message: String }

    private func history(seed: UInt64, trips: Int = 4,
                         options: PurchaseHistoryFixture.Options = .init()) throws -> PurchaseHistoryFixture {
        let f = try PurchaseHistoryFixture(trips: trips, itemsPerTrip: 5, seed: seed, options: options)
        histories.append(f)
        return f
    }

    @discardableResult
    private func assertSame(_ f: PurchaseHistoryFixture, _ state: String, file: StaticString = #filePath,
                            line: UInt = #line) throws -> Read {
        f.drainPublicationQueue()
        let old = legacySnapshot(f.cart, householdID: f.householdID, listID: f.listID)
        let new = snapshot(f.cart, householdID: f.householdID, listID: f.listID)
        XCTAssertEqual(new, old, state, file: file, line: line)
        return new
    }

    private func snapshot(_ cart: PersonalCartService, householdID: UUID, listID: UUID) -> Read {
        Result { try cart.cartSnapshot(householdID: householdID, listID: listID) }
            .mapError { ReadFailure(message: $0.localizedDescription) }
    }

    /// `PersonalCartPresentation.readSnapshot` as it was before SHOPPING-545: five
    /// reads, each in its own transaction.
    private func legacySnapshot(_ service: PersonalCartService, householdID: UUID, listID: UUID) -> Read {
        do {
            let entries = try service.entries(householdID: householdID, listID: listID)
            let history = try service.history(householdID: householdID, listID: listID)
            let recovery: PersonalCartRecoverySnapshot?
            do { recovery = try service.legacyRecoverySnapshot(householdID: householdID, listID: listID) }
            catch { recovery = nil }
            do {
                return .success(PersonalCartSnapshot(entries: entries, history: history, recovery: recovery,
                    outstandingNeedIDs: try service.outstandingNeedIDs(householdID: householdID, listID: listID),
                    presence: try service.presence(householdID: householdID, listID: listID), householdError: nil))
            } catch {
                return .success(PersonalCartSnapshot(entries: entries, history: history, recovery: recovery,
                    outstandingNeedIDs: [], presence: [], householdError: error.localizedDescription))
            }
        } catch {
            return .failure(ReadFailure(message: error.localizedDescription))
        }
    }

    private func counting(_ body: () -> Void) -> PersonalCartWorkCounts {
        let before = PersonalCartWorkCounts.current
        body()
        let after = PersonalCartWorkCounts.current
        return PersonalCartWorkCounts(decodes: after.decodes - before.decodes,
                                      transactions: after.transactions - before.transactions)
    }

    private func insertPersonal(_ f: PurchaseHistoryFixture, kind: String, payload: Data?) throws {
        try f.cart.transact { repository in
            let record = PersonalCartRecord(context: repository.context)
            repository.context.assign(record, to: try XCTUnwrap(repository.persistence.primaryStore))
            record.id = UUID()
            record.kind = kind
            record.accountBinding = repository.session.accountBinding
            record.payload = payload
        }
    }
}

private extension PersonalCartService {
    /// `recoverySnapshot` as it was before SHOPPING-545.
    func legacyRecoverySnapshot(householdID: UUID, listID: UUID) throws -> PersonalCartRecoverySnapshot {
        let pending: [LegacyCartReviewSnapshot]
        let legacyError: String?
        do {
            pending = try pendingLegacyReview(householdID: householdID, listID: listID)
            legacyError = nil
        } catch {
            pending = []
            legacyError = error.localizedDescription
        }
        let otherScopes = try savedCartScopes().filter {
            $0.householdID != householdID || $0.listID != listID
        }
        let earlierHistory = try transact(save: false) { repository in
            let request = ClearOperation.fetchRequest()
            let operations = try repository.context.fetch(request)
            let lists = GroceryList.fetchRequest()
            lists.predicate = NSPredicate(format: "id == %@ AND household.id == %@",
                listID as CVarArg, householdID as CVarArg)
            let candidates = try repository.context.fetch(lists)
            guard candidates.count == 1 else { return false }
            return !ClearOperationSelection.valid(operations, list: candidates[0]).isEmpty
        }
        return PersonalCartRecoverySnapshot(pendingLegacyReview: pending, legacyReviewError: legacyError,
            otherSavedScopes: otherScopes, hasEarlierClearedGroceries: earlierHistory)
    }
}
