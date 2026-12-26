import Foundation
import Testing
@testable import ShoppingCore

@Suite("grocery-list")
struct GroceryListTests {
    @Test("Category and name order · Category order, Uncategorized last and Name order")
    func categoryOrder() throws {
        var world = try World.standard()
        try world.add("Butter", category: World.dairy)
        try world.add("Apples", category: World.produce)
        try world.add("Tape")
        #expect(world.home.listContent().sections.map(\.title) == ["Produce", "Dairy", "Uncategorized"])
        #expect(world.listed == ["Apples", "Butter", "Tape"])
    }

    @Test("Row content · Full row and Bare row")
    func rows() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.add("Bread")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 2, note: "whole", person: World.sam)))
        let full = try #require(world.listRow("Milk"))
        #expect(full.quantity == 2 && full.listingNote == "whole" && full.person == "Sam")
        #expect(full.storeSummary == "Any store" && !full.storeRestricted)
        let bare = try #require(world.listRow("Bread"))
        #expect(bare.quantity == nil && bare.listingNote.isEmpty && bare.person == nil)
        #expect(bare.itemNote.isEmpty && bare.cartedBy.isEmpty && bare.alreadyPurchasedBy == nil)
    }

    @Test("Row content · The same note twice", arguments: [
        ("whole", "whole", ["whole"]),
        ("  Whole ", "whole", ["Whole"]),
        ("whole", "organic", ["whole", "organic"]),
        ("", "organic", ["organic"]),
        ("whole", "", ["whole"]),
        ("", "", []),
    ])
    func notesShownOnce(listingNote: String, itemNote: String, shown: [String]) throws {
        var world = try World.standard()
        let milk = try world.run(.createItem(ItemEdit(name: "Milk", note: itemNote)))
        try world.run(.list(item: milk))
        try world.run(.editListing(item: milk, ListingEdit(note: listingNote)))
        #expect(world.listRow("Milk")?.notes == shown)
    }

    @Test("Add from the list · New item, and Several in a row")
    func newItems() throws {
        var world = try World.standard()
        let id = try world.add("  Oat milk ")
        try world.add("Eggs")
        #expect(id == "item-oat%20milk")
        #expect(world.home.listContent().sections.map(\.title) == ["Uncategorized"])
        #expect(world.listed == ["Eggs", "Oat milk"])
        #expect(world.listRow("Oat milk")?.storeSummary == "Any store")
        #expect(world.catalog == ["Eggs", "Oat milk"])
    }

    @Test("Add from the list · an empty name is refused")
    func emptyName() throws {
        var world = try World.standard()
        #expect(throws: Refusal.emptyName) { try world.add("   ") }
    }

    @Test("Category and store while adding · Category chosen while adding")
    func categoryWhileAdding() throws {
        var world = try World.standard()
        let kale = try world.add("Kale", category: World.produce, stores: [World.costco])
        #expect(world.home.listContent().sections.map(\.title) == ["Produce"])
        #expect(world.home.items[kale]?.categoryRef == World.produce)
        #expect(world.listRow("Kale")?.storeSummary == "Costco")
    }

    @Test("Adding an existing catalog item · Saved rules reused")
    func savedRulesReused() throws {
        var world = try World.standard()
        let id = try world.run(.createItem(ItemEdit(name: "Paper towels", stores: [World.costco])))
        #expect(world.listed.isEmpty)
        let listedID = try world.add(" paper TOWELS", category: World.dairy)
        #expect(listedID == id)
        #expect(world.catalog == ["Paper towels"])
        #expect(world.listRow("Paper towels")?.storeSummary == "Costco")
        #expect(world.home.listContent().sections.map(\.title) == ["Uncategorized"])
    }

    @Test("Adding an existing catalog item · Already listed")
    func alreadyListed() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 2, note: "whole")))
        let before = world.home
        let outcome = try world.home.applying(.add(name: "Milk"))
        #expect(outcome.home == before && outcome.undo == nil && outcome.subject == milk)
    }

    @Test("Listing details start blank · Quantity is not remembered")
    func freshListing() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 3, note: "now", person: World.sam)))
        try world.run(.cart(item: milk))
        try world.run(.checkout)
        try world.add("Milk")
        let row = try #require(world.listRow("Milk"))
        #expect(row.quantity == nil && row.listingNote.isEmpty && row.person == nil)
    }

    @Test("Edit a listed item · Invalid quantity", arguments: ["0", "100", "-1", "1.5", "two"])
    func invalidQuantity(text: String) throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 2)))
        #expect(throws: Refusal.invalidQuantity) { try Listing.quantity(fromText: text) }
        #expect(throws: Refusal.invalidQuantity) { try world.run(.editListing(item: milk, ListingEdit(quantity: Int(text) ?? 0))) }
        #expect(world.listRow("Milk")?.quantity == 2)
    }

    @Test("Edit a listed item · a valid quantity is blank or 1 to 99", arguments: [("", nil), (" ", nil), ("1", 1), (" 99 ", 99)] as [(String, Int?)])
    func validQuantity(text: String, expected: Int?) throws {
        #expect(try Listing.quantity(fromText: text) == expected)
    }

    @Test("Edit a listed item · Remove keeps the catalog item")
    func removeKeepsCatalogItem() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.cart(item: milk), by: World.alex)
        try world.run(.unlist(item: milk))
        #expect(world.listed.isEmpty && world.catalog == ["Milk"])
        #expect(world.home.cart.isEmpty)
    }

    @Test("Empty states · Filters hide everything")
    func emptyStates() throws {
        var world = try World.standard()
        #expect(world.home.listContent().empty == .nothingHere)
        let milk = try world.add("Milk")
        #expect(world.home.listContent().empty == nil)
        #expect(world.home.listContent(Filter(category: World.dairy)).empty == .nothingMatches)
        #expect(world.home.listContent(Filter()).names == ["Milk"])
        try world.run(.cart(item: milk))
        #expect(world.home.listContent(Filter(category: World.dairy)).empty == .nothingHere)
    }
}
