import Foundation
import Testing
@testable import ShoppingCore

/// One test per finding of the SHOPPING-565 review, named for the scenario it proves.
@Suite("Review findings")
struct ReviewFindingsTests {
    // MARK: - Restore notices across a relisting

    @Test("undo-and-restore · No notice without a loss · Listed again after my checkout, and Bought again after my checkout")
    func listedAgainAfterMyCheckout() throws {
        var w = try World.standard()
        let milk = try w.add("Milk")
        try w.run(.cart(item: milk))
        try w.run(.checkout)
        var incoming = try w.home.applying(.list(item: milk), by: World.alex, newID: { "L2" }).home
        #expect(w.home.overwrites(of: w.undo.entries, by: incoming).isEmpty)
        incoming = try incoming.applying(.cart(item: milk), by: World.alex).home
        incoming = try incoming.applying(.checkout, by: World.alex, at: World.day0.addingTimeInterval(60)).home
        #expect(w.home.overwrites(of: w.undo.entries, by: incoming).isEmpty)
    }

    @Test("undo-and-restore · No notice without a loss · A removal that was listed again raises no notice")
    func listedAgainAfterMyRemoval() throws {
        var w = try World.standard()
        let milk = try w.add("Milk")
        try w.run(.unlist(item: milk))
        let incoming = try w.home.applying(.list(item: milk), by: World.alex, newID: { "L2" }).home
        #expect(w.home.overwrites(of: w.undo.entries, by: incoming).isEmpty)
    }

    @Test("undo-and-restore · No notice without a loss · My edit was to a listing that is gone")
    func editToReplacedListing() throws {
        var w = try World.standard()
        let milk = try w.add("Milk")
        try w.run(.editListing(item: milk, ListingEdit(quantity: 3)))
        var incoming = try w.home.applying(.cart(item: milk), by: World.alex).home
        incoming = try incoming.applying(.checkout, by: World.alex).home
        incoming = try incoming.applying(.list(item: milk), by: World.alex, newID: { "L2" }).home
        #expect(w.home.overwrites(of: w.undo.entries, by: incoming).isEmpty)
        #expect(incoming.items[milk]?.listing?.quantity == nil)
    }

    @Test("undo-and-restore · Notice when my change was replaced: the same listing still raises it")
    func sameListingStillRaisesNotice() throws {
        var w = try World.standard()
        let milk = try w.add("Milk")
        try w.run(.editListing(item: milk, ListingEdit(quantity: 3)))
        let incoming = try w.home.applying(.editListing(item: milk, ListingEdit(quantity: 1)), by: World.alex).home
        let found = w.home.overwrites(of: w.undo.entries, by: incoming)
        #expect(found.map(\.path) == [["listing", "quantity"]])
        #expect(try incoming.applying(.restore(#require(found.first))).home.items[milk]?.listing?.quantity == 3)
    }

    // MARK: - Undo across a relisting

    @Test("undo-and-restore · Undo restores only what it changed · A newer listing is kept")
    func newerListingKept() throws {
        var w = try World.standard()
        let milk = try w.add("Milk")
        try w.run(.editListing(item: milk, ListingEdit(quantity: 3, urgent: true)))
        let mine = try #require(w.undo.entries.last)
        try w.run(.cart(item: milk), by: World.alex)
        try w.run(.checkout, by: World.alex)
        try w.run(.list(item: milk), by: World.alex)
        try w.run(.editListing(item: milk, ListingEdit(quantity: 5, urgent: true)), by: World.alex)
        let before = w.home
        w.home = w.home.undoing(mine)
        #expect(w.home.items[milk]?.listing?.quantity == 5 && w.home.items[milk]?.listing?.urgent == true)
        #expect(w.home == before)
    }

    @Test("undo-and-restore · Undo restores only what it changed · Undoing my add does not remove a newer listing")
    func undoAddKeepsNewerListing() throws {
        var w = try World.standard()
        let milk = try w.run(.createItem(ItemEdit(name: "Milk")))
        try w.run(.list(item: milk))
        let mine = try #require(w.undo.entries.last)
        try w.run(.cart(item: milk), by: World.alex)
        try w.run(.checkout, by: World.alex)
        try w.run(.list(item: milk), by: World.alex)
        w.home = w.home.undoing(mine)
        #expect(w.listed == ["Milk"])
    }

    @Test("undo-and-restore · Undo restores only what it changed: undoing my removal does not replace a newer listing")
    func undoRemovalKeepsNewerListing() throws {
        var w = try World.standard()
        let milk = try w.add("Milk")
        try w.run(.editListing(item: milk, ListingEdit(quantity: 2)))
        try w.run(.unlist(item: milk))
        let mine = try #require(w.undo.entries.last)
        try w.run(.list(item: milk), by: World.alex)
        try w.run(.editListing(item: milk, ListingEdit(quantity: 5)), by: World.alex)
        let before = w.home
        w.home = w.home.undoing(mine)
        #expect(w.home == before)
    }

