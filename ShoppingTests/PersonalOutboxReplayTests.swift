import CoreData
import XCTest
@testable import Shopping

/// SHOPPING-542: a full outbox replay skips the subjects it proves are already
/// written. A full pass is idempotent, so the planned pass is equivalent to it
/// exactly when the unplanned pass, run straight afterwards, writes nothing and
/// reports the same failures. `legacyReplayOutbox` is that unplanned pass: the
/// replay as it was before the plan, kept here as the oracle.
final class PersonalOutboxReplayTests: XCTestCase {
    private var histories: [PurchaseHistoryFixture] = []

    override func tearDownWithError() throws {
        for history in histories { try history.close() }
        histories = []
    }

    // MARK: - Fixed point

    func testAHistoryWithNothingPublishedReplaysToAFixedPoint() throws {
        for seed: UInt64 in [1, 2, 3] {
            let f = try history(seed: seed, settled: false)
            XCTAssertEqual(try identities(f, kind: "presence"), [], "The fixture defers every presence publication")
            XCTAssertEqual(try assertFixedPoint(f), [])
            XCTAssertFalse(try identities(f, kind: "presence").isEmpty)
        }
    }

    func testASettledReplayOpensNoPublishTransaction() throws {
        let f = try history(seed: 4)
        let before = try rows(f)
        XCTAssertEqual(try settledWork(f).transactions, Self.settledTransactions)
        XCTAssertEqual(try rows(f), before)
        XCTAssertEqual(try assertFixedPoint(f), [])
    }

    func testADeletedPresenceRecordIsPublishedAgainAndNothingElse() throws {
        for seed: UInt64 in [5, 6] {
            let f = try history(seed: seed)
            let settled = try identities(f)
            let removed = try delete(f, household: "presence", stride: 2)
            XCTAssertGreaterThan(removed, 0)
            XCTAssertEqual(try kindsWritten(f) { f.cart.replayOutbox() }, Array(repeating: "presence", count: removed))
            XCTAssertEqual(try identities(f), settled)
            XCTAssertEqual(try assertFixedPoint(f), [])
        }
    }

    func testADeletedReceiptIsPublishedAgain() throws {
        for seed: UInt64 in [7, 8] {
            let f = try history(seed: seed)
            let settled = try identities(f)
            XCTAssertEqual(try delete(f, household: "purchase", limit: 1, where: isOwnReceipt(f)), 1)
            XCTAssertEqual(try delete(f, household: "retraction") {
                try PersonalCartCoding.decode(HouseholdRetractionEvent.self, $0.payload).receiptIDs.count > 1
            }, 1, "The restored last trip retracts several receipts")
            // The checkout's and the restore's markers are still there.
            XCTAssertEqual(try kindsWritten(f) { f.cart.replayOutbox() }, ["purchase", "retraction"])
            XCTAssertEqual(try identities(f), settled)
            XCTAssertEqual(try assertFixedPoint(f), [])
        }
    }

    func testAMissingCompletionMarkerIsWrittenAgain() throws {
        for seed: UInt64 in [9, 10] {
            let f = try history(seed: seed)
            let settled = try identities(f)
            XCTAssertEqual(try delete(f, personal: "published", limit: 1), 1)
            XCTAssertEqual(try delete(f, personal: "restorePublished"), 1)
            XCTAssertEqual(try kindsWritten(f) { f.cart.replayOutbox() }, ["published", "restorePublished"])
            XCTAssertEqual(try identities(f), settled)
            XCTAssertEqual(try assertFixedPoint(f), [])
        }
    }

    func testAHomeHeldByNativeAccessWritesNothingUntilAccessReturns() throws {
        let f = try history(seed: 11)
        let settled = try identities(f)
        try removeOneOfEach(f)
        try f.setOnline(false)
        let held = try rows(f)
        XCTAssertEqual(try assertFixedPoint(f), [])
        XCTAssertEqual(try rows(f), held, "A held home publishes nothing")
        XCTAssertEqual(try settledWork(f).transactions, Self.settledTransactions, "No held subject reaches its publish step")
        try f.setOnline(true)
        XCTAssertEqual(try assertFixedPoint(f), [])
        XCTAssertEqual(try identities(f), settled)
    }

