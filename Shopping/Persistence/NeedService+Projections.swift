import CoreData
import os

enum StoreEligibility: Equatable {
    case anyStore
    case activeStores([UUID])
    case needsStore
}

// Screen and Siri reads.
extension NeedService {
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

    /// The needs whose occurrence ID is set and not shared with another need in `needs`.
    private static func unambiguousOccurrences(_ needs: [Need]) -> [Need] {
        let counts = Dictionary(needs.map { ($0.id, 1) }, uniquingKeysWith: +)
        return needs.filter { $0.id != PersistenceModel.unsetID && counts[$0.id] == 1 }
    }
}
