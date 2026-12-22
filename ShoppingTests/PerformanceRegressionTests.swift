import XCTest
@testable import Shopping

final class PerformanceRegressionTests: XCTestCase {
    private final class MeasurementBox: @unchecked Sendable {
        let operation: () throws -> Void
        var result: Result<[TimeInterval], Error>?

        init(operation: @escaping () throws -> Void) {
            self.operation = operation
        }
    }

    private var fixture: ShoppingPreviewEnvironment!

    override func setUpWithError() throws {
        fixture = try ShoppingPreviewFixtures.make(.stress)
    }

    override func tearDown() {
        fixture = nil
    }

    func testStressFixtureProjectionLatency() throws {
        waitForTraceAttachmentIfRequested()
        let service = fixture.service
        let ids = fixture.ids
        let storeID = try XCTUnwrap(ids.storeIDs["store-3"])
        let categoryID = try XCTUnwrap(ids.categoryIDs["category-12"])

        try assertLatency(name: "catalog.all", limit: 0.100) {
            _ = try service.filteredCatalogItemIDs(householdID: ids.householdID, filter: CatalogItemFilter())
        }
        try assertLatency(name: "catalog.filtered", limit: 0.100) {
            _ = try service.filteredCatalogItemIDs(
                householdID: ids.householdID,
                filter: CatalogItemFilter(
                    purchase: PurchaseFilter(selectedStoreID: storeID),
                    text: "item 09",
                    categoryIDs: [categoryID]
                )
            )
        }
        try assertLatency(name: "groceries.all", limit: 0.100) {
            _ = try service.filteredActiveNeedIDs(householdID: ids.householdID, filter: GroceryNeedFilter())
        }
        try assertLatency(name: "groceries.filtered", limit: 0.100) {
            _ = try service.filteredActiveNeedIDs(
                householdID: ids.householdID,
                filter: GroceryNeedFilter(
                    purchase: PurchaseFilter(selectedStoreID: storeID),
                    text: "item 01",
                    categoryID: categoryID,
                    urgency: NeedUrgency.normal.rawValue
                )
            )
        }
    }

    private func waitForTraceAttachmentIfRequested() {
        guard let rawDelay = ProcessInfo.processInfo.environment["SHOPPING_PERFORMANCE_TRACE_DELAY"],
              let delay = TimeInterval(rawDelay), delay > 0 else { return }
        let ready = expectation(description: "Wait for an external trace attachment")
        DispatchQueue.global().asyncAfter(deadline: .now() + delay) {
            ready.fulfill()
        }
        wait(for: [ready], timeout: delay + 1)
    }

    func testStressFixtureBatchPreviewLatency() throws {
        let service = fixture.service
        let ids = fixture.ids
        let selectedIDs = Set(ids.itemIDs.values)
        try assertLatency(name: "catalog.batch-preview", limit: 0.150, iterations: 10) {
            _ = try service.captureManagementBatch(
                entity: .catalogItem,
                action: .delete,
                ids: selectedIDs,
                householdID: ids.householdID,
                listID: ids.listID
            )
        }
    }

    func testCatalogSuggestionMatcherLatency() throws {
        let candidates = (0..<1_000).map { index in
            CatalogSuggestionCandidate(
                id: UUID(uuidString: String(
                    format: "00000000-0000-0000-0000-%012d", index + 1
                ))!,
                name: String(format: "Catalog item %04d", index + 1)
            )
        }
        let expectedID = candidates[998].id
        XCTAssertEqual(
            CatalogSuggestionMatcher.suggestions(
                for: "Catalog item 0999", candidates: candidates
            ).first?.candidate.id,
            expectedID
        )
        try assertLatency(name: "catalog.suggestions", limit: 0.100) {
            _ = CatalogSuggestionMatcher.suggestions(
                for: "Catalog item 0999", candidates: candidates
            )
        }
    }

    // MARK: - Purchase history (SHOPPING-546)