    @Test("undo-and-restore · Undo restores only what it changed: undoing my checkout does not replace a newer listing")
    func undoCheckoutKeepsNewerListing() throws {
        var w = try World.standard()
        let milk = try w.add("Milk")
        try w.run(.editListing(item: milk, ListingEdit(quantity: 2)))
        try w.run(.cart(item: milk))
        try w.run(.checkout)
        let mine = try #require(w.undo.entries.last)
        try w.run(.list(item: milk), by: World.alex)
        let relisted = try #require(w.home.items[milk])
        w.home = w.home.undoing(mine)
        #expect(w.home.items[milk] == relisted && relisted.listing?.quantity == nil)
        #expect(w.cartRow("Milk")?.alreadyPurchasedBy == "Me")
    }

    @Test("undo-and-restore · Undo restores only what it changed: undoing the add of a new item keeps it once someone listed it again")
    func undoNewItemKeepsNewerListing() throws {
        var w = try World.standard()
        let milk = try w.add("Milk")
        let mine = try #require(w.undo.entries.last)
        try w.run(.cart(item: milk), by: World.alex)
        try w.run(.checkout, by: World.alex)
        try w.run(.list(item: milk), by: World.alex)
        w.home = w.home.undoing(mine)
        #expect(w.listed == ["Milk"])
    }

    @Test("undo-and-restore · Restore: a value from a listing that has been replaced is not written onto the new one")
    func restoreOntoReplacedListing() throws {
        var w = try World.standard()
        let milk = try w.add("Milk")
        try w.run(.editListing(item: milk, ListingEdit(quantity: 3)))
        let incoming = try w.home.applying(.editListing(item: milk, ListingEdit(quantity: 1)), by: World.alex).home
        let notice = try #require(w.home.overwrites(of: w.undo.entries, by: incoming).first)
        w.home = incoming
        try w.run(.cart(item: milk), by: World.alex)
        try w.run(.checkout, by: World.alex)
        try w.run(.list(item: milk), by: World.alex)
        let outcome = try w.home.applying(.restore(notice))
        #expect(outcome.home == w.home && outcome.undo == nil)
    }

    // MARK: - Undo and carts

    @Test("undo-and-restore · Undo leaves no cart entry without its item · Checkout undone after a one-time item expired")
    func checkoutUndoneAfterExpiry() throws {
        var w = try World.standard()
        let candles = try w.add("Candles", oneTime: true)
        try w.run(.cart(item: candles))
        try w.run(.checkout)
        w.home = w.home.discardingExpiredOneTimeItems(at: World.day0.addingTimeInterval(8 * 86_400))
        w.undoLast()
        #expect(w.home.items.isEmpty && w.home.cart.isEmpty && w.home.cartContent().total == 0)
    }

    @Test("undo-and-restore · Undo leaves no cart entry without its item · Add undone while in Alex's cart")
    func addUndoneWhileCarted() throws {
        var w = try World.standard()
        let milk = try w.add("Milk")
        let mine = try #require(w.undo.entries.last)
        try w.run(.cart(item: milk), by: World.alex)
        w.home = w.home.undoing(mine)
        #expect(w.home.items[milk] == nil && w.home.cart.isEmpty)

        let eggs = try w.run(.createItem(ItemEdit(name: "Eggs")))
        try w.run(.list(item: eggs))
        let listed = try #require(w.undo.entries.last)
        try w.run(.cart(item: eggs), by: World.alex)
        w.home = w.home.undoing(listed)
        #expect(w.home.items[eggs]?.listing == nil && w.home.cart.isEmpty)
        #expect(w.cartRow("Eggs", me: World.alex) == nil)
    }

    // MARK: - Removal and carts

    /// Alex bought Milk while I held it, it was listed again, and I chose Buy anyway.
    private func boughtAnyway() throws -> (World, milk: String) {
        var w = try World.standard()
        let milk = try w.add("Milk")
        try w.run(.cart(item: milk))
        try w.run(.cart(item: milk), by: World.alex)
        try w.run(.checkout, by: World.alex)
        try w.run(.list(item: milk), by: World.alex)
        #expect(w.cartRow("Milk")?.alreadyPurchasedBy == "Alex")
        try w.run(.buyAnyway(item: milk))
        #expect(w.cartRow("Milk") != nil && w.cartRow("Milk")?.alreadyPurchasedBy == nil)
        return (w, milk)
    }

    @Test("grocery-list · Removing from the list empties carts · Removed while in Alex's cart")
    func removedWhileInAlexsCart() throws {
        var w = try World.standard()
        let milk = try w.add("Milk")
        try w.run(.cart(item: milk), by: World.alex)
        try w.run(.unlist(item: milk))
        #expect(w.home.cart.isEmpty && w.cartRow("Milk", me: World.alex) == nil)
    }

    @Test("grocery-list · Removing from the list empties carts · Removed after Buy anyway")
    func removedAfterBuyAnyway() throws {
        var (w, milk) = try boughtAnyway()
        try w.run(.unlist(item: milk), by: World.alex)
        #expect(w.myCart.isEmpty && w.home.cart.isEmpty)
    }

