import CoreData
import XCTest
@testable import Shopping

/// The add commands read each fulfilled-needs rule once and share it. These tests check
/// every shared answer against a fresh read of the rule at the moment it is used, and
/// hold a batch to a fixed number of rule reads however many groceries it names.
final class CatalogAddFulfilledNeedsTests: XCTestCase {
    static let itemCount = 8

    /// A home and its catalog, with steps named by item so two homes compare.
    final class Home {
        let f: PurchaseHistoryFixture
        var adds: NeedService { f.service }
        let itemIDs: [UUID]
        var checkoutIDs: [UUID] = []

        init(items: Int = CatalogAddFulfilledNeedsTests.itemCount) throws {
            let home = try PurchaseHistoryFixture()
            f = home
            itemIDs = try (0..<items).map { try home.service.createItem(name: "Item \($0)", householdID: home.householdID) }
        }

        private func index(of itemID: UUID?) -> Int { itemID.flatMap(itemIDs.firstIndex) ?? -1 }

        private struct NeedRow {
            let id: UUID, item: Int, revision: Int64, archived: Bool
        }

        private func needs() throws -> [NeedRow] {
            try f.service.readCommitted { context in
                try context.fetch(Need.fetchRequest()).map {
                    NeedRow(id: $0.id, item: self.index(of: $0.item?.id), revision: $0.revision, archived: $0.archived)
                }
            }
        }

        private func items(_ needIDs: [UUID]) throws -> [Int] {
            let rows = try needs()
            return needIDs.map { id in rows.first { $0.id == id }?.item ?? -1 }.sorted()
        }

        /// The groceries and what each rule says of them, named by item so two homes compare.
        func state() throws -> [String] {
            let h = f.householdID, persistence = f.persistence
            let household = try f.service.readCommitted {
                try PersonalDemandProjection.fulfilledNeedIDs(householdID: h, persistence: persistence, in: $0)
            }
            let shopper = try f.service.readCommitted {
                try PersonalDemandProjection.shopperFulfilledNeedIDs(householdID: h, persistence: persistence, in: $0)
            }
            return try needs().filter { !$0.archived }.map {
                "item \($0.item) revision \($0.revision) household \(household.contains($0.id)) shopper \(shopper.contains($0.id))"
            }.sorted()
        }

        func perform(_ step: Step) throws -> String {
            let h = f.householdID, l = f.listID
            switch step {
            case .batch(let items, let renewCarted):
                let preview = try adds.captureCatalogAdd(itemIDs: Set(items.map { itemIDs[$0] }), householdID: h, listID: l,
                                                         selectedStoreID: nil)
                let entries = preview.token.entries
                    .map { "\(index(of: $0.itemID)) \($0.disposition.rawValue) \($0.needID != nil)" }.sorted()
                let result = try adds.applyCatalogAdd(preview.token, renewCarted: renewCarted)
                return "preview \(entries) \(preview.addCount) \(preview.existingCount) \(preview.needAgainCount) "
                    + "applied added \(try self.items(result.addedNeedIDs)) existing \(try self.items(result.existingNeedIDs)) "
                    + "renewed \(try self.items(result.renewedNeedIDs)) changed \(result.changedCount) missing \(result.missingCount)"
            case .single(let item):
                let itemID = itemIDs[item]
                let membership = try adds.catalogListMembership(itemIDs: [itemID], householdID: h, listID: l)[itemID]
                var expected: (id: UUID, revision: Int64)?
                if case .present(let needID, let revision) = membership { expected = (needID, revision) }
                let itemRevision = try f.service.readCommitted { context in
                    let request = Item.fetchRequest()
                    request.predicate = NSPredicate(format: "id == %@", itemID as CVarArg)
                    return try XCTUnwrap(context.fetch(request).first).revision
                }
                let result = try adds.applyCatalogSuggestion(
                    itemID: itemID, itemRevision: itemRevision, expectedNeedID: expected?.id,
                    expectedNeedRevision: expected?.revision, listID: l, householdID: h, purchaseFilter: PurchaseFilter(),
                    categoryID: nil, textFilter: "", urgentOnly: false, renewCarted: false)
                switch result {
                case .added(let id): return "added \(try self.items([id]))"
                case .focusExisting(let id): return "focused \(try self.items([id]))"
                case .renewed(let id): return "renewed \(try self.items([id]))"
                }
            case .cart(let item):
                guard let need = try needs().first(where: { $0.item == item && !$0.archived }) else { return "no grocery" }
                try f.cart.cart(needID: need.id, householdID: h, listID: l, presencePolicy: .deferred)
                return "carted"
            case .checkout:
                let entries = try f.cart.entries(householdID: h, listID: l)
                let outcome = try f.cart.checkout(f.cart.prepareCheckout(tokens: entries.map(\.token)))
                checkoutIDs.append(outcome.operationID)
                return "bought \(try self.items(Array(outcome.purchasedNeedIDs))) pending \(outcome.pendingPublication)"
            case .restore(let choice):
                guard !checkoutIDs.isEmpty else { return "no checkout" }
                let outcome = try f.cart.restore(checkoutID: checkoutIDs[choice % checkoutIDs.count])
                return "restored \(try self.items(Array(outcome.purchasedNeedIDs)))"
            case .receipt(let item, let stale):
                guard let need = try needs().first(where: { $0.item == item && !$0.archived }) else { return "no grocery" }
                _ = try f.importSecondShopperReceipt(needID: need.id, stale: stale)
                return "receipt"
            case .setOnline(let online):
                guard f.shares.online != online else { return "unchanged" }
                try f.setOnline(online)
                return "online \(online)"
            case .resumeOutbox:
                try f.cart.resumePending()
                return "resumed"
            }
        }