    func testAHomeBlockedInTheLedgerWritesNothingAndStillSkipsWhatIsSettled() throws {
        let f = try history(seed: 12)
        try removeOneOfEach(f)
        try f.cart.blockHomeEffects(householdID: f.householdID, listID: f.listID, share: OfflineParticipantShares.share,
            reason: .revoked, operationID: UUID())
        let blocked = try rows(f)
        // The presence need, the checkout and the restore would each be refused by
        // their publish step, so none reaches it.
        XCTAssertEqual(try settledWork(f).transactions, Self.settledTransactions)
        XCTAssertEqual(try rows(f), blocked)
        XCTAssertEqual(try assertFixedPoint(f), [])
    }

    func testACheckoutSavedOfflineStaysHeldAndPublishesOnceOnline() throws {
        let f = try history(seed: 13, settled: false, options: PurchaseHistoryFixture.Options())
        let heldID = try XCTUnwrap(f.heldCheckoutID)
        let marker = PersonalCartCoding.stableID("published", heldID.uuidString)
        XCTAssertEqual(try assertFixedPoint(f), [])
        XCTAssertFalse(try identities(f, kind: "published").contains("published \(marker)"))
        XCTAssertEqual(try identities(f, kind: "presence"), [])
        try f.setOnline(true)
        XCTAssertEqual(try assertFixedPoint(f), [])
        XCTAssertTrue(try identities(f, kind: "published").contains("published \(marker)"))
        XCTAssertEqual(try settledWork(f).transactions, Self.settledTransactions)
    }

    // MARK: - Homes that cannot be published to (SHOPPING-549)

    func testAHomeWhoseHouseholdRowIsGoneWritesNothing() throws {
        let f = try history(seed: 22)
        try deleteHouseholdRow(f)
        let gone = try rows(f)
        XCTAssertFalse(gone.isEmpty, "The private records outlive the home")
        XCTAssertEqual(try assertFixedPoint(f), [])
        XCTAssertEqual(try rows(f), gone)
        XCTAssertEqual(try settledWork(f).transactions, Self.settledTransactions, "No subject of the missing home is retried")
    }

    func testAHomeWithARecordedDeletionWritesNothing() throws {
        let f = try history(seed: 23)
        try removeOneOfEach(f)
        try recordDeletion(f)
        let deleted = try rows(f)
        XCTAssertEqual(try assertFixedPoint(f), [])
        XCTAssertEqual(try rows(f), deleted, "A deleted home publishes nothing")
        XCTAssertEqual(try settledWork(f).transactions, Self.settledTransactions)
    }

    func testTwoHomesInOneAccountAreSettledAndHeldEachOnItsOwn() throws {
        let f = try history(seed: 24)
        let second = try addSecondHome(f)
        XCTAssertEqual(try assertFixedPoint(f), [])
        let settled = try identities(f)
        func presence(of householdID: UUID) throws -> [String] {
            try f.cart.transact(save: false) { repository in
                try PersonalCartRepository.sharedValues(HouseholdPresenceEvent.self, kind: "presence",
                    householdID: householdID, in: repository.context).keys.map(\.uuidString).sorted()
            }
        }
        let firstPresence = try presence(of: f.householdID)
        XCTAssertFalse(try presence(of: second.householdID).isEmpty)
        try f.cart.blockHomeEffects(householdID: second.householdID, listID: second.listID,
            share: OfflineParticipantShares.share, reason: .revoked, operationID: UUID())
        XCTAssertGreaterThan(try delete(f, household: "presence"), firstPresence.count)
        XCTAssertGreaterThan(try delete(f, personal: "published"), f.checkoutIDs.count)
        XCTAssertEqual(try assertFixedPoint(f), [])
        XCTAssertEqual(try presence(of: f.householdID), firstPresence, "The first home publishes again")
        XCTAssertEqual(try presence(of: second.householdID), [], "The blocked home stays held")
        let markers = try identities(f, kind: "published")
        XCTAssertEqual(markers.count, f.checkoutIDs.count, "Only the first home's checkouts complete")
        XCTAssertTrue(Set(markers).isSubset(of: Set(settled)))
        XCTAssertEqual(try settledWork(f).transactions, Self.settledTransactions, "The blocked home's subjects are not retried")
    }

