import Foundation
import ShoppingFixtures
import Testing
@testable import ShoppingCore

@Suite("import")
struct ImportTests {
    @Test("What is imported · Catalog and list arrive")
    func catalogAndListArrive() throws {
        let items = (1...200).map { number in
            ExportItem(
                name: "Item \(number)", category: number.isMultiple(of: 2) ? "Dairy" : nil,
                listed: number <= 12 ? ExportListing(quantity: number, note: "note \(number)", person: "Sam") : nil
            )
        }
        let file = ExportFile(stores: ["Costco"], categories: ["Produce", "Dairy"], people: ["Sam"], items: items)
        let data = try JSONEncoder().encode(file)
        let home = try Home(name: "Our house").importing(try ExportFile.decode(data))
        #expect(home.catalogSections().flatMap(\.rows).count == 200)
        let rows = home.listContent().sections.flatMap(\.rows)
        #expect(rows.count == 12)
        let first = try #require(rows.first { $0.name == "Item 1" })
        #expect(first.person == "Sam" && first.quantity == 1)
        #expect(home.listContent().sections.map(\.title) == ["Dairy", "Uncategorized"])
        #expect(rows.allSatisfy { $0.quantity != nil && $0.listingNote.hasPrefix("note") })
        #expect(home.settingsRows(.category).map(\.name) == ["Produce", "Dairy"])
    }

    @Test("What is imported · Urgent in the file")
    func urgentInTheFileIsLeftOut() throws {
        let json = #"{"format":"shopping-export-1","stores":[],"categories":[],"people":[],"items":[{"name":"Milk","listed":{"quantity":2,"urgent":true}}]}"#
        let home = try Home(name: "Our house").importing(try ExportFile.decode(Data(json.utf8)))
        #expect(home.listContent().sections.flatMap(\.rows).map(\.quantity) == [2])
    }

    @Test("Restrictions stay restrictions · Archived store, and a restriction with no store named")
    func restrictionsStay() throws {
        let file = ExportFile(stores: ["Costco", "Harbor Market"], items: [
            ExportItem(name: "Fish", stores: ["harbor market"], listed: ExportListing()),
            ExportItem(name: "Honey", stores: [], anyStore: false, listed: ExportListing()),
            ExportItem(name: "Milk", stores: ["Costco"], anyStore: true, listed: ExportListing()),
            ExportItem(name: "Coffee", stores: ["Harbor Market", "Costco"], listed: ExportListing()),
        ])
        let home = try Home(name: "Our house").importing(file)
        let summaries = Dictionary(uniqueKeysWithValues: home.listContent().sections.flatMap(\.rows).map { ($0.name, $0.storeSummary) })
        #expect(summaries == ["Fish": "Harbor Market", "Honey": "Unknown store", "Milk": "Any store", "Coffee": "Costco, Harbor Market"])
        #expect(home.listContent(Filter(store: "store-costco")).names == ["Coffee", "Milk"])
    }

    @Test("Import replaces contents and keeps members · Refresh the trial; Nothing past is imported · Carts start empty")
    func replacesContents() throws {
        var world = try World.standard()
        let test = try world.add("Test item")
        try world.run(.cart(item: test))
        let home = try world.home.importing(Fixture.small.file)
        #expect(home.name == "Our house" && home.members == world.home.members)
        #expect(home.cart.isEmpty && home.items[test] == nil)
        #expect(home.listContent().names == ["Apples", "Milk", "Paper towels"])
        #expect(home.settingsRows(.store).map(\.name) == ["Costco", "Whole Foods"])
        #expect(try home.importing(Fixture.small.file).listContent().names == home.listContent().names)
    }

    @Test("One-time items on the list arrive as one-time items; unlisted ones are dropped")
    func oneTimeItems() throws {
        let file = ExportFile(items: [
            ExportItem(name: "Gift card", oneTime: true, listed: ExportListing(quantity: 1)),
            ExportItem(name: "Gift card", oneTime: true, listed: ExportListing()),
            ExportItem(name: "Old candles", oneTime: true),
            ExportItem(name: "Gift card"),
        ])
        let home = try Home(name: "Our house").importing(file)
        #expect(home.listContent().names == ["Gift card", "Gift card"])
        #expect(home.catalogSections().flatMap(\.rows).map(\.name) == ["Gift card"])
        #expect(home.items.count == 3)
    }

    @Test("A bad file changes nothing · Wrong file", arguments: [
        Data([0xFF, 0xD8, 0xFF, 0xE0]), Data("{}".utf8), Data(#"{"format":"other","stores":[],"categories":[],"people":[],"items":[]}"#.utf8),
    ])
    func wrongFile(data: Data) throws {
        #expect(throws: ImportError.notAnExport) { try ExportFile.decode(data) }
        #expect(ImportError.notAnExport.message == "This file is not a Shopping export.")
    }

    @Test("A bad file changes nothing · an export that cannot be imported is refused whole", arguments: [
        ExportItem(name: "Milk", category: "Nowhere"), ExportItem(name: "Milk", stores: ["Nowhere"]),
        ExportItem(name: "Milk", listed: ExportListing(person: "Nobody")), ExportItem(name: "Milk", listed: ExportListing(quantity: 0)),
        ExportItem(name: "apples"), ExportItem(name: " "),
    ])
    func invalidExport(item: ExportItem) throws {
        let file = ExportFile(stores: ["Costco"], categories: ["Produce"], people: ["Sam"], items: [ExportItem(name: "Apples"), item])
        #expect(throws: ImportError.self) { try Home(name: "Our house").importing(file) }
    }

    @Test("Every fixture loads", arguments: zip(Fixture.allCases, [(6, 3), (61, 14), (500, 42), (1000, 84)]))
    func fixtures(fixture: Fixture, counts: (items: Int, listed: Int)) throws {
        let home = fixture.home
        #expect(home.items.count == counts.items)
        #expect(home.items.values.count { $0.listing != nil } == counts.listed)
        if fixture == .typical {
            #expect(home.cartContent().total == 1 && home.cartContent(me: Fixture.alexID).total == 2)
            #expect(home.listContent().sections.flatMap(\.rows).contains { $0.cartedBy == ["Alex"] })
        }
    }

    @Test("The example in docs/import-format.md is the small fixture")
    func documentedExample() throws {
        let doc = try String(contentsOf: URL(filePath: #filePath).appending(path: "../../../../../docs/import-format.md").standardized, encoding: .utf8)
        let start = try #require(doc.range(of: "```json\n"))
        let end = try #require(doc.range(of: "\n```", range: start.upperBound..<doc.endIndex))
        let example = try ExportFile.decode(Data(doc[start.upperBound..<end.lowerBound].utf8))
        #expect(example == Fixture.small.file)
    }
}
