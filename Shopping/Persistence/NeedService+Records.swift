import CoreData

/// What one archive, restore or removal command actually did to a managed record.
/// Single-record and batch commands share the helpers that produce it.
enum ManagementOutcome: Equatable, Sendable {
    case archived
    case restored
    case deleted
    /// A removal kept the record, archived, because it was (or was reviewed as) still in use.
    case archivedInsteadOfDeletion
    /// The record was already in the requested state.
    case unchanged
}

struct ValidatedCatalogItemValues {
    let name: String
    let notes: String
    let category: Category?
    let stores: Set<Store>
    let anyStore: Bool
}

// Lookups, validation, revisions and lifecycle rules that two or more NeedService concerns share.
// Internal so the `NeedService+*.swift` files can call them; only those files may.
extension NeedService {
    func editNeed(id: UUID, change: @escaping (Need) -> Void) throws {
        try write { context in
            guard let need = try self.need(id: id, in: context) else {
                throw NeedServiceError.needNotFound
            }
            try self.recordEdit(of: need)
            change(need)
        }
    }

    func makeNeed(
        title: String, kind: NeedKind, list: GroceryList, context: NSManagedObjectContext
    ) -> Need {
        let need: Need = insert("Need", in: context)
        need.id = UUID()
        need.kind = kind.rawValue
        need.title = title
        need.notes = ""
        need.quantity = nil
        need.carted = false
        need.cartedAt = nil
        need.urgency = "normal"
        need.lifecycle = .new
        need.oneTimeAnyStore = false
        if let store = list.objectID.persistentStore {
            context.assign(need, to: store)
        }
        need.list = list
        return need
    }

    /// After personal-cart activation the legacy flag is LegacyCartReview evidence, not cart
    /// state: it neither drives catalog disposition nor is cleared by a re-add, so it stays
    /// for the explicit Keep/Claim/Discard decision.
    func legacyCartFlagIsLive(_ need: Need) -> Bool {
        !persistence.personalCartsEnabled && need.carted
    }

    /// Legacy cart commands (carting, uncarting, Clear carted) exist only before personal-cart
    /// activation; afterwards the personal cart is the only cart and the flag must stay untouched.
    func requireLegacyCartMode() throws {
        guard !persistence.personalCartsEnabled else { throw NeedServiceError.legacyCartRetired }
    }

    func renewLegacyCartFlag(for need: Need) {
        guard legacyCartFlagIsLive(need) else { return }
        setCartedState(false, for: need)
    }

    func setCartedState(_ carted: Bool, for need: Need) {
        if carted {
            if !need.carted || need.cartedAt == nil {
                let now = Date()
                let latestKnownEntry = need.list?.needs?
                    .filter { $0 !== need && $0.carted }
                    .compactMap(\.cartedAt)
                    .max()
                need.cartedAt = latestKnownEntry.map {
                    max(now, $0.addingTimeInterval(0.001))
                } ?? now
            }
        } else {
            need.cartedAt = nil
        }
        need.carted = carted
    }

    func household(id: UUID, in context: NSManagedObjectContext) throws -> Household? {
        try fetch(id: id, request: Household.fetchRequest(), in: context)
    }

    func list(id: UUID, in context: NSManagedObjectContext) throws -> GroceryList? {
        try fetch(id: id, request: GroceryList.fetchRequest(), in: context)
    }

    func item(id: UUID, in context: NSManagedObjectContext) throws -> Item? {
        try fetch(id: id, request: Item.fetchRequest(), in: context, identityError: .invalidCatalogIdentity)
    }

    func store(id: UUID, in context: NSManagedObjectContext) throws -> Store? {
        try fetch(id: id, request: Store.fetchRequest(), in: context, identityError: .invalidStoreIdentity)
    }

    func category(id: UUID, in context: NSManagedObjectContext) throws -> Category? {
        try fetch(id: id, request: Category.fetchRequest(), in: context)
    }