    func testARestoreThatRestoredNothingCompletesWithoutHomeAccess() throws {
        let f = try history(seed: 25)
        let empty = try f.cart.restore(checkoutID: try XCTUnwrap(f.checkoutIDs.last), effects: .deferred)
        XCTAssertTrue(empty.purchasedNeedIDs.isEmpty, "The fixture already restored the last trip")
        f.drainPublicationQueue()
        XCTAssertEqual(try assertFixedPoint(f), [])
        let marker = "restorePublished \(PersonalCartCoding.stableID("restore-published", empty.operationID.uuidString))"
        XCTAssertTrue(try identities(f).contains(marker))
        XCTAssertEqual(try delete(f, personal: "restorePublished"), 2)
        try f.setOnline(false)
        XCTAssertEqual(try assertFixedPoint(f), [])
        XCTAssertEqual(try identities(f, kind: "restorePublished"), [marker], "Only the empty restore needs no access")
        try f.setOnline(true)
        XCTAssertEqual(try assertFixedPoint(f), [])
        XCTAssertEqual(try identities(f, kind: "restorePublished").count, 2)
    }

    func testARestoreWhoseCheckoutIsMissingStaysIncompleteWithoutAFailure() throws {
        let f = try history(seed: 26)
        XCTAssertEqual(try delete(f, personal: "restorePublished"), 1)
        try f.removePrivateRecord(id: try XCTUnwrap(f.checkoutIDs.last))
        // Presence no longer cites the missing checkout, so the replay publishes it anew.
        let failures = try assertFixedPoint(f)
        XCTAssertFalse(failures.contains { $0.hasPrefix("restore ") }, "A restore waits for its checkout: \(failures)")
        XCTAssertEqual(try identities(f, kind: "restorePublished"), [])
        XCTAssertEqual(try assertFixedPoint(f), failures)
    }

    func testACheckoutThatAcceptedNothingWritesOnlyItsMarker() throws {
        let f = try history(seed: 27)
        let needID = try f.service.addOneTimeNeed(title: "Changed bread", householdID: f.householdID, listID: f.listID)
        let receipt = try f.cart.cart(needID: needID, householdID: f.householdID, listID: f.listID, presencePolicy: .deferred)
        let captured = try f.cart.prepareCheckout(tokens: [try XCTUnwrap(receipt.entry?.token)])
        try f.service.setNeedQuantity(needID: needID, householdID: f.householdID, listID: f.listID, quantity: 3)
        let outcome = try f.cart.checkout(captured, effects: .deferred)
        XCTAssertEqual(outcome.purchasedCount, 0)
        f.drainPublicationQueue()
        XCTAssertEqual(try assertFixedPoint(f), [])
        let purchases = try identities(f, kind: "purchase")
        let marker = "published \(PersonalCartCoding.stableID("published", outcome.operationID.uuidString))"
        XCTAssertTrue(try identities(f).contains(marker))
        XCTAssertGreaterThan(try delete(f, personal: "published"), f.checkoutIDs.count)
        XCTAssertEqual(try assertFixedPoint(f), [])
        XCTAssertTrue(try identities(f).contains(marker))
        XCTAssertEqual(try identities(f, kind: "purchase"), purchases)
    }

    func testAPresenceRecordFromTheLegacyProducerIsKept() throws {
        let f = try history(seed: 28)
        let rewritten = try rewritePresenceAsLegacy(f, needID: f.standingNeedIDs[3])
        let legacy = try rows(f)
        XCTAssertEqual(try assertFixedPoint(f), [])
        XCTAssertEqual(try rows(f), legacy, "The legacy record is neither rewritten nor reported")
        XCTAssertEqual(try settledWork(f).transactions, Self.settledTransactions)
        XCTAssertTrue(legacy.contains { $0.hasPrefix("presence \(rewritten) ") })
    }

    func testARetiredCommandAuthorityFailsEveryStepAndSettlesNothing() throws {
        let f = try history(seed: 29)
        let authority = UICommandAuthority()
        let scoped = f.cart.scoped(to: authority)
        XCTAssertEqual(try assertFixedPoint(f, service: scoped), [])
        authority.retire()
        let before = try rows(f)
        let failures = try assertFixedPoint(f, service: scoped)
        XCTAssertEqual(try rows(f), before)
        // Every record is written, yet a retired screen's replay must not call any of them done.
        XCTAssertEqual(failures.filter { $0.hasPrefix("checkout ") }.count, f.checkoutIDs.count)
        XCTAssertEqual(failures.filter { $0.hasPrefix("restore ") }.count, 1)
        XCTAssertTrue(failures.contains { $0.hasPrefix("presence ") })
        XCTAssertTrue(failures.allSatisfy { $0.hasSuffix(String(reflecting: UICommandAuthority.Failure.retired)) }, "\(failures)")
    }

