import CoreData
import XCTest
@testable import Shopping

/// Compares the fulfilled-needs rules with their frozen pre-Phase 51 copy after
/// every step of seeded random histories. A rewrite of the rules is behaviour-neutral
/// when both give the same needs, or refuse with the same error, at every step.
final class FulfilledNeedsDifferentialTests: XCTestCase {
    enum Outcome: Equatable {
        case fulfilled(Set<UUID>)
        case refused(PersonalCartError)
        case failed(String)

        init(_ read: () throws -> Set<UUID>) {
            do { self = .fulfilled(try read()) }
            catch let error as PersonalCartError { self = .refused(error) }
            catch { self = .failed(String(describing: type(of: error))) }
        }
    }

    /// One implementation's answers at one moment.
    struct Answers: Equatable {
        var receipt: Outcome
        var household: Outcome
        var shopper: Outcome
    }

    typealias ReceiptRule = (UUID, NSManagedObjectContext) throws -> Set<UUID>
    typealias PersonalRule = (UUID, PersistenceController, NSManagedObjectContext, ShopperSession?) throws -> Set<UUID>

    struct Rules {
        let receipt: ReceiptRule
        let household: PersonalRule
        let shopper: PersonalRule

        static let production = Rules(receipt: HouseholdDemandProjection.fulfilledNeedIDs(householdID:in:),
                                      household: PersonalDemandProjection.fulfilledNeedIDs,
                                      shopper: PersonalDemandProjection.shopperFulfilledNeedIDs)
        static let oracle = Rules(receipt: LegacyFulfilledNeedsOracle.receiptFulfilledNeedIDs,
                                  household: LegacyFulfilledNeedsOracle.fulfilledNeedIDs,
                                  shopper: LegacyFulfilledNeedsOracle.shopperFulfilledNeedIDs)

        /// Each rule on its own fresh context, as its callers read it.
        func answers(_ f: PurchaseHistoryFixture) -> Answers {
            let h = f.householdID, persistence = f.persistence
            func read(_ rule: @escaping (NSManagedObjectContext) throws -> Set<UUID>) -> Outcome {
                Outcome { try f.service.readCommitted(rule) }
            }
            return Answers(receipt: read { try receipt(h, $0) },
                           household: read { try household(h, persistence, $0, nil) },
                           shopper: read { try shopper(h, persistence, $0, nil) })
        }
    }

    enum Operation: String, CaseIterable {
        case add, addOneTime, edit, ruleChange, cart, uncart, checkout, restore, archive
        case matchingReceipt, staleReceipt, retraction, halfImport, undecodableImport, conflictingImport
        case goOffline, goOnline, resumeOutbox
        case block, grant, readOnly, writable
        case deletion, corruptAccess, foreignCheckout, otherListCheckout

        /// Carting and checking out come up most, so most histories hold purchases.
        var weight: Int {
            switch self {
            case .cart, .checkout: 12
            case .add, .restore, .goOnline, .grant, .writable: 6
            case .block, .readOnly, .deletion, .corruptAccess: 1
            default: 2
            }
        }
    }

    /// A home and the little a random step needs to remember about it.
    final class History {
        let f: PurchaseHistoryFixture
        var generator: PurchaseHistoryFixture.Generator
        let itemIDs: [UUID]
        let storeIDs: [UUID]
        var checkoutIDs: [UUID] = []
        var receiptIDs: [UUID] = []
        /// A broken import that the next step takes away, so the history goes on.
        var brokenImport: NSManagedObjectID?
        /// Private records written past the commands' guards. Each stays a step or more, so they overlap.
        var passingRecords: [UUID] = []

        init(seed: UInt64) throws {
            let home = try PurchaseHistoryFixture()
            f = home
            generator = PurchaseHistoryFixture.Generator(state: seed)
            storeIDs = try (0..<2).map { try home.service.createStore(name: "Store \($0)", householdID: home.householdID) }
            itemIDs = try (0..<6).map { try home.service.createItem(name: "Item \($0)", householdID: home.householdID) }
        }

        private func activeNeeds() throws -> [(id: UUID, revision: Int64)] {
            try f.service.readCommitted { context in
                let request = Need.fetchRequest()
                request.predicate = NSPredicate(format: "archived == NO")
                return try context.fetch(request).map { ($0.id, $0.revision) }.sorted { $0.0.uuidString < $1.0.uuidString }
            }
        }

