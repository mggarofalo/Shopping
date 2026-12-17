import CoreData

struct RememberedDuplicateGroup: Equatable {
    let itemID: UUID
    let candidates: [RememberedDuplicateCandidate]
}

struct RememberedDuplicateCandidate: Equatable {
    let needID: UUID
    let quantity: Int64?
    let carted: Bool
    let urgency: NeedUrgency
    let notes: String
    let revision: Int64
}

struct RememberedNeedValues: Equatable, Sendable {
    var quantity: Int64? = nil
    var purchaseNotes: String = ""
    var urgency: NeedUrgency = .normal
}

struct CreatedRememberedGrocery: Equatable, Sendable {
    let itemID: UUID
    let needID: UUID
}

// Grocery need commands: remembered and one-time needs, quantity, urgency and promotion.
extension NeedService {
    func createRememberedGrocery(
        householdID: UUID,
        listID: UUID,
        catalog: CatalogItemValues,
        need: RememberedNeedValues = RememberedNeedValues(),
        personID: UUID? = nil,
        allowingCatalogNameCollision: Bool = false
    ) throws -> CreatedRememberedGrocery {
        try validate(needValues: need)
        return try write { context in
            guard let household = try self.household(id: householdID, in: context) else {
                throw NeedServiceError.householdNotFound
            }
            guard let list = try self.list(id: listID, in: context) else {
                throw NeedServiceError.listNotFound
            }
            try self.validate(list: list, belongsTo: household)
            let validatedCatalog = try self.validatedCatalogValues(catalog, household: household, in: context)
            let collisions = try self.catalogNameCollisions(
                name: validatedCatalog.name, household: household, excluding: nil, in: context
            )
            if !allowingCatalogNameCollision && !collisions.isEmpty {
                throw NeedServiceError.catalogNameCollision(collisions)
            }
            let item = self.insertCatalogItem(validatedCatalog, household: household, in: context)
            let newNeed = self.insertRememberedNeed(item: item, list: list, values: need, in: context)
            newNeed.person = try self.validatedPerson(id: personID, household: household, in: context)
            return CreatedRememberedGrocery(itemID: item.id, needID: newNeed.id)
        }
    }

    func saveRememberedGrocery(
        needID: UUID,
        householdID: UUID,
        listID: UUID,
        catalog: CatalogItemValues,
        need values: RememberedNeedValues,
        personID: UUID? = nil,
        allowingCatalogNameCollision: Bool = false
    ) async throws {
        try validate(needValues: values)
        try await write { context in
            let resolved = try self.validatedActiveNeed(
                needID: needID, householdID: householdID, listID: listID, in: context
            )
            guard resolved.need.kind == NeedKind.remembered.rawValue,
                  let item = resolved.need.item else { throw NeedServiceError.scopeChanged }
            guard item.id != PersistenceModel.unsetID,
                  let canonicalItem = try self.item(id: item.id, in: context),
                  canonicalItem === item else {
                throw NeedServiceError.invalidCatalogIdentity
            }
            try self.validate(item: item, belongsTo: resolved.household)
            let active = try self.activeRememberedNeeds(itemID: item.id, listID: listID, in: context)
            guard active.count == 1, active[0] === resolved.need else {
                if active.count > 1 {
                    throw NeedServiceError.activeRememberedNeedDuplicates(
                        try self.duplicateGroup(itemID: item.id, needs: active)
                    )
                }
                throw NeedServiceError.scopeChanged
            }
            let validatedCatalog = try self.validatedCatalogValues(
                catalog, household: resolved.household,
                allowingArchivedCategoryID: item.category?.id,
                keepingStoreIDs: Self.keptStoreIDs(anyStore: item.anyStore, storeIDs: item.stores?.map(\.id)),
                in: context
            )
            let normalizedNameChanged = CatalogProjection.normalizedName(item.name) !=
                CatalogProjection.normalizedName(validatedCatalog.name)
            if normalizedNameChanged {
                let collisions = try self.catalogNameCollisions(
                    name: validatedCatalog.name,
                    household: resolved.household,
                    excluding: item.id,
                    in: context
                )
                if !allowingCatalogNameCollision && !collisions.isEmpty {
                    throw NeedServiceError.catalogNameCollision(collisions)
                }
            }
            item.name = validatedCatalog.name
            item.notes = validatedCatalog.notes
            item.category = validatedCatalog.category
            item.anyStore = validatedCatalog.anyStore
            item.stores = validatedCatalog.stores
            try self.advanceRevision(of: item)
            resolved.need.title = validatedCatalog.name
            resolved.need.person = try self.validatedPerson(
                id: personID, household: resolved.household,
                allowingArchivedID: resolved.need.person?.id, in: context
            )
            try self.apply(values, to: resolved.need)
        }
    }

