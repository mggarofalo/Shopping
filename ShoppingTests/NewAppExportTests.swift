import CoreData
import Foundation
import Testing
@testable import Shopping

/// SHOPPING-562: the file Settings exports for the rewritten app.
@Suite("New app export", .tags(.unit))
struct NewAppExportTests {
    private typealias Entry = NewAppExportFile.Entry
    private typealias Listing = NewAppExportFile.Listing

    private func edit(_ persistence: PersistenceController, _ body: (NSManagedObjectContext) throws -> Void) throws {
        let context = persistence.simulationContext()
        try context.performAndWait {
            try body(context)
            try context.save()
        }
    }

    private func record<T: IdentifiedManagedObject>(_ type: T.Type, _ id: UUID, in context: NSManagedObjectContext) throws -> T {
        let request = NSFetchRequest<T>(entityName: String(describing: type))
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        return try #require(try context.fetch(request).first)
    }

    @Test("A fixture Home exports its stores, categories, people, catalog and outstanding list")
    func fixtureHome() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold(name: "Home")
        let (homeID, listID) = (home.householdID, home.listID)

        let costco = try service.createStore(name: "Costco", householdID: homeID, displayOrder: 0)
        let wholeFoods = try service.createStore(name: "Whole Foods", householdID: homeID, displayOrder: 1)
        let harbor = try service.createStore(name: "Harbor Market", householdID: homeID, displayOrder: 2)
        let costcoAgain = try service.createStore(name: "Costco", householdID: homeID, displayOrder: 3)
        let blankStore = try service.createStore(name: "Blank", householdID: homeID, displayOrder: 4)
        let produce = try service.createCategory(name: "Produce", householdID: homeID, displayOrder: 0)
        let dairy = try service.createCategory(name: "Dairy", householdID: homeID, displayOrder: 1)
        let uncategorized = try service.createCategory(name: "uncategorized", householdID: homeID, displayOrder: 2)
        let spices = try service.createCategory(name: "Spices", householdID: homeID, displayOrder: 3)
        let seasonal = try service.createCategory(name: "Seasonal", householdID: homeID, displayOrder: 4)
        let sam = try service.createPerson(name: "Sam", householdID: homeID, displayOrder: 0)
        let alex = try service.createPerson(name: "Alex", householdID: homeID, displayOrder: 1)
        let jo = try service.createPerson(name: "Jo", householdID: homeID, displayOrder: 2)

        let milk = try service.createItem(name: "Milk", notes: "whole", categoryID: dairy, householdID: homeID)
        let milkAgain = try service.createItem(name: "Milk again", householdID: homeID)
        _ = try service.createItem(name: "Fish", categoryID: produce, storeIDs: [harbor], householdID: homeID, anyStore: false)
        _ = try service.createItem(name: "Coffee", notes: " whole bean ", storeIDs: [costco, wholeFoods],
                                   householdID: homeID, anyStore: false)
        _ = try service.createItem(name: "Batteries", storeIDs: [costcoAgain], householdID: homeID, anyStore: false)
        _ = try service.createItem(name: "Salt", categoryID: spices, householdID: homeID)
        _ = try service.createItem(name: "Tape", categoryID: uncategorized, householdID: homeID)
        _ = try service.createItem(name: "Ghost", storeIDs: [blankStore], householdID: homeID, anyStore: false)
        let both = try service.createItem(name: "Both", storeIDs: [costco], householdID: homeID, anyStore: false)
        let apples = try service.createItem(name: "Apples", categoryID: produce, householdID: homeID)
        let water = try service.createItem(name: "Water", householdID: homeID)
        let bread = try service.createItem(name: "Bread", householdID: homeID)
        let honey = try service.createItem(name: "Honey", householdID: homeID)
        let oldThing = try service.createItem(name: "Old thing", householdID: homeID)
        let retired = try service.createItem(name: "Retired", householdID: homeID)

        let milkNeed = try service.addRememberedNeed(itemID: milk, listID: listID, householdID: homeID, quantity: 2,
                                                     notes: "the big one", urgency: .urgent)
        let applesNeed = try service.addRememberedNeed(itemID: apples, listID: listID, householdID: homeID, quantity: 6)
        let waterNeed = try service.addRememberedNeed(itemID: water, listID: listID, householdID: homeID, quantity: 9)
        let breadNeed = try service.addRememberedNeed(itemID: bread, listID: listID, householdID: homeID)
        let honeyNeed = try service.addRememberedNeed(itemID: honey, listID: listID, householdID: homeID)
        _ = try service.addRememberedNeed(itemID: retired, listID: listID, householdID: homeID, urgency: .urgent)
        let giftCard = try service.addOneTimeNeed(title: "Gift card", categoryID: produce, storeIDs: [wholeFoods],
                                                  anyStore: false, quantity: 1, householdID: homeID, listID: listID)
        let giftCardAgain = try service.addOneTimeNeed(title: "Gift card", householdID: homeID, listID: listID)

