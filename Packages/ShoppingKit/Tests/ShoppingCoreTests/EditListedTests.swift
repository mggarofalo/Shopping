import Foundation
import Testing
@testable import ShoppingCore

@Suite("SHOPPING-566 review fixes")
struct EditListedTests {
    @Test("grocery-list · Edit a listed item · Category set from the list; undo-and-restore · One undo step for one edit · Editor save undone at once")
    func editorSaveIsOneStep() throws {
        var world = try World.standard()
        let oat = try world.add("Oat milk")
        let steps = world.undo.entries.count
        try world.run(.editListed(
            item: oat, ItemEdit(name: "Oat milk", category: World.dairy, stores: [World.costco]), ListingEdit(quantity: 2)
        ))
        #expect(world.home.listContent().sections.map(\.title) == ["Dairy"])
        #expect(world.home.catalogSections().map(\.title) == ["Dairy"])
        #expect(world.listRow("Oat milk")?.quantity == 2 && world.listRow("Oat milk")?.storeSummary == "Costco")
        #expect(world.undo.entries.count == steps + 1)
        world.undoLast()
        #expect(world.home.listContent().sections.map(\.title) == ["Uncategorized"])
        #expect(world.listRow("Oat milk")?.quantity == nil && world.listRow("Oat milk")?.storeSummary == "Any store")
    }

    @Test("one-time-items · Add a one-time item · Category set afterwards")
    func oneTimeCategoryAfterwards() throws {
        var world = try World.standard()
        let candles = try world.add("Birthday candles", oneTime: true)
        try world.run(.editListed(item: candles, ItemEdit(name: "Birthday candles", category: World.produce), ListingEdit()))
        #expect(world.home.listContent().sections.map(\.title) == ["Produce"])
        #expect(world.catalog.isEmpty && world.listRow("Birthday candles")?.oneTime == true)
    }

    @Test("An editor save that is refused changes nothing")
    func refusedSaveChangesNothing() throws {
        var world = try World.standard()
        let milk = try world.add("Milk")
        let before = world.home
        #expect(throws: Refusal.invalidQuantity) {
            try world.run(.editListed(item: milk, ItemEdit(name: "Milk", category: World.dairy), ListingEdit(quantity: 0)))
        }
        #expect(world.home == before)
    }

    @Test("undo-and-restore · One undo step for one edit · Quantity steps undone at once")
    func quantityStepsFold() throws {
        var world = try World.standard()
        let eggs = try world.add("Eggs")
        try world.run(.editListing(item: eggs, ListingEdit(quantity: 12)))
        var undo = world.undo
        for quantity in 13...15 {
            let outcome = try world.home.applying(.editListing(item: eggs, ListingEdit(quantity: quantity)))
            world.home = outcome.home
            let entry = try #require(outcome.undo)
            // The first step of a run is its own entry; the rest join it.
            if quantity == 13 { undo.push(entry) } else { undo.extend(with: entry) }
        }
        #expect(undo.entries.count == world.undo.entries.count + 1)
        let run = undo.pop()
        world.home = world.home.undoing(try #require(run))
        #expect(world.listRow("Eggs")?.quantity == 12)
    }

    @Test("Steps that cancel out leave no undo entry, and a different record is not folded in")
    func foldingEdges() throws {
        var world = try World.standard()
        let eggs = try world.add("Eggs")
        let milk = try world.add("Milk")
        var undo = UndoList()
        func step(_ item: String, _ quantity: Int?) throws -> UndoEntry {
            let outcome = try world.home.applying(.editListing(item: item, ListingEdit(quantity: quantity)))
            world.home = outcome.home
            return try #require(outcome.undo)
        }
        undo.push(try step(eggs, 2))
        undo.extend(with: try step(milk, 2))
        #expect(undo.entries.count == 2)
        undo.extend(with: try step(milk, nil))
        #expect(undo.entries.count == 1 && undo.entries.last?.changes.first?.id == eggs)
    }
}