        private func pick<T>(_ values: [T]) throws -> T {
            guard let value = values.randomElement(using: &generator) else { throw Skipped() }
            return value
        }

        struct Skipped: Error {}

        /// Throws when the step did not apply or the command refused it; the history goes on either way.
        func perform(_ operation: Operation) throws {
            let h = f.householdID, l = f.listID
            switch operation {
            case .add:
                _ = try f.service.addRememberedNeed(itemID: pick(itemIDs), listID: l)
            case .addOneTime:
                try f.service.addOneTimeNeed(title: "One-time \(Int.random(in: 0..<1_000_000, using: &generator))",
                                             householdID: h, listID: l)
            case .edit:
                try f.service.setNeedQuantity(needID: pick(activeNeeds()).id, householdID: h, listID: l,
                                              quantity: Int64.random(in: 1...9, using: &generator))
            case .ruleChange:
                let anyStore = Bool.random(using: &generator)
                try f.service.setPurchaseRules(itemID: pick(itemIDs), anyStore: anyStore,
                                               storeIDs: anyStore ? [] : [pick(storeIDs)])
            case .cart:
                try f.cart.cart(needID: pick(activeNeeds()).id, householdID: h, listID: l, presencePolicy: .deferred)
            case .uncart:
                try f.cart.uncart(pick(f.cart.entries(householdID: h, listID: l)).token, presencePolicy: .deferred)
            case .checkout:
                let entries = try f.cart.entries(householdID: h, listID: l).filter { _ in Int.random(in: 0..<4, using: &generator) > 0 }
                let buyAnyway = Bool.random(using: &generator)
                    ? Set(entries.flatMap { $0.purchaseNotices.map(\.receiptID) }) : []
                let outcome = try f.cart.checkout(f.cart.prepareCheckout(tokens: entries.map(\.token)),
                                                  buyAnywayReceiptIDs: buyAnyway)
                checkoutIDs.append(outcome.operationID)
            case .restore:
                _ = try f.cart.restore(checkoutID: pick(checkoutIDs))
            case .archive:
                let need = try pick(activeNeeds())
                _ = try f.service.removeNeed(needID: need.id, householdID: h, listID: l, expectedRevision: need.revision)
            case .matchingReceipt, .staleReceipt:
                receiptIDs.append(try f.importSecondShopperReceipt(needID: pick(activeNeeds()).id,
                                                                   stale: operation == .staleReceipt))
            case .retraction:
                let id = UUID()
                try f.importHouseholdRecord(id: id, kind: "retraction",
                                            value: HouseholdRetractionEvent(id: id, receiptIDs: [pick(receiptIDs)]))
            case .halfImport:
                brokenImport = try f.importHouseholdRecord(
                    id: Bool.random(using: &generator) ? UUID() : PersistenceModel.unsetID,
                    kind: pick(["purchase", "demand", "retraction"]), payload: nil)
            case .undecodableImport:
                brokenImport = try f.importHouseholdRecord(id: UUID(), kind: pick(["purchase", "demand", "retraction"]),
                                                           payload: Data("{}".utf8))
            case .conflictingImport:
                let events = try f.service.readCommitted { context in
                    try PersonalCartRepository.sharedValues(HouseholdDemandEvent.self, kind: "demand", householdID: h,
                                                            in: context).values.sorted { $0.id.uuidString < $1.id.uuidString }
                }
                let event = try pick(events)
                brokenImport = try f.importHouseholdRecord(id: event.id, kind: "demand", value: HouseholdDemandEvent(
                    id: event.id, householdID: h, listID: l, needID: event.needID, replaces: event.replaces,
                    ancestors: event.ancestors, archived: event.archived, quantity: event.quantity, notes: event.notes,
                    urgency: event.urgency, title: event.title + " (conflict)"))
            case .goOffline:
                guard f.shares.online else { throw Skipped() }
                try f.setOnline(false)
            case .goOnline:
                guard !f.shares.online else { throw Skipped() }
                try f.setOnline(true)
            case .resumeOutbox:
                try f.cart.resumePending()
            case .block:
                try f.cart.blockHomeEffects(householdID: h, listID: l, share: OfflineParticipantShares.share,
                                            reason: Bool.random(using: &generator) ? .left : .revoked, operationID: UUID())
            case .grant:
                try f.cart.grantHomeEffects(householdID: h, listID: l, share: OfflineParticipantShares.share,
                                            observedBlockIDs: f.cart.homeEffectBoundary(householdID: h, listID: l),
                                            operationID: UUID())
            case .readOnly:
                try f.cart.recordReadOnlyHome(householdID: h, listID: l, share: OfflineParticipantShares.share,
                                              operationID: UUID())
            case .writable:
                let restrictions = try f.cart.homePermissionBoundary(householdID: h, listID: l)
                guard !restrictions.isEmpty else { throw Skipped() }
                try f.cart.recordWritableHome(householdID: h, listID: l, share: OfflineParticipantShares.share,
                                              observedRestrictionIDs: restrictions, operationID: UUID())
            case .deletion:
                let root = "x-coredata://differential/Household/p1"
                let graph = HomeGraphIdentity(storeIdentifier: "differential", rootURI: root, householdID: h, listID: l)
                try pass(kind: "homeDeletion") { id in
                    HomeDeletionCommand(id: id, target: .owned(scope: ActiveHomeScope(session: f.session, graph: graph),
                                                               storeURL: URL(fileURLWithPath: "/differential.sqlite"), share: nil),
                                        homeName: "Home", preparedAt: Date(timeIntervalSinceReferenceDate: 0), objectURIs: [root])
                }
            case .corruptAccess:
                let other = ShopperSession(accountBinding: "another-account", shopperID: f.session.shopperID,
                                           containerIdentifier: f.session.containerIdentifier, environment: f.session.environment)
                try pass(kind: "homeAccess") { id in
                    HomeAccessRecord(id: id, scope: HomeEffectScope(session: other, householdID: h, listID: l),
                                     share: OfflineParticipantShares.share, action: .readOnly)
                }
            case .foreignCheckout, .otherListCheckout:
                let intent = try pick(ownCheckouts())
                let foreign = operation == .foreignCheckout
                try pass(kind: "checkout") { id in
                    PersonalCheckoutIntent(token: PersonalCheckoutToken(
                        id: id, accountBinding: foreign ? "another-account" : intent.token.accountBinding,
                        householdID: h, listID: foreign ? l : UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!,
                        storeID: intent.token.storeID, captures: intent.token.captures,
                        homeEffectAuthority: intent.token.homeEffectAuthority), accepted: intent.accepted,
                        buyAnywayReceiptIDs: intent.buyAnywayReceiptIDs, createdAt: intent.createdAt)
                }
            }
        }