    // MARK: - Failures stay reported

    func testAConflictingPresenceRecordIsReportedByEveryReplay() throws {
        let f = try history(seed: 14)
        var needID: UUID?
        try edit(f, household: "presence") { index, row, _ in
            guard index == 0 else { return }
            let event = try PersonalCartCoding.decode(HouseholdPresenceEvent.self, row.payload)
            needID = event.needID
            row.payload = try PersonalCartCoding.encode(HouseholdPresenceEvent(id: event.id, shopperID: event.shopperID,
                householdID: event.householdID, listID: event.listID, needID: event.needID,
                quantity: (event.quantity ?? 0) + 1, generation: event.generation, evidence: event.evidence,
                removed: event.removed))
        }
        let expected = ["presence \(try XCTUnwrap(needID)) \(String(reflecting: PersonalCartError.corruptRecord))"]
        XCTAssertEqual(try assertFixedPoint(f), expected)
        // Only the conflicting need reaches its publish step, on every replay.
        XCTAssertEqual(try settledWork(f).transactions, Self.settledTransactions + 1)
    }

    func testAConflictingReceiptIsReportedByEveryReplay() throws {
        let f = try history(seed: 15)
        let shopperID = f.session.shopperID
        var checkoutID: UUID?
        try edit(f, household: "purchase") { _, row, _ in
            let event = try PersonalCartCoding.decode(HouseholdPurchaseEvent.self, row.payload)
            guard checkoutID == nil, event.shopperID == shopperID else { return }
            checkoutID = event.checkoutID
            row.payload = try PersonalCartCoding.encode(HouseholdPurchaseEvent(id: event.id, checkoutID: event.checkoutID,
                shopperID: UUID(), householdID: event.householdID, listID: event.listID, capture: event.capture))
        }
        let failures = try assertFixedPoint(f)
        XCTAssertTrue(failures.contains(
            "checkout \(try XCTUnwrap(checkoutID)) \(String(reflecting: PersonalCartError.corruptRecord))"), "\(failures)")
    }

    func testAPrivateRecordStillImportingFailsTheScanAndSettlesNothing() throws {
        let f = try history(seed: 16)
        try insertPersonal(f, kind: "checkout", payload: nil)
        let failures = try assertFixedPoint(f)
        XCTAssertEqual(failures.first, "scan - \(String(reflecting: PersonalCartError.incompleteImport))")
    }

    func testAnUnreadablePrivateCartRecordIsReportedByEveryReplay() throws {
        let f = try history(seed: 17)
        try insertPersonal(f, kind: "cart", payload: Data("{".utf8))
        XCTAssertFalse(try assertFixedPoint(f).isEmpty)
    }

    func testAnUnreadableAccessLedgerIsReportedForEverySubjectItStops() throws {
        let f = try history(seed: 21)
        try insertPersonal(f, kind: "homeAccess", payload: Data("{".utf8))
        let failures = try assertFixedPoint(f)
        // Every record is written, yet no publish step can check the home's access.
        XCTAssertEqual(failures.filter { $0.hasPrefix("checkout ") }.count, f.checkoutIDs.count)
        XCTAssertTrue(failures.contains { $0.hasPrefix("restore ") })
        XCTAssertTrue(failures.contains { $0.hasPrefix("presence ") })
    }

    func testAHouseholdRecordStillImportingHoldsPresenceWithoutAFailure() throws {
        let f = try history(seed: 18)
        XCTAssertEqual(try delete(f, household: "presence", limit: 1), 1)
        let context = f.persistence.simulationContext()
        let householdID = f.householdID
        try context.performAndWait {
            let request = Household.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", householdID as CVarArg)
            // A demand record another device is still sending: no payload yet.
            let record = HouseholdCartRecord(context: context)
            record.id = UUID()
            record.kind = "demand"
            record.household = try XCTUnwrap(context.fetch(request).first)
            try context.save()
        }
        let importing = try rows(f)
        XCTAssertEqual(try assertFixedPoint(f), [])
        XCTAssertEqual(try rows(f), importing)
    }