        let other = try service.createHousehold(name: "Other home")
        _ = try service.createStore(name: "Elsewhere", householdID: other.householdID)
        let foreign = try service.createItem(name: "Foreign", householdID: other.householdID)
        _ = try service.addRememberedNeed(itemID: foreign, listID: other.listID, householdID: other.householdID)

        // States the commands refuse or only sync and older builds produce.
        try edit(persistence) { context in
            try record(Store.self, harbor, in: context).isArchived = true
            try record(Store.self, blankStore, in: context).name = "  "
            try record(Shopping.Category.self, spices, in: context).isArchived = true
            try record(Shopping.Category.self, seasonal, in: context).isArchived = true
            try record(Person.self, alex, in: context).isArchived = true
            try record(Person.self, jo, in: context).isArchived = true
            try record(Item.self, milkAgain, in: context).name = " milk "
            try record(Item.self, both, in: context).anyStore = true
            try record(Item.self, oldThing, in: context).isArchived = true
            try record(Item.self, retired, in: context).isArchived = true
            try record(Need.self, milkNeed, in: context).person = try record(Person.self, sam, in: context)
            try record(Need.self, applesNeed, in: context).carted = true
            let waterNeed = try record(Need.self, waterNeed, in: context)
            waterNeed.quantity = 250
            waterNeed.person = try record(Person.self, alex, in: context)
            try record(Need.self, breadNeed, in: context).archived = true
            try record(Need.self, honeyNeed, in: context).item = nil
            context.delete(try record(Item.self, honey, in: context))
        }

        let file = try service.newAppExport(householdID: homeID, listID: listID)

        // Records that share a name are numbered in UUID order.
        let milkFirst = milk.uuidString < milkAgain.uuidString
        let milkListing = Listing(quantity: 2, note: "the big one", urgent: true, person: "Sam")
        let milks = milkFirst
            ? [Entry(name: "Milk", category: "Dairy", note: "whole", listed: milkListing), Entry(name: "milk (2)")]
            : [Entry(name: "milk"), Entry(name: "Milk (2)", category: "Dairy", note: "whole", listed: milkListing)]
        let giftCards = [
            (giftCard, Entry(name: "Gift card", category: "Produce", stores: ["Whole Foods"], oneTime: true,
                             listed: Listing(quantity: 1))),
            (giftCardAgain, Entry(name: "Gift card", oneTime: true, listed: Listing()))
        ].sorted { $0.0.uuidString < $1.0.uuidString }.map(\.1)
        #expect(file == NewAppExportFile(
            stores: ["Costco", "Whole Foods", "Costco (2)", "Harbor Market"],
            categories: ["Produce", "Dairy", "Spices"],
            people: ["Sam", "Alex"],
            items: [
                Entry(name: "Apples", category: "Produce", listed: Listing(quantity: 6)),
                Entry(name: "Batteries", stores: ["Costco (2)"]),
                Entry(name: "Both"),
                Entry(name: "Bread"),
                Entry(name: "Coffee", stores: ["Costco", "Whole Foods"], note: "whole bean"),
                Entry(name: "Fish", category: "Produce", stores: ["Harbor Market"]),
                Entry(name: "Ghost", anyStore: false)
            ] + milks + [
                Entry(name: "Salt", category: "Spices"),
                Entry(name: "Tape"),
                Entry(name: "Water", listed: Listing(quantity: 99, person: "Alex"))
            ] + giftCards + [
                Entry(name: "Honey", anyStore: false, oneTime: true, listed: Listing()),
                Entry(name: "Retired", oneTime: true, listed: Listing(urgent: true))
            ]
        ))
        #expect(NewAppImportRules.refusal(of: try file.jsonData()) == nil)
        #expect(try service.newAppExport(householdID: homeID, listID: listID) == file, "exporting changes nothing")
    }

    @Test("Several outstanding groceries for one catalog item become one listing")
    func duplicateRememberedNeeds() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold()
        let milk = try service.createItem(name: "Milk", householdID: home.householdID)
        let first = try service.addRememberedNeed(itemID: milk, listID: home.listID, quantity: 2)
        let second = try service.addOneTimeNeed(title: "Milk", quantity: 5, urgency: .urgent,
                                                householdID: home.householdID, listID: home.listID)
        try edit(persistence) { context in
            let need = try record(Need.self, second, in: context)
            need.kind = NeedKind.remembered.rawValue
            need.item = try record(Item.self, milk, in: context)
        }

        let file = try service.newAppExport(householdID: home.householdID, listID: home.listID)

        let quantity = first.uuidString < second.uuidString ? 2 : 5
        #expect(file.items == [Entry(name: "Milk", listed: Listing(quantity: quantity, urgent: true))])
    }

    @Test("An empty Home exports an importable empty file, and an unknown Home is refused")
    func emptyHome() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold()

        let file = try service.newAppExport(householdID: home.householdID, listID: home.listID)

        #expect(file == NewAppExportFile())
        #expect(NewAppImportRules.refusal(of: try file.jsonData()) == nil)
        #expect(throws: NeedServiceError.householdNotFound) {
            try service.newAppExport(householdID: UUID(), listID: home.listID)
        }
    }

    @Test("The file is written as Shopping export.json and omits absent fields")
    func writesFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = NewAppExportFile(stores: ["Costco"], items: [Entry(name: "Milk", listed: Listing())])

        let url = try file.write(to: directory)

        #expect(url.lastPathComponent == "Shopping export.json")
        let data = try Data(contentsOf: url)
        #expect(try JSONDecoder().decode(NewAppExportFile.self, from: data) == file)
        let item = try #require(((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["items"]
            as? [[String: Any]])?.first)
        #expect(Set(item.keys) == ["name", "listed"])
        #expect((item["listed"] as? [String: Any])?.isEmpty == true)
    }

    private struct Provider: ShopperSessionProviding {
        let session: ShopperSession
        func currentSession() throws -> ShopperSession { session }
    }

    @Test("A grocery in a personal cart is listed, and one checked out is not")
    func personalCartAndCheckout() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let session = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.export",
            environment: "Development", accountRecordName: "shopper")
        let persistence = try PersistenceController(storeURL: directory.appendingPathComponent("Export.sqlite"))
        defer {
            persistence.writer.performAndWait { persistence.writer.reset() }
            persistence.container.viewContext.performAndWait { persistence.container.viewContext.reset() }
            for store in persistence.container.persistentStoreCoordinator.persistentStores {
                try? persistence.container.persistentStoreCoordinator.remove(store)
            }
            try? FileManager.default.removeItem(at: directory)
        }
        persistence.homeNativeShares = OfflineParticipantShares()
        let cart = PersonalCartService(persistence: persistence, sessionProvider: Provider(session: session))
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold(name: "Shared home")
        let milk = try service.addRememberedNeed(itemID: service.createItem(name: "Milk", householdID: home.householdID),
                                                 listID: home.listID, quantity: 2)
        try cart.cart(needID: milk, householdID: home.householdID, listID: home.listID)

        #expect(try service.newAppExport(householdID: home.householdID, listID: home.listID).items
            == [Entry(name: "Milk", listed: Listing(quantity: 2))])

        _ = try cart.checkout(cart.prepareCheckout(
            tokens: cart.entries(householdID: home.householdID, listID: home.listID).map(\.token)))

        #expect(try service.newAppExport(householdID: home.householdID, listID: home.listID).items
            == [Entry(name: "Milk")])
    }
}

