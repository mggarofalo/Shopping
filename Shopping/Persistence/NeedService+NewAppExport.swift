import CoreData

// The one-off export the rewritten app imports (SHOPPING-562). It only reads.
extension NeedService {
    /// The Home's stores, categories, people, catalog and outstanding list as a file the new
    /// app's import accepts. What is outstanding is decided by `groceryNeedProjection`.
    func newAppExport(householdID: UUID, listID: UUID) throws -> NewAppExportFile {
        let outstanding = try groceryNeedProjection(
            householdID: householdID, listID: listID, filter: GroceryNeedFilter()).matchingNeedIDs
        return try readCommitted { context in
            guard let household = try self.household(id: householdID, in: context) else {
                throw NeedServiceError.householdNotFound
            }
            let request = Need.fetchRequest()
            request.predicate = NeedLifecycle.activeNeeds(matching: NSPredicate(
                format: "id IN %@ AND list.id == %@ AND list.household == %@",
                outstanding as NSArray, listID as CVarArg, household))
            let needs = try context.fetch(request).sorted { $0.id.uuidString < $1.id.uuidString }
            var builder = NewAppExportBuilder(household: household)
            return builder.file(outstanding: needs)
        }
    }
}

/// Builds the file from one Home's records on that Home's context.
private struct NewAppExportBuilder {
    private typealias Named<Record> = (record: Record, name: String)

    private let household: Household
    private let stores: [Named<Store>]
    private let categories: [Named<Category>]
    private let people: [Named<Person>]
    private var usedCategories: Set<NSManagedObjectID> = []
    private var usedPeople: Set<NSManagedObjectID> = []

    init(household: Household) {
        self.household = household
        stores = Self.named(household.stores, in: household) { ($0.name, $0.isArchived, $0.displayOrder) }
        // The import keeps no category called Uncategorized: an item without one is Uncategorized.
        categories = Self.named(household.categories, in: household) { ($0.name, $0.isArchived, $0.displayOrder) }
            .filter { NewAppExportNames.key($0.record.name) != "uncategorized" }
        people = Self.named(household.people, in: household) { ($0.name, $0.isArchived, $0.displayOrder) }
    }

    mutating func file(outstanding needs: [Need]) -> NewAppExportFile {
        let items = Self.owned(household.items, in: household).filter { !$0.isArchived }.sorted {
            let (lhs, rhs) = (NewAppExportNames.key($0.name), NewAppExportNames.key($1.name))
            return lhs == rhs ? $0.id.uuidString < $1.id.uuidString : lhs < rhs
        }
        var names = NewAppExportNames(reserving: items.map(\.name))
        var entries: [NewAppExportFile.Entry] = []
        var entryIndex: [NSManagedObjectID: Int] = [:]
        for item in items {
            guard let name = names.unique(item.name) else { continue }
            entryIndex[item.objectID] = entries.count
            entries.append(entry(name: name, item: item, resolved: true))
        }
        var oneTime: [NewAppExportFile.Entry] = []
        for need in needs {
            let listing = listing(need)
            if let index = need.item.flatMap({ entryIndex[$0.objectID] }) {
                // Several outstanding groceries for one catalog item become one listing.
                if entries[index].listed == nil {
                    entries[index].listed = listing
                } else if listing.urgent == true {
                    entries[index].listed?.urgent = true
                }
            } else if var entry = oneTimeEntry(need) {
                entry.oneTime = true
                entry.listed = listing
                oneTime.append(entry)
            }
        }
        // By name, then in the order of the groceries' UUIDs.
        oneTime = oneTime.enumerated().sorted {
            let (lhs, rhs) = (NewAppExportNames.key($0.element.name), NewAppExportNames.key($1.element.name))
            return lhs == rhs ? $0.offset < $1.offset : lhs < rhs
        }.map(\.element)
        return NewAppExportFile(
            stores: stores.map(\.name),
            categories: categories.filter { !$0.record.isArchived || usedCategories.contains($0.record.objectID) }
                .map(\.name),
            people: people.filter { !$0.record.isArchived || usedPeople.contains($0.record.objectID) }.map(\.name),
            items: entries + oneTime
        )
    }