    // MARK: - The plan's access check

    func testThePlanAnswersHomeAccessAsThePublishStepDoes() throws {
        let f = try history(seed: 19)
        try assertGateMatches(f, "online")
        try f.setOnline(false)
        try assertGateMatches(f, "offline")
        try f.setOnline(true)
        try f.cart.blockHomeEffects(householdID: f.householdID, listID: f.listID, share: OfflineParticipantShares.share,
            reason: .left, operationID: UUID())
        try assertGateMatches(f, "blocked")
        try insertPersonal(f, kind: "homeAccess", payload: Data("{".utf8))
        try assertGateMatches(f, "unreadable ledger")
    }

    // MARK: - Scaling

    /// The replay that finds nothing to publish is what every launch, foreground
    /// and import pays, so its work must grow with the history, not its square.
    func testASettledReplayDoesLinearWorkInAConstantNumberOfTransactions() throws {
        let small = try settledWork(history(seed: 20, trips: 5))
        let large = try settledWork(history(seed: 20, trips: 10))
        print("PersonalOutboxReplayTests settled replay: 20 purchases \(small), 40 purchases \(large)")
        XCTAssertEqual(small.transactions, Self.settledTransactions)
        XCTAssertEqual(large.transactions, Self.settledTransactions)
        XCTAssertLessThanOrEqual(Double(large.decodes), 2.3 * Double(small.decodes))
    }

    // MARK: - Support

    /// Two scans and two plans, whatever the history holds.
    private static let settledTransactions = 4

    /// A home with no held checkout, online, and by default replayed once so that
    /// every receipt, marker and presence record is written.
    private func history(seed: UInt64, trips: Int = 4, settled: Bool = true,
                         options: PurchaseHistoryFixture.Options? = nil) throws -> PurchaseHistoryFixture {
        var online = PurchaseHistoryFixture.Options()
        online.holdsOfflineCheckout = false
        let f = try PurchaseHistoryFixture(trips: trips, itemsPerTrip: 4, seed: seed, options: options ?? online)
        histories.append(f)
        if settled { XCTAssertTrue(f.cart.replayOutbox().isEmpty) }
        return f
    }

    /// Runs the planned replay, then the unplanned one, and requires the second to
    /// change no record and report what the first did. Returns those failures.
    private func assertFixedPoint(_ f: PurchaseHistoryFixture, service: PersonalCartService? = nil,
                                  file: StaticString = #filePath, line: UInt = #line) throws -> [String] {
        let service = service ?? f.cart
        let planned = service.replayOutbox().map(Self.describe)
        let before = try rows(f)
        let full = service.legacyReplayOutbox().map(Self.describe)
        XCTAssertEqual(try rows(f), before, "The full pass wrote what the planned pass skipped", file: file, line: line)
        XCTAssertEqual(full, planned, "The full pass reports other failures", file: file, line: line)
        return planned
    }

    private static func describe(_ failure: PersonalOutboxFailure) -> String {
        "\(failure.step.rawValue) \(failure.subjectID?.uuidString ?? "-") \(String(reflecting: failure.error))"
    }

    /// The work of a replay that leaves the records as they are, so it can run twice.
    /// The counters are process-wide and background work only adds to them: the
    /// smaller of two samples is the replay's own.
    private func settledWork(_ f: PurchaseHistoryFixture) throws -> PersonalCartWorkCounts {
        f.drainPublicationQueue()
        return HistoryScalingWorkTests.work { f.cart.replayOutbox() }
    }

    /// The kinds of the records `replay` writes: rows that did not exist before it.
    private func kindsWritten(_ f: PurchaseHistoryFixture, by replay: () -> Void) throws -> [String] {
        func kinds() throws -> [NSManagedObjectID: String] {
            try f.cart.transact(save: false) { repository in
                let household = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
                let shared = try repository.context.fetch(household).map { ($0.objectID, $0.kind) }
                let personal = try repository.privateRecords().map { ($0.objectID, $0.kind) }
                return Dictionary(uniqueKeysWithValues: shared + personal)
            }
        }
        f.drainPublicationQueue()
        let before = try kinds()
        replay()
        return try kinds().filter { before[$0.key] == nil }.values.sorted()
    }