    func saveOneTimeGrocery(
        needID: UUID,
        householdID: UUID,
        listID: UUID,
        title: String,
        categoryID: UUID?,
        storeIDs: Set<UUID>,
        anyStore: Bool,
        need values: RememberedNeedValues,
        personID: UUID? = nil
    ) async throws {
        let title = try validatedName(title)
        try validate(needValues: values)
        try await write { context in
            let resolved = try self.validatedActiveNeed(
                needID: needID, householdID: householdID, listID: listID, in: context
            )
            guard resolved.need.isUnpromotedOneTime else { throw NeedServiceError.scopeChanged }
            let stores = try self.validatedStores(
                ids: storeIDs,
                household: resolved.household,
                requiringActiveStoreUnless: anyStore,
                keeping: Self.keptStoreIDs(anyStore: resolved.need.oneTimeAnyStore,
                                           storeIDs: resolved.need.oneTimeStores?.map(\.id)),
                in: context
            )
            let category = try self.validatedCategory(
                id: categoryID, household: resolved.household,
                allowingArchivedID: resolved.need.oneTimeCategory?.id,
                in: context
            )
            resolved.need.title = title
            resolved.need.oneTimeCategory = category
            resolved.need.oneTimeStores = stores
            resolved.need.oneTimeAnyStore = anyStore
            resolved.need.person = try self.validatedPerson(
                id: personID, household: resolved.household,
                allowingArchivedID: resolved.need.person?.id, in: context
            )
            try self.apply(values, to: resolved.need)
        }
    }

    func removeNeed(
        needID: UUID,
        householdID: UUID,
        listID: UUID,
        expectedRevision: Int64
    ) throws -> UUID {
        try write { context in
            let resolved = try self.validatedActiveNeed(
                needID: needID, householdID: householdID, listID: listID, in: context
            )
            let operationID = UUID()
            try self.transition(resolved.need) {
                try $0.cleared(by: operationID, expectedRevision: expectedRevision)
            }
            let token = ClearCartedToken(
                id: operationID,
                householdID: householdID,
                listID: listID,
                revisionsByNeedID: [needID: expectedRevision]
            )
            let operation: ClearOperation = self.insert("ClearOperation", in: context)
            operation.id = operationID
            operation.createdAt = Date()
            operation.snapshot = try self.encoder.encode(token)
            self.route(operation, with: resolved.household, in: context)
            operation.household = resolved.household
            operation.list = resolved.list
            return operationID
        }
    }

    func setPurchaseRules(itemID: UUID, anyStore: Bool?, storeIDs: Set<UUID>) throws {
        try write { context in
            guard let item = try self.item(id: itemID, in: context) else {
                throw NeedServiceError.itemNotFound
            }
            guard let itemHousehold = item.household else {
                throw NeedServiceError.scopeChanged
            }
            let resolvedAnyStore = anyStore ?? item.anyStore
            let stores = try self.validatedStores(
                ids: storeIDs,
                household: itemHousehold,
                requiringActiveStoreUnless: resolvedAnyStore,
                keeping: Self.keptStoreIDs(anyStore: item.anyStore, storeIDs: item.stores?.map(\.id)),
                in: context
            )
            item.anyStore = resolvedAnyStore
            item.stores = stores
            try self.advanceRevision(of: item)
        }
    }

    func updateItemMetadata(
        itemID: UUID,
        householdID: UUID,
        name: String,
        notes: String,
        categoryID: UUID?,
        isArchived: Bool
    ) throws {
        let name = try validatedName(name)
        try write { context in
            guard let item = try self.item(id: itemID, in: context) else {
                throw NeedServiceError.itemNotFound
            }
            guard let household = item.household, household.id == householdID else {
                throw NeedServiceError.scopeChanged
            }
            item.name = name
            item.notes = self.trimmedNotes(notes)
            item.category = try self.validatedCategory(
                id: categoryID, household: household,
                allowingArchivedID: item.category?.id,
                in: context
            )
            item.isArchived = isArchived
            try self.advanceRevision(of: item)
        }
    }

    @discardableResult
    func activeRememberedNeedID(itemID: UUID, listID: UUID) throws -> UUID? {
        try readOnWriter { context in
            guard let item = try self.item(id: itemID, in: context) else { throw NeedServiceError.itemNotFound }
            guard let list = try self.list(id: listID, in: context) else { throw NeedServiceError.listNotFound }
            guard item.household == list.household else { throw NeedServiceError.scopeChanged }
            let active = try self.activeRememberedNeeds(itemID: itemID, listID: listID, in: context)
            guard active.count < 2 else {
                throw NeedServiceError.activeRememberedNeedDuplicates(try self.duplicateGroup(itemID: itemID, needs: active))
            }
            return active.first?.id
        }
    }

