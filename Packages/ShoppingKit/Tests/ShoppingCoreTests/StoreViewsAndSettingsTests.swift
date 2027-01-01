import Foundation
import Testing
@testable import ShoppingCore

@Suite("store-views and household-settings")
struct StoreViewsAndSettingsTests {
    /// Milk (Any store, Dairy), Paper towels (Costco), Coffee (Costco and Trader Joe's),
    /// Fish (Whole Foods), Apples (Produce).
    static func stocked() throws -> World {
        var world = try World.standard()
        try world.add("Milk", category: World.dairy)
        try world.add("Paper towels", stores: [World.costco])
        try world.add("Coffee", stores: [World.traderJoes, World.costco])
        try world.add("Fish", stores: [World.wholeFoods])
        try world.add("Apples", category: World.produce)
        return world
    }

    @Test("Store eligibility · Any store, Restricted here, Restricted elsewhere", arguments: [
        ("Milk", true), ("Paper towels", true), ("Coffee", true), ("Fish", false),
    ])
    func eligibility(name: String, shown: Bool) throws {
        let world = try Self.stocked()
        #expect((world.listRow(name, Filter(store: World.costco)) != nil) == shown)
        #expect(world.listRow(name, Filter()) != nil)
    }

    @Test("Search and the category filter only narrow · Search elsewhere, and Category filter")
    func filtersOnlyNarrow() throws {
        let world = try Self.stocked()
        #expect(world.home.listContent(Filter(store: World.costco, search: "Fish")).names.isEmpty)
        #expect(world.home.listContent(Filter(store: World.costco, category: World.dairy)).names == ["Milk"])
        #expect(world.home.listContent(Filter(category: RowSection.uncategorizedID)).names == ["Coffee", "Fish", "Paper towels"])
        let all = Set(world.home.listContent(Filter(store: World.costco)).names)
        for filter in [Filter(store: World.costco, search: "e"), Filter(store: World.costco, category: World.dairy)] {
            #expect(Set(world.home.listContent(filter).names).isSubset(of: all))
        }
    }

    @Test("Search · Accents ignored, and Notes are not searched", arguments: [
        ("jalapeno", ["Jalapeño peppers"]), ("JALAPEÑO  pep", ["Jalapeño peppers"]), ("whole", []), ("", ["Jalapeño peppers", "Milk"]),
    ])
    func search(text: String, expected: [String]) throws {
        var world = try World.standard()
        try world.add("Jalapeño   peppers")
        let milk = try world.add("Milk")
        try world.run(.editItem(item: milk, ItemEdit(name: "Milk", note: "whole")))
        try world.run(.editListing(item: milk, ListingEdit(note: "whole")))
        #expect(world.home.listContent(Filter(search: text)).names.map { Names.searchKey($0) } == expected.map { Names.searchKey($0) })
    }

    @Test("Store summary · Unrestricted item, and Two stores", arguments: [
        ("Milk", "Any store", false), ("Paper towels", "Costco", true), ("Coffee", "Costco, Trader Joe's", true),
    ])
    func summary(name: String, summary: String, restricted: Bool) throws {
        let world = try Self.stocked()
        let selected = try #require(world.listRow(name, Filter(store: World.costco)))
        #expect(selected.storeSummary == summary && selected.storeRestricted == restricted)
        #expect(world.listRow(name) == selected, "Selecting a store changes which rows show, not what a row says.")
    }

    @Test("A missing store stays a restriction · Only store is missing")
    func missingStore() throws {
        var world = try Self.stocked()
        let fish = try #require(world.home.catalogID(named: "Fish"))
        world.home.stores[World.wholeFoods] = nil
        #expect(world.listRow("Fish", Filter(store: World.costco)) == nil)
        #expect(world.listRow("Fish")?.storeSummary == "Unknown store")
        try world.run(.editItem(item: fish, ItemEdit(name: "Fish", stores: [World.wholeFoods, World.costco])))
        #expect(world.listRow("Fish")?.storeSummary == "Costco, Unknown store")
        #expect(throws: Refusal.notFound) { try world.run(.editItem(item: fish, ItemEdit(name: "Fish", stores: ["store-nowhere"]))) }
    }

