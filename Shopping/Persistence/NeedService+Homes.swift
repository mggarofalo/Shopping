import CoreData

// Home creation, rename and replay.
extension NeedService {
    func firstHouseholdSelection() throws -> (householdID: UUID, listID: UUID)? {
        return try readOnWriter { context in
            let request = Household.fetchRequest()
            request.sortDescriptors = [NSSortDescriptor(key: "id", ascending: true)]
            for household in try context.fetch(request) {
                guard household.id != Self.unsetImportedID,
                      let list = household.groceryList,
                      list.id != Self.unsetImportedID,
                      household.objectID.persistentStore == list.objectID.persistentStore else { continue }
                return (household.id, list.id)
            }
            return nil
        }
    }

    func isPersistentStoreEmpty() throws -> Bool {
        return try readOnWriter { context in
            for entityName in ["Household", "Store", "Category", "Person", "Item", "GroceryList", "Need", "ClearOperation"] {
                let request = NSFetchRequest<NSFetchRequestResult>(entityName: entityName)
                request.fetchLimit = 1
                if try context.count(for: request) > 0 { return false }
            }
            return true
        }
    }

    @discardableResult
    func createHousehold(name: String = "Household") throws -> (householdID: UUID, listID: UUID) {
        let name = try validatedName(name)
        return try write { context in
            let household: Household = self.insert("Household", in: context)
            household.id = UUID()
            household.name = name
            if let store = self.persistence.primaryStore {
                context.assign(household, to: store)
            }
            let list: GroceryList = self.insert("GroceryList", in: context)
            list.id = UUID()
            self.route(list, with: household, in: context)
            list.household = household
            return (household.id, list.id)
        }
    }

    /// Renaming never changes a home's identity or moves its graph between stores.
    /// Permission is checked by the normal save policy for the exact imported root.
    func renameHome(name: String, scope: ActiveHomeScope) throws {
        let name = try validatedName(name)
        try write { context in
            guard let session = try self.persistence.personalCartSessionProvider?.currentSession(),
                  session.accountBinding == scope.accountBinding,
                  session.containerIdentifier == scope.containerIdentifier,
                  session.environment == scope.environment else { throw ShopperSessionError.accountChanged }
            let root = try self.exactHomeRoot(scope.graph, in: context)
            root.name = name
        }
    }

    /// Local names have no account session, but still require the exact mounted
    /// graph and its store. A stale Settings screen cannot rename a new home.
    func renameLocalHome(name: String, graph: HomeGraphIdentity) throws {
        let name = try validatedName(name)
        try write { context in
            guard self.persistence.personalCartSessionProvider == nil,
                  let store = self.persistence.primaryStore,
                  self.persistence.role(of: store) == .local,
                  store.identifier == graph.storeIdentifier else {
                throw NeedServiceError.scopeChanged
            }
            let root = try self.exactHomeRoot(graph, in: context)
            guard root.objectID.persistentStore === store else { throw NeedServiceError.scopeChanged }
            root.name = name
        }
    }

    private func exactHomeRoot(_ graph: HomeGraphIdentity, in context: NSManagedObjectContext) throws -> Household {
        guard graph.householdID != PersistenceModel.unsetID, graph.listID != PersistenceModel.unsetID else {
            throw NeedServiceError.scopeChanged
        }
        let rootRequest = Household.fetchRequest()
        rootRequest.predicate = NSPredicate(format: "id == %@", graph.householdID as CVarArg)
        let listRequest = GroceryList.fetchRequest()
        listRequest.predicate = NSPredicate(format: "id == %@", graph.listID as CVarArg)
        let roots = try context.fetch(rootRequest)
        let lists = try context.fetch(listRequest)
        guard roots.count == 1, lists.count == 1,
              let root = roots.first, let list = lists.first,
              !root.objectID.isTemporaryID, !list.objectID.isTemporaryID,
              let store = root.objectID.persistentStore,
              persistence.role(of: store) != nil,
              store.identifier == graph.storeIdentifier,
              root.objectID.uriRepresentation().absoluteString == graph.rootURI,
              list.objectID.persistentStore === store,
              root.groceryList == list, list.household == root else { throw NeedServiceError.scopeChanged }
        return root
    }

    /// Retries only the identities from a durable, explicitly initiated creation command.
    /// A partial or ambiguous match is retained for recovery, never replaced with new IDs.
    func createHousehold(command: HomeCreationCommand) throws -> (householdID: UUID, listID: UUID) {
        let name = try validatedName(command.name)
        return try write { context in
            guard let store = self.persistence.primaryStore,
                  store.identifier == command.storeIdentifier,
                  self.persistence.role(of: store) == .ownerPrivate || self.persistence.role(of: store) == .local,
                  try self.persistence.personalCartSessionProvider?.currentSession() == command.session else {
                throw ShopperSessionError.accountChanged
            }
            return try self.replayHousehold(name: name, householdID: command.householdID,
                listID: command.listID, store: store, context: context)
        }
    }

    func createLocalHousehold(command: LocalHomeCreationCommand) throws -> (householdID: UUID, listID: UUID) {
        let name = try validatedName(command.name)
        return try persistence.writer.performAndWait {
            let result = try write { context in
                guard let store = self.persistence.primaryStore,
                      store.identifier == command.storeIdentifier,
                      self.persistence.role(of: store) == .local,
                      self.persistence.personalCartSessionProvider == nil else { throw NeedServiceError.scopeChanged }
                let request = Household.fetchRequest()
                request.predicate = NSPredicate(format: "id == %@", command.householdID as CVarArg)
                let isNew = try context.count(for: request) == 0
                let ids = try self.replayHousehold(name: name, householdID: command.householdID,
                    listID: command.listID, store: store, context: context)
                return (ids, isNew)
            }
            if result.1 {
                // Creation is already durable. An unavailable optional eligibility
                // record must keep the Home, never make creation retryable.
                if let url = persistence.primaryStore?.url,
                   let evidence = try? LocalStarterEligibility.capture(command: command, persistence: persistence,
                                                                       context: persistence.writer) {
                    try? LocalStarterJournal(storeURL: url).save(evidence)
                }
            }
            return result.0
        }
    }

    private func replayHousehold(name: String, householdID: UUID, listID: UUID,
                                 store: NSPersistentStore, context: NSManagedObjectContext)
        throws -> (householdID: UUID, listID: UUID) {
        let rootsRequest = Household.fetchRequest()
        rootsRequest.predicate = NSPredicate(format: "id == %@", householdID as CVarArg)
        let listsRequest = GroceryList.fetchRequest()
        listsRequest.predicate = NSPredicate(format: "id == %@", listID as CVarArg)
        let roots = try context.fetch(rootsRequest), lists = try context.fetch(listsRequest)
        if !roots.isEmpty || !lists.isEmpty {
            guard roots.count == 1, lists.count == 1,
                  let root = roots.first, let list = lists.first,
                  root.objectID.persistentStore == store, list.objectID.persistentStore == store,
                  root.groceryList == list, list.household == root else { throw NeedServiceError.scopeChanged }
            return (root.id, list.id)
        }
        let household: Household = insert("Household", in: context)
        household.id = householdID
        household.name = name
        context.assign(household, to: store)
        let list: GroceryList = insert("GroceryList", in: context)
        list.id = listID
        route(list, with: household, in: context)
        list.household = household
        return (household.id, list.id)
    }
}
