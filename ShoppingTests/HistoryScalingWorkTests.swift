import CoreData
import XCTest
@testable import Shopping

/// Gates how the reads behind Groceries, Catalog and the cart grow with a home's
/// purchase history. It counts work (record decodes and cart transactions), never
/// time, so the result is the same on every machine and toolchain.
///
/// The histories are built once for the class and only read, so no test may write
/// to them.
final class HistoryScalingWorkTests: XCTestCase {
    /// The two history sizes every scaling check compares.
    static let purchases = (small: 40, large: 80)
    private static let itemsPerTrip = 10
    private static var fixtures: [Int: PurchaseHistoryFixture] = [:]

    override class func tearDown() {
        for fixture in fixtures.values { try? fixture.close() }
        fixtures = [:]
        super.tearDown()
    }

    static func fixture(purchases: Int) throws -> PurchaseHistoryFixture {
        if let fixture = fixtures[purchases] { return fixture }
        let fixture = try PurchaseHistoryFixture(trips: purchases / itemsPerTrip, itemsPerTrip: itemsPerTrip, seed: 51)
        fixtures[purchases] = fixture
        print("HistoryScaling purchases=\(purchases) build=\(String(format: "%.2f", fixture.buildSeconds))s \(try fixture.recordCounts())")
        return fixture
    }

    /// The work one call of `body` does. Background work can only add to a count,
    /// so the smaller of two runs is the read's own.
    static func work(_ body: () throws -> Void) rethrows -> PersonalCartWorkCounts {
        var least: PersonalCartWorkCounts?
        for _ in 0..<2 {
            let before = PersonalCartWorkCounts.current
            try body()
            let after = PersonalCartWorkCounts.current
            let run = PersonalCartWorkCounts(decodes: after.decodes - before.decodes,
                                             transactions: after.transactions - before.transactions)
            least = PersonalCartWorkCounts(decodes: min(least?.decodes ?? .max, run.decodes),
                                           transactions: min(least?.transactions ?? .max, run.transactions))
        }
        return least ?? PersonalCartWorkCounts()
    }

    /// The reads a visible result waits on, by name.
    static func reads(_ f: PurchaseHistoryFixture) -> [(name: String, read: () throws -> Void)] {
        let h = f.householdID, l = f.listID
        return [
            ("receiptRule", { _ = try f.service.readCommitted { try HouseholdDemandProjection.fulfilledNeedIDs(householdID: h, in: $0) } }),
            ("householdRule", { _ = try f.service.readCommitted {
                try PersonalDemandProjection.fulfilledNeedIDs(householdID: h, persistence: f.persistence, in: $0)
            } }),
            ("shopperRule", { _ = try f.service.readCommitted {
                try PersonalDemandProjection.shopperFulfilledNeedIDs(householdID: h, persistence: f.persistence, in: $0)
            } }),
            ("groceryNeedProjection", { _ = try f.service.groceryNeedProjection(householdID: h, listID: l, filter: GroceryNeedFilter()) }),
            ("catalogListMembership", { _ = try f.service.catalogListMembership(itemIDs: Set(f.itemIDs), householdID: h, listID: l) }),
            ("outstandingNeedIDs", { _ = try f.cart.outstandingNeedIDs(householdID: h, listID: l) }),
            ("cartSnapshot", { _ = try f.cart.cartSnapshot(householdID: h, listID: l) })
        ]
    }

