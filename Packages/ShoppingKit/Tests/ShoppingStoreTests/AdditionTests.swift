import ShoppingCore
import ShoppingFixtures
import Testing
@testable import ShoppingStore

/// What the add field and the `Add item` Shortcuts action share: one call that lists a
/// name and says what that came to.
@MainActor @Suite("Adding by name")
struct AdditionTests {
    let state = HomeState(home: Fixture.small.home)

    @Test("grocery-list · A name the catalog lacks is created and listed")
    func newName() throws {
        let added = try state.add(name: "  Zucchini bread ")
        #expect(added.name == "Zucchini bread" && added.outcome == .added)
        #expect(state.home.items[added.item]?.listing != nil)
        #expect(state.undoTitle == "Add Zucchini bread")
    }

    @Test("grocery-list · A catalog item's name lists that item, whatever its case")
    func catalogName() throws {
        let butter = try #require(state.home.catalogID(named: "Butter"))
        #expect(state.home.items[butter]?.listing == nil)
        let count = state.home.items.count
        let added = try state.add(name: "butter")
        #expect(added == Addition(item: butter, name: "Butter", outcome: .added))
        #expect(state.home.items.count == count && state.home.items[butter]?.listing != nil)
    }

    @Test("grocery-list · A name already on the list changes nothing and says so")
    func alreadyListed() throws {
        let before = state.home
        let added = try state.add(name: "MILK")
        #expect(added.name == "Milk" && added.outcome == .alreadyListed)
        #expect(state.home == before)
        #expect(try state.add(item: added.item).outcome == .alreadyListed)
    }

    @Test("grocery-list · A name in my cart changes nothing and says so")
    func alreadyInMyCart() throws {
        let milk = try #require(state.home.catalogID(named: "Milk"))
        try state.run(.cart(item: milk))
        let before = state.home
        #expect(try state.add(name: "Milk").outcome == .alreadyInMyCart)
        #expect(state.home == before)
    }

    @Test("A one-time item is always new, even under a catalog item's name")
    func oneTime() throws {
        let milk = try #require(state.home.catalogID(named: "Milk"))
        let added = try state.add(name: "Milk", oneTime: true)
        #expect(added.item != milk && added.outcome == .added)
    }

    @Test("An empty name is refused")
    func emptyName() {
        #expect(throws: Refusal.emptyName) { try state.add(name: "   ") }
    }
}
