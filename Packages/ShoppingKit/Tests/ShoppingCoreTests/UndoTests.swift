import Foundation
import Testing
@testable import ShoppingCore

/// Only a checkout is undone by the shopper. The other undo tests cover the undo list itself,
/// which Restore and the rollback of a failed save read.
@Suite("undo-and-restore")
struct UndoTests {
    @Test("The undo list: a removal is undone")
    func undoRemoval() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 2)))
        try world.run(.unlist(item: milk))
        #expect(world.listed.isEmpty)
        world.undoLast()
        #expect(world.listRow("Milk")?.quantity == 2)
    }

    @Test("The undo list: two steps back")
    func stepBackTwice() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        let eggs = try world.add("Eggs")
        try world.run(.cart(item: milk))
        try world.run(.cart(item: eggs))
        world.undoLast()
        world.undoLast()
        #expect(world.listed == ["Eggs", "Milk"] && world.myCart.isEmpty)
    }

    @Test("Undo checkout · Checkout undone")
    func checkoutUndone() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        let eggs = try world.add("Eggs")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 2, note: "whole", person: World.sam)))
        try world.run(.cart(item: milk))
        try world.run(.cart(item: eggs))
        let before = world.home
        try world.run(.checkout)
        world.undoLast()
        #expect(world.home == before)
        #expect(world.myCart == ["Eggs", "Milk"] && world.cartRow("Milk")?.quantity == 2)
        #expect(world.home.listContent(me: World.alex).sections.flatMap(\.rows).map(\.cartedBy) == [["Me"], ["Me"]])
    }

    @Test("Undo keeps later changes · A newer listing is kept")
    func newerListingKeptAfterCheckout() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 3)))
        try world.run(.cart(item: milk))
        try world.run(.checkout)
        let mine = try #require(world.undo.entries.last)
        try world.run(.list(item: milk), by: World.alex)
        try world.run(.editListing(item: milk, ListingEdit(quantity: 5)), by: World.alex)
        world.home = world.home.undoing(mine)
        #expect(world.home.items[milk]?.listing?.quantity == 5)
    }

    @Test("A Home and an undo list saved with the Urgent marking still open, and the undo still works")
    func savedUrgentIsIgnored() throws {
        let listing = #"{"id":"L1","addedAt":0,"quantity":2,"note":"","urgent":true}"#
        let json = #"{"name":"Home","items":{"item-milk":{"name":"Milk","listing":\#(listing)}}}"#
        var home = try JSONDecoder().decode(Home.self, from: Data(json.utf8))
        #expect(home.listContent().sections.flatMap(\.rows).map(\.quantity) == [2])
        let entry = #"{"id":"\#(UUID().uuidString)","title":"Remove Milk","changes":[{"kind":"item","id":"item-milk","#
            + #""before":{"name":"Milk","listing":\#(listing)},"after":{"name":"Milk"}}]}"#
        let removal = try JSONDecoder().decode(UndoEntry.self, from: Data(entry.utf8))
        home = try home.applying(.unlist(item: "item-milk")).home
        #expect(home.listContent().names.isEmpty)
        home = home.undoing(removal)
        #expect(home.listContent().sections.flatMap(\.rows).map(\.quantity) == [2])
        #expect(!String(decoding: try JSONEncoder().encode(home), as: UTF8.self).contains("urgent"))
    }

    @Test("The undo list round-trips through its file form")
    func undoListRoundTrips() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.cart(item: milk))
        try world.run(.checkout)
        let reloaded = try JSONDecoder().decode(UndoList.self, from: JSONEncoder().encode(world.undo))
        #expect(reloaded == world.undo)
        let home = try JSONDecoder().decode(Home.self, from: JSONEncoder().encode(world.home))
        #expect(home == world.home)
        #expect(home.undoing(try #require(reloaded.entries.last)).cartContent().names == ["Milk"])
    }

    @Test("The undo list keeps the last 20")
    func keepsTwenty() throws {
        var world = try World.standard()
        for number in 1...25 { try world.add("Item \(number)") }
        #expect(world.undo.entries.count == 20)
        #expect(world.undo.entries.first?.title == "Add Item 6")
        for _ in 1...25 { world.undoLast() }
        #expect(world.listed.count == 5)
    }

    @Test("The undo list: a later edit by someone else is kept")
    func laterEditKept() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 2)))
        let mine = try world.home.applying(.editListing(item: milk, ListingEdit(quantity: 3)))
        let theirs = try mine.home.applying(.editListing(item: milk, ListingEdit(quantity: 3, note: "whole")), by: World.alex)
        let undone = theirs.home.undoing(try #require(mine.undo))
        #expect(undone.items[milk]?.listing?.quantity == 2 && undone.items[milk]?.listing?.note == "whole")
    }

    @Test("Notice when my change was replaced · Offline edit loses; Restore · Restore my quantity")
    func offlineEditLoses() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 3)))
        let incoming = try world.home.applying(.editListing(item: milk, ListingEdit(quantity: 1)), by: World.alex).home
        let found = world.home.overwrites(of: world.undo.entries, by: incoming)
        #expect(found == [Overwrite(
            kind: .item, recordID: milk, path: ["listing", "quantity"], mine: .number(3), theirs: .number(1),
            listingID: world.home.items[milk]?.listing?.id
        )])
        let restored = try incoming.applying(.restore(try #require(found.first)))
        #expect(restored.home.items[milk]?.listing?.quantity == 3)
        #expect(restored.home.undoing(try #require(restored.undo)) == incoming)
        #expect(try JSONDecoder().decode([Overwrite].self, from: JSONEncoder().encode(found)) == found)
    }

    @Test("No notice without a loss · Different details, the same value, or a purchase", arguments: [
        Command.editListing(item: "item-milk", ListingEdit(quantity: 3, note: "whole")),
        .editListing(item: "item-milk", ListingEdit(quantity: 3)),
        .editItem(item: "item-milk", ItemEdit(name: "Whole milk")),
        .unlist(item: "item-milk"),
        .deleteItem(item: "item-milk"),
    ])
    func noNotice(theirs: Command) throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        try world.run(.editListing(item: milk, ListingEdit(quantity: 3)))
        let incoming = try world.home.applying(theirs, by: World.alex).home
        #expect(world.home.overwrites(of: world.undo.entries, by: incoming).isEmpty)
    }

    @Test("Property: undoing any change restores the Home exactly", arguments: [1, 2, 3, 4, 5] as [UInt64])
    func undoRestoresExactly(seed: UInt64) throws {
        var random = SeededGenerator(state: seed)
        var world = try World.standard()
        var carriedOut = 0
        for step in 0..<300 {
            let before = world.home
            let items = before.items.keys.sorted()
            let item = items.randomElement(using: &random) ?? "item-none"
            let name = ["Milk", "Eggs", "Kale", "Fish", "Bread", "Tea"].randomElement(using: &random)!
            let store = [World.costco, World.wholeFoods, "store-gone"].randomElement(using: &random)!
            let commands: [Command] = [
                .add(name: name), .add(name: name, category: World.dairy, stores: [store]), .add(name: name, oneTime: true),
                .list(item: item), .unlist(item: item), .cart(item: item), .uncart(item: item), .buyAnyway(item: item),
                .checkout, .promote(item: item), .deleteItem(item: item),
                .editListing(item: item, ListingEdit(quantity: Int.random(in: 0...100, using: &random), note: name, person: World.sam)),
                .editItem(item: item, ItemEdit(name: name + " 2", category: World.produce, stores: [store], note: name)),
                .addEntry(.person, name: name), .renameEntry(.store, id: World.costco, name: name),
                .reorder(.category, ids: [World.dairy, World.produce].shuffled(using: &random)),
                .deleteEntry(.person, id: World.sam), .deleteEntry(.store, id: World.traderJoes),
            ]
            let member = step.isMultiple(of: 3) ? World.alex : Member.localID
            guard let outcome = try? before.applying(commands.randomElement(using: &random)!, by: member, at: World.day0, newID: { "n\(step)" }) else { continue }
            world.home = outcome.home
            guard let entry = outcome.undo else { continue }
            carriedOut += 1
            #expect(outcome.home.undoing(entry) == before)
            #expect(outcome.home.undoing(try JSONDecoder().decode(UndoEntry.self, from: JSONEncoder().encode(entry))) == before)
        }
        #expect(carriedOut > 60)
    }

    @Test("Property: a purchased item never returns to the list through an edit", arguments: [11, 12, 13] as [UInt64])
    func purchasedStaysOffTheList(seed: UInt64) throws {
        var random = SeededGenerator(state: seed)
        var world = try World.standard()
        let milk = try world.add("Milk")
        var edits: [UndoEntry] = []
        for quantity in 1...5 {
            let outcome = try world.home.applying(.editListing(item: milk, ListingEdit(quantity: quantity)))
            world.home = outcome.home
            edits.append(try #require(outcome.undo))
        }
        let standing = world.home
        try world.run(.cart(item: milk), by: World.alex)
        try world.run(.checkout, by: World.alex)
        let lost = standing.overwrites(of: edits, by: world.home)
        #expect(lost.isEmpty)
        for _ in 0..<40 {
            switch Int.random(in: 0..<4, using: &random) {
            case 0: world.home = world.home.undoing(edits.randomElement(using: &random)!)
            case 1: _ = try? world.run(.editListing(item: milk, ListingEdit(quantity: 7)))
            case 2: try world.run(.editItem(item: milk, ItemEdit(name: "Milk", note: "n\(Int.random(in: 0..<9, using: &random))")))
            default:
                let overwrite = Overwrite(kind: .item, recordID: milk, path: ["listing", "quantity"], mine: .number(4), theirs: nil)
                try world.run(.restore(overwrite))
            }
            #expect(world.home.items[milk]?.listing == nil)
        }
    }
}
