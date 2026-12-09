import CoreData
import Foundation

// Writes ShoppingV6Migration.sqlite from the compiled V6 model (SHOPPING-460):
//   xcrun momc Shopping/Models/Shopping.xcdatamodeld/ShoppingV6.xcdatamodel /tmp/V6.mom
//   swift ShoppingTests/Fixtures/generate-shopping-v6-fixture.swift /tmp/V6.mom ShoppingTests/Fixtures/ShoppingV6Migration.sqlite
// V6 added Person; the store has people and carted needs, which V7's personal carts must not claim.

enum FixtureGenerationError: Error {
    case usage
    case modelUnreadable
}

let arguments = CommandLine.arguments
guard arguments.count == 3 else { throw FixtureGenerationError.usage }
guard let model = NSManagedObjectModel(contentsOf: URL(fileURLWithPath: arguments[1])) else {
    throw FixtureGenerationError.modelUnreadable
}

let storeURL = URL(fileURLWithPath: arguments[2])
let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
// A single-file store, so the fixture is one bundled resource.
let store = try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: storeURL,
    options: [NSSQLitePragmasOption: ["journal_mode": "DELETE"]])
let context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
context.persistentStoreCoordinator = coordinator

func insert(_ entityName: String) -> NSManagedObject {
    NSManagedObject(entity: model.entitiesByName[entityName]!, insertInto: context)
}

func id(_ text: String) -> UUID { UUID(uuidString: text)! }

try context.performAndWait {
    let household = insert("Household")
    household.setValue(id("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa6"), forKey: "id")
    household.setValue("V6 household", forKey: "name")

    let list = insert("GroceryList")
    list.setValue(id("bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb6"), forKey: "id")
    list.setValue(household, forKey: "household")

    let market = insert("Store")
    market.setValue(id("cccccccc-cccc-cccc-cccc-ccccccccccc6"), forKey: "id")
    market.setValue("Market", forKey: "name")
    market.setValue(Int64(1), forKey: "revision")
    market.setValue(household, forKey: "household")

    let produce = insert("Category")
    produce.setValue(id("dddddddd-dddd-dddd-dddd-ddddddddddd6"), forKey: "id")
    produce.setValue("Produce", forKey: "name")
    produce.setValue(household, forKey: "household")

    let sam = insert("Person")
    sam.setValue(id("eeeeeeee-eeee-eeee-eeee-eeeeeeeeeee1"), forKey: "id")
    sam.setValue("Sam", forKey: "name")
    sam.setValue(Int64(0), forKey: "displayOrder")
    sam.setValue(Int64(2), forKey: "revision")
    sam.setValue(household, forKey: "household")

    let robin = insert("Person")
    robin.setValue(id("eeeeeeee-eeee-eeee-eeee-eeeeeeeeeee2"), forKey: "id")
    robin.setValue("Robin", forKey: "name")
    robin.setValue(Int64(1), forKey: "displayOrder")
    robin.setValue(true, forKey: "isArchived")
    robin.setValue(household, forKey: "household")

    let apples = insert("Item")
    apples.setValue(id("ffffffff-ffff-ffff-ffff-fffffffffff6"), forKey: "id")
    apples.setValue("Apples", forKey: "name")
    apples.setValue("Crisp", forKey: "notes")
    apples.setValue(false, forKey: "anyStore")
    apples.setValue(produce, forKey: "category")
    apples.setValue(household, forKey: "household")
    apples.mutableSetValue(forKey: "stores").add(market)

    let remembered = insert("Need")
    remembered.setValue(id("66666666-6666-6666-6666-666666666661"), forKey: "id")
    remembered.setValue("remembered", forKey: "kind")
    remembered.setValue("Apples", forKey: "title")
    remembered.setValue(Int64(3), forKey: "quantity")
    remembered.setValue("urgent", forKey: "urgency")
    remembered.setValue(Int64(4), forKey: "revision")
    remembered.setValue(true, forKey: "carted")
    remembered.setValue(Date(timeIntervalSince1970: 1_750_000_000), forKey: "cartedAt")
    remembered.setValue(apples, forKey: "item")
    remembered.setValue(sam, forKey: "person")
    remembered.setValue(list, forKey: "list")

    let oneTime = insert("Need")
    oneTime.setValue(id("66666666-6666-6666-6666-666666666662"), forKey: "id")
    oneTime.setValue("oneTime", forKey: "kind")
    oneTime.setValue("Birthday candles", forKey: "title")
    oneTime.setValue("Blue", forKey: "notes")
    oneTime.setValue("normal", forKey: "urgency")
    oneTime.setValue(true, forKey: "carted")
    oneTime.setValue(false, forKey: "oneTimeAnyStore")
    oneTime.setValue(robin, forKey: "person")
    oneTime.setValue(list, forKey: "list")
    oneTime.mutableSetValue(forKey: "oneTimeStores").add(market)

    try context.save()
}
try coordinator.remove(store)
