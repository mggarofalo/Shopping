import CoreData

/// Adds retained causal evidence in the same transaction as each actual need mutation.
enum HouseholdDemandJournal {
    static func captureChanges(in context: NSManagedObjectContext, persistence: PersistenceController) throws {
        // Category is display grouping, not demand: a one-time category edit that is demand also advances revision.
        let keys: Set<String> = ["revision", "quantity", "notes", "urgency", "archived", "title", "kind", "item", "list",
                                 "oneTimeAnyStore", "oneTimeStores", "person"]
        let ruleChanged = ruleChangedNeeds(in: context)
        let needs = Set(context.insertedObjects.union(context.updatedObjects).compactMap { $0 as? Need }).union(ruleChanged)
        // Read once per home per save, not per need: a save touching many needs would
        // otherwise decode the home's whole demand history once per need (SHOPPING-438).
        var demand: [UUID: [HouseholdDemandEvent]] = [:]
        var fulfilled: [UUID: Set<UUID>] = [:]
        for need in needs {
            guard context.insertedObjects.contains(need) || ruleChanged.contains(need)
                    || !keys.isDisjoint(with: need.changedValues().keys),
                  need.id != PersistenceModel.unsetID,
                  let list = need.list, let household = list.household,
                  let store = household.objectID.persistentStore else { continue }
            if demand[household.id] == nil {
                demand[household.id] = Array(try PersonalCartRepository.sharedValues(
                    HouseholdDemandEvent.self, kind: "demand", householdID: household.id, in: context
                ).values)
            }
            let ancestors = Set((demand[household.id] ?? []).filter { $0.needID == need.id }.map(\.id))
            var replaces: Set<UUID> = []
            if context.insertedObjects.contains(need), let item = need.item {
                let request = Need.fetchRequest()
                request.predicate = NSPredicate(format: "item == %@ AND list == %@ AND id != %@", item, list, need.id as CVarArg)
                let previous = try context.fetch(request)
                if fulfilled[household.id] == nil {
                    fulfilled[household.id] = try PersonalDemandProjection.fulfilledNeedIDs(householdID: household.id,
                        persistence: persistence, in: context)
                }
                let fulfilledIDs = fulfilled[household.id] ?? []
                replaces = Set(previous.filter { $0.archived || fulfilledIDs.contains($0.id) }.map(\.id))
            }
            let id = UUID()
            let event = HouseholdDemandEvent(id: id, householdID: household.id, listID: list.id,
                                            needID: need.id, replaces: replaces, ancestors: ancestors, archived: need.archived,
                                            quantity: need.quantity, notes: need.notes, urgency: need.urgency, title: need.title)
            let record = HouseholdCartRecord(context: context)
            context.assign(record, to: store)
            record.id = id
            record.kind = "demand"
            record.payload = try PersonalCartCoding.encode(event)
            record.household = household
            demand[household.id, default: []].append(event)
        }
    }

    /// Active needs whose purchase rules really changed through their catalog item or a store.
    /// Rule evidence compares content only, so a reverted rule change would let an old receipt
    /// match again; new demand evidence keeps the reopened need outstanding (SHOPPING-295).
    private static func ruleChangedNeeds(in context: NSManagedObjectContext) -> Set<Need> {
        var needs = Set<Need>()
        for object in context.updatedObjects {
            if let item = object as? Item, differs(item, ["anyStore", "stores"]) {
                needs.formUnion(item.needs ?? [])
            } else if let store = object as? Store, differs(store, ["isArchived"]) {
                needs.formUnion((store.items ?? []).flatMap { $0.needs ?? [] })
                needs.formUnion(store.oneTimeNeeds ?? [])
            }
        }
        return needs.filter { !$0.archived && !$0.isDeleted }
    }

    /// True only when a value differs from the last saved one; reassigning an equal value is not a change.
    private static func differs(_ object: NSManagedObject, _ keys: [String]) -> Bool {
        let changed = object.changedValues()
        let committed = object.committedValues(forKeys: keys)
        return keys.contains { key in
            guard changed[key] != nil else { return false }
            return identity(committed[key]) != identity(object.value(forKey: key))
        }
    }

    private static func identity(_ value: Any?) -> AnyHashable {
        switch value {
        case let objects as Set<NSManagedObject>: return Set(objects.map(\.objectID))
        case let objects as NSSet: return Set(objects.compactMap { ($0 as? NSManagedObject)?.objectID })
        case let flag as Bool: return flag
        case nil, is NSNull: return Set<NSManagedObjectID>()
        default: return String(describing: value)
        }
    }
}