    /// The history sizes the wall-clock gate compares, in purchases.
    static let historyPurchases = (small: 400, large: 800)
    private static let historyItemsPerTrip = 25
    private static var histories: [Int: PurchaseHistoryFixture] = [:]

    override class func tearDown() {
        for history in histories.values { try? history.close() }
        histories = [:]
        super.tearDown()
    }

    /// A verified home with that many purchases and nothing left to publish.
    private static func history(purchases: Int) throws -> PurchaseHistoryFixture {
        if let history = histories[purchases] { return history }
        let history = try PurchaseHistoryFixture(trips: purchases / historyItemsPerTrip,
                                                 itemsPerTrip: historyItemsPerTrip, seed: 51)
        // The fixture defers every cart's presence, so its first replay publishes all of it.
        // That replay belongs to the setup; the benchmarks time a home with nothing left to publish.
        let started = ProcessInfo.processInfo.systemUptime
        try history.setOnline(true)
        history.drainPublicationQueue()
        try history.cart.resumePending()
        let settleSeconds = ProcessInfo.processInfo.systemUptime - started
        histories[purchases] = history
        print(String(format: "SHOPPING_PERF history.build purchases=%d seconds=%.1f settle=%.1f", purchases,
                     history.buildSeconds, settleSeconds) + " \(try history.recordCounts())")
        return history
    }

    /// Worst-case limits at 800 purchases (docs/performance-validation.md). The three reads
    /// that run at about 100 ms are held to the 300 ms budget itself. The cart snapshot and
    /// the re-add run too close to it for a wall-clock gate, and the replay has no budget:
    /// their limits are three times the worst of three local runs, rounded up to 50 ms, and
    /// catch a return to quadratic reads and nothing subtler.
    private static let historyLimits: [String: TimeInterval] = [
        "shopperRule": 0.300,
        "groceryNeedProjection": 0.300,
        "catalogListMembership": 0.300,
        "cartSnapshot": 0.800,
        "catalogSuggestion.readd": 0.750,
        "outbox.resume": 1.000
    ]
    /// Twice the purchases may take this many times as long.
    private static let historyGrowthLimit = 2.6

    func testPurchaseHistoryReadLatency() throws {
        let small = try Self.history(purchases: Self.historyPurchases.small)
        let large = try Self.history(purchases: Self.historyPurchases.large)
        let largeReads = HistoryScalingWorkTests.reads(large)
        for (index, read) in HistoryScalingWorkTests.reads(small).enumerated() {
            guard let limit = Self.historyLimits[read.name] else { continue }
            try assertHistoryLatency(name: read.name, limit: limit, small: read.read, large: largeReads[index].read)
        }
    }

    func testPurchaseHistoryOutboxResumeLatency() throws {
        let small = try Self.history(purchases: Self.historyPurchases.small)
        let large = try Self.history(purchases: Self.historyPurchases.large)
        try assertHistoryLatency(name: "outbox.resume", limit: try XCTUnwrap(Self.historyLimits["outbox.resume"]),
                                 small: { try small.cart.resumePending() }, large: { try large.cart.resumePending() })
    }