    /// A grocery with no exported catalog item to carry it: an unpromoted one-time grocery, one
    /// whose catalog item is archived, or one whose catalog item is missing or unresolved.
    private mutating func oneTimeEntry(_ need: Need) -> NewAppExportFile.Entry? {
        if let item = need.item {
            let name = NewAppExportNames.display(item.name)
            guard !name.isEmpty || !NewAppExportNames.display(need.title).isEmpty else { return nil }
            return entry(name: name.isEmpty ? NewAppExportNames.display(need.title) : name, item: item,
                         resolved: Self.owns(item, household))
        }
        let isOneTime = need.kind == NeedKind.oneTime.rawValue
        let name = NewAppExportNames.display(need.title)
        guard !name.isEmpty else { return nil }
        var entry = NewAppExportFile.Entry(name: name, category: categoryName(need.oneTimeCategory))
        // A remembered grocery that lost its catalog item never becomes Any store.
        (entry.stores, entry.anyStore) = rule(
            stores: isOneTime ? need.oneTimeStores : nil, anyStore: need.oneTimeAnyStore, resolved: isOneTime)
        return entry
    }

    private mutating func entry(name: String, item: Item, resolved: Bool) -> NewAppExportFile.Entry {
        var entry = NewAppExportFile.Entry(
            name: name, category: categoryName(item.category), note: Self.text(item.notes))
        (entry.stores, entry.anyStore) = rule(stores: item.stores, anyStore: item.anyStore, resolved: resolved)
        return entry
    }

    /// Any store has no stores. A restriction keeps the stores the file can name, archived ones
    /// included, and one left with no store stays a restriction through `anyStore: false`.
    private func rule(stores saved: Set<Store>?, anyStore: Bool, resolved: Bool) -> (stores: [String]?, anyStore: Bool?) {
        let saved = saved ?? []
        if resolved, PurchaseRuleValue(explicitStoreIDs: Set(saved.map(\.id)), anyStore: anyStore).allowsAnyStore {
            return (nil, nil)
        }
        let names = stores.filter { saved.contains($0.record) }.map(\.name)
        return names.isEmpty ? (nil, false) : (names, nil)
    }

    private mutating func listing(_ need: Need) -> NewAppExportFile.Listing {
        let person = need.person.flatMap { person in people.first { $0.record == person } }
        if let person { usedPeople.insert(person.record.objectID) }
        return NewAppExportFile.Listing(
            quantity: need.quantity.flatMap { quantity in
                quantity < NewAppExportFile.quantityRange.lowerBound
                    ? nil : Int(min(quantity, NewAppExportFile.quantityRange.upperBound))
            },
            note: Self.text(need.notes),
            urgent: need.urgency == NeedUrgency.urgent.rawValue ? true : nil,
            person: person?.name
        )
    }

    private mutating func categoryName(_ category: Category?) -> String? {
        guard let named = category.flatMap({ category in categories.first { $0.record == category } }) else {
            return nil
        }
        usedCategories.insert(named.record.objectID)
        return named.name
    }

    private static func text(_ text: String) -> String? {
        let text = NewAppExportNames.display(text)
        return text.isEmpty ? nil : text
    }

    /// The Home's own records with a usable identity.
    private static func owned<Record: IdentifiedManagedObject>(_ records: Set<Record>?, in household: Household) -> [Record] {
        (records ?? []).filter { owns($0, household) }
    }

    private static func owns(_ record: IdentifiedManagedObject, _ household: Household) -> Bool {
        record.id != PersistenceModel.unsetID && household.id != PersistenceModel.unsetID &&
            ShareAssociationScope.household(for: record) == household &&
            record.objectID.persistentStore == household.objectID.persistentStore
    }

    /// The Home's records of one kind in Settings order (active, then archived), each with its
    /// exported name. A record with a blank name is left out.
    private static func named<Record: IdentifiedManagedObject>(
        _ records: Set<Record>?, in household: Household,
        values: (Record) -> (name: String, isArchived: Bool, displayOrder: Int64)
    ) -> [Named<Record>] {
        let ordered = owned(records, in: household).sorted {
            let (lhs, rhs) = (values($0), values($1))
            if lhs.isArchived != rhs.isArchived { return !lhs.isArchived }
            return lhs.displayOrder == rhs.displayOrder
                ? $0.id.uuidString < $1.id.uuidString : lhs.displayOrder < rhs.displayOrder
        }
        var names = NewAppExportNames(reserving: ordered.map { values($0).name })
        return ordered.compactMap { record in names.unique(values(record).name).map { (record, $0) } }
    }
}