        private func ownCheckouts() throws -> [PersonalCheckoutIntent] {
            try f.cart.transact(save: false) { repository in
                try repository.values(PersonalCheckoutIntent.self, kind: "checkout")
                    .sorted { $0.key.uuidString < $1.key.uuidString }.map(\.value)
            }
        }

        private func pass<Value: Codable & Equatable>(kind: String, _ value: (UUID) throws -> Value) throws {
            let id = UUID()
            try f.importPrivateRecord(id: id, kind: kind, value: try value(id))
            passingRecords.append(id)
        }

        /// Ends each passing record with an even chance, before the next step.
        func endPassingRecords() throws {
            for id in passingRecords where Bool.random(using: &generator) {
                try f.removePrivateRecord(id: id)
                passingRecords.removeAll { $0 == id }
            }
        }

        func endBrokenImport() throws {
            guard let brokenImport else { return }
            try f.removeHouseholdRecord(brokenImport)
            self.brokenImport = nil
        }
    }

    /// What the random histories reached, so equal answers are not vacuous.
    struct Reached {
        var applied: [Operation: Int] = [:]
        var fulfilled = 0
        var shopperBeyondHousehold = 0
        var householdBeyondReceipt = 0
        var refused: [PersonalCartError: Int] = [:]
        var failed = 0
        /// The shared records read cleanly and the shopper's own records refused the read.
        var privatelyRefused: [PersonalCartError: Int] = [:]
        var rulesDisagreeOnError = 0

        mutating func note(_ answers: Answers) {
            switch (answers.receipt, answers.household, answers.shopper) {
            case let (.fulfilled(receipt), .fulfilled(household), .fulfilled(shopper)):
                if !receipt.isEmpty { fulfilled += 1 }
                if shopper.count > household.count { shopperBeyondHousehold += 1 }
                if household.count > receipt.count { householdBeyondReceipt += 1 }
            case let (.fulfilled, household, .refused(error)):
                privatelyRefused[error, default: 0] += 1
                if household != .refused(error) { rulesDisagreeOnError += 1 }
            case (.refused(let error), _, _): refused[error, default: 0] += 1
            case (.failed, _, _): failed += 1
            default: break
            }
        }

