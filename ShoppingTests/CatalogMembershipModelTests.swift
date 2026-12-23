import CoreData
import XCTest
@testable import Shopping

/// Catalog's row membership (SHOPPING-541): which items offer Add, Remove or Review duplicates,
/// read once per store change rather than once per keystroke.
@MainActor
final class CatalogMembershipModelTests: XCTestCase {
    private struct Fixture {
        let persistence: PersistenceController
        let service: NeedService
        let householdID: UUID
        let listID: UUID
        let onList: UUID
        let notOnList: UUID
        let duplicated: UUID
        let archived: UUID
        var itemIDs: Set<UUID> { [onList, notOnList, duplicated, archived] }
    }

    private struct ReadFailure: Error {}

    /// Counts the reads the model makes; `poisoned` items make a membership read fail.
    private final class CountingSource: @unchecked Sendable {
        private let lock = NSLock()
        private var catalogReadCount = 0
        private var membershipReadCount = 0
        let poisoned: Set<UUID>

        init(poisoned: Set<UUID> = []) { self.poisoned = poisoned }

        var catalogReads: Int { lock.withLock { catalogReadCount } }
        var membershipReads: Int { lock.withLock { membershipReadCount } }

        func source(_ service: NeedService) -> CatalogMembershipSource {
            let real = CatalogMembershipSource(service: service)
            return CatalogMembershipSource(
                catalogItemIDs: { householdID in
                    self.lock.withLock { self.catalogReadCount += 1 }
                    return try real.catalogItemIDs(householdID)
                },
                memberships: { itemIDs, householdID, listID in
                    self.lock.withLock { self.membershipReadCount += 1 }
                    guard itemIDs.isDisjoint(with: self.poisoned) else { throw ReadFailure() }
                    return try real.memberships(itemIDs, householdID, listID)
                })
        }
    }