    func person(id: UUID, in context: NSManagedObjectContext) throws -> Person? {
        try fetch(
            id: id, request: Person.fetchRequest(), in: context,
            identityError: .invalidPersonIdentity
        )
    }

    func nextActivePersonOrder(
        in household: Household, excluding person: Person? = nil
    ) -> Int64 {
        let used = Set((household.people ?? []).filter {
            $0 !== person && !$0.isArchived
        }.map(\.displayOrder))
        if let maximum = used.max(), maximum < Int64.max { return maximum + 1 }
        var candidate: Int64 = 0
        while used.contains(candidate), candidate < Int64.max { candidate += 1 }
        return candidate
    }

    func nextActiveStoreOrder(
        in household: Household, excluding store: Store? = nil
    ) -> Int64 {
        let used = Set((household.stores ?? []).filter {
            $0 !== store && !$0.isArchived
        }.map(\.displayOrder))
        if let maximum = used.max(), maximum < Int64.max { return maximum + 1 }
        var candidate: Int64 = 0
        while used.contains(candidate), candidate < Int64.max { candidate += 1 }
        return candidate
    }

    func validatedPerson(
        id: UUID?, household: Household, allowingArchivedID: UUID? = nil,
        in context: NSManagedObjectContext
    ) throws -> Person? {
        guard let id else { return nil }
        guard let person = try person(id: id, in: context) else {
            throw NeedServiceError.personNotFound
        }
        guard belongs(person, to: household) else { throw NeedServiceError.scopeChanged }
        guard !person.isArchived || person.id == allowingArchivedID else {
            throw NeedServiceError.personNotFound
        }
        return person
    }

    private func nextActiveCategoryOrder(in household: Household, excluding category: Category) -> Int64 {
        let used = Set((household.categories ?? []).filter {
            $0 !== category && !$0.isArchived
        }.map(\.displayOrder))
        if let maximum = used.max(), maximum < Int64.max { return maximum + 1 }
        var candidate: Int64 = 0
        while used.contains(candidate), candidate < Int64.max { candidate += 1 }
        return candidate
    }

    func validatedCategory(
        id: UUID?,
        household: Household,
        allowingArchivedID: UUID? = nil,
        in context: NSManagedObjectContext
    ) throws -> Category? {
        guard let id else { return nil }
        guard let category = try category(id: id, in: context) else {
            throw NeedServiceError.categoryNotFound
        }
        guard category.household == household,
              category.objectID.persistentStore == household.objectID.persistentStore else {
            throw NeedServiceError.scopeChanged
        }
        guard !category.isArchived || category.id == allowingArchivedID else {
            throw NeedServiceError.categoryNotFound
        }
        return category
    }

    func catalogItem(_ item: Item, isEligibleFor selectedStore: Store?) -> Bool {
        let stores = item.stores ?? []
        if item.anyStore || stores.isEmpty { return true }
        guard let selectedStore else { return true }
        return stores.contains(selectedStore)
    }

    func catalogItem(
        _ item: Item,
        need: Need?,
        matches constraint: CatalogAddScopeConstraint,
        activeStoreIDs: Set<UUID>
    ) -> Bool {
        guard constraint.purchaseFilter.matches(item.purchaseRule, activeStoreIDs: activeStoreIDs),
              constraint.categoryID == nil || item.category?.id == constraint.categoryID
        else { return false }
        guard constraint.urgentOnly else { return true }
        return need.map { $0.urgency == NeedUrgency.urgent.rawValue }
            ?? (constraint.newNeedUrgency == .urgent)
    }