    /// Every household and private record, byte for byte.
    private func rows(_ f: PurchaseHistoryFixture) throws -> [String] {
        try f.cart.transact(save: false) { repository in
            let household = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
            let shared = try repository.context.fetch(household).map {
                "\($0.kind) \($0.id) \($0.payload?.base64EncodedString() ?? "-")"
            }
            let personal = try repository.privateRecords().map {
                "\($0.kind) \($0.id) \($0.command?.base64EncodedString() ?? "-") \($0.payload?.base64EncodedString() ?? "-")"
            }
            return (shared + personal).sorted()
        }
    }

    /// Which records exist, by kind and ID. A record written again may order a set
    /// differently in its payload; the full pass that follows checks it is equal.
    private func identities(_ f: PurchaseHistoryFixture, kind: String? = nil) throws -> [String] {
        try rows(f).map { $0.split(separator: " ").prefix(2).joined(separator: " ") }
            .filter { kind == nil || $0.hasPrefix("\(kind!) ") }
    }

    /// Changes records of one kind as another device or a lost write would, in a
    /// stable order, outside the app's own commands.
    private func edit(_ f: PurchaseHistoryFixture, household kind: String,
                      _ body: (Int, HouseholdCartRecord, NSManagedObjectContext) throws -> Void) throws {
        let context = f.persistence.simulationContext()
        try context.performAndWait {
            let request = NSFetchRequest<HouseholdCartRecord>(entityName: "HouseholdCartRecord")
            request.predicate = NSPredicate(format: "kind == %@", kind)
            for (index, row) in try context.fetch(request).sorted(by: { $0.id.uuidString < $1.id.uuidString }).enumerated() {
                try body(index, row, context)
            }
            try context.save()
        }
    }

    /// Deletes matching records at every `stride`th place in ID order, up to `limit`.
    @discardableResult
    private func delete(_ f: PurchaseHistoryFixture, household kind: String, limit: Int = .max, stride: Int = 1,
                        where matches: (HouseholdCartRecord) throws -> Bool = { _ in true }) throws -> Int {
        var matched = 0, removed = 0
        try edit(f, household: kind) { _, row, context in
            guard try matches(row) else { return }
            defer { matched += 1 }
            guard matched % stride == 0, removed < limit else { return }
            context.delete(row)
            removed += 1
        }
        return removed
    }

    @discardableResult
    private func delete(_ f: PurchaseHistoryFixture, personal kind: String, limit: Int = .max) throws -> Int {
        let context = f.persistence.simulationContext()
        return try context.performAndWait {
            let request = NSFetchRequest<PersonalCartRecord>(entityName: "PersonalCartRecord")
            request.predicate = NSPredicate(format: "kind == %@", kind)
            let doomed = try context.fetch(request).sorted { $0.id.uuidString < $1.id.uuidString }.prefix(limit)
            doomed.forEach(context.delete)
            try context.save()
            return doomed.count
        }
    }

    private func isOwnReceipt(_ f: PurchaseHistoryFixture) -> (HouseholdCartRecord) throws -> Bool {
        let shopperID = f.session.shopperID
        // The second shopper's receipts are imports this shopper never publishes.
        return { try PersonalCartCoding.decode(HouseholdPurchaseEvent.self, $0.payload).shopperID == shopperID }
    }

    /// One presence record, one of this shopper's receipts and one completion marker.
    private func removeOneOfEach(_ f: PurchaseHistoryFixture) throws {
        XCTAssertEqual(try delete(f, household: "presence", limit: 1), 1)
        XCTAssertEqual(try delete(f, household: "purchase", limit: 1, where: isOwnReceipt(f)), 1)
        XCTAssertEqual(try delete(f, personal: "restorePublished"), 1)
    }

    /// The home's row vanishes, as when the shopper leaves it; the private records stay.
    private func deleteHouseholdRow(_ f: PurchaseHistoryFixture) throws {
        let context = f.persistence.simulationContext()
        let householdID = f.householdID
        try context.performAndWait {
            let request = Household.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", householdID as CVarArg)
            let homes = try context.fetch(request)
            XCTAssertEqual(homes.count, 1)
            homes.forEach(context.delete)
            try context.save()
        }
    }