    private func makeFixture() throws -> Fixture {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold()
        let onList = try service.createItem(name: "Milk", householdID: home.householdID)
        let notOnList = try service.createItem(name: "Beans", householdID: home.householdID)
        let duplicated = try service.createItem(name: "Eggs", householdID: home.householdID)
        let archived = try service.createItem(name: "Flour", householdID: home.householdID)
        _ = try service.setCatalogItemArchived(itemID: archived, householdID: home.householdID,
                                               listID: home.listID, archived: true)
        _ = try service.addRememberedNeed(itemID: onList, listID: home.listID)
        let duplicatedNeed = try service.addRememberedNeed(itemID: duplicated, listID: home.listID)
        // A replica can leave two active needs for one item; Catalog must ask for review.
        let context = persistence.simulationContext()
        try context.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", duplicatedNeed as CVarArg)
            let original = try XCTUnwrap(context.fetch(request).first)
            let duplicate = Need(context: context)
            duplicate.id = UUID()
            duplicate.kind = NeedKind.remembered.rawValue
            duplicate.title = original.title
            duplicate.revision = 1
            duplicate.list = original.list
            duplicate.item = original.item
            try context.save()
        }
        return Fixture(persistence: persistence, service: service, householdID: home.householdID,
                       listID: home.listID, onList: onList, notOnList: notOnList,
                       duplicated: duplicated, archived: archived)
    }

    private func scope(_ f: Fixture, source: CatalogMembershipSource, householdID: UUID? = nil,
                       listID: UUID?? = nil, isCurrent: @escaping @MainActor () -> Bool = { true },
                       report: @escaping @MainActor (Error) -> Void = { XCTFail("Unexpected error \($0)") })
        -> CatalogMembershipScope {
        CatalogMembershipScope(householdID: householdID ?? f.householdID, listID: listID ?? f.listID,
                               source: source, isCurrent: isCurrent, report: report)
    }

    /// What Catalog showed before SHOPPING-541: a membership read of only the rows shown.
    private func expectedRows(_ itemIDs: Set<UUID>, in f: Fixture) throws -> [UUID: CatalogRowMembership] {
        let memberships = try f.service.catalogListMembership(
            itemIDs: itemIDs, householdID: f.householdID, listID: f.listID)
        return memberships.mapValues { membership in
            switch membership {
            case .absent: .notOnList
            case .ambiguous: .conflicted
            case .present(let needID, let revision):
                .onList(CatalogNeedRemovalTarget(needID: needID, revision: revision,
                    householdID: f.householdID, listID: f.listID))
            }
        }
    }

    private func rows(_ model: CatalogMembershipModel, _ itemIDs: Set<UUID>) -> [UUID: CatalogRowMembership] {
        Dictionary(uniqueKeysWithValues: itemIDs.map { ($0, model.membership(of: $0)) })
    }

    /// Waits until every requested read has finished.
    private func settle() async throws {
        try await waitForState("membership reads finish") { CoalescedRefresh.runningCount == 0 }
    }

    private func subsets(of itemIDs: Set<UUID>) -> [Set<UUID>] {
        itemIDs.reduce(into: [Set<UUID>()]) { subsets, id in subsets += subsets.map { $0.union([id]) } }
    }

    func testEveryShownSetMatchesAReadOfOnlyThoseRows() async throws {
        let f = try makeFixture()
        let counter = CountingSource()
        let scope = scope(f, source: counter.source(f.service))
        let model = CatalogMembershipModel()
        XCTAssertEqual(model.membership(of: f.onList), .unknown, "Nothing is offered before a read")

        model.storeChanged(scope)
        model.show(f.itemIDs, in: scope)
        try await settle()
        let expectedAll = try expectedRows(f.itemIDs, in: f)
        XCTAssertEqual(expectedAll[f.duplicated], .conflicted)
        XCTAssertEqual(expectedAll[f.notOnList], .notOnList)
        XCTAssertNotNil(expectedAll[f.onList]?.removalTarget)

        for shown in subsets(of: f.itemIDs) {
            model.show(shown, in: scope)
            try await settle()
            XCTAssertEqual(rows(model, shown), try expectedRows(shown, in: f), "Shown \(shown.count) rows")
        }
        XCTAssertEqual(counter.catalogReads, 1)
        XCTAssertEqual(counter.membershipReads, 1, "Sixteen shown sets, one membership read")
    }

    func testTypingReadsNoMembershipAndAStoreChangeReadsOnce() async throws {
        let f = try makeFixture()
        let counter = CountingSource()
        let scope = scope(f, source: counter.source(f.service))
        let model = CatalogMembershipModel()
        model.storeChanged(scope)
        model.show(f.itemIDs, in: scope)
        try await settle()
        XCTAssertEqual(counter.membershipReads, 1)

        for shown: Set<UUID> in [[f.onList], [], [f.notOnList, f.duplicated], f.itemIDs] {
            model.show(shown, in: scope)
        }
        try await settle()
        XCTAssertEqual(counter.membershipReads, 1, "A text-only change reads no membership")
        XCTAssertEqual(counter.catalogReads, 1)

        let added = try f.service.addRememberedNeed(itemID: f.notOnList, listID: f.listID)
        model.storeChanged(scope)
        XCTAssertNotEqual(model.membership(of: f.onList), .unknown, "Rows keep their actions while the store rereads")
        model.show(f.itemIDs, in: scope)
        try await settle()
        XCTAssertEqual(counter.membershipReads, 2, "A store change reads membership once")
        XCTAssertEqual(model.membership(of: f.notOnList).removalTarget?.needID, added)
        XCTAssertEqual(rows(model, f.itemIDs), try expectedRows(f.itemIDs, in: f))
    }

    func testAnItemTheCatalogReadDidNotSeeIsReadBeforeItIsOffered() async throws {
        let f = try makeFixture()
        let counter = CountingSource()
        let scope = scope(f, source: counter.source(f.service))
        let model = CatalogMembershipModel()
        model.storeChanged(scope)
        model.show(f.itemIDs, in: scope)
        try await settle()

        let newItem = try f.service.createItem(name: "Rice", householdID: f.householdID)
        model.show(f.itemIDs.union([newItem]), in: scope)
        XCTAssertEqual(model.membership(of: newItem), .unknown)
        try await settle()
        XCTAssertEqual(model.membership(of: newItem), .notOnList)
        XCTAssertEqual(counter.membershipReads, 2)
    }

    func testAnItemThatBreaksTheCatalogReadFallsBackToReadingTheShownRows() async throws {
        let f = try makeFixture()
        let counter = CountingSource(poisoned: [f.archived])
        var errors = 0
        let scope = scope(f, source: counter.source(f.service), report: { _ in errors += 1 })
        let model = CatalogMembershipModel()
        let healthy: Set<UUID> = [f.onList, f.notOnList, f.duplicated]

        model.storeChanged(scope)
        model.show(healthy, in: scope)
        try await settle()
        XCTAssertEqual(rows(model, healthy), try expectedRows(healthy, in: f))
        XCTAssertEqual(errors, 0, "Only the hidden item fails, as a read of the shown rows never saw it")

        model.show(f.itemIDs, in: scope)
        try await settle()
        XCTAssertTrue(rows(model, f.itemIDs).values.allSatisfy { $0 == .unknown })
        XCTAssertEqual(errors, 1)

        model.show([f.onList], in: scope)
        try await settle()
        XCTAssertEqual(rows(model, [f.onList]), try expectedRows([f.onList], in: f))
        XCTAssertEqual(counter.membershipReads, 4, "After a failure every shown set is read, as before")
    }

    func testAReadTheScreenNoLongerShowsPublishesNothing() async throws {
        let f = try makeFixture()
        let counter = CountingSource(poisoned: [f.archived])
        var current = true
        let healthy = scope(f, source: CountingSource().source(f.service), isCurrent: { current })
        let failing = scope(f, source: counter.source(f.service), isCurrent: { current },
                            report: { XCTFail("A stale failure raises no alert: \($0)") })
        let model = CatalogMembershipModel()

        current = false
        model.storeChanged(healthy)
        model.show(f.itemIDs, in: healthy)
        try await settle()
        XCTAssertEqual(model.membership(of: f.onList), .unknown)

        model.storeChanged(failing)
        model.show(f.itemIDs, in: failing)
        try await settle()
        XCTAssertEqual(model.membership(of: f.onList), .unknown)
    }

    func testNoListOrAnotherHomeOffersNothing() async throws {
        let f = try makeFixture()
        let counter = CountingSource()
        let model = CatalogMembershipModel()
        let noList = scope(f, source: counter.source(f.service), listID: .some(nil))
        model.storeChanged(noList)
        model.show(f.itemIDs, in: noList)
        try await settle()
        XCTAssertEqual(model.membership(of: f.onList), .unknown)
        XCTAssertEqual(counter.membershipReads, 0)

        let current = scope(f, source: counter.source(f.service))
        model.storeChanged(current)
        try await settle()
        XCTAssertNotEqual(model.membership(of: f.onList), .unknown)

        let otherHome = try f.service.createHousehold()
        model.storeChanged(scope(f, source: counter.source(f.service), householdID: otherHome.householdID,
                                 listID: otherHome.listID))
        XCTAssertEqual(model.membership(of: f.onList), .unknown, "Another Home never shows this list's targets")
        try await settle()

        model.storeChanged(current)
        try await settle()
        model.reset()
        XCTAssertEqual(model.membership(of: f.onList), .unknown)
    }
}