    /// Each run adds an item whose last grocery was bought, so the add replaces a purchased occurrence.
    func testPurchaseHistoryReaddLatency() throws {
        let iterations = 10
        func readd(_ f: PurchaseHistoryFixture) throws -> () throws -> Void {
            let membership = try f.service.catalogListMembership(itemIDs: Set(f.tripItemIDs), householdID: f.householdID,
                                                                 listID: f.listID)
            var absent = f.tripItemIDs.filter { membership[$0] == .absent }
            XCTAssertGreaterThan(absent.count, iterations, "Too few bought items to add again")
            let revisions = try f.service.readCommitted { context in
                Dictionary(uniqueKeysWithValues: try context.fetch(Item.fetchRequest()).map { ($0.id, $0.revision) })
            }
            return {
                let itemID = try XCTUnwrap(absent.popLast())
                let result = try f.service.applyCatalogSuggestion(
                    itemID: itemID, itemRevision: try XCTUnwrap(revisions[itemID]), expectedNeedID: nil,
                    expectedNeedRevision: nil, listID: f.listID, householdID: f.householdID,
                    purchaseFilter: PurchaseFilter(), categoryID: nil, textFilter: "", urgentOnly: false, renewCarted: false)
                guard case .added = result else { throw HistoryBenchmarkError.notAddedAgain }
            }
        }
        let name = "catalogSuggestion.readd"
        try assertHistoryLatency(name: name, limit: try XCTUnwrap(Self.historyLimits[name]), iterations: iterations,
                                 small: try readd(Self.history(purchases: Self.historyPurchases.small)),
                                 large: try readd(Self.history(purchases: Self.historyPurchases.large)))
    }

    private func assertHistoryLatency(name: String, limit: TimeInterval, iterations: Int = 20,
                                      small: @escaping () throws -> Void, large: @escaping () throws -> Void) throws {
        let atSmall = try measure(name: "history\(Self.historyPurchases.small).\(name)", iterations: iterations,
                                  operation: small)
        let atLarge = try measure(name: "history\(Self.historyPurchases.large).\(name)", iterations: iterations,
                                  operation: large)
        let growth = atLarge.p50 / atSmall.p50
        print(String(format: "SHOPPING_PERF history.growth.%@ x%.2f", name, growth))
        XCTAssertLessThan(atLarge.worst, limit,
                          "\(name) exceeded the \(Int(limit * 1_000)) ms limit at \(Self.historyPurchases.large) purchases")
        XCTAssertLessThanOrEqual(growth, Self.historyGrowthLimit, "\(name) grows faster than the purchase history")
    }

    private enum HistoryBenchmarkError: Error { case notAddedAgain }

    private struct Latency {
        let p50: TimeInterval
        let p95: TimeInterval
        let worst: TimeInterval
    }

    private func assertLatency(
        name: String,
        limit: TimeInterval,
        iterations: Int = 20,
        operation: @escaping () throws -> Void
    ) throws {
        let latency = try measure(name: name, iterations: iterations, operation: operation)
        XCTAssertLessThan(latency.worst, limit, "\(name) exceeded the \(Int(limit * 1_000)) ms regression limit")
    }

    /// Warms the operation once, then times it off the main thread.
    private func measure(name: String, iterations: Int, operation: @escaping () throws -> Void) throws -> Latency {
        let finished = expectation(description: "Measure \(name) off the main thread")
        let measurement = MeasurementBox(operation: operation)
        DispatchQueue.global(qos: .userInitiated).async {
            measurement.result = Result {
                try measurement.operation()
                var durations: [TimeInterval] = []
                for _ in 0..<iterations {
                    let start = ProcessInfo.processInfo.systemUptime
                    try measurement.operation()
                    durations.append(ProcessInfo.processInfo.systemUptime - start)
                }
                return durations
            }
            finished.fulfill()
        }
        wait(for: [finished], timeout: 300)
        var durations = try XCTUnwrap(measurement.result).get()
        durations.sort()
        let p50Index = min(durations.count - 1, max(0, Int(ceil(Double(durations.count) * 0.50)) - 1))
        let p50 = durations[p50Index]
        let p95Index = min(durations.count - 1, max(0, Int(ceil(Double(durations.count) * 0.95)) - 1))
        let p95 = durations[p95Index]
        let worst = try XCTUnwrap(durations.last)
        print(String(
            format: "SHOPPING_PERF %@ p50=%.3fms p95=%.3fms worst=%.3fms iterations=%d",
            name, p50 * 1_000, p95 * 1_000, worst * 1_000, iterations
        ))
        return Latency(p50: p50, p95: p95, worst: worst)
    }
}
