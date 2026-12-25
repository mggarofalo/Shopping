import Foundation
import ShoppingCore
import ShoppingFixtures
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

    @Test("undo-and-restore · Undo survives relaunch · Relaunch then undo")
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
        #expect(state.list.sections.flatMap(\.rows).first { $0.name == "Paper towels" }?.padlock == true)
        try state.run(.add(name: "Fish"))
        #expect(state.list.sections.flatMap(\.rows).map(\.name) == ["Apples", "Milk", "Paper towels"])
        await state.waitForSave()
        let reopened = try open()
        #expect(reopened.filter.store == costco && reopened.list.total == 4)
        reopened.filter.store = nil
        #expect(reopened.list.sections.flatMap(\.rows).count == 4)
        #expect(reopened.list.sections.flatMap(\.rows).allSatisfy { !$0.padlock })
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
        let keystroke = milliseconds { state.addText = number.isMultiple(of: 2) ? "sal" : "salt" }
        let size = try Data(contentsOf: directory.appending(path: "home.json")).count
        print(String(format: "MEASURE %@: file %d KB, launch read %.2f ms, write %.2f ms, keystroke %.2f ms",
                     fixture.rawValue, size / 1024, launch, write, keystroke))
        #expect(launch < 200 && write < 50 && keystroke < 50)
        await state.waitForSave()
    }
}
