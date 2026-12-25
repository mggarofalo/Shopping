import Foundation
import Testing
@testable import ShoppingCore

@Suite("cart-and-checkout")
struct CartTests {
    @Test("Move an item to my cart · Cart from the list; Take an item out of my cart · Uncart")
    func cartAndUncart() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 2, note: "whole")))
        let before = world.home
        try world.run(.cart(item: milk))
        #expect(world.listed.isEmpty && world.myCart == ["Milk"])
        #expect(world.cartRow("Milk")?.quantity == 2 && world.cartRow("Milk")?.alreadyPurchasedBy == nil)
        try world.run(.uncart(item: milk))
        #expect(world.home == before)
    }

    @Test("Carting an item that is not listed is refused")
    func cartUnlisted() throws {
        var world = try World.standard()
        let bread = try world.run(.createItem(ItemEdit(name: "Bread")))
        #expect(throws: Refusal.notListed) { try world.run(.cart(item: bread)) }
        #expect(throws: Refusal.notFound) { try world.run(.cart(item: "item-nothing")) }
    }

    @Test("Other shoppers' carts are visible and not editable · Alex carts Milk")
    func alexCartsMilk() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.cart(item: milk), by: World.alex)
        #expect(world.listRow("Milk")?.cartedBy == ["Alex"])
        #expect(world.myCart.isEmpty)
        try world.run(.cart(item: milk))
        #expect(world.myCart == ["Milk"] && world.home.cartContent(me: World.alex).names == ["Milk"])
    }

    @Test("In my cart view · Grouped, with the same store selection and search as the list")
    func cartGrouped() throws {
        var world = try World.standard()
        let butter = try world.add("Butter", category: World.dairy)
        let apples = try world.add("Apples", category: World.produce, stores: [World.costco])
        try world.run(.cart(item: butter))
        try world.run(.cart(item: apples))
        #expect(world.home.cartContent().sections.map(\.title) == ["Produce", "Dairy"])
        #expect(world.home.cartContent(Filter(store: World.wholeFoods)).names == ["Butter"])
        #expect(world.home.cartContent(Filter(search: "app")).names == ["Apples"])
        #expect(world.home.cartContent(Filter(search: "zzz")).empty == .nothingMatches)
        #expect(world.home.cartContent(Filter(search: "zzz")).total == 2)
    }

    @Test("Check out · Check out three, and Other carts untouched")
    func checkout() throws {
        var world = try World.standard()
        let ids = try ["Milk", "Bread", "Fish"].map { try world.add($0, stores: $0 == "Fish" ? [World.wholeFoods] : []) }
        let eggs = try world.add("Eggs")
        try world.run(.cart(item: eggs), by: World.alex)
        for id in ids { try world.run(.cart(item: id)) }
        #expect(world.home.cartContent(Filter(store: World.costco)).total == 3)
        try world.run(.checkout)
        #expect(world.undo.entries.last?.title == "Check out (3)")
        #expect(world.myCart.isEmpty && world.listed == ["Eggs"])
        #expect(world.catalog.count == 4)
        #expect(world.home.cartContent(me: World.alex).names == ["Eggs"])
        #expect(world.home.items[ids[0]]?.purchasedBy == Member.localID)
        #expect(world.home.items[ids[0]]?.purchasedAt == World.day0)
    }

    @Test("Already purchased notice · Partner bought it; Remove or Buy anyway · Remove")
    func partnerBoughtIt() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.cart(item: milk))
        try world.run(.cart(item: milk), by: World.alex)
        try world.run(.checkout, by: World.alex)
        #expect(world.listed.isEmpty && world.myCart == ["Milk"])
        #expect(world.cartRow("Milk")?.alreadyPurchasedBy == "Alex")
        let listBefore = world.home.items
        try world.run(.uncart(item: milk))
        #expect(world.myCart.isEmpty && world.home.items == listBefore)
    }

    @Test("Remove or Buy anyway · Buy anyway after relisting")
    func buyAnywayAfterRelisting() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.cart(item: milk))
        try world.run(.cart(item: milk), by: World.alex)
        try world.run(.checkout, by: World.alex)
        try world.run(.list(item: milk), by: World.alex)
        #expect(world.listed == ["Milk"] && world.cartRow("Milk")?.alreadyPurchasedBy == "Alex")
        try world.run(.buyAnyway(item: milk))
        #expect(world.listed.isEmpty && world.cartRow("Milk")?.alreadyPurchasedBy == nil)
        try world.run(.checkout)
        #expect(world.home.items[milk]?.listing == nil && world.myCart.isEmpty)
        #expect(world.home.items[milk]?.purchasedBy == Member.localID)
    }

    @Test("Remove or Buy anyway · Buy anyway while the item is off the list keeps an ordinary entry")
    func buyAnywayOffList() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.cart(item: milk))
        try world.run(.cart(item: milk), by: World.alex)
        try world.run(.checkout, by: World.alex)
        try world.run(.buyAnyway(item: milk))
        #expect(world.myCart == ["Milk"] && world.cartRow("Milk")?.alreadyPurchasedBy == nil)
        try world.run(.checkout)
        #expect(world.myCart.isEmpty && world.home.items[milk]?.purchasedBy == World.alex)
    }

    @Test("Checkout never removes a newer listing unasked · Unanswered notice")
    func unansweredNotice() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.cart(item: milk))
        try world.run(.cart(item: milk), by: World.alex)
        try world.run(.checkout, by: World.alex)
        try world.run(.list(item: milk), by: World.alex)
        try world.run(.checkout)
        #expect(world.myCart.isEmpty && world.listed == ["Milk"])
    }
}