    @Test("Store needs · Only here, Here or elsewhere, Any store, and Nothing to buy there")
    func storeNeeds() throws {
        var world = try Self.stocked()
        try world.add("Salmon", stores: [World.wholeFoods])
        #expect(world.home.storeNeeds() == [
            World.costco: StoreNeed(only: 1, shared: 1),
            World.traderJoes: StoreNeed(shared: 1),
            World.wholeFoods: StoreNeed(only: 2),
        ])
        let fish = try #require(world.home.catalogID(named: "Fish"))
        try world.run(.unlist(item: fish))
        #expect(world.home.storeNeeds()[World.wholeFoods] == StoreNeed(only: 1), "An item off the list is no reason to go.")
        #expect(try World.standard().home.storeNeeds().isEmpty)
    }

    @Test("Store needs · In my cart, In another member's cart, and Listed again after a checkout", arguments: [
        Member.localID, World.alex,
    ])
    func storeNeedsAndCarts(member: String) throws {
        var world = try Self.stocked()
        let coffee = try #require(world.home.catalogID(named: "Coffee"))
        let fish = try #require(world.home.catalogID(named: "Fish"))
        try world.run(.cart(item: coffee), by: member)
        try world.run(.cart(item: fish), by: member)
        #expect(world.home.storeNeeds() == [World.costco: StoreNeed(only: 1)])
        try world.run(.uncart(item: coffee), by: member)
        #expect(world.home.storeNeeds()[World.traderJoes] == StoreNeed(shared: 1))

        // Someone else checks Fish out and lists it again: the first cart entry is stale and hides nothing.
        let other = member == World.alex ? Member.localID : World.alex
        try world.run(.cart(item: fish), by: other)
        try world.run(.checkout, by: other)
        #expect(world.home.storeNeeds()[World.wholeFoods] == nil)
        try world.run(.list(item: fish), by: other)
        #expect(world.home.isStale(try #require(world.home.cart[CartEntry.id(item: fish, member: member)])))
        #expect(world.home.storeNeeds()[World.wholeFoods] == StoreNeed(only: 1))
    }

    @Test("Store needs · A missing store")
    func storeNeedsMissingStore() throws {
        var world = try Self.stocked()
        world.home.stores[World.traderJoes] = nil
        world.home.stores[World.wholeFoods] = nil
        #expect(world.home.storeNeeds() == [World.costco: StoreNeed(only: 2)], "Coffee has one store left that can be visited; Fish has none.")
    }

    // MARK: household-settings

    @Test("Stores · Rename")
    func renameStore() throws {
        var world = try World.standard()
        let tj = try world.run(.addEntry(.store, name: "TJ"))
        try world.add("Coffee", stores: [tj])
        try world.run(.renameEntry(.store, id: tj, name: "Trader Joes"))
        #expect(world.listRow("Coffee")?.storeSummary == "Trader Joes")
    }

    @Test("Names are unique ignoring case", arguments: [
        (SettingsKind.store, "costco", "Costco"), (.category, " DAIRY ", "Dairy"), (.person, "sam", "Sam"),
        (.category, "uncategorized", "Uncategorized"),
    ])
    func uniqueNames(kind: SettingsKind, name: String, existing: String) throws {
        var world = try World.standard()
        #expect(throws: Refusal.nameTaken(existing: existing)) { try world.run(.addEntry(kind, name: name)) }
        let other = try world.run(.addEntry(kind, name: "Other"))
        #expect(throws: Refusal.nameTaken(existing: existing)) { try world.run(.renameEntry(kind, id: other, name: name)) }
        #expect(throws: Refusal.emptyName) { try world.run(.addEntry(kind, name: " ")) }
    }

    @Test("Categories · Reorder")
    func reorderCategories() throws {
        var world = try World.standard()
        try world.add("Butter", category: World.dairy)
        try world.add("Apples", category: World.produce)
        try world.run(.reorder(.category, ids: [World.dairy, World.produce]))
        #expect(world.home.listContent().sections.map(\.title) == ["Dairy", "Produce"])
        #expect(world.home.settingsRows(.category).map(\.name) == ["Dairy", "Produce"])
        #expect(throws: Refusal.notFound) { try world.run(.reorder(.category, ids: [World.dairy])) }
        world.undoLast()
        #expect(world.home.settingsRows(.category).map(\.name) == ["Produce", "Dairy"])
    }

    @Test("A store or category in use cannot be deleted · Store in use, and Store no longer in use")
    func storeInUse() throws {
        var world = try World.standard()
        let ids = try ["A", "B", "C", "D"].map { try world.add($0, category: World.dairy, stores: [World.costco]) }
        #expect(world.home.settingsRows(.store).first?.itemCount == 4)
        #expect(throws: Refusal.inUse(name: "Costco", itemCount: 4)) { try world.run(.deleteEntry(.store, id: World.costco)) }
        #expect(throws: Refusal.inUse(name: "Dairy", itemCount: 4)) { try world.run(.deleteEntry(.category, id: World.dairy)) }
        #expect(Refusal.inUse(name: "Costco", itemCount: 4).message.contains("4 items use Costco"))
        for id in ids { try world.run(.editItem(item: id, ItemEdit(name: world.home.items[id]!.name, stores: [World.wholeFoods]))) }
        try world.run(.deleteEntry(.store, id: World.costco))
        try world.run(.deleteEntry(.category, id: World.dairy))
        #expect(world.home.settingsRows(.store).map(\.name) == ["Whole Foods", "Trader Joe's"])
        #expect(world.home.items.values.allSatisfy { $0.storeRefs == [World.wholeFoods] })
    }

    @Test("People · Delete an assigned person")
    func deletePerson() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 2, person: World.sam)))
        try world.run(.deleteEntry(.person, id: World.sam))
        #expect(world.listRow("Milk")?.person == nil && world.listRow("Milk")?.quantity == 2)
        world.undoLast()
        #expect(world.listRow("Milk")?.person == "Sam")
    }
}
