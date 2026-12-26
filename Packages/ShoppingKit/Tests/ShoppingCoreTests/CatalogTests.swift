import Foundation
import Testing
@testable import ShoppingCore

@Suite("catalog and one-time-items")
struct CatalogTests {
    @Test("What a catalog item remembers · Reused details")
    func reusedDetails() throws {
        var world = try World.standard()
        try world.run(.addEntry(.category, name: "Pantry"))
        let coffee = try world.add("Coffee", category: "category-pantry", stores: [World.costco])
        try world.run(.editItem(item: coffee, ItemEdit(name: "Coffee", category: "category-pantry", stores: [World.costco], note: "whole bean")))
        try world.run(.cart(item: coffee))
        try world.run(.checkout)
        try world.add("coffee")
        let row = try #require(world.listRow("Coffee"))
        #expect(world.home.listContent().sections.map(\.title) == ["Pantry"])
        #expect(row.storeSummary == "Costco" && row.itemNote == "whole bean")
    }

    @Test("Purchase rules · Default and Restrict")
    func purchaseRules() throws {
        var world = try World.standard()
        try world.add("Milk")
        let towels = try world.add("Paper towels")
        try world.run(.editItem(item: towels, ItemEdit(name: "Paper towels", stores: [World.costco, World.costco])))
        #expect(world.home.items[towels]?.storeRefs == [World.costco])
        #expect(world.home.listContent(Filter(store: World.costco)).names == ["Milk", "Paper towels"])
        #expect(world.home.listContent(Filter(store: World.wholeFoods)).names == ["Milk"])
        try world.run(.editItem(item: towels, ItemEdit(name: "Paper towels", stores: [])))
        #expect(world.listRow("Paper towels")?.storeSummary == "Any store")
    }

    @Test("Browse the catalog · On-list marking; Add to the list from the catalog · Add")
    func browseAndAdd() throws {
        var world = try World.standard()
        try world.add("Milk", category: World.dairy)
        let bread = try world.run(.createItem(ItemEdit(name: "Bread")))
        try world.add("Gift card", oneTime: true)
        var rows = world.home.catalogSections().flatMap(\.rows)
        #expect(rows.map(\.name) == ["Milk", "Bread"] && rows.map(\.onList) == [true, false])
        #expect(world.home.catalogSections(search: "bre").flatMap(\.rows).map(\.name) == ["Bread"])
        try world.run(.list(item: bread))
        rows = world.home.catalogSections().flatMap(\.rows)
        #expect(rows.map(\.onList) == [true, true] && world.listed.contains("Bread"))
    }

    @Test("Browse the catalog · Listing details stay on the list")
    func catalogRowsCarryNoListingDetails() throws {
        var world = try World.standard()
        let milk = try world.run(.createItem(ItemEdit(name: "Milk", stores: [World.costco], note: "organic")))
        try world.run(.list(item: milk))
        try world.run(.editListing(item: milk, ListingEdit(quantity: 2, note: "whole", person: World.sam)))
        try world.run(.cart(item: milk), by: World.alex)
        #expect(world.listRow("Milk")?.cartedBy == ["Alex"] && world.listRow("Milk")?.quantity == 2)
        let row = try #require(world.home.catalogSections().flatMap(\.rows).first)
        #expect(row.onList && row.notes == ["organic"] && row.storeSummary == "Costco" && row.storeRestricted)
        #expect(row.quantity == nil && row.person == nil && row.cartedBy.isEmpty)
    }

