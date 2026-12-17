import CoreData

/// What removing a store or person does.
enum StoreRemovalAction: Equatable {
    case delete
    case archive
    /// Already archived and still referenced: nothing can change.
    case keepArchived
}

// Store, category and person commands.
extension NeedService {
    @discardableResult
    func createStore(
        name: String,
        householdID: UUID,
        listID: UUID? = nil,
        displayOrder: Int64? = nil
    ) throws -> UUID {
        let name = try validatedName(name)
        return try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let store: Store = self.insert("Store", in: context)
            store.id = UUID()
            store.name = name
            store.displayOrder = displayOrder ?? self.nextActiveStoreOrder(in: household)
            store.isArchived = false
            self.route(store, with: household, in: context)
            store.household = household
            return store.id
        }
    }

    @discardableResult
    func createCategory(
        name: String,
        householdID: UUID,
        listID: UUID? = nil,
        displayOrder: Int64? = nil
    ) throws -> UUID {
        let name = try validatedName(name)
        return try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let category: Category = self.insert("Category", in: context)
            category.id = UUID()
            category.name = name
            category.isArchived = false
            if let displayOrder {
                category.displayOrder = displayOrder
            } else {
                let currentMaximum = household.categories?.map(\.displayOrder).max() ?? -1
                category.displayOrder = currentMaximum == Int64.max ? Int64.max : currentMaximum + 1
            }
            self.route(category, with: household, in: context)
            category.household = household
            return category.id
        }
    }

    @discardableResult
    func createOrReuseActiveCategory(
        name: String,
        householdID: UUID,
        listID: UUID? = nil
    ) throws -> UUID {
        let name = try validatedName(name)
        let normalizedName = CatalogProjection.normalizedName(name)
        return try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let allCategories = try context.fetch(Category.fetchRequest())
            let identityCounts = Dictionary(grouping: allCategories, by: \.id).mapValues(\.count)
            let matches = allCategories.filter {
                $0.household == household && !$0.isArchived &&
                    $0.id != PersistenceModel.unsetID && identityCounts[$0.id] == 1 &&
                    $0.objectID.persistentStore == household.objectID.persistentStore &&
                    CatalogProjection.normalizedName($0.name) == normalizedName
            }
            guard matches.count < 2 else { throw NeedServiceError.scopeChanged }
            if let existing = matches.first { return existing.id }

            let category: Category = self.insert("Category", in: context)
            category.id = UUID()
            category.name = name
            category.isArchived = false
            let currentMaximum = household.categories?.map(\.displayOrder).max() ?? -1
            category.displayOrder = currentMaximum == Int64.max ? Int64.max : currentMaximum + 1
            self.route(category, with: household, in: context)
            category.household = household
            return category.id
        }
    }

    @discardableResult
    func createPerson(
        name: String,
        householdID: UUID,
        listID: UUID? = nil,
        displayOrder: Int64? = nil
    ) throws -> UUID {
        let name = try validatedName(name)
        return try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let person: Person = self.insert("Person", in: context)
            person.id = UUID()
            person.name = name
            person.isArchived = false
            person.displayOrder = displayOrder ?? self.nextActivePersonOrder(in: household)
            self.route(person, with: household, in: context)
            person.household = household
            return person.id
        }
    }

    func renamePerson(
        name: String, personID: UUID, householdID: UUID, listID: UUID? = nil
    ) throws {
        let name = try validatedName(name)
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let person = try self.validatedPersonForManagement(
                personID: personID, household: household, in: context
            )
            person.name = name
            try self.advanceRevision(of: person)
        }
    }

    @discardableResult
    func setPersonArchived(
        _ archived: Bool, personID: UUID, householdID: UUID, listID: UUID? = nil
    ) throws -> ManagementOutcome {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let person = try self.validatedPersonForManagement(
                personID: personID, household: household, in: context
            )
            return try self.setArchived(archived, person: person, household: household)
        }
    }

    func reorderPeople(
        _ orderedPersonIDs: [UUID], householdID: UUID, listID: UUID? = nil
    ) throws {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let owned = try context.fetch(Person.fetchRequest()).filter {
                !$0.isArchived && self.belongs($0, to: household)
            }
            let ownedIDs = owned.map(\.id)
            guard !ownedIDs.contains(PersistenceModel.unsetID),
                  Set(ownedIDs).count == owned.count,
                  Set(orderedPersonIDs).count == orderedPersonIDs.count,
                  Set(ownedIDs) == Set(orderedPersonIDs) else { throw NeedServiceError.scopeChanged }
            for person in owned {
                guard let canonical = try self.person(id: person.id, in: context), canonical === person else {
                    throw NeedServiceError.scopeChanged
                }
            }
            let byID = Dictionary(uniqueKeysWithValues: owned.map { ($0.id, $0) })
            for (index, id) in orderedPersonIDs.enumerated() {
                guard let person = byID[id], person.displayOrder != Int64(index) else { continue }
                person.displayOrder = Int64(index)
                try self.advanceRevision(of: person)
            }
        }
    }

    func personRemovalAction(
        personID: UUID, householdID: UUID, listID: UUID
    ) throws -> StoreRemovalAction {
        try readOnWriter { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let person = try self.validatedPersonForManagement(
                personID: personID, household: household, in: context
            )
            guard self.personIsReferenced(person) else { return .delete }
            return person.isArchived ? .keepArchived : .archive
        }
    }

    @discardableResult
    func removePerson(
        personID: UUID, householdID: UUID, listID: UUID,
        confirmedAction: StoreRemovalAction? = nil
    ) throws -> StoreRemovalAction {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let person = try self.validatedPersonForManagement(
                personID: personID, household: household, in: context
            )
            // A reviewed archive or keep-archived never becomes a permanent delete.
            let outcome = try self.remove(
                person, reviewedAsArchive: confirmedAction == .archive || confirmedAction == .keepArchived, in: context
            )
            return outcome == .deleted ? .delete : .archive
        }
    }

    func renameCategory(
        name: String,
        categoryID: UUID,
        householdID: UUID,
        listID: UUID? = nil
    ) throws {
        let name = try validatedName(name)
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            guard let category = try self.category(id: categoryID, in: context) else {
                throw NeedServiceError.categoryNotFound
            }
            guard category.household == household,
                  category.objectID.persistentStore == household.objectID.persistentStore else {
                throw NeedServiceError.scopeChanged
            }
            category.name = name
            try self.advanceRevision(of: category)
        }
    }

    @discardableResult
    func setCategoryArchived(
        _ archived: Bool,
        categoryID: UUID,
        householdID: UUID,
        listID: UUID? = nil
    ) throws -> ManagementOutcome {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            guard let category = try self.category(id: categoryID, in: context) else {
                throw NeedServiceError.categoryNotFound
            }
            guard self.belongs(category, to: household) else {
                throw NeedServiceError.scopeChanged
            }
            return try self.setArchived(archived, category: category, household: household)
        }
    }

    func reorderCategories(
        _ orderedCategoryIDs: [UUID],
        householdID: UUID,
        listID: UUID? = nil
    ) throws {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let request = Category.fetchRequest()
            let owned = try context.fetch(request).filter {
                $0.household == household &&
                    $0.objectID.persistentStore == household.objectID.persistentStore
            }
            let active = owned.filter { !$0.isArchived }
            let ownedIDs = active.map(\.id)
            guard !ownedIDs.contains(PersistenceModel.unsetID),
                  Set(ownedIDs).count == active.count,
                  Set(orderedCategoryIDs).count == orderedCategoryIDs.count,
                  Set(ownedIDs) == Set(orderedCategoryIDs) else {
                throw NeedServiceError.scopeChanged
            }
            for category in owned {
                guard let canonical = try self.category(id: category.id, in: context), canonical === category else {
                    throw NeedServiceError.scopeChanged
                }
            }
            let byID = Dictionary(uniqueKeysWithValues: active.map { ($0.id, $0) })
            for (index, id) in orderedCategoryIDs.enumerated() {
                guard let category = byID[id] else { continue }
                let order = Int64(index)
                if category.displayOrder != order {
                    category.displayOrder = order
                    try self.advanceRevision(of: category)
                }
            }
        }
    }

    @discardableResult
    func setStoreArchived(
        _ archived: Bool,
        storeID: UUID,
        householdID: UUID,
        listID: UUID? = nil
    ) throws -> ManagementOutcome {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            guard let store = try self.store(id: storeID, in: context) else {
                throw NeedServiceError.storeNotFound
            }
            guard store.household == household,
                  store.objectID.persistentStore == household.objectID.persistentStore else {
                throw NeedServiceError.scopeChanged
            }
            return try self.setArchived(archived, store: store, household: household)
        }
    }

    func renameStore(
        name: String,
        storeID: UUID,
        householdID: UUID,
        listID: UUID? = nil
    ) throws {
        let name = try validatedName(name)
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            guard let store = try self.store(id: storeID, in: context) else { throw NeedServiceError.storeNotFound }
            guard store.household == household,
                  store.objectID.persistentStore == household.objectID.persistentStore else { throw NeedServiceError.scopeChanged }
            store.name = name
            try self.advanceRevision(of: store)
        }
    }

    func reorderStores(
        _ orderedStoreIDs: [UUID],
        householdID: UUID,
        listID: UUID? = nil
    ) throws {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let request = Store.fetchRequest()
            let owned = try context.fetch(request).filter {
                !$0.isArchived && $0.household == household &&
                    $0.objectID.persistentStore == household.objectID.persistentStore
            }
            let ownedIDs = owned.map(\.id)
            guard !ownedIDs.contains(PersistenceModel.unsetID),
                  Set(ownedIDs).count == owned.count,
                  Set(orderedStoreIDs).count == orderedStoreIDs.count,
                  Set(owned.map(\.id)) == Set(orderedStoreIDs) else { throw NeedServiceError.scopeChanged }
            for store in owned {
                guard let canonical = try self.store(id: store.id, in: context), canonical === store else {
                    throw NeedServiceError.scopeChanged
                }
            }
            let byID = Dictionary(uniqueKeysWithValues: owned.map { ($0.id, $0) })
            for (index, id) in orderedStoreIDs.enumerated() {
                guard let store = byID[id] else { continue }
                let order = Int64(index)
                if store.displayOrder != order {
                    store.displayOrder = order
                    try self.advanceRevision(of: store)
                }
            }
        }
    }

    func storeRemovalAction(
        storeID: UUID,
        householdID: UUID,
        listID: UUID
    ) throws -> StoreRemovalAction {
        try readOnWriter { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let store = try self.validatedStoreForManagement(
                storeID: storeID, household: household, in: context
            )
            guard self.storeHasReferences(store) else { return .delete }
            return store.isArchived ? .keepArchived : .archive
        }
    }

    @discardableResult
    func removeStore(
        storeID: UUID,
        householdID: UUID,
        listID: UUID,
        confirmedAction: StoreRemovalAction? = nil
    ) throws -> StoreRemovalAction {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let store = try self.validatedStoreForManagement(
                storeID: storeID, household: household, in: context
            )
            // A reviewed archive or keep-archived never becomes a permanent delete.
            let outcome = try self.remove(
                store, reviewedAsArchive: confirmedAction == .archive || confirmedAction == .keepArchived, in: context
            )
            return outcome == .deleted ? .delete : .archive
        }
    }

    private func validatedPersonForManagement(
        personID: UUID, household: Household, in context: NSManagedObjectContext
    ) throws -> Person {
        guard let person = try person(id: personID, in: context) else {
            throw NeedServiceError.personNotFound
        }
        guard belongs(person, to: household) else { throw NeedServiceError.scopeChanged }
        return person
    }

    private func validatedStoreForManagement(
        storeID: UUID,
        household: Household,
        in context: NSManagedObjectContext
    ) throws -> Store {
        guard let store = try self.store(id: storeID, in: context) else {
            throw NeedServiceError.storeNotFound
        }
        guard store.household == household,
              store.objectID.persistentStore == household.objectID.persistentStore else {
            throw NeedServiceError.scopeChanged
        }
        return store
    }

    // MARK: Archive commands
    // One helper per entity, shared by the single-record and batch commands so both
    // archive, restore and remove identically and report what actually happened.
}
