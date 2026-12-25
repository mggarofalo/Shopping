import Foundation
import Testing
@testable import ShoppingCore

@Suite("store-views and household-settings")
struct StoreViewsAndSettingsTests {
    /// Milk (Any store, Dairy), Paper towels (Costco), Coffee (Costco and Trader Joe's),
    /// Fish (Whole Foods, Urgent), Apples (Produce).
    static func stocked() throws -> World {
        var world = try World.standard()
        try world.add("Milk", category: World.dairy)
        try world.add("Paper towels", stores: [World.costco])
        try world.add("Coffee", stores: [World.traderJoes, World.costco])
        let fish = try world.add("Fish", stores: [World.wholeFoods])
        try world.run(.editListing(item: fish, ListingEdit(urgent: true)))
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

    @Test("Filters only narrow · Urgent elsewhere, and Category filter")
    func filtersOnlyNarrow() throws {
        let world = try Self.stocked()
        #expect(world.home.listContent(Filter(store: World.costco, urgentOnly: true)).names.isEmpty)
        #expect(world.home.listContent(Filter(store: World.costco, category: World.dairy)).names == ["Milk"])
        #expect(world.home.listContent(Filter(category: RowSection.uncategorizedID)).names == ["Fish", "Coffee", "Paper towels"])
        let all = Set(world.home.listContent(Filter(store: World.costco)).names)
        for filter in [Filter(store: World.costco, search: "e"), Filter(store: World.costco, urgentOnly: true)] {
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

    @Test("Store summary · Unrestricted item, and Two stores; Only buy here padlock", arguments: [
        ("Milk", "Any store", false), ("Paper towels", "Costco", true), ("Coffee", "Costco, Trader Joe's", false),
    ])
    func summaryAndPadlock(name: String, summary: String, padlock: Bool) throws {
        let world = try Self.stocked()
        let selected = try #require(world.listRow(name, Filter(store: World.costco)))
        #expect(selected.storeSummary == summary && selected.padlock == padlock)
        #expect(world.listRow(name)?.padlock == false)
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