    @Test("Edit a catalog item · Rename while listed")
    func renameWhileListed() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.editItem(item: milk, ItemEdit(name: "Whole milk")))
        #expect(world.listed == ["Whole milk"])
        #expect(try world.add("Milk").hasPrefix("item-milk-id"))
        #expect(world.listed == ["Milk", "Whole milk"])
    }

    @Test("Unique names · Duplicate name refused", arguments: ["milk", " MILK "])
    func duplicateName(name: String) throws {
        var world = try World.standard()
        try world.add("Milk")
        let oat = try world.add("Oat drink")
        #expect(throws: Refusal.nameTaken(existing: "Milk")) { try world.run(.editItem(item: oat, ItemEdit(name: name))) }
        #expect(throws: Refusal.nameTaken(existing: "Milk")) { try world.run(.createItem(ItemEdit(name: name))) }
        #expect(world.catalog == ["Milk", "Oat drink"])
        #expect(Refusal.nameTaken(existing: "Milk").message.contains("Milk"))
        try world.run(.editItem(item: oat, ItemEdit(name: "OAT DRINK")))
    }

    @Test("Delete a catalog item · Delete and undo")
    func deleteAndUndo() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 2, note: "whole")))
        try world.run(.cart(item: milk), by: World.alex)
        let before = world.home
        try world.run(.deleteItem(item: milk))
        #expect(world.catalog.isEmpty && world.listed.isEmpty && world.home.cart.isEmpty)
        world.undoLast()
        #expect(world.home == before)
        #expect(world.listRow("Milk")?.quantity == 2 && world.listRow("Milk")?.listingNote == "whole")
    }

    // MARK: one-time-items

    @Test("Add a one-time item · Listed like any other; Kept out of the catalog and suggestions · Not suggested")
    func oneTimeListedNotSuggested() throws {
        var world = try World.standard()
        try world.run(.addEntry(.category, name: "Party"))
        try world.add("Birthday candles", category: "category-party", oneTime: true)
        #expect(world.home.listContent().sections.map(\.title) == ["Party"])
        #expect(world.catalog.isEmpty)
        #expect(world.home.matches(for: "Birth").isEmpty)
    }

    @Test("Independent identity · Same name twice")
    func sameNameTwice() throws {
        var world = try World.standard()
        try world.add("Gift card")
        try world.add("Gift card", oneTime: true)
        try world.run(.add(name: "Gift card", oneTime: true), by: World.alex)
        #expect(world.listed == ["Gift card", "Gift card", "Gift card"])
        #expect(world.catalog == ["Gift card"])
    }

    @Test("Promote to the catalog · Promote")
    func promote() throws {
        var world = try World.standard()
        let water = try world.add("Sparkling water", oneTime: true)
        try world.run(.promote(item: water))
        #expect(world.catalog == ["Sparkling water"] && world.listed == ["Sparkling water"])
        let twin = try world.add("Sparkling water", oneTime: true)
        #expect(throws: Refusal.nameTaken(existing: "Sparkling water")) { try world.run(.promote(item: twin)) }
    }

    @Test("Cart, checkout and undo · Checkout undone")
    func oneTimeCheckoutUndone() throws {
        var world = try World.standard()
        let candles = try world.add("Birthday candles", oneTime: true)
        try world.run(.cart(item: candles))
        try world.run(.checkout)
        #expect(world.listed.isEmpty && world.myCart.isEmpty && world.home.items[candles] != nil)
        world.undoLast()
        #expect(world.myCart == ["Birthday candles"])
    }

    @Test("Bought one-time items do not accumulate · Discarded", arguments: [(6.0, true), (8.0, false)])
    func discarded(daysLater: Double, kept: Bool) throws {
        var world = try World.standard()
        let candles = try world.add("Birthday candles", oneTime: true)
        let milk = try world.add("Milk")
        try world.run(.cart(item: candles))
        try world.run(.cart(item: milk))
        try world.run(.checkout)
        let later = world.home.discardingExpiredOneTimeItems(at: World.day0.addingTimeInterval(daysLater * 86_400))
        #expect((later.items[candles] != nil) == kept)
        #expect(later.items[milk] != nil)
    }

    @Test("A one-time item removed from the list is discarded, and undo brings it back")
    func oneTimeRemoved() throws {
        var world = try World.standard()
        let candles = try world.add("Birthday candles", oneTime: true)
        let before = world.home
        try world.run(.unlist(item: candles))
        #expect(world.home.items.isEmpty)
        world.undoLast()
        #expect(world.home == before)
    }

    // MARK: the add field

    @Test("Matches put names that start with the text first, and stop at the limit")
    func matches() throws {
        var world = try World.standard()
        for name in ["Oat milk", "Milk", "Milk chocolate", "Almond milk", "Jalapeño peppers"] { try world.add(name) }
        let index = NameIndex(world.home)
        #expect(world.home.matches(for: "milk", names: index).map(\.name) == ["Milk", "Milk chocolate", "Almond milk", "Oat milk"])
        #expect(world.home.matches(for: " MILK", names: index, limit: 2).map(\.name) == ["Milk", "Milk chocolate"])
        #expect(world.home.matches(for: "jalapeno").map(\.name) == ["Jalapeño peppers"])
        #expect(world.home.matches(for: "  ").isEmpty)
    }
}