    func addRememberedNeed(
        itemID: UUID,
        listID: UUID,
        householdID: UUID? = nil,
        quantity: Int64? = nil,
        notes: String? = nil,
        urgency: NeedUrgency = .normal
    ) throws -> UUID {
        if let quantity, !(1...99).contains(quantity) { throw NeedServiceError.invalidQuantity }
        return try write { context in
            guard let item = try self.item(id: itemID, in: context) else {
                throw NeedServiceError.itemNotFound
            }
            guard let list = try self.list(id: listID, in: context) else {
                throw NeedServiceError.listNotFound
            }
            if let householdID {
                guard let expectedHousehold = try self.household(id: householdID, in: context),
                      list.household == expectedHousehold,
                      item.household == expectedHousehold else {
                    throw NeedServiceError.scopeChanged
                }
            }
            guard let household = item.household,
                  list.household == household,
                  item.objectID.persistentStore == list.objectID.persistentStore else {
                throw NeedServiceError.scopeChanged
            }
            let active = try self.activeRememberedNeeds(itemID: itemID, listID: listID, in: context)
            if let existing = active.first {
                guard active.count == 1 else {
                    throw NeedServiceError.activeRememberedNeedDuplicates(try self.duplicateGroup(itemID: itemID, needs: active))
                }
                try self.recordEdit(of: existing)
                if let quantity { existing.quantity = quantity }
                if let notes { existing.notes = self.trimmedNotes(notes) }
                self.renewLegacyCartFlag(for: existing)
                existing.urgency = urgency.rawValue
                return existing.id
            }
            guard !item.isArchived else {
                throw NeedServiceError.itemArchived
            }
            let need = self.makeNeed(title: item.name, kind: .remembered, list: list, context: context)
            need.item = item
            need.quantity = quantity
            need.notes = notes.map(self.trimmedNotes) ?? ""
            need.urgency = urgency.rawValue
            return need.id
        }
    }

    @discardableResult
    func addOneTimeNeed(
        title: String,
        notes: String = "",
        categoryID: UUID? = nil,
        storeIDs: Set<UUID> = [],
        anyStore: Bool = true,
        quantity: Int64? = nil,
        urgency: NeedUrgency = .normal,
        personID: UUID? = nil,
        householdID: UUID? = nil,
        listID: UUID
    ) throws -> UUID {
        let title = try validatedName(title)
        if let quantity, !(1...99).contains(quantity) { throw NeedServiceError.invalidQuantity }
        return try write { context in
            guard let list = try self.list(id: listID, in: context) else {
                throw NeedServiceError.listNotFound
            }
            guard let household = list.household else {
                throw NeedServiceError.scopeChanged
            }
            if let householdID {
                guard let expectedHousehold = try self.household(id: householdID, in: context),
                      household == expectedHousehold else { throw NeedServiceError.scopeChanged }
            }
            let stores = try self.validatedStores(
                ids: storeIDs,
                household: household,
                requiringActiveStoreUnless: anyStore,
                in: context
            )
            let category = try self.validatedCategory(id: categoryID, household: household, in: context)
            let person = try self.validatedPerson(id: personID, household: household, in: context)
            let need = self.makeNeed(title: title, kind: .oneTime, list: list, context: context)
            need.notes = self.trimmedNotes(notes)
            need.quantity = quantity
            need.urgency = urgency.rawValue
            need.oneTimeAnyStore = anyStore
            need.oneTimeCategory = category
            need.oneTimeStores = stores
            need.person = person
            return need.id
        }
    }

    func setQuantity(_ quantity: Int64?, needID: UUID) throws {
        if let quantity, !(1...99).contains(quantity) {
            throw NeedServiceError.invalidQuantity
        }
        try editNeed(id: needID) { $0.quantity = quantity }
    }

    func setNeedQuantity(needID: UUID, householdID: UUID, listID: UUID, quantity: Int64?) throws {
        if let quantity, !(1...99).contains(quantity) { throw NeedServiceError.invalidQuantity }
        try write { context in
            let resolved = try self.validatedActiveNeed(
                needID: needID, householdID: householdID, listID: listID, in: context)
            try self.recordEdit(of: resolved.need)
            resolved.need.quantity = quantity
        }
    }

    func setUrgency(_ urgency: NeedUrgency, needID: UUID) throws {
        try editNeed(id: needID) { $0.urgency = urgency.rawValue }
    }

