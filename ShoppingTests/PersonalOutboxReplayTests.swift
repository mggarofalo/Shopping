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
        let work = try replayWork(f)
        XCTAssertEqual(work.transactions, Self.settledTransactions)
        XCTAssertEqual(try rows(f), before)
        XCTAssertEqual(try assertFixedPoint(f), [])
    }

    func testADeletedPresenceRecordIsPublishedAgainAndNothingElse() throws {
        for seed: UInt64 in [5, 6] {
            let f = try history(seed: seed)
            let settled = try identities(f)
            let removed = try delete(f, household: "presence", stride: 2)
            XCTAssertGreaterThan(removed, 0)
            // One publish transaction per need whose record is gone.
            XCTAssertEqual(try replayWork(f).transactions, Self.settledTransactions + removed)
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
            // A checkout and a restore, each in two transactions.
            XCTAssertEqual(try replayWork(f).transactions, Self.settledTransactions + 4)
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
            XCTAssertEqual(try replayWork(f).transactions, Self.settledTransactions + 4)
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
        // The presence need, the checkout and the restore each reach their publish
        // step, which refuses in its first transaction.
        XCTAssertEqual(try replayWork(f).transactions, Self.settledTransactions + 3)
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
        XCTAssertEqual(try replayWork(f).transactions, Self.settledTransactions)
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
        // Only the conflicting need reaches its publish step.
        XCTAssertEqual(try replayWork(f).transactions, Self.settledTransactions + 1)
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
        let small = try replayWork(history(seed: 20, trips: 5))
        let large = try replayWork(history(seed: 20, trips: 10))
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
    private func assertFixedPoint(_ f: PurchaseHistoryFixture, file: StaticString = #filePath,
                                  line: UInt = #line) throws -> [String] {
        let planned = f.cart.replayOutbox().map(Self.describe)
        let before = try rows(f)
        let full = f.cart.legacyReplayOutbox().map(Self.describe)
        XCTAssertEqual(try rows(f), before, "The full pass wrote what the planned pass skipped", file: file, line: line)
        XCTAssertEqual(full, planned, "The full pass reports other failures", file: file, line: line)
        return planned
    }

    private static func describe(_ failure: PersonalOutboxFailure) -> String {
        "\(failure.step.rawValue) \(failure.subjectID?.uuidString ?? "-") \(String(reflecting: failure.error))"
    }

    private func replayWork(_ f: PurchaseHistoryFixture) throws -> PersonalCartWorkCounts {
        f.drainPublicationQueue()
        let before = PersonalCartWorkCounts.current
        f.cart.replayOutbox()
        let after = PersonalCartWorkCounts.current
        return PersonalCartWorkCounts(decodes: after.decodes - before.decodes,
                                      transactions: after.transactions - before.transactions)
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
