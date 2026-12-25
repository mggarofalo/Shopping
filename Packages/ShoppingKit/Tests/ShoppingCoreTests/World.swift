import Foundation
@testable import ShoppingCore

/// A Home under test with its undo list and predictable record names.
struct World {
    static let alex = "member-alex"
    static let day0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    var home = Home(name: "Our house").addingMember(id: World.alex, name: "Alex")
    var undo = UndoList()
    private var counter = 0

    /// Stores Costco, Whole Foods and Trader Joe's; categories Produce then Dairy; the person Sam.
    static func standard() throws -> World {
        var world = World()
        for store in ["Costco", "Whole Foods", "Trader Joe's"] { try world.run(.addEntry(.store, name: store)) }
        for category in ["Produce", "Dairy"] { try world.run(.addEntry(.category, name: category)) }
        try world.run(.addEntry(.person, name: "Sam"))
        world.undo = UndoList()
        return world
    }

    static let costco = "store-costco"
    static let wholeFoods = "store-whole%20foods"
    static let traderJoes = "store-trader%20joe%27s"
    static let produce = "category-produce"
    static let dairy = "category-dairy"
    static let sam = "person-sam"

    @discardableResult
    mutating func run(_ command: Command, by member: String = Member.localID, at now: Date = World.day0) throws -> String {
        var next = counter
        let outcome = try home.applying(command, by: member, at: now) {
            next += 1
            return "id\(next)"
        }
        counter = next
        home = outcome.home
        if let entry = outcome.undo { undo.push(entry) }
        return outcome.subject ?? ""
    }

    mutating func undoLast() {
        if let entry = undo.pop() { home = home.undoing(entry) }
    }

    /// Adds and lists a catalog item, returning its record name.
    @discardableResult
    mutating func add(_ name: String, category: String? = nil, stores: [String] = [], oneTime: Bool = false) throws -> String {
        try run(.add(name: name, category: category, stores: stores, oneTime: oneTime))
    }

    var listed: [String] { home.listContent().names }
    var myCart: [String] { home.cartContent().names }
    var catalog: [String] { home.catalogSections().flatMap(\.rows).map(\.name) }

    func listRow(_ name: String, _ filter: Filter = Filter()) -> Row? {
        home.listContent(filter).sections.flatMap(\.rows).first { $0.name == name }
    }

    func cartRow(_ name: String, me: String = Member.localID) -> Row? {
        home.cartContent(me: me).sections.flatMap(\.rows).first { $0.name == name }
    }
}

extension ListContent {
    var names: [String] { sections.flatMap(\.rows).map(\.name) }
}

/// A small repeatable random source for the property tests.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state >> 11 | state << 53
    }
}