        /// The step's answer, or the kind of error it refused with.
        func outcome(_ step: Step) -> String {
            do { return try perform(step) }
            catch { return "refused \(type(of: error)) \(String(describing: error).prefix { $0 != "(" })" }
        }
    }

    enum Step {
        case batch(items: [Int], renewCarted: Bool)
        case single(item: Int)
        case cart(item: Int)
        case checkout
        case restore(Int)
        case receipt(item: Int, stale: Bool)
        case setOnline(Bool)
        case resumeOutbox

        static func random(using generator: inout PurchaseHistoryFixture.Generator) -> Step {
            let item = Int.random(in: 0..<CatalogAddFulfilledNeedsTests.itemCount, using: &generator)
            switch Int.random(in: 0..<20, using: &generator) {
            case 0..<5:
                let items = (0..<CatalogAddFulfilledNeedsTests.itemCount).filter { _ in Bool.random(using: &generator) }
                return .batch(items: items.isEmpty ? [item] : items, renewCarted: Bool.random(using: &generator))
            case 5..<7: return .single(item: item)
            case 7..<12: return .cart(item: item)
            case 12..<15: return .checkout
            case 15: return .restore(Int.random(in: 0..<8, using: &generator))
            case 16: return .receipt(item: item, stale: Bool.random(using: &generator))
            case 17, 18: return .setOnline(false)
            default: return Bool.random(using: &generator) ? .setOnline(true) : .resumeOutbox
            }
        }
    }

    override func tearDown() {
        CommandFulfilledNeeds.audit.withLock { $0 = nil }
        super.tearDown()
    }

