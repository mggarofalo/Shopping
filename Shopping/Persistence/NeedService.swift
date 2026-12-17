import CoreData
import os

struct ClearCartedToken: Codable, Equatable, Sendable {
    let id: UUID
    let householdID: UUID
    let listID: UUID
    let revisionsByNeedID: [UUID: Int64]

    /// True when this token is `confirmed` limited to some of its groceries, as a
    /// clear operation stores it. Older builds stored the whole confirmed token.
    func isNarrowing(of confirmed: ClearCartedToken) -> Bool {
        id == confirmed.id && householdID == confirmed.householdID && listID == confirmed.listID
            && revisionsByNeedID.allSatisfy { confirmed.revisionsByNeedID[$0.key] == $0.value }
    }
}

struct ClearCartedPreview: Equatable, Sendable {
    let token: ClearCartedToken
    let rows: [ClearCartedPreviewRow]
}

struct ClearCartedPreviewRow: Equatable, Sendable {
    let needID: UUID
    let revision: Int64
    let title: String
    let quantity: Int64?
    let oneTime: Bool
}

enum StoreEligibility: Equatable {
    case anyStore
    case activeStores([UUID])
    case needsStore
}


// Core Data work and the JSON coders are accessed only from the serial writer context.
final class NeedService: @unchecked Sendable {
    // Internal, not private, so the `NeedService+*.swift` extension files share them.
    // Only those files may use them; other code goes through NeedService commands.
    static let unsetImportedID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    let persistence: PersistenceController
    let commandAuthority: UICommandAuthority?
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()

    init(persistence: PersistenceController, commandAuthority: UICommandAuthority? = nil) {
        self.persistence = persistence
        self.commandAuthority = commandAuthority
    }

    func scoped(to authority: UICommandAuthority) -> NeedService {
        NeedService(persistence: persistence, commandAuthority: authority)
    }

    func groceryActionNeeds(ids: Set<UUID>, householdID: UUID, listID: UUID) throws -> [GroceryActionNeed] {
        guard !ids.isEmpty else { return [] }
        return try groceryActionNeeds(householdID: householdID, listID: listID) { household in
            NeedLifecycle.activeNeeds(matching: NSPredicate(
                format: "id IN %@ AND list.id == %@ AND list.household == %@",
                Array(ids) as NSArray, listID as CVarArg, household))
        }
    }

    /// Outstanding one-time needs, so a spoken add can report one that is already on the list.
    func oneTimeGroceryActionNeeds(householdID: UUID, listID: UUID) throws -> [GroceryActionNeed] {
        try groceryActionNeeds(householdID: householdID, listID: listID) { household in
            NeedLifecycle.activeNeeds(matching: NSPredicate(
                format: "kind == %@ AND list.id == %@ AND list.household == %@",
                NeedKind.oneTime.rawValue, listID as CVarArg, household))
        }
    }

    private func groceryActionNeeds(
        householdID: UUID, listID: UUID, predicate: @escaping (Household) -> NSPredicate
    ) throws -> [GroceryActionNeed] {
        try readOnWriter { context in
            try self.commandAuthority?.validate()
            let session = try self.persistence.personalCartSessionProvider?.currentSession()
            guard session?.accountBinding == self.persistence.personalCartInitialBinding else {
                throw PersonalCartError.accountChanged
            }
            let household = try self.validatedCommandHousehold(householdID: householdID, listID: listID, in: context)
            let request = Need.fetchRequest()
            request.predicate = predicate(household)
            let result = try self.shopperOutstanding(context.fetch(request), in: context).filter {
                $0.objectID.persistentStore == household.objectID.persistentStore &&
                ($0.item.map { $0.household == household && $0.objectID.persistentStore == household.objectID.persistentStore } ?? true)
            }.map { GroceryActionNeed(id: $0.id, title: $0.kind == NeedKind.oneTime.rawValue ? $0.title : ($0.item?.name ?? $0.title), notes: $0.notes,
                                      urgent: $0.urgency == NeedUrgency.urgent.rawValue) }
            try self.commandAuthority?.validate()
            guard try self.persistence.personalCartSessionProvider?.currentSession() == session else {
                throw PersonalCartError.accountChanged
            }
            return result
        }
    }