    func rememberOneTimeGroceryCreatingItem(
        needID: UUID,
        householdID: UUID,
        listID: UUID,
        catalog: CatalogItemValues,
        need values: RememberedNeedValues,
        personID: UUID? = nil,
        allowingCatalogNameCollision: Bool = false
    ) throws -> UUID {
        try validate(needValues: values)
        return try write { context in
            let resolved = try self.validatedActiveNeed(needID: needID, householdID: householdID, listID: listID, in: context)
            guard resolved.need.isUnpromotedOneTime else { throw NeedServiceError.scopeChanged }
            // A plain one-time save keeps the need's own archived category, so remembering it does too.
            let validated = try self.validatedCatalogValues(
                catalog, household: resolved.household,
                allowingArchivedCategoryID: resolved.need.oneTimeCategory?.id,
                keepingStoreIDs: Self.keptStoreIDs(anyStore: resolved.need.oneTimeAnyStore,
                                                   storeIDs: resolved.need.oneTimeStores?.map(\.id)),
                in: context)
            let collisions = try self.catalogNameCollisions(name: validated.name, household: resolved.household, excluding: nil, in: context)
            guard allowingCatalogNameCollision || collisions.isEmpty else { throw NeedServiceError.catalogNameCollision(collisions) }
            let item = self.insertCatalogItem(validated, household: resolved.household, in: context)
            resolved.need.person = try self.validatedPerson(
                id: personID, household: resolved.household,
                allowingArchivedID: resolved.need.person?.id, in: context
            )
            try self.promote(resolved.need, to: item, values: values)
            return item.id
        }
    }

    func rememberOneTimeGrocery(
        needID: UUID,
        householdID: UUID,
        listID: UUID,
        existingItemID: UUID,
        need values: RememberedNeedValues,
        personID: UUID? = nil
    ) throws -> UUID {
        try validate(needValues: values)
        return try write { context in
            let resolved = try self.validatedActiveNeed(needID: needID, householdID: householdID, listID: listID, in: context)
            guard resolved.need.isUnpromotedOneTime else { throw NeedServiceError.scopeChanged }
            guard let item = try self.item(id: existingItemID, in: context) else { throw NeedServiceError.itemNotFound }
            try self.validate(item: item, belongsTo: resolved.household)
            guard !item.isArchived else { throw NeedServiceError.itemArchived }
            let conflicts = try self.activeRememberedNeeds(itemID: item.id, listID: listID, in: context)
            if let conflict = conflicts.first {
                guard conflicts.count == 1 else { throw NeedServiceError.activeRememberedNeedDuplicates(try self.duplicateGroup(itemID: item.id, needs: conflicts)) }
                throw NeedServiceError.activeRememberedNeedConflict(conflict.id)
            }
            resolved.need.person = try self.validatedPerson(
                id: personID, household: resolved.household,
                allowingArchivedID: resolved.need.person?.id, in: context
            )
            try self.promote(resolved.need, to: item, values: values)
            return item.id
        }
    }

    func rememberedDuplicateGroups(householdID: UUID, listID: UUID) throws -> [RememberedDuplicateGroup] {
        try readOnWriter { context in
            guard let list = try self.list(id: listID, in: context), list.household?.id == householdID else {
                throw NeedServiceError.scopeChanged
            }
            let request = Need.fetchRequest()
            request.predicate = NeedLifecycle.activeNeeds(
                matching: NSPredicate(format: "list.id == %@ AND item != nil", listID as CVarArg))
            let needs = try context.fetch(request)
            try self.validateOccurrenceIdentities(needs)
            let grouped = Dictionary(grouping: needs, by: { $0.item!.id })
            return try grouped.compactMap { itemID, needs in
                guard needs.count > 1 else { return nil }
                return try self.duplicateGroup(itemID: itemID, needs: needs)
            }.sorted { $0.itemID.uuidString < $1.itemID.uuidString }
        }
    }

    private func insertRememberedNeed(
        item: Item,
        list: GroceryList,
        values: RememberedNeedValues,
        in context: NSManagedObjectContext
    ) -> Need {
        let need = makeNeed(title: item.name, kind: .remembered, list: list, context: context)
        need.item = item
        need.quantity = values.quantity
        need.notes = trimmedNotes(values.purchaseNotes)
        need.urgency = values.urgency.rawValue
        return need
    }

    private func apply(_ values: RememberedNeedValues, to need: Need) throws {
        try recordEdit(of: need)
        need.quantity = values.quantity
        need.notes = trimmedNotes(values.purchaseNotes)
        need.urgency = values.urgency.rawValue
    }

    private func promote(_ need: Need, to item: Item, values: RememberedNeedValues) throws {
        try recordEdit(of: need)
        need.item = item
        need.kind = NeedKind.remembered.rawValue
        need.title = item.name
        need.oneTimeCategory = nil
        need.oneTimeStores = []
        need.oneTimeAnyStore = false
        need.quantity = values.quantity
        need.notes = trimmedNotes(values.purchaseNotes)
        need.urgency = values.urgency.rawValue
    }
}
