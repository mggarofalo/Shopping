import CoreData
import Foundation
import Testing
@testable import Shopping

@MainActor
@Suite("Active remembered need index", .tags(.unit, .persistence))
struct ActiveRememberedNeedIndexTests {
    private struct Fixture {
        let persistence: PersistenceController
        let service: NeedService
        let ids: (householdID: UUID, listID: UUID)
        var context: NSManagedObjectContext { persistence.container.viewContext }

        init() throws {
            persistence = try PersistenceController(inMemory: true)
            service = NeedService(persistence: persistence)
            ids = try service.createHousehold()
        }

        var needs: [Need] { (try? context.fetch(NavigationFetchRequests.needs())) ?? [] }

        var canonicalList: GroceryList? {
            GroceryRowScope.canonicalList(
                (try? context.fetch(NavigationFetchRequests.lists())) ?? [],
                households: (try? context.fetch(NavigationFetchRequests.households())) ?? [],
                selection: PersistenceSelection(householdID: ids.householdID, listID: ids.listID))
        }

        func index(outstandingNeedIDs: Set<UUID>? = nil,
                   includesItem: (Item) -> Bool = { _ in true }) -> ActiveRememberedNeedIndex {
            ActiveRememberedNeedIndex(needs: needs, canonicalList: canonicalList,
                outstandingNeedIDs: outstandingNeedIDs, includesItem: includesItem)
        }

        /// A replica's second active remembered need for the item of `needID`, saved to the store.
        func insertDuplicate(of needID: UUID) throws {
            let replica = persistence.simulationContext()
            try replica.performAndWait {
                let request = Need.fetchRequest()
                request.predicate = NSPredicate(format: "id == %@", needID as CVarArg)
                let original = try #require(try replica.fetch(request).first)
                let duplicate = try #require(
                    NSEntityDescription.insertNewObject(forEntityName: "Need", into: replica) as? Need)
                duplicate.id = UUID()
                duplicate.kind = NeedKind.remembered.rawValue
                duplicate.title = original.title
                duplicate.notes = ""
                duplicate.urgency = NeedUrgency.normal.rawValue
                duplicate.archived = false
                duplicate.list = original.list
                duplicate.item = original.item
                try replica.save()
            }
        }
    }

    private func remembered(_ name: String, in fixture: Fixture) throws -> (itemID: UUID, needID: UUID) {
        let itemID = try fixture.service.createItem(name: name, householdID: fixture.ids.householdID)
        let needID = try fixture.service.addRememberedNeed(itemID: itemID, listID: fixture.ids.listID)
        return (itemID, needID)
    }

    @Test("Each item with one active remembered need maps to it")
    func singleNeedIsIndexed() throws {
        let fixture = try Fixture()
        let milk = try remembered("Milk", in: fixture)
        let index = fixture.index()
        #expect(index[milk.itemID]?.id == milk.needID)
        #expect(!index.isAmbiguous(milk.itemID))
    }

    @Test("Duplicate active needs make the item ambiguous and choose none")
    func duplicatesAreAmbiguous() throws {
        let fixture = try Fixture()
        let milk = try remembered("Milk", in: fixture)
        let eggs = try remembered("Eggs", in: fixture)
        try fixture.insertDuplicate(of: milk.needID)
        try fixture.insertDuplicate(of: milk.needID)
        let index = fixture.index()
        #expect(index[milk.itemID] == nil)
        #expect(index.isAmbiguous(milk.itemID))
        #expect(index.ambiguousItemIDs == [milk.itemID])
        #expect(index[eggs.itemID]?.id == eggs.needID)
    }

    @Test("One-time, archived and not-outstanding needs are left out")
    func inactiveNeedsAreLeftOut() throws {
        let fixture = try Fixture()
        let milk = try remembered("Milk", in: fixture)
        let bread = try remembered("Bread", in: fixture)
        _ = try fixture.service.addOneTimeNeed(title: "Cups", listID: fixture.ids.listID)
        try #require(fixture.needs.first { $0.id == bread.needID }).archived = true

        let index = fixture.index()
        #expect(index.needsByItemID.keys.sorted { $0.uuidString < $1.uuidString } == [milk.itemID])

        let carted = fixture.index(outstandingNeedIDs: [])
        #expect(carted.needsByItemID.isEmpty)
        #expect(fixture.index(outstandingNeedIDs: [milk.needID])[milk.itemID]?.id == milk.needID)
    }

    @Test("An excluded item is neither indexed nor ambiguous")
    func excludedItemsAreLeftOut() throws {
        let fixture = try Fixture()
        let milk = try remembered("Milk", in: fixture)
        try fixture.insertDuplicate(of: milk.needID)
        let index = fixture.index { $0.id != milk.itemID }
        #expect(index[milk.itemID] == nil)
        #expect(!index.isAmbiguous(milk.itemID))
    }

    @Test("Needs outside the canonical list are left out")
    func otherListIsLeftOut() throws {
        let fixture = try Fixture()
        let milk = try remembered("Milk", in: fixture)
        let index = ActiveRememberedNeedIndex(needs: fixture.needs, canonicalList: nil, outstandingNeedIDs: nil)
        #expect(index[milk.itemID] == nil)
    }
}