    func catalogActionItems(householdID: UUID, listID: UUID) throws -> [CatalogActionItem] {
        try readOnWriter { context in
            try self.commandAuthority?.validate()
            let session = try self.persistence.personalCartSessionProvider?.currentSession()
            guard session?.accountBinding == self.persistence.personalCartInitialBinding else {
                throw PersonalCartError.accountChanged
            }
            let household = try self.validatedCommandHousehold(householdID: householdID, listID: listID, in: context)
            let request = Item.fetchRequest()
            request.predicate = NSPredicate(format: "household == %@ AND isArchived == NO", household)
            request.relationshipKeyPathsForPrefetching = ["category", "stores"]
            let items = try self.validCatalogItems(context.fetch(request)).filter {
                $0.household == household && $0.objectID.persistentStore == household.objectID.persistentStore
            }
            let result = items.compactMap { item -> CatalogActionItem? in
                let stores = Array(item.stores ?? [])
                guard stores.allSatisfy({ $0.id != PersistenceModel.unsetID && self.belongs($0, to: household) }),
                      item.category.map({ $0.id != PersistenceModel.unsetID && self.belongs($0, to: household) }) ?? true,
                      !CatalogProjection.normalizedName(item.name).isEmpty else { return nil }
                return CatalogActionItem(id: item.id, revision: item.revision, name: item.name,
                    category: item.category?.name ?? "Uncategorized",
                    purchaseRules: CatalogSuggestionPurchaseSummary.text(anyStore: item.anyStore,
                        savedStoreLabels: stores.map { $0.name + ($0.isArchived ? " (archived)" : "") },
                        hasSavedStores: !stores.isEmpty))
            }
            try self.commandAuthority?.validate()
            guard try self.persistence.personalCartSessionProvider?.currentSession() == session else {
                throw PersonalCartError.accountChanged
            }
            return result
        }
    }

    func allCatalogItemIDs(householdID: UUID) throws -> Set<UUID> {
        try readOnWriter { context in
            let request = Item.fetchRequest()
            request.predicate = NSPredicate(
                format: "household.id == %@",
                householdID as CVarArg
            )
            return Set(try self.validCatalogItems(try context.fetch(request)).filter { !$0.isArchived }.map(\.id))
        }
    }

    func allActiveNeedIDs(householdID: UUID) throws -> Set<UUID> {
        try readOnWriter { context in
            let request = Need.fetchRequest()
            request.predicate = NeedLifecycle.activeNeeds(matching: NSPredicate(
                format: "list.household.id == %@",
                householdID as CVarArg
            ))
            let needs = try context.fetch(request)
            try self.validateOccurrenceIdentities(needs)
            return Set(needs.map(\.id))
        }
    }

    func filteredCatalogItemIDs(
        householdID: UUID,
        filter: CatalogItemFilter,
        includeArchived: Bool = false
    ) throws -> [UUID] {
        let signpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
        os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Catalog projection", signpostID: signpostID)
        defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Catalog projection", signpostID: signpostID) }
        return try readCommitted { context in
            guard let household = try self.household(id: householdID, in: context) else {
                throw NeedServiceError.householdNotFound
            }
            let activeStores = try self.activeStoreIDs(household: household, in: context)
            let request = Item.fetchRequest()
            request.predicate = NSPredicate(
                format: "household.id == %@",
                householdID as CVarArg
            )
            let items = try self.validCatalogItems(try context.fetch(request)).filter {
                $0.household == household &&
                    $0.objectID.persistentStore == household.objectID.persistentStore
            }
            return items.filter { item in
                guard includeArchived || !item.isArchived else { return false }
                let storeIDs = Set(item.stores?.map(\.id) ?? [])
                let value = PurchaseRuleValue(
                    explicitStoreIDs: storeIDs,
                    anyStore: item.anyStore,
                    hasResolvedIdentity: true
                )
                return filter.purchase.matches(value, activeStoreIDs: activeStores) &&
                    CatalogProjection.textMatches(item.name, query: filter.text) &&
                    (filter.categoryIDs.isEmpty || item.category.map { filter.categoryIDs.contains($0.id) } == true)
            }.map(\.id).sorted { $0.uuidString < $1.uuidString }
        }
    }