    /// The frozen copy of the rules agrees with production on a history holding every
    /// kind of record the fixture makes, offline and verified.
    func testFrozenOracleMatchesProductionRules() throws {
        for purchases in [Self.purchases.small, Self.purchases.large] {
            let f = try Self.fixture(purchases: purchases)
            defer { try? f.setOnline(false) }
            for online in [false, true] {
                try f.setOnline(online)
                let state = "purchases=\(purchases) online=\(online)"
                let h = f.householdID, persistence = f.persistence
                let rules = try f.service.readCommitted { context in (
                    receipt: try HouseholdDemandProjection.fulfilledNeedIDs(householdID: h, in: context),
                    household: try PersonalDemandProjection.fulfilledNeedIDs(householdID: h, persistence: persistence, in: context),
                    shopper: try PersonalDemandProjection.shopperFulfilledNeedIDs(householdID: h, persistence: persistence, in: context)
                ) }
                let oracle = try f.service.readCommitted { context in (
                    receipt: try LegacyFulfilledNeedsOracle.receiptFulfilledNeedIDs(householdID: h, in: context),
                    household: try LegacyFulfilledNeedsOracle.fulfilledNeedIDs(householdID: h, persistence: persistence, in: context),
                    shopper: try LegacyFulfilledNeedsOracle.shopperFulfilledNeedIDs(householdID: h, persistence: persistence, in: context)
                ) }
                XCTAssertEqual(rules.receipt, oracle.receipt, state)
                XCTAssertEqual(rules.household, oracle.household, state)
                XCTAssertEqual(rules.shopper, oracle.shopper, state)

                // The history exercises each rule's own branch, so equal sets are not vacuous.
                XCTAssertGreaterThanOrEqual(rules.receipt.count, purchases / 2, state)
                XCTAssertTrue(rules.receipt.isSubset(of: rules.household), state)
                XCTAssertTrue(rules.household.isSubset(of: rules.shopper), state)
                XCTAssertTrue(rules.receipt.isDisjoint(with: f.standingNeedIDs),
                              "Stale and retracted receipts fulfil nothing: \(state)")
                // The held checkout has no receipt: only this shopper's view counts it
                // offline, and the household rule joins in once the session is verified.
                XCTAssertEqual(rules.shopper.subtracting(rules.receipt).count, 1, state)
                XCTAssertEqual(rules.household.subtracting(rules.receipt).count, online ? 1 : 0, state)
            }
        }
    }

    /// Prints each read's work at both sizes. The scaling limits arrive with the
    /// refactor that makes each read linear; until then this only records the counts.
    /// The launch line's counts are the store's records by kind.
    func testLaunchRecordCountsMatchTheStore() throws {
        let f = try Self.fixture(purchases: Self.purchases.small)
        let expected = try f.recordCounts()
        let counts = try f.service.readCommitted { try CartRecordCounts(in: $0) }
        XCTAssertEqual(counts.household, expected.household)
        XCTAssertEqual(counts.personal, expected.personal)
        XCTAssertTrue(counts.summary.contains("purchase=\(expected.household["purchase"] ?? 0)"), counts.summary)
        XCTAssertTrue(counts.summary.hasPrefix("household[demand="), counts.summary)
    }

    /// Reads whose work must grow with the history, not with its square.
    static let linearReads: Set<String> = ["receiptRule", "householdRule", "shopperRule", "groceryNeedProjection",
                                            "catalogListMembership", "outstandingNeedIDs", "cartSnapshot"]
    /// Twice the purchases may cost this many times the decodes.
    static let linearLimit = 2.3

    func testReportsWorkAtBothSizes() throws {
        let small = try Self.fixture(purchases: Self.purchases.small)
        let large = try Self.fixture(purchases: Self.purchases.large)
        for f in [small, large] { try f.setOnline(true) }
        defer { for f in [small, large] { try? f.setOnline(false) } }
        for (index, read) in Self.reads(small).enumerated() {
            let atSmall = try Self.work(read.read)
            let atLarge = try Self.work(Self.reads(large)[index].read)
            XCTAssertGreaterThan(atSmall.decodes, 0, "\(read.name) decodes records")
            print(String(format: "HistoryScaling %@ decodes %d -> %d (x%.2f) transactions %d -> %d", read.name,
                         atSmall.decodes, atLarge.decodes, Double(atLarge.decodes) / Double(max(atSmall.decodes, 1)),
                         atSmall.transactions, atLarge.transactions))
            guard Self.linearReads.contains(read.name) else { continue }
            XCTAssertLessThanOrEqual(Double(atLarge.decodes), Self.linearLimit * Double(atSmall.decodes),
                                     "\(read.name) decodes grow faster than the purchase history")
        }
    }
}