    func validatedStores(
        ids: Set<UUID>,
        household: Household,
        requiringActiveStoreUnless anyStore: Bool,
        keeping savedStoreIDs: Set<UUID>? = nil,
        in context: NSManagedObjectContext
    ) throws -> Set<Store> {
        let request = Store.fetchRequest()
        request.predicate = NSPredicate(format: "id IN %@", Array(ids))
        let stores = try context.fetch(request)
        guard Set(stores.map(\.id)) == ids else { throw NeedServiceError.storeNotFound }
        guard stores.count == ids.count,
              stores.allSatisfy({
                  $0.household == household &&
                  $0.objectID.persistentStore == household.objectID.persistentStore
              }) else { throw NeedServiceError.scopeChanged }
        try Self.requireUsableStoreRule(Set(stores), anyStore: anyStore, keeping: savedStoreIDs)
        return Set(stores)
    }

    /// The saved explicit stores a save may keep unchanged, or nil when the saved rule is `Any store`.
    static func keptStoreIDs(anyStore: Bool, storeIDs: [UUID]?) -> Set<UUID>? {
        anyStore ? nil : Set(storeIDs ?? [])
    }

    /// Every save's purchase-rule check: explicit stores with `Any store` off need an active one,
    /// unless they are the saved rule unchanged, as an archived category may be kept (SHOPPING-368).
    private static func requireUsableStoreRule(_ stores: Set<Store>, anyStore: Bool, keeping savedStoreIDs: Set<UUID>?) throws {
        guard anyStore || stores.isEmpty || stores.contains(where: { !$0.isArchived })
            || Set(stores.map(\.id)) == savedStoreIDs else { throw NeedServiceError.storeNotFound }
    }

    func belongs(_ store: Store, to household: Household) -> Bool {
        store.household == household &&
            store.objectID.persistentStore == household.objectID.persistentStore
    }

    func belongs(_ category: Category, to household: Household) -> Bool {
        category.household == household &&
            category.objectID.persistentStore == household.objectID.persistentStore
    }

    func belongs(_ person: Person, to household: Household) -> Bool {
        person.household == household &&
            person.objectID.persistentStore == household.objectID.persistentStore
    }

    /// Records an edit of an active need, refusing one that is no longer active.
    func recordEdit(of need: Need) throws {
        try transition(need) { try $0.edited() }
    }

    /// Applies a lifecycle transition; a refused one means the caller's scope changed.
    func transition(_ need: Need, _ change: (NeedLifecycle) throws -> NeedLifecycle) throws {
        do {
            need.lifecycle = try change(need.lifecycle)
        } catch is NeedLifecycle.Rejection {
            throw NeedServiceError.scopeChanged
        }
    }

    func advanceRevision(of store: Store) throws {
        let (revision, overflow) = store.revision.addingReportingOverflow(1)
        guard !overflow else { throw NeedServiceError.scopeChanged }
        store.revision = revision
    }

    func advanceRevision(of category: Category) throws {
        let (revision, overflow) = category.revision.addingReportingOverflow(1)
        guard !overflow else { throw NeedServiceError.scopeChanged }
        category.revision = revision
    }

    func advanceRevision(of person: Person) throws {
        let (revision, overflow) = person.revision.addingReportingOverflow(1)
        guard !overflow else { throw NeedServiceError.scopeChanged }
        person.revision = revision
    }

    func advanceRevision(of item: Item) throws {
        let (revision, overflow) = item.revision.addingReportingOverflow(1)
        guard !overflow else { throw NeedServiceError.scopeChanged }
        item.revision = revision
    }