    func filteredActiveNeedIDs(householdID: UUID, filter: GroceryNeedFilter) throws -> [UUID] {
        try groceryNeedProjection(householdID: householdID, filter: filter).matchingNeedIDs
    }

    func groceryNeedProjection(householdID: UUID, listID: UUID? = nil,
                               filter: GroceryNeedFilter) throws -> GroceryNeedProjection {
        let signpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
        os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Grocery projection", signpostID: signpostID)
        defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Grocery projection", signpostID: signpostID) }
        if filter.carted != nil { try requireLegacyCartMode() }
        return try readCommitted { context in
            let activeStores = try self.activeStoreIDs(householdID: householdID, in: context)
            let request = Need.fetchRequest()
            request.predicate = NeedLifecycle.activeNeeds(matching: NSPredicate(
                format: "list.household.id == %@",
                householdID as CVarArg
            ))
            if let listID {
                request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                    request.predicate!, NSPredicate(format: "list.id == %@", listID as CVarArg)
                ])
            }
            request.relationshipKeyPathsForPrefetching = [
                "list", "list.household", "item", "item.household", "item.stores", "item.category",
                "oneTimeStores", "oneTimeCategory"
            ]
            // An ambiguous occurrence is left out so one duplicate cannot hide the whole list;
            // commands on it still fail closed through `validateOccurrenceIdentities`.
            let activeNeeds = Self.unambiguousOccurrences(
                try self.shopperOutstanding(context.fetch(request), in: context))
            let candidateItemIDs = Set(activeNeeds.compactMap { need -> UUID? in
                guard let item = need.item, item.id != PersistenceModel.unsetID else { return nil }
                return item.id
            })
            let resolvedItems = try self.fetchBatch(
                ids: candidateItemIDs,
                request: Item.fetchRequest(),
                id: \.id,
                in: context,
                identityError: .invalidCatalogIdentity
            )
            var matchingNeedIDs: [UUID] = []
            var storeCountOccurrences: [StorePurchaseCountOccurrence] = []
            for need in activeNeeds {
                let item = need.item
                let isOneTime = need.kind == NeedKind.oneTime.rawValue
                let resolvedItem = item.flatMap { candidate -> Item? in
                    guard candidate.id != PersistenceModel.unsetID,
                          candidate.household == need.list?.household,
                          candidate.objectID.persistentStore == need.objectID.persistentStore,
                          resolvedItems[candidate.id] === candidate else { return nil }
                    return candidate
                }
                let value = PurchaseRuleValue(
                    explicitStoreIDs: item.map { Set($0.stores?.map(\.id) ?? []) }
                        ?? (isOneTime ? Set(need.oneTimeStores?.map(\.id) ?? []) : []),
                    anyStore: item?.anyStore ?? (isOneTime && need.oneTimeAnyStore),
                    hasResolvedIdentity: resolvedItem != nil || (item == nil && isOneTime)
                )
                // Legacy cart flags have no ownership after personal-cart activation.
                if !self.legacyCartFlagIsLive(need) {
                    let stores = item?.stores ?? (isOneTime ? need.oneTimeStores ?? [] : [])
                    let countRule = PurchaseRuleValue(
                        explicitStoreIDs: value.explicitStoreIDs, anyStore: value.anyStore,
                        hasResolvedIdentity: value.hasResolvedIdentity &&
                            PurchaseRuleIdentity.storesAreResolved(stores, household: need.list?.household)
                    )
                    storeCountOccurrences.append(StorePurchaseCountOccurrence(id: need.id, rule: countRule))
                }
                if filter.purchase.matches(value, activeStoreIDs: activeStores) &&
                    CatalogProjection.textMatches(item?.name ?? need.title, query: filter.text) &&
                    (filter.categoryID == nil || (item?.category ?? (isOneTime ? need.oneTimeCategory : nil))?.id == filter.categoryID) &&
                    (filter.carted == nil || need.carted == filter.carted) &&
                    (filter.urgency == nil || need.urgency == filter.urgency) {
                    matchingNeedIDs.append(need.id)
                }
            }
            return GroceryNeedProjection(
                matchingNeedIDs: matchingNeedIDs.sorted { $0.uuidString < $1.uuidString },
                storeCountOccurrences: storeCountOccurrences, activeStoreIDs: activeStores
            )
        }
    }

    func storeEligibility(itemID: UUID) throws -> StoreEligibility {
        try readOnWriter { context in
            guard let item = try self.item(id: itemID, in: context) else {
                throw NeedServiceError.itemNotFound
            }
            guard item.household != nil else { return .needsStore }
            if item.anyStore || (item.stores ?? []).isEmpty { return .anyStore }
            let active = try self.validActiveStores(
                Array(item.stores ?? [])
            ).filter {
                !$0.isArchived && $0.household != nil && $0.household == item.household &&
                    $0.objectID.persistentStore == item.objectID.persistentStore
            }.sorted(by: Self.storeDisplayOrder)
            return active.isEmpty ? .needsStore : .activeStores(active.map(\.id))
        }
    }

    static func storeDisplayOrder(_ lhs: Store, _ rhs: Store) -> Bool {
        ordered(lhsOrder: lhs.displayOrder, lhsID: lhs.id, rhsOrder: rhs.displayOrder, rhsID: rhs.id)
    }

    static func categoryDisplayOrder(_ lhs: Category, _ rhs: Category) -> Bool {
        ordered(lhsOrder: lhs.displayOrder, lhsID: lhs.id, rhsOrder: rhs.displayOrder, rhsID: rhs.id)
    }

    private static func ordered(lhsOrder: Int64, lhsID: UUID, rhsOrder: Int64, rhsID: UUID) -> Bool {
        lhsOrder == rhsOrder ? lhsID.uuidString < rhsID.uuidString : lhsOrder < rhsOrder
    }

    func setCarted(_ carted: Bool, needID: UUID) throws {
        try requireLegacyCartMode()
        try editNeed(id: needID) { self.setCartedState(carted, for: $0) }
    }

    func setNeedCarted(needID: UUID, householdID: UUID, listID: UUID, carted: Bool) throws {
        try requireLegacyCartMode()
        try write { context in
            let resolved = try self.validatedActiveNeed(
                needID: needID, householdID: householdID, listID: listID, in: context)
            try self.recordEdit(of: resolved.need)
            self.setCartedState(carted, for: resolved.need)
        }
    }

    func captureCarted(
        householdID: UUID,
        listID: UUID,
        // A pre-confirmation allowlist captured by the caller (for example, visible or selected rows).
        restrictedToNeedIDs: Set<UUID>? = nil
    ) throws -> ClearCartedToken {
        try prepareClearCarted(
            householdID: householdID, listID: listID, filter: GroceryNeedFilter(carted: true),
            restrictedToNeedIDs: restrictedToNeedIDs
        ).token
    }

    func prepareCheckout(householdID: UUID, listID: UUID) throws -> ClearCartedPreview {
        try prepareClearCarted(
            householdID: householdID,
            listID: listID,
            filter: GroceryNeedFilter(carted: true)
        )
    }

    func prepareClearCarted(
        householdID: UUID,
        listID: UUID,
        filter: GroceryNeedFilter,
        restrictedToNeedIDs: Set<UUID>? = nil
    ) throws -> ClearCartedPreview {
        try requireLegacyCartMode()
        return try readOnWriter { context in
            guard let household = try self.household(id: householdID, in: context),
                let list = try self.list(id: listID, in: context)
            else { throw NeedServiceError.scopeChanged }
            try self.validate(list: list, belongsTo: household)
            let activeStores = try self.activeStoreIDs(household: household, in: context)
            let request = Need.fetchRequest()
            request.predicate = NeedLifecycle.activeNeeds(
                matching: NSPredicate(format: "list == %@ AND carted == YES", list))
            let candidates = try context.fetch(request)
            try self.validateOccurrenceIdentities(candidates)
            let captured = try candidates.filter { need in
                guard restrictedToNeedIDs?.contains(need.id) ?? true else { return false }
                guard let canonicalNeed = try self.need(id: need.id, in: context), canonicalNeed === need
                else {
                    throw NeedServiceError.invalidOccurrenceIdentity
                }
                let item = need.item
                if let item {
                    guard let canonicalItem = try self.item(id: item.id, in: context), canonicalItem === item
                    else {
                        throw NeedServiceError.invalidCatalogIdentity
                    }
                    try self.validate(item: item, belongsTo: household)
                }
                let oneTime = need.kind == NeedKind.oneTime.rawValue
                let relatedStores = item?.stores ?? (oneTime ? need.oneTimeStores ?? [] : [])
                for store in relatedStores {
                    guard let canonicalStore = try self.store(id: store.id, in: context),
                        canonicalStore === store,
                        store.household == household,
                        store.objectID.persistentStore == household.objectID.persistentStore
                    else {
                        throw NeedServiceError.invalidStoreIdentity
                    }
                }
                let relatedCategory = item?.category ?? (oneTime ? need.oneTimeCategory : nil)
                if let category = relatedCategory {
                    guard let canonicalCategory = try self.category(id: category.id, in: context),
                        canonicalCategory === category,
                        category.household == household,
                        category.objectID.persistentStore == household.objectID.persistentStore
                    else {
                        throw NeedServiceError.categoryNotFound
                    }
                }
                if let person = need.person {
                    guard person.id != PersistenceModel.unsetID,
                          let canonicalPerson = try self.person(id: person.id, in: context),
                          canonicalPerson === person,
                          self.belongs(person, to: household) else {
                        throw NeedServiceError.invalidPersonIdentity
                    }
                }
                let value = PurchaseRuleValue(
                    explicitStoreIDs: item.map { Set($0.stores?.map(\.id) ?? []) }
                        ?? (oneTime ? Set(need.oneTimeStores?.map(\.id) ?? []) : []),
                    anyStore: item?.anyStore ?? (oneTime && need.oneTimeAnyStore),
                    hasResolvedIdentity: item != nil || oneTime)
                return filter.purchase.matches(value, activeStoreIDs: activeStores)
                    && CatalogProjection.textMatches(item?.name ?? need.title, query: filter.text)
                    && (filter.categoryID == nil
                        || (item?.category ?? (oneTime ? need.oneTimeCategory : nil))?.id == filter.categoryID)
                    && (filter.urgency == nil || need.urgency == filter.urgency)
            }
            var snapshot: [UUID: Int64] = [:]
            for need in captured {
                guard need.id != PersistenceModel.unsetID, snapshot[need.id] == nil else {
                    throw NeedServiceError.invalidOccurrenceIdentity
                }
                snapshot[need.id] = need.revision
            }
            let token = ClearCartedToken(
                id: UUID(), householdID: householdID, listID: listID, revisionsByNeedID: snapshot)
            let rows = CategoryGrouping.orderedNeeds(
                captured,
                categories: Array(household.categories ?? []),
                household: household
            ).map {
                ClearCartedPreviewRow(
                    needID: $0.id, revision: $0.revision, title: $0.item?.name ?? $0.title,
                    quantity: $0.quantity, oneTime: $0.kind == NeedKind.oneTime.rawValue)
            }
            return ClearCartedPreview(token: token, rows: rows)
        }
    }

    @discardableResult
    func clearCarted(using token: ClearCartedToken) throws -> Int {
        try requireLegacyCartMode()
        return try write { context in
            guard let household = try self.household(id: token.householdID, in: context),
                  let list = try self.list(id: token.listID, in: context),
                  list.household == household else {
                throw NeedServiceError.scopeChanged
            }
            if let existing = try self.clearOperation(id: token.id, in: context) {
                guard existing.household == household, existing.list == list else {
                    throw NeedServiceError.scopeChanged
                }
                guard let snapshot = existing.snapshot else {
                    throw NeedServiceError.incompleteRecoveryData
                }
                let existingToken = try self.decoder.decode(ClearCartedToken.self, from: snapshot)
                // The stored token holds only what the first confirmation cleared.
                guard existingToken.isNarrowing(of: token) else { throw NeedServiceError.scopeChanged }
                // A retry after a committed clear reports that clear, not a fresh one (SHOPPING-424).
                return existingToken.revisionsByNeedID.count
            }

            var cleared: [UUID: Int64] = [:]
            for (needID, capturedRevision) in token.revisionsByNeedID {
                guard let need = try self.need(id: needID, in: context),
                      need.list == list,
                      need.carted,
                      let lifecycle = try? need.lifecycle.cleared(by: token.id, expectedRevision: capturedRevision) else {
                    continue
                }
                need.lifecycle = lifecycle
                cleared[needID] = capturedRevision
            }
            // A clear that cleared nothing has nothing to restore, so it leaves no operation.
            guard !cleared.isEmpty else { return 0 }
            let operation: ClearOperation = self.insert("ClearOperation", in: context)
            operation.id = token.id
            operation.createdAt = Date()
            operation.snapshot = try self.encoder.encode(ClearCartedToken(id: token.id,
                householdID: token.householdID, listID: token.listID, revisionsByNeedID: cleared))
            self.route(operation, with: household, in: context)
            operation.household = household
            operation.list = list
            return cleared.count
        }
    }

    @discardableResult
    func undoClear(
        operationID: UUID,
        expectedHouseholdID: UUID? = nil,
        expectedListID: UUID? = nil
    ) throws -> Int {
        try write { context in
            guard let operation = try self.clearOperation(id: operationID, in: context) else { return 0 }
            if expectedHouseholdID != nil || expectedListID != nil {
                guard let expectedHouseholdID, let expectedListID,
                      let expectedHousehold = try self.household(id: expectedHouseholdID, in: context),
                      let expectedList = try self.list(id: expectedListID, in: context),
                      expectedList.household == expectedHousehold,
                      operation.household == expectedHousehold,
                      operation.list == expectedList else {
                    throw NeedServiceError.scopeChanged
                }
            }
            guard let snapshot = operation.snapshot else { throw NeedServiceError.incompleteRecoveryData }
            let token = try self.decoder.decode(ClearCartedToken.self, from: snapshot)
            guard token.id == operationID,
                  operation.household?.id == token.householdID,
                  operation.list?.id == token.listID else {
                throw NeedServiceError.scopeChanged
            }

            // A need that counts as fulfilled, such as one a newer occurrence replaced, stays off
            // the list, so restoring it would report a grocery nobody can see (SHOPPING-470).
            let captured = try token.revisionsByNeedID.keys.compactMap { try self.need(id: $0, in: context) }
            let outstandingIDs = Set(try self.outstanding(captured, in: context).map(\.id))
            var count = 0
            for (needID, capturedRevision) in token.revisionsByNeedID {
                guard let need = try self.need(id: needID, in: context),
                      outstandingIDs.contains(need.id),
                      let restored = try? need.lifecycle.restored(from: operationID, capturedRevision: capturedRevision),
                      need.list?.id == token.listID,
                      need.list?.household?.id == token.householdID else {
                    continue
                }
                if let itemID = need.item?.id,
                   try self.hasActiveRememberedNeed(itemID: itemID, listID: token.listID, excluding: need.id, in: context) {
                    continue
                }
                need.lifecycle = restored
                count += 1
            }
            return count
        }
    }

    private func clearOperation(id: UUID, in context: NSManagedObjectContext) throws -> ClearOperation? {
        try fetch(
            id: id,
            request: ClearOperation.fetchRequest(),
            in: context,
            identityError: .invalidClearOperationIdentity
        )
    }

    private func hasActiveRememberedNeed(
        itemID: UUID,
        listID: UUID,
        excluding needID: UUID,
        in context: NSManagedObjectContext
    ) throws -> Bool {
        let request = Need.fetchRequest()
        request.predicate = NeedLifecycle.activeNeeds(matching: NSPredicate(
            format: "item.id == %@ AND list.id == %@ AND id != %@",
            itemID as CVarArg,
            listID as CVarArg,
            needID as CVarArg
        ))
        return try !self.outstanding(context.fetch(request), in: context).isEmpty
    }

    /// The needs whose occurrence ID is set and not shared with another need in `needs`.
    private static func unambiguousOccurrences(_ needs: [Need]) -> [Need] {
        let counts = Dictionary(needs.map { ($0.id, 1) }, uniquingKeysWith: +)
        return needs.filter { $0.id != PersistenceModel.unsetID && counts[$0.id] == 1 }
    }

    func readOnWriter<T>(_ body: @escaping (NSManagedObjectContext) throws -> T) throws -> T {
        var result: Result<T, Error>!
        persistence.writer.performAndWait {
            self.persistence.writer.reset()
            result = Result { try body(self.persistence.writer) }
        }
        return try result.get()
    }

    /// Screen projections read committed rows on their own context. They must not queue
    /// behind launch sync, history merges or commands that hold the writer.
    func readCommitted<T>(_ body: @escaping (NSManagedObjectContext) throws -> T) throws -> T {
        let context = persistence.container.newBackgroundContext()
        var result: Result<T, Error>!
        context.performAndWait { result = Result { try body(context) } }
        return try result.get()
    }

    func write<T>(_ body: @escaping (NSManagedObjectContext) throws -> T) throws -> T {
        let commandSignpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
        os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Persistence command", signpostID: commandSignpostID)
        defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Persistence command", signpostID: commandSignpostID) }
        var result: Result<T, Error>!
        persistence.writer.performAndWait {
            result = Result { try self.performWrite(body) }
        }
        return try result.get()
    }

    func write<T>(_ body: @escaping (NSManagedObjectContext) throws -> T) async throws -> T {
        let commandSignpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
        os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Persistence command", signpostID: commandSignpostID)
        defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Persistence command", signpostID: commandSignpostID) }
        return try await persistence.writer.perform { try self.performWrite(body) }
    }

    private func performWrite<T>(_ body: (NSManagedObjectContext) throws -> T) throws -> T {
        try commandAuthority?.validate()
        let accountSession = try persistence.personalCartSessionProvider?.currentSession()
        guard accountSession?.accountBinding == persistence.personalCartInitialBinding else {
            throw PersonalCartError.accountChanged
        }
        persistence.writer.reset()
        do {
            let value = try body(persistence.writer)
            if persistence.writer.hasChanges {
                let saveSignpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
                os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Core Data save", signpostID: saveSignpostID)
                defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Core Data save", signpostID: saveSignpostID) }
                guard try persistence.personalCartSessionProvider?.currentSession() == accountSession else {
                    throw PersonalCartError.accountChanged
                }
                try persistence.prepareForSave(persistence.writer)
                try commandAuthority?.validate()
                try persistence.writer.save()
                if persistence.shareAssociationJournal != nil {
                    NotificationCenter.default.post(
                        name: PersistenceController.pendingShareAssociation,
                        object: persistence
                    )
                }
            }
            return value
        } catch {
            persistence.writer.rollback()
            throw error
        }
    }
}