    /// The permanent deletion record, without running the deletion itself.
    private func recordDeletion(_ f: PurchaseHistoryFixture) throws {
        let homes = try HomeDiscoveryService(persistence: f.persistence).discover().homes
        let graph = try XCTUnwrap(homes.first { $0.graph.householdID == f.householdID }?.graph)
        let command = HomeDeletionCommand(id: UUID(),
            target: .owned(scope: ActiveHomeScope(session: f.session, graph: graph),
                           storeURL: try XCTUnwrap(f.persistence.primaryStore?.url), share: nil),
            homeName: "History home", preparedAt: Date(), objectURIs: [graph.rootURI])
        try f.cart.transact { try $0.retainHomeDeletion(command) }
    }

    /// A second verified home in the same account, with one checkout and one carted
    /// grocery, replayed so that all of it is written.
    private func addSecondHome(_ f: PurchaseHistoryFixture) throws -> (householdID: UUID, listID: UUID) {
        let home = try f.service.createHousehold(name: "Second home")
        let identity = try f.cart.transact(save: false) {
            try $0.nativeAccessIdentity(for: $0.household(home.householdID))
        }
        let gate = f.persistence.homeNativeAccess
        XCTAssertTrue(gate.finish(gate.begin(try XCTUnwrap(identity)), access: .writable))
        for title in ["Second bread", "Second milk"] {
            let needID = try f.service.addOneTimeNeed(title: title, householdID: home.householdID, listID: home.listID)
            _ = try f.cart.cart(needID: needID, householdID: home.householdID, listID: home.listID, presencePolicy: .deferred)
        }
        let tokens = try f.cart.entries(householdID: home.householdID, listID: home.listID).prefix(1).map(\.token)
        let outcome = try f.cart.checkout(f.cart.prepareCheckout(tokens: tokens), effects: .deferred)
        XCTAssertEqual(outcome.purchasedCount, 1)
        f.drainPublicationQueue()
        XCTAssertTrue(f.cart.replayOutbox().isEmpty)
        return (home.householdID, home.listID)
    }