    func validatedCatalogValues(
        _ values: CatalogItemValues,
        household: Household,
        allowingArchivedCategoryID: UUID? = nil,
        keepingStoreIDs savedStoreIDs: Set<UUID>? = nil,
        in context: NSManagedObjectContext
    ) throws -> ValidatedCatalogItemValues {
        let name = try validatedName(values.name)
        let category = try validatedCategory(
            id: values.categoryID, household: household,
            allowingArchivedID: allowingArchivedCategoryID,
            in: context
        )
        var stores: Set<Store> = []
        for id in values.storeIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
            guard let store = try store(id: id, in: context) else {
                throw NeedServiceError.storeNotFound
            }
            guard store.household == household,
                  store.objectID.persistentStore == household.objectID.persistentStore else {
                throw NeedServiceError.scopeChanged
            }
            stores.insert(store)
        }
        try Self.requireUsableStoreRule(stores, anyStore: values.anyStore, keeping: savedStoreIDs)
        return ValidatedCatalogItemValues(
            name: name,
            notes: trimmedNotes(values.notes),
            category: category,
            stores: stores,
            anyStore: values.anyStore || stores.isEmpty
        )
    }

    func insertCatalogItem(
        _ values: ValidatedCatalogItemValues,
        household: Household,
        in context: NSManagedObjectContext
    ) -> Item {
        let item: Item = insert("Item", in: context)
        item.id = UUID()
        item.name = values.name
        item.notes = values.notes
        item.anyStore = values.anyStore
        item.isArchived = false
        route(item, with: household, in: context)
        item.household = household
        item.category = values.category
        item.stores = values.stores
        return item
    }

    func validate(needValues: RememberedNeedValues) throws {
        if let quantity = needValues.quantity, !(1...99).contains(quantity) {
            throw NeedServiceError.invalidQuantity
        }
    }

    func validate(list: GroceryList, belongsTo household: Household) throws {
        guard list.household == household,
              list.objectID.persistentStore == household.objectID.persistentStore else {
            throw NeedServiceError.scopeChanged
        }
    }

    func validatedCommandHousehold(
        householdID: UUID,
        listID: UUID?,
        in context: NSManagedObjectContext
    ) throws -> Household {
        guard let household = try household(id: householdID, in: context) else {
            throw NeedServiceError.householdNotFound
        }
        guard let listID else { return household }
        guard let list = try list(id: listID, in: context) else {
            throw NeedServiceError.scopeChanged
        }
        try validate(list: list, belongsTo: household)
        return household
    }

    func setArchived(
        _ archived: Bool, person: Person, household: Household
    ) throws -> ManagementOutcome {
        guard person.isArchived != archived else { return .unchanged }
        person.isArchived = archived
        if !archived { person.displayOrder = nextActivePersonOrder(in: household, excluding: person) }
        try advanceRevision(of: person)
        return archived ? .archived : .restored
    }

    func setArchived(
        _ archived: Bool, store: Store, household: Household
    ) throws -> ManagementOutcome {
        guard store.isArchived != archived else { return .unchanged }
        store.isArchived = archived
        if !archived { store.displayOrder = nextActiveStoreOrder(in: household, excluding: store) }
        try advanceRevision(of: store)
        return archived ? .archived : .restored
    }

    func setArchived(
        _ archived: Bool, category: Category, household: Household
    ) throws -> ManagementOutcome {
        guard category.isArchived != archived else { return .unchanged }
        category.isArchived = archived
        if !archived { category.displayOrder = nextActiveCategoryOrder(in: household, excluding: category) }
        try advanceRevision(of: category)
        return archived ? .archived : .restored
    }

    func setArchived(_ archived: Bool, item: Item) throws -> ManagementOutcome {
        guard item.isArchived != archived else { return .unchanged }
        item.isArchived = archived
        try advanceRevision(of: item)
        return archived ? .archived : .restored
    }

    /// Deletes an unreferenced person; a referenced one, or one reviewed as an archive, is archived.
    func remove(
        _ person: Person, reviewedAsArchive: Bool, in context: NSManagedObjectContext
    ) throws -> ManagementOutcome {
        guard reviewedAsArchive || personIsReferenced(person) else {
            context.delete(person)
            return .deleted
        }
        guard !person.isArchived else { return .unchanged }
        person.isArchived = true
        try advanceRevision(of: person)
        return .archivedInsteadOfDeletion
    }

    /// Deletes an unreferenced store; a referenced one, or one reviewed as an archive, is archived
    /// so its purchase rules never silently become unrestricted.
    func remove(
        _ store: Store, reviewedAsArchive: Bool, in context: NSManagedObjectContext
    ) throws -> ManagementOutcome {
        guard reviewedAsArchive || storeHasReferences(store) else {
            context.delete(store)
            return .deleted
        }
        guard !store.isArchived else { return .unchanged }
        store.isArchived = true
        try advanceRevision(of: store)
        return .archivedInsteadOfDeletion
    }

    /// Deletes an unreferenced catalog item; one with needs, or reviewed as an archive, is archived.
    func remove(
        _ item: Item, reviewedAsArchive: Bool, in context: NSManagedObjectContext
    ) throws -> ManagementOutcome {
        guard reviewedAsArchive || catalogItemHasReferences(item) else {
            context.delete(item)
            return .deleted
        }
        guard !item.isArchived else { return .unchanged }
        item.isArchived = true
        try advanceRevision(of: item)
        return .archivedInsteadOfDeletion
    }

    func personIsReferenced(_ person: Person) -> Bool {
        !(person.needs?.isEmpty ?? true)
    }

    func storeHasReferences(_ store: Store) -> Bool {
        !(store.items?.isEmpty ?? true) || !(store.oneTimeNeeds?.isEmpty ?? true)
    }

    func catalogItemHasReferences(_ item: Item) -> Bool {
        !(item.needs?.isEmpty ?? true)
    }

    func validatedActiveNeed(
        needID: UUID,
        householdID: UUID,
        listID: UUID,
        in context: NSManagedObjectContext
    ) throws -> (need: Need, list: GroceryList, household: Household) {
        guard let household = try self.household(id: householdID, in: context) else {
            throw NeedServiceError.householdNotFound
        }
        guard let list = try self.list(id: listID, in: context) else {
            throw NeedServiceError.listNotFound
        }
        try validate(list: list, belongsTo: household)
        guard let need = try self.need(id: needID, in: context) else {
            throw NeedServiceError.needNotFound
        }
        guard need.lifecycle.isActive,
              need.list == list,
              need.objectID.persistentStore == list.objectID.persistentStore else {
            throw NeedServiceError.scopeChanged
        }
        return (need, list, household)
    }

    func catalogNameCollisions(
        name: String,
        household: Household,
        excluding itemID: UUID?,
        in context: NSManagedObjectContext
    ) throws -> [UUID] {
        let request = Item.fetchRequest()
        request.predicate = NSPredicate(format: "household.id == %@", household.id as CVarArg)
        let normalized = CatalogProjection.normalizedName(name)
        let items = try context.fetch(request)
        try validateCatalogIdentities(items)
        return items
            .filter {
                $0.household == household &&
                    $0.objectID.persistentStore == household.objectID.persistentStore &&
                    $0.id != itemID &&
                    CatalogProjection.normalizedName($0.name) == normalized
            }
            .map(\.id)
            .sorted { $0.uuidString < $1.uuidString }
    }

    func validate(item: Item, belongsTo household: Household) throws {
        guard item.household == household,
              item.objectID.persistentStore == household.objectID.persistentStore else {
            throw NeedServiceError.scopeChanged
        }
    }

    func activeStoreIDs(householdID: UUID, in context: NSManagedObjectContext) throws -> Set<UUID> {
        let request = Store.fetchRequest()
        request.predicate = NSPredicate(
            format: "household.id == %@",
            householdID as CVarArg
        )
        return Set(try validActiveStores(try context.fetch(request)).filter { !$0.isArchived }.map(\.id))
    }

    func activeStoreIDs(household: Household, in context: NSManagedObjectContext) throws -> Set<UUID> {
        let request = Store.fetchRequest()
        request.predicate = NSPredicate(format: "household.id == %@", household.id as CVarArg)
        let stores = try validActiveStores(try context.fetch(request)).filter {
            $0.household == household &&
                $0.objectID.persistentStore == household.objectID.persistentStore
        }
        return Set(stores.filter { !$0.isArchived }.map(\.id))
    }

    func validCatalogItems(_ items: [Item]) throws -> [Item] {
        var seen: Set<UUID> = []
        return try items.compactMap { item in
            guard item.id != PersistenceModel.unsetID else { return nil }
            guard seen.insert(item.id).inserted else { throw NeedServiceError.invalidCatalogIdentity }
            return item
        }
    }

    private func validateCatalogIdentities(_ items: [Item]) throws {
        var seen: Set<UUID> = []
        for item in items {
            guard item.id != PersistenceModel.unsetID, seen.insert(item.id).inserted else {
                throw NeedServiceError.invalidCatalogIdentity
            }
        }
    }

    func validActiveStores(_ stores: [Store]) throws -> [Store] {
        var seen: Set<UUID> = []
        return try stores.compactMap { store in
            guard store.id != PersistenceModel.unsetID else { return nil }
            guard seen.insert(store.id).inserted else { throw NeedServiceError.invalidStoreIdentity }
            return store
        }
    }

    func validatedName(_ value: String) throws -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw NeedServiceError.invalidName }
        return trimmed
    }

    func trimmedNotes(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func need(id: UUID, in context: NSManagedObjectContext) throws -> Need? {
        guard id != PersistenceModel.unsetID else { throw NeedServiceError.invalidOccurrenceIdentity }
        let request = Need.fetchRequest()
        request.fetchLimit = 2
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        let matches = try context.fetch(request)
        guard matches.count < 2 else { throw NeedServiceError.invalidOccurrenceIdentity }
        return matches.first
    }

    func fetch<T: NSManagedObject>(
        id: UUID,
        request: NSFetchRequest<T>,
        in context: NSManagedObjectContext,
        identityError: NeedServiceError = .scopeChanged
    ) throws -> T? {
        guard id != PersistenceModel.unsetID else { throw identityError }
        request.fetchLimit = 2
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        let matches = try context.fetch(request)
        guard matches.count < 2 else { throw identityError }
        return matches.first
    }

    func fetchBatch<T: NSManagedObject>(
        ids: Set<UUID>,
        request: NSFetchRequest<T>,
        id idKeyPath: KeyPath<T, UUID>,
        in context: NSManagedObjectContext,
        identityError: NeedServiceError = .scopeChanged
    ) throws -> [UUID: T] {
        guard !ids.contains(PersistenceModel.unsetID) else { throw identityError }
        guard !ids.isEmpty else { return [:] }
        request.predicate = NSPredicate(format: "id IN %@", Array(ids))
        let matches = try context.fetch(request)
        var byID: [UUID: T] = [:]
        for match in matches {
            let id = match[keyPath: idKeyPath]
            guard ids.contains(id), byID.updateValue(match, forKey: id) == nil else {
                throw identityError
            }
        }
        return byID
    }

    func activeRememberedNeeds(
        itemID: UUID,
        listID: UUID,
        in context: NSManagedObjectContext,
        fulfilled: CommandFulfilledNeeds? = nil
    ) throws -> [Need] {
        let request = Need.fetchRequest()
        request.predicate = NeedLifecycle.activeNeeds(matching: NSPredicate(
            format: "item.id == %@ AND list.id == %@",
            itemID as CVarArg,
            listID as CVarArg
        ))
        let needs = try context.fetch(request)
        try validateOccurrenceIdentities(needs)
        return try outstanding(needs, in: context, fulfilled: fulfilled).sorted { $0.id.uuidString < $1.id.uuidString }
    }

    func activeRememberedNeeds(
        itemIDs: Set<UUID>,
        listID: UUID,
        in context: NSManagedObjectContext,
        fulfilled: CommandFulfilledNeeds? = nil
    ) throws -> [UUID: [Need]] {
        guard !itemIDs.contains(PersistenceModel.unsetID), listID != PersistenceModel.unsetID else {
            throw NeedServiceError.scopeChanged
        }
        guard !itemIDs.isEmpty else { return [:] }
        let request = Need.fetchRequest()
        request.relationshipKeyPathsForPrefetching = ["item"]
        request.predicate = NeedLifecycle.activeNeeds(matching: NSPredicate(
            format: "item.id IN %@ AND list.id == %@",
            Array(itemIDs), listID as CVarArg
        ))
        let needs = try context.fetch(request)
        try validateOccurrenceIdentities(needs)
        var grouped: [UUID: [Need]] = [:]
        for need in try outstanding(needs, in: context, fulfilled: fulfilled) {
            guard let itemID = need.item?.id, itemIDs.contains(itemID) else {
                throw NeedServiceError.scopeChanged
            }
            grouped[itemID, default: []].append(need)
        }
        return grouped.mapValues { $0.sorted { $0.id.uuidString < $1.id.uuidString } }
    }

    /// Mutations and dedupe use the household rule, so a re-add agrees with the
    /// replacement lineage that `HouseholdDemandJournal` records in the same save.
    /// A command that checks more than once passes its `fulfilled`, so the rule is read once.
    func outstanding(_ needs: [Need], in context: NSManagedObjectContext,
                     fulfilled: CommandFulfilledNeeds? = nil) throws -> [Need] {
        try outstanding(needs, rule: .household, fulfilled: fulfilled ?? commandFulfilledNeeds(in: context))
    }

    /// What this shopper sees: their own checkouts leave at once, verified or not.
    func shopperOutstanding(_ needs: [Need], in context: NSManagedObjectContext,
                            fulfilled: CommandFulfilledNeeds? = nil) throws -> [Need] {
        try outstanding(needs, rule: .shopper, fulfilled: fulfilled ?? commandFulfilledNeeds(in: context))
    }

    func outstanding(_ needs: [Need], rule: CommandFulfilledNeeds.Rule,
                     fulfilled: CommandFulfilledNeeds) throws -> [Need] {
        guard persistence.personalCartsEnabled else { return needs }
        let householdIDs = Set(needs.compactMap { $0.list?.household?.id })
        var fulfilledNeedIDs: Set<UUID> = []
        for id in householdIDs {
            fulfilledNeedIDs.formUnion(try fulfilled.needIDs(rule, householdID: id))
        }
        return needs.filter { !fulfilledNeedIDs.contains($0.id) }
    }

    func duplicateGroup(itemID: UUID, needs: [Need]) throws -> RememberedDuplicateGroup {
        try validateOccurrenceIdentities(needs)
        let candidates = needs.map {
            RememberedDuplicateCandidate(
                needID: $0.id,
                quantity: $0.quantity,
                carted: legacyCartFlagIsLive($0),
                urgency: NeedUrgency(rawValue: $0.urgency) ?? .normal,
                notes: $0.notes,
                revision: $0.revision
            )
        }.sorted { $0.needID.uuidString < $1.needID.uuidString }
        return RememberedDuplicateGroup(itemID: itemID, candidates: candidates)
    }

    func validateOccurrenceIdentities(_ needs: [Need]) throws {
        var seen: Set<UUID> = []
        for need in needs {
            guard need.id != PersistenceModel.unsetID, seen.insert(need.id).inserted else {
                throw NeedServiceError.invalidOccurrenceIdentity
            }
        }
    }

    func insert<T: NSManagedObject>(_ entityName: String, in context: NSManagedObjectContext) -> T {
        NSEntityDescription.insertNewObject(forEntityName: entityName, into: context) as! T
    }

    func route(_ object: NSManagedObject, with household: Household, in context: NSManagedObjectContext) {
        guard let store = household.objectID.persistentStore else { return }
        context.assign(object, to: store)
    }
}
