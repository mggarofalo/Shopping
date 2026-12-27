import Foundation
import Observation
import ShoppingCore
import ShoppingFixtures
import Synchronization
import Testing
@testable import ShoppingStore

@MainActor @Suite("ShoppingStore")
struct StoreTests {
    let directory = FileManager.default.temporaryDirectory.appending(path: "shoppingkit-\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "shoppingkit-\(UUID().uuidString)")!

    func open() throws -> HomeState {
        HomeState(store: try HomeStore(directory: directory), defaults: defaults)
    }

    @Test("responsiveness · Changes show at once: a write is in the snapshot before it reaches disk")
    func writeShowsThenPersists() async throws {
        let state = try open()
        #expect(state.list.empty == .nothingHere && state.undoTitle == nil)
        let milk = try #require(try state.run(.add(name: "Milk")))
        #expect(state.list.sections.flatMap(\.rows).map(\.name) == ["Milk"])
        #expect(state.catalog.flatMap(\.rows).map(\.onList) == [true] && state.undoTitle == "Add Milk")
        #expect(!FileManager.default.fileExists(atPath: directory.appending(path: "home.json").path))
        try state.run(.cart(item: milk))
        #expect(state.list.empty == .nothingHere && state.cart.total == 1)
        await state.waitForSave()
        let reopened = try open()
        #expect(reopened.home == state.home && reopened.cart.total == 1 && reopened.undoTitle == "Cart Milk")
    }

    @Test("The undo list is saved with the Home: a checkout is undone after a relaunch")
    func relaunchThenUndo() async throws {
        let state = try open()
        let milk = try #require(try state.run(.add(name: "Milk")))
        try state.run(.editListing(item: milk, ListingEdit(quantity: 2)))
        try state.run(.cart(item: milk))
        try state.run(.checkout)
        await state.waitForSave()
        let reopened = try open()
        #expect(reopened.cart.total == 0 && reopened.undoTitle == "Check out (1)")
        reopened.undo()
        #expect(reopened.cart.sections.flatMap(\.rows).map(\.quantity) == [2])
        await reopened.waitForSave()
        #expect(try open().undoTitle == "Cart Milk")
    }

    @Test("The undo list: a run of steps is one entry")
    func stepperRunIsOneUndo() throws {
        let state = try open()
        let eggs = try #require(try state.run(.add(name: "Eggs")))
        try state.run(.editListing(item: eggs, ListingEdit(quantity: 13)))
        try state.run(.editListing(item: eggs, ListingEdit(quantity: 14)), extendingUndo: true)
        try state.run(.editListing(item: eggs, ListingEdit(quantity: 15)), extendingUndo: true)
        state.undo()
        #expect(state.list.sections.flatMap(\.rows).map(\.quantity) == [nil] && state.undoTitle == "Add Eggs")
        // After an undo there is no run to join: the step is its own entry, not part of the add.
        try state.run(.editListing(item: eggs, ListingEdit(quantity: 2)), extendingUndo: true)
        state.undo()
        #expect(state.list.sections.flatMap(\.rows).map(\.name) == ["Eggs"] && state.undoTitle == "Add Eggs")
        #expect(state.home.isInCart(eggs) == false)
    }

    @Test("A failed save rolls the change back and says so")
    func failedSaveRollsBack() async throws {
        let state = try open()
        try state.run(.add(name: "Milk"))
        await state.waitForSave()
        try FileManager.default.removeItem(at: directory)
        try Data().write(to: directory)
        try state.run(.add(name: "Eggs"))
        try state.run(.add(name: "Flour"))
        #expect(state.list.total == 3)
        await state.waitForSave()
        #expect(state.list.sections.flatMap(\.rows).map(\.name) == ["Milk"])
        #expect(state.undoTitle == "Add Milk" && state.saveError != nil)
        #expect(state.catalog.flatMap(\.rows).count == 1)
    }

    @Test("undo-and-restore · A change that cannot be saved is undone · Save fails")
    func saveFailsThenRelaunch() async throws {
        let state = try open()
        try state.run(.add(name: "Milk"))
        await state.waitForSave()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
        try state.run(.add(name: "Eggs"))
        await state.waitForSave()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        #expect(state.list.sections.flatMap(\.rows).map(\.name) == ["Milk"])
        #expect(state.undoTitle == "Add Milk" && state.saveError != nil)
        let reopened = try open()
        #expect(reopened.list.sections.flatMap(\.rows).map(\.name) == ["Milk"] && reopened.undoTitle == "Add Milk")
        #expect(reopened.home == state.home)
    }

    @Test("One file holds the Home and the undo list, so a save cannot keep one and lose the other")
    func oneFile() async throws {
        let state = try open()
        try state.run(.add(name: "Milk"))
        await state.waitForSave()
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["home.json"])
        // Whatever sits where the old undo file was cannot make a save half fail.
        try FileManager.default.createDirectory(at: directory.appending(path: "undo.json/x"), withIntermediateDirectories: true)
        try state.run(.add(name: "Eggs"))
        await state.waitForSave()
        #expect(state.saveError == nil)
        let reopened = try open()
        #expect(reopened.list.sections.flatMap(\.rows).map(\.name) == ["Eggs", "Milk"] && reopened.undoTitle == "Add Eggs")
    }