    /// Every answer a command takes from its shared read is what a fresh read of the rule
    /// gives at that moment, after whatever the command has already changed.
    func testEverySharedAnswerMatchesAFreshReadOnRandomHistories() throws {
        CommandFulfilledNeeds.audit.withLock { $0 = CommandFulfilledNeeds.Audit() }
        var batches = 0, hiddenRenewals = 0, batchesRenewingSeveral = 0, singleAdds = 0
        for seed in 0..<UInt64(12) {
            var generator = PurchaseHistoryFixture.Generator(state: seed)
            let home = try Home()
            defer { try? home.f.close() }
            var steps: [String] = []
            for _ in 0..<40 {
                let step = Step.random(using: &generator)
                let outcome = home.outcome(step)
                steps.append("\(step)")
                let audit = CommandFulfilledNeeds.audit.withLock { $0 }
                XCTAssertEqual(audit?.stale, 0, "seed \(seed) after \(steps): \(outcome)")
                guard audit?.stale == 0 else { return }
                let hidden = outcome.components(separatedBy: " add true").count - 1
                if case .batch = step, !outcome.hasPrefix("refused") {
                    batches += 1
                    hiddenRenewals += hidden
                    if hidden > 1 { batchesRenewingSeveral += 1 }
                }
                if case .single = step, outcome.hasPrefix("added") { singleAdds += 1 }
            }
        }
        let audit = try XCTUnwrap(CommandFulfilledNeeds.audit.withLock { $0 })
        XCTAssertGreaterThan(audit.shared, batches, "Few answers came from a shared read")
        XCTAssertGreaterThan(batches, 0)
        XCTAssertGreaterThan(hiddenRenewals, 0, "No batch renewed a grocery hidden by a held checkout")
        XCTAssertGreaterThan(batchesRenewingSeveral, 0, "No batch checked a hidden grocery after renewing another")
        XCTAssertGreaterThan(singleAdds, 0)
        print("CatalogAddFulfilledNeeds batches=\(batches) hiddenRenewals=\(hiddenRenewals) "
            + "batchesRenewingSeveral=\(batchesRenewingSeveral) singleAdds=\(singleAdds) sharedAnswers=\(audit.shared)")
    }

    /// Twenty groceries hidden by one held checkout: the preview and the add each read
    /// a rule at most twice, where every grocery used to read the shopper rule again.
    /// The counters are process-wide and background work only adds to them, so each read
    /// is sampled twice, and the add, which cannot repeat, runs in two identical homes.
    func testBatchAddReadsEachRuleAtMostTwice() throws {
        var applyDecodes = Int.max, limit = 0
        for _ in 0..<2 {
            let home = try Home(items: 20)
            defer { try? home.f.close() }
            let h = home.f.householdID, l = home.f.listID, persistence = home.f.persistence
            _ = try home.perform(.batch(items: Array(0..<20), renewCarted: false))
            for item in 0..<20 { _ = try home.perform(.cart(item: item)) }
            _ = try home.perform(.setOnline(false))
            XCTAssertTrue(try home.perform(.checkout).hasSuffix("pending true"))
            home.f.drainPublicationQueue()

            let householdRead = try HistoryScalingWorkTests.work {
                _ = try home.f.service.readCommitted {
                    try PersonalDemandProjection.fulfilledNeedIDs(householdID: h, persistence: persistence, in: $0)
                }
            }.decodes
            let shopperRead = try HistoryScalingWorkTests.work {
                _ = try home.f.service.readCommitted {
                    try PersonalDemandProjection.shopperFulfilledNeedIDs(householdID: h, persistence: persistence, in: $0)
                }
            }.decodes
            XCTAssertGreaterThan(householdRead, 0)
            XCTAssertGreaterThan(shopperRead, 0)

            var preview: CatalogAddPreview?
            let previewDecodes = try HistoryScalingWorkTests.work {
                preview = try home.adds.captureCatalogAdd(itemIDs: Set(home.itemIDs), householdID: h, listID: l,
                                                          selectedStoreID: nil)
            }.decodes
            let token = try XCTUnwrap(preview).token
            XCTAssertEqual(token.entries.filter { $0.disposition == .add && $0.needID != nil }.count, 20,
                           "Every grocery is hidden by the held checkout")
            let before = PersonalCartWorkCounts.current
            let result = try home.adds.applyCatalogAdd(token, renewCarted: false)
            applyDecodes = min(applyDecodes, (PersonalCartWorkCounts.current - before).decodes)
            XCTAssertEqual(result.addedNeedIDs.count, 20)
            limit = 2 * (householdRead + shopperRead)
            print("CatalogAddFulfilledNeeds decodes householdRead=\(householdRead) shopperRead=\(shopperRead) "
                + "preview=\(previewDecodes) apply=\(applyDecodes)")
            XCTAssertLessThanOrEqual(previewDecodes, householdRead + shopperRead, "The preview reads each rule once")
            // A shopper read per grocery, as before the shared read, would be twenty of them.
            XCTAssertLessThan(limit, 20 * shopperRead, "The limit would allow a read per grocery")
        }
        XCTAssertGreaterThan(applyDecodes, 0)
        XCTAssertLessThanOrEqual(applyDecodes, limit,
                                 "The add reads each rule at most twice, the save journal's read included")
    }
}