        mutating func add(_ other: Reached) {
            applied.merge(other.applied, uniquingKeysWith: +)
            refused.merge(other.refused, uniquingKeysWith: +)
            privatelyRefused.merge(other.privatelyRefused, uniquingKeysWith: +)
            rulesDisagreeOnError += other.rulesDisagreeOnError
            fulfilled += other.fulfilled
            shopperBeyondHousehold += other.shopperBeyondHousehold
            householdBeyondReceipt += other.householdBeyondReceipt
            failed += other.failed
        }
    }

    static let histories = 50
    static let operationsPerHistory = 40

    /// Runs the seeded histories, comparing `rules` with `reference` after every step.
    /// One at a time: the commands hop to the main queue, which a test thread waiting on workers would block.
    static func compare(_ rules: Rules, with reference: Rules, operations: [Operation] = Operation.allCases,
                        file: StaticString = #filePath, line: UInt = #line) throws -> Reached {
        let operations = operations.flatMap { Array(repeating: $0, count: $0.weight) }
        var total = Reached()
        for seed in 0..<UInt64(histories) {
            total.add(try run(seed: seed, rules, reference, operations, file: file, line: line))
        }
        return total
    }

    private static func run(seed: UInt64, _ rules: Rules, _ reference: Rules, _ operations: [Operation],
                            file: StaticString, line: UInt) throws -> Reached {
        var reached = Reached()
        let history = try History(seed: seed)
        defer { try? history.f.close() }
        var steps: [String] = []
        for _ in 0..<operationsPerHistory {
            try history.endBrokenImport()
            try history.endPassingRecords()
            guard let operation = operations.randomElement(using: &history.generator) else { continue }
            let applied = (try? history.perform(operation)) != nil
            if applied { reached.applied[operation, default: 0] += 1 }
            steps.append(applied ? operation.rawValue : "(\(operation.rawValue))")
            let expected = reference.answers(history.f), actual = rules.answers(history.f)
            reached.note(expected)
            guard actual == expected else {
                XCTFail("seed \(seed) after \(steps.joined(separator: ", ")): \(actual) is not \(expected)",
                        file: file, line: line)
                break
            }
        }
        return reached
    }

    func testRulesMatchTheFrozenOracleOnRandomHistories() throws {
        let reached = try Self.compare(.production, with: .oracle)
        for operation in Operation.allCases {
            XCTAssertGreaterThan(reached.applied[operation] ?? 0, 0, "No history applied \(operation.rawValue)")
        }
        XCTAssertGreaterThan(reached.fulfilled, 0)
        XCTAssertGreaterThan(reached.shopperBeyondHousehold, 0, "No own checkout was held from the household rule")
        XCTAssertGreaterThan(reached.householdBeyondReceipt, 0, "No own checkout counted before its receipt")
        XCTAssertGreaterThan(reached.refused[.incompleteImport] ?? 0, 0)
        XCTAssertGreaterThan(reached.refused[.corruptRecord] ?? 0, 0)
        XCTAssertGreaterThan(reached.failed, 0, "No undecodable record was read")
        XCTAssertGreaterThan(reached.privatelyRefused[.corruptRecord] ?? 0, 0, "No damaged home access was read")
        XCTAssertGreaterThan(reached.privatelyRefused[.incompleteImport] ?? 0, 0, "No foreign checkout was read")
        XCTAssertGreaterThan(reached.rulesDisagreeOnError, 0, "No checkout of another list was read")
        print("FulfilledNeedsDifferential reached \(reached.applied.map { "\($0.key.rawValue)=\($0.value)" }.sorted().joined(separator: " ")) "
            + "fulfilled=\(reached.fulfilled) shopperBeyondHousehold=\(reached.shopperBeyondHousehold) "
            + "householdBeyondReceipt=\(reached.householdBeyondReceipt) refused=\(reached.refused) failed=\(reached.failed) "
            + "privatelyRefused=\(reached.privatelyRefused) rulesDisagreeOnError=\(reached.rulesDisagreeOnError)")
    }
}