    @Test("A Home file missing fields added later opens with their defaults")
    func fileMissingFields() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "home.json")
        try Data(#"{"home":{"name":"Ours","items":{"item-milk":{"name":"Milk","listing":{"id":"L1","addedAt":0}}}}}"#.utf8).write(to: url)
        let state = try open()
        #expect(state.home.name == "Ours" && state.undoTitle == nil)
        #expect(state.list.sections.flatMap(\.rows).map(\.name) == ["Milk"])
        try state.run(.add(name: "Eggs"))
        await state.waitForSave()
        #expect(try open().list.total == 2)
    }

    @Test("store-views · Store selection is per device · Selected store deleted")
    func selectedStoreDeleted() throws {
        let state = HomeState(home: Fixture.small.home, defaults: defaults)
        let aldi = try #require(try state.run(.addEntry(.store, name: "Aldi")))
        let produce = try #require(try state.run(.addEntry(.category, name: "Tinned")))
        state.filter = Filter(store: aldi, category: produce)
        #expect(state.list.empty == .nothingMatches)
        try state.run(.deleteEntry(.category, id: produce))
        #expect(state.filter.category == nil && state.filter.store == aldi)
        try state.run(.deleteEntry(.store, id: aldi))
        #expect(state.filter.store == nil && defaults.string(forKey: "selectedStore") == nil)
        #expect(state.list.sections.flatMap(\.rows).count == state.list.total && state.list.empty == nil)
        state.filter.store = try #require(state.stores.first?.id)
        state.undo()
        state.undo()
        #expect(state.filter.store != nil)
    }

    @Test("store-views · Store needs count what is still to buy · In my cart, and Search and filters")
    func storeNeeds() throws {
        let state = HomeState(home: Fixture.typical.home, defaults: defaults)
        let id = { (name: String) in state.stores.first { $0.name == name }?.id ?? "" }
        let needs = [
            id("Costco"): StoreNeed(only: 1, shared: 1), id("Trader Joe's"): StoreNeed(shared: 1),
            id("Whole Foods"): StoreNeed(only: 1), id("Harbor Market"): StoreNeed(only: 1),
        ]
        #expect(state.storeNeeds == needs)
        state.filter = Filter(store: id("Whole Foods"), search: "milk", category: RowSection.uncategorizedID)
        #expect(state.storeNeeds == needs)
        try state.run(.cart(item: try #require(state.home.catalogID(named: "Coffee"))))
        #expect(state.storeNeeds[id("Trader Joe's")] == nil && state.storeNeeds[id("Costco")] == StoreNeed(only: 1))
        state.undo()
        #expect(state.storeNeeds == needs)
    }

    @Test("A Home file that cannot be read is an error and is left alone")
    func unreadableHomeFile() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "home.json")
        try Data("not json".utf8).write(to: url)
        #expect(throws: (any Error).self) { try HomeStore(directory: directory) }
        #expect(try Data(contentsOf: url) == Data("not json".utf8))
    }

    @Test("store-views · Store selection is per device · Relaunch, and Cleared")
    func storeSelection() async throws {
        let state = HomeState(home: Fixture.small.home, store: try HomeStore(directory: directory), defaults: defaults)
        let costco = try #require(state.stores.first { $0.name == "Costco" }?.id)
        state.filter.store = costco
        try state.run(.add(name: "Fish"))
        #expect(state.list.sections.flatMap(\.rows).map(\.name) == ["Apples", "Milk", "Paper towels"])
        await state.waitForSave()
        let reopened = try open()
        #expect(reopened.filter.store == costco && reopened.list.total == 4)
        reopened.filter.store = nil
        #expect(reopened.list.sections.flatMap(\.rows).count == 4)
        #expect(try open().filter.store == nil)
    }

    @Test("The add field's matches and the catalog search follow the text")
    func matchesAndSearch() throws {
        let state = HomeState(home: Fixture.typical.home, defaults: defaults)
        state.addText = "mil"
        #expect(state.addMatches.map(\.name) == ["Milk", "Oat milk"])
        try state.run(.add(name: "Milkshake"))
        #expect(state.addMatches.map(\.name) == ["Milk", "Milkshake", "Oat milk"])
        state.undo()
        #expect(state.addMatches.map(\.name) == ["Milk", "Oat milk"])
        state.catalogSearch = "creme"
        #expect(state.catalog.flatMap(\.rows).map(\.name) == ["Crème fraîche"])
        #expect(throws: Refusal.nameTaken(existing: "Milk")) { try state.run(.createItem(ItemEdit(name: "milk"))) }
    }

    @Test("import · Import replaces contents; A bad file changes nothing")
    func importThroughState() async throws {
        let state = try open()
        try state.run(.add(name: "Test item"))
        #expect(throws: ImportError.notAnExport) { try state.importFile(Data("photo".utf8)) }
        #expect(state.list.total == 1)
        try state.importFile(Fixture.typical.data)
        #expect(state.list.total == 14 && state.catalog.flatMap(\.rows).count == 60 && state.undoTitle == nil)
        #expect(state.stores.count == 5 && state.categories.count == 8 && state.people.count == 2)
        await state.waitForSave()
        #expect(try open().list == state.list)
    }

    @Test("one-time-items · Discarded: a launch drops one-time items bought over 7 days ago")
    func launchDiscards() async throws {
        let state = try open()
        let candles = try #require(try state.run(.add(name: "Birthday candles", oneTime: true)))
        try state.run(.cart(item: candles))
        try state.run(.checkout)
        await state.waitForSave()
        let store = try HomeStore(directory: directory)
        #expect(HomeState(store: store, defaults: defaults, now: Date().addingTimeInterval(6 * 86_400)).home.items.count == 1)
        let later = HomeState(store: store, defaults: defaults, now: Date().addingTimeInterval(8 * 86_400))
        #expect(later.home.items.isEmpty)
        await later.waitForSave()
        #expect(try HomeStore(directory: directory).initial.home.items.isEmpty)
    }

    @Test("one-time-items · Bought one-time items do not accumulate · Discarded without a relaunch")
    func discardedWithoutRelaunch() async throws {
        let state = try open()
        let candles = try #require(try state.run(.add(name: "Birthday candles", oneTime: true)))
        try state.run(.cart(item: candles))
        try state.run(.checkout)
        state.discardExpiredOneTimeItems(at: Date().addingTimeInterval(6 * 86_400))
        #expect(state.home.items.count == 1)
        state.discardExpiredOneTimeItems(at: Date().addingTimeInterval(8 * 86_400))
        #expect(state.home.items.isEmpty)
        state.undo()
        #expect(state.home.items.isEmpty && state.cart.total == 0 && state.checkoutCount == 0)
        await state.waitForSave()
        #expect(try open().home.items.isEmpty)
    }

    @Test("cart-and-checkout · Check out · Notice entries are not counted: the count is ready for the view")
    func checkoutCountInState() throws {
        let state = HomeState(home: Fixture.typical.home, defaults: defaults)
        #expect(state.checkoutCount == 1 && state.cart.total == 1)
        let milk = try #require(state.list.sections.flatMap(\.rows).first?.id)
        try state.run(.cart(item: milk))
        #expect(state.checkoutCount == 2)
        state.filter.search = "zzz"
        #expect(state.checkoutCount == 2 && state.cart.empty == .nothingMatches)
        try state.run(.checkout)
        #expect(state.checkoutCount == 0 && state.undoTitle == "Check out (2)")
    }

    @Test("Typing in one field leaves the values the other inputs feed untouched")
    func inputsRefreshOnlyWhatTheyFeed() {
        let state = HomeState(home: Fixture.typical.home, defaults: defaults)
        func changed(by action: () -> Void) -> Set<String> {
            let touched = Mutex(Set<String>())
            func watch(_ name: String, _ read: () -> Void) {
                withObservationTracking(read) { touched.withLock { _ = $0.insert(name) } }
            }
            watch("list") { _ = state.list }
            watch("cart") { _ = state.cart }
            watch("catalog") { _ = state.catalog }
            watch("addMatches") { _ = state.addMatches }
            watch("stores") { _ = state.stores }
            action()
            return touched.withLock { $0 }
        }
        #expect(changed { state.addText = "mil" } == ["addMatches"])
        #expect(changed { state.catalogSearch = "mil" } == ["catalog"])
        #expect(changed { state.filter.search = "mil" }.isSubset(of: ["list", "cart"]))
    }

    @Test("responsiveness · Cold launch: the launch read, a write and a keystroke stay cheap", arguments: [Fixture.items500, .items1000])
    func launchCost(fixture: Fixture) async throws {
        try await HomeStore(directory: directory).save(HomeStore.Contents(home: fixture.home))
        let clock = ContinuousClock()
        func milliseconds(_ work: () throws -> Void) rethrows -> Double {
            let samples = try (0..<9).map { _ in try clock.measure(work) }.sorted()
            return Double(samples[4].components.attoseconds) / 1e15 + Double(samples[4].components.seconds) * 1000
        }
        var state = try open()
        let launch = try milliseconds { state = try open() }
        var number = 0
        let write = try milliseconds {
            number += 1
            try state.run(.add(name: "Brand new item \(number)"))
        }
        let keystroke = milliseconds {
            number += 1
            state.addText = number.isMultiple(of: 2) ? "sal" : "salt"
        }
        let search = milliseconds {
            number += 1
            state.filter.search = number.isMultiple(of: 2) ? "sal" : "salt"
        }
        let catalogSearch = milliseconds {
            number += 1
            state.catalogSearch = number.isMultiple(of: 2) ? "sal" : "salt"
        }
        let size = try Data(contentsOf: directory.appending(path: "home.json")).count
        print(String(format: "MEASURE %@: file %d KB, launch read %.2f ms, write %.2f ms, add keystroke %.2f ms, list search keystroke %.2f ms, catalog search keystroke %.2f ms",
                     fixture.rawValue, size / 1024, launch, write, keystroke, search, catalogSearch))
        #expect(launch < 200 && write < 50 && keystroke < 50 && search < 50 && catalogSearch < 50)
        await state.waitForSave()
    }
}