    /// Rewrites a grocery's presence record as earlier app versions wrote it: the same
    /// event under the generation of the edit with the least ID, where the current
    /// producer names the latest. Returns the record's ID.
    ///
    /// The two differ only for a grocery that left the cart after several cart
    /// generations, and only when the least edit ID is not in the last of them. Edit
    /// IDs are random, so the grocery is carted and removed until that is so.
    private func rewritePresenceAsLegacy(_ f: PurchaseHistoryFixture, needID: UUID) throws -> UUID {
        var generations: (legacy: UUID, current: UUID)?
        for _ in 0..<12 where generations == nil {
            let receipt = try f.cart.cart(needID: needID, householdID: f.householdID, listID: f.listID, presencePolicy: .deferred)
            _ = try f.cart.uncart(try XCTUnwrap(receipt.entry?.token), presencePolicy: .deferred)
            let edits = try f.cart.transact(save: false) {
                try $0.values(PersonalCartCommandResult.self, kind: "cart").values.compactMap(\.edit)
                    .filter { $0.snapshot.needID == needID }
            }
            let tips = edits.filter { candidate in !edits.contains { $0.ancestors.contains(candidate.id) } }
            guard let first = edits.min(by: { $0.id.uuidString < $1.id.uuidString })?.snapshot.id,
                  let last = tips.max(by: { $0.id.uuidString < $1.id.uuidString })?.snapshot.id, first != last else { continue }
            generations = (first, last)
        }
        let (legacy, current) = try XCTUnwrap(generations, "Every cart generation of the grocery has one ID")
        XCTAssertTrue(f.cart.replayOutbox().isEmpty)
        var rewritten: [UUID] = []
        try edit(f, household: "presence") { _, row, _ in
            let event = try PersonalCartCoding.decode(HouseholdPresenceEvent.self, row.payload)
            guard event.needID == needID, event.removed, event.generation == current else { return }
            rewritten.append(event.id)
            row.payload = try PersonalCartCoding.encode(HouseholdPresenceEvent(id: event.id, shopperID: event.shopperID,
                householdID: event.householdID, listID: event.listID, needID: event.needID, quantity: event.quantity,
                generation: legacy, evidence: event.evidence, removed: event.removed))
        }
        XCTAssertEqual(rewritten.count, 1, "The grocery's latest presence record")
        return try XCTUnwrap(rewritten.first)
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

    /// Every effect in the history, and one that names no record, asked both ways.
    private func assertGateMatches(_ f: PurchaseHistoryFixture, _ state: String, file: StaticString = #filePath,
                                   line: UInt = #line) throws {
        struct Subject { let kind: HomeEffectKind, id: UUID, householdID: UUID, listID: UUID }
        let (asked, mismatches) = try f.cart.transact(save: false) { repository -> (Int, [String]) in
            let gate = PersonalOutboxPlan.HomeGate(repository: repository)
            func home(_ kind: HomeEffectKind, _ id: UUID) -> Subject {
                Subject(kind: kind, id: id, householdID: f.householdID, listID: f.listID)
            }
            // An effect of each kind that names no record.
            var subjects = [home(.checkout, UUID()), home(.restore, UUID()), home(.cartGeneration, UUID())]
            if let checkouts = try? repository.values(PersonalCheckoutIntent.self, kind: "checkout") {
                subjects += checkouts.keys.map { home(.checkout, $0) }
                // A checkout asked about under another home.
                subjects += checkouts.keys.prefix(1).map {
                    Subject(kind: .checkout, id: $0, householdID: UUID(), listID: f.listID)
                }
            }
            if let restores = try? repository.values(PersonalRestoreIntent.self, kind: "restore") {
                subjects += restores.keys.map { home(.restore, $0) }
            }
            if let results = try? repository.values(PersonalCartCommandResult.self, kind: "cart") {
                subjects += Set(results.values.compactMap(\.edit).map(\.snapshot.token.generation)).map {
                    home(.cartGeneration, $0)
                }
            }
            let mismatches = subjects.compactMap { subject -> String? in
                let planned = Result { try gate.mayPublish(kind: subject.kind, subjectID: subject.id,
                    householdID: subject.householdID, listID: subject.listID) }
                let published = Result { try repository.homeEffectMayPublish(kind: subject.kind, subjectID: subject.id,
                    householdID: subject.householdID, listID: subject.listID) }
                let answers = (String(reflecting: planned), String(reflecting: published))
                return answers.0 == answers.1 ? nil : "\(subject.kind) \(subject.id): \(answers.0) != \(answers.1)"
            }
            return (subjects.count, mismatches)
        }
        XCTAssertGreaterThan(asked, 3, state, file: file, line: line)
        XCTAssertEqual(mismatches, [], state, file: file, line: line)
    }
}

/// The full replay as it was before SHOPPING-542: every checkout, every restore
/// and every need with a cart edit, each through its publish step.
private extension PersonalCartService {
    func legacyReplayOutbox() -> [PersonalOutboxFailure] {
        var failures: [PersonalOutboxFailure] = []
        func attempt(_ step: PersonalOutboxFailure.Step, _ subjectID: UUID?, _ work: () throws -> Void) {
            do { if step == .scan { try work() } else { try legacyQuarantineUnavailable(work) } } catch {
                failures.append(PersonalOutboxFailure(step: step, subjectID: subjectID, error: error))
            }
        }
        var pending: (checkouts: [UUID], restores: [UUID]) = ([], [])
        attempt(.scan, nil) {
            pending = try transact(save: false) { repository in
                let checkouts = try repository.values(PersonalCheckoutIntent.self, kind: "checkout").keys
                let restores = try repository.values(PersonalRestoreIntent.self, kind: "restore").keys
                return (checkouts.sorted { $0.uuidString < $1.uuidString }, restores.sorted { $0.uuidString < $1.uuidString })
            }
        }
        for id in pending.checkouts { attempt(.checkout, id) { try publishCheckout(id: id) } }
        for id in pending.restores { attempt(.restore, id) { try publishRestore(id: id) } }
        var needIDs: [UUID] = []
        attempt(.scan, nil) {
            needIDs = try transact(save: false) { repository in
                Set(try repository.values(PersonalCartCommandResult.self, kind: "cart").values.compactMap(\.edit)
                    .map { $0.snapshot.needID }).sorted { $0.uuidString < $1.uuidString }
            }
        }
        for needID in needIDs { attempt(.presence, needID) { try republishPresence(needIDs: [needID]) } }
        return failures
    }

    private func legacyQuarantineUnavailable(_ publish: () throws -> Void) throws {
        do { try publish() }
        catch let error as PersonalCartError where error == .permissionDenied || error == .unavailable
            || error == .quarantined || error == .incompleteImport { return }
        catch is PersistencePermissionError { return }
    }
}