    @Test("catalog · Delete a catalog item: it leaves every cart, including a Buy anyway entry")
    func deleteEmptiesCarts() throws {
        var (w, milk) = try boughtAnyway()
        try w.run(.cart(item: milk), by: World.alex)
        try w.run(.deleteItem(item: milk), by: World.alex)
        #expect(w.home.cart.isEmpty && w.myCart.isEmpty)
    }

    @Test("cart-and-checkout · Remove or Buy anyway · Bought again after Buy anyway")
    func boughtAgainAfterBuyAnyway() throws {
        var (w, milk) = try boughtAnyway()
        try w.run(.cart(item: milk), by: World.alex)
        try w.run(.checkout, by: World.alex)
        #expect(w.cartRow("Milk")?.alreadyPurchasedBy == "Alex")
        #expect(w.listed.isEmpty)
    }

    @Test("cart-and-checkout · Check out · Notice entries are not counted")
    func checkoutCount() throws {
        var (w, milk) = try boughtAnyway()
        let eggs = try w.add("Eggs")
        let salt = try w.add("Salt")
        try w.run(.cart(item: eggs))
        try w.run(.cart(item: salt))
        #expect(w.home.checkoutCount() == 3 && w.home.cartContent().total == 3)
        try w.run(.cart(item: milk), by: World.alex)
        try w.run(.checkout, by: World.alex)
        try w.run(.cart(item: salt), by: World.alex)
        #expect(w.cartRow("Milk")?.alreadyPurchasedBy == "Alex")
        #expect(w.home.checkoutCount() == 2 && w.home.cartContent().total == 3)
        #expect(w.home.checkoutCount(me: World.alex) == 1)
        try w.run(.checkout)
        #expect(w.undo.entries.last?.title == "Check out (2)" && w.myCart.isEmpty)
    }

    // MARK: - Record names

    @Test("import · A restriction with no store stays a restriction · A store named Missing")
    func storeNamedMissing() throws {
        let file = ExportFile(stores: ["Costco"], items: [ExportItem(name: "Honey", anyStore: false, listed: ExportListing())])
        var home = try Home(name: "H").importing(file)
        let missing = try #require(try home.applying(.addEntry(.store, name: "Missing")).subject)
        home = try home.applying(.addEntry(.store, name: "Missing")).home
        let honey = try #require(home.items["item-honey"])
        #expect(home.storeSummary(honey) == "Unknown store")
        #expect(!honey.isEligible(at: missing))
        #expect(home.listContent(Filter(store: missing)).names.isEmpty)
        #expect(try home.applying(.deleteEntry(.store, id: missing)).home.stores[missing] == nil)

        let named = ExportFile(stores: ["Missing"], items: [ExportItem(name: "Honey", anyStore: false, listed: ExportListing())])
        let imported = try Home(name: "H").importing(named)
        #expect(imported.storeSummary(try #require(imported.items["item-honey"])) == "Unknown store")
    }

    @Test("Record names are the same for a name typed precomposed and decomposed")
    func recordNamesNormalizeUnicode() throws {
        let composed = "Jalape\u{00F1}o", decomposed = "Jalapen\u{0303}o"
        #expect(Names.recordName("item", composed) == Names.recordName("item", decomposed))
        var w = try World.standard()
        let first = try w.add(composed)
        #expect(try w.add(decomposed) == first)
        #expect(w.home.items.count == 1)
    }

    @Test("Record names of long names that differ only at the end stay different and within 200 characters")
    func longRecordNames() {
        let stem = String(repeating: "é", count: 40)
        let apples = Names.recordName("item", stem + " apples"), pears = Names.recordName("item", stem + " pears")
        #expect(apples != pears)
        #expect(apples.count <= 205 && pears.count <= 205)
        #expect(apples == Names.recordName("item", stem + " APPLES "))
        #expect(apples.allSatisfy { $0.isASCII })
    }

    // MARK: - Decoding

    @Test("A record missing a field decodes with that field's default")
    func recordsDecodeWithDefaults() throws {
        let json = #"{"name":"Home","items":{"item-milk":{"name":"Milk","listing":{"id":"L1","addedAt":0}}}}"#
        let home = try JSONDecoder().decode(Home.self, from: Data(json.utf8))
        let milk = try #require(home.items["item-milk"])
        #expect(milk.storeRefs.isEmpty && milk.note.isEmpty && !milk.oneTime && milk.categoryRef == nil)
        #expect(milk.listing?.note == "" && milk.listing?.urgent == false && milk.listing?.quantity == nil)
        #expect(home.stores.isEmpty && home.cart.isEmpty && home.members.isEmpty)
        #expect(home.listContent().names == ["Milk"])
        #expect(try JSONDecoder().decode(Home.self, from: JSONEncoder().encode(home)) == home)
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(Home.self, from: Data(#"{"name":"Home","items":{"item-milk":{}}}"#.utf8))
        }
    }
}