/// A copy of the rules by which the new app's import (`Home.importing` on the `restart`
/// branch) refuses a whole file, so the tests prove an export is never refused.
enum NewAppImportRules {
    private struct File: Decodable {
        let format: String
        let stores: [String]
        let categories: [String]
        let people: [String]
        let items: [Item]
    }

    private struct Item: Decodable {
        let name: String
        let category: String?
        let stores: [String]?
        let anyStore: Bool?
        let oneTime: Bool?
        let listed: Listed?
    }

    private struct Listed: Decodable {
        let quantity: Int?
        let person: String?
    }

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Why the import would refuse `data`, or nil when it would accept it.
    static func refusal(of data: Data) -> String? {
        guard let file = try? JSONDecoder().decode(File.self, from: data), file.format == "shopping-export-1" else {
            return "not an export"
        }
        let stores = Set(file.stores.map(key)), people = Set(file.people.map(key))
        let categories = Set(file.categories.map(key)).subtracting(["uncategorized"])
        if stores.contains("") || people.contains("") || categories.contains("") { return "a blank name" }
        var catalog = Set<String>()
        for item in file.items {
            let name = key(item.name)
            if name.isEmpty { return "an item has no name" }
            if !(item.oneTime ?? false), !catalog.insert(name).inserted { return "two catalog items named \(name)" }
            if !(item.anyStore ?? (item.stores ?? []).isEmpty),
               let missing = (item.stores ?? []).first(where: { !stores.contains(key($0)) }) {
                return "\(name) names the missing store \(missing)"
            }
            if let quantity = item.listed?.quantity, !(1...99).contains(quantity) { return "\(name) has quantity \(quantity)" }
            if let person = item.listed?.person, !people.contains(key(person)) { return "\(name) names the missing person \(person)" }
            if let category = item.category, key(category) != "uncategorized", !categories.contains(key(category)) {
                return "\(name) names the missing category \(category)"
            }
        }
        return nil
    }
}
