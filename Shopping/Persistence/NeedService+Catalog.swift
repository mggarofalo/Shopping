import CoreData
import os

enum CatalogRemovalAction: Equatable, Sendable {
    case delete
    case archive
    case keepArchived
}

struct CatalogItemValues: Equatable, Sendable {
    var name: String
    var notes: String
    var categoryID: UUID?
    var anyStore: Bool
    var storeIDs: Set<UUID>
}

struct CatalogRemovalPreview: Equatable, Sendable {
    let action: CatalogRemovalAction
    let values: CatalogItemValues
    let isArchived: Bool
    let revision: Int64
}

enum CatalogAddDisposition: String, Codable, Equatable, Sendable {
    case add
    case focusExisting
    case needAgain
    case archived
    case ineligible
    /// The item can be bought at the selected store but falls outside the caller's
    /// other captured filters (`CatalogAddScopeConstraint`).
    case outsideFilters
}

struct CatalogAddScopeConstraint: Equatable, Sendable {
    let purchaseFilter: PurchaseFilter
    let categoryID: UUID?
    let urgentOnly: Bool
    let newNeedUrgency: NeedUrgency
}

enum CatalogListMembership: Equatable, Sendable {
    case absent
    case present(needID: UUID, revision: Int64)
    case ambiguous
}

struct CatalogAddEntry: Codable, Equatable, Sendable {
    let itemID: UUID
    let itemRevision: Int64
    let needID: UUID?
    let needRevision: Int64?
    let disposition: CatalogAddDisposition
}

struct CatalogAddToken: Codable, Equatable, Sendable {
    let id: UUID
    let householdID: UUID
    let listID: UUID
    let selectedStoreID: UUID?
    let entries: [CatalogAddEntry]
}

struct CatalogAddPreview: Equatable, Sendable {
    let token: CatalogAddToken
    let addCount: Int
    let existingCount: Int
    let needAgainCount: Int
    let archivedCount: Int
    let ineligibleCount: Int
}

struct CatalogAddResult: Equatable, Sendable {
    let addedNeedIDs: [UUID]
    let existingNeedIDs: [UUID]
    let renewedNeedIDs: [UUID]
    let archivedCount: Int
    let ineligibleCount: Int
    let changedCount: Int
    let missingCount: Int
}

enum CatalogSuggestionSelectionResult: Equatable, Sendable {
    case added(UUID)
    case focusExisting(UUID)
    case renewed(UUID)
}

// Catalog items, adding them to the list, and catalog suggestions.
extension NeedService {
    /// A conflicted item must not prevent the rest of Catalog from displaying its actions.
    func catalogListMembership(
        itemIDs: Set<UUID>, householdID: UUID, listID: UUID
    ) throws -> [UUID: CatalogListMembership] {
        try readCommitted { context in
            _ = try self.validatedCommandHousehold(householdID: householdID, listID: listID, in: context)
            let groups = try self.activeRememberedNeeds(itemIDs: itemIDs, listID: listID, in: context)
            return Dictionary(uniqueKeysWithValues: itemIDs.map { itemID in
                let needs = groups[itemID] ?? []
                let membership: CatalogListMembership
                if needs.count > 1 { membership = .ambiguous }
                else if let need = needs.first { membership = .present(needID: need.id, revision: need.revision) }
                else { membership = .absent }
                return (itemID, membership)
            })
        }
    }

    func captureCatalogAdd(
        itemIDs: Set<UUID>,
        householdID: UUID,
        listID: UUID,
        selectedStoreID: UUID?,
        scopeConstraint: CatalogAddScopeConstraint? = nil
    ) throws -> CatalogAddPreview {
        let signpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
        os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Catalog add preview", signpostID: signpostID)
        defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Catalog add preview", signpostID: signpostID) }
        return try readOnWriter { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let selectedStore = try self.validatedCatalogAddStore(
                id: selectedStoreID, household: household, in: context
            )
            let itemRequest = Item.fetchRequest()
            itemRequest.relationshipKeyPathsForPrefetching = ["stores"]
            let itemsByID = try self.fetchBatch(
                ids: itemIDs, request: itemRequest, id: \.id, in: context,
                identityError: .invalidCatalogIdentity
            )
            let fulfilled = self.commandFulfilledNeeds(in: context)
            let needsByItemID = try self.activeRememberedNeeds(
                itemIDs: itemIDs, listID: listID, in: context, fulfilled: fulfilled
            )
            let activeStoreIDs = try self.activeStoreIDs(household: household, in: context)
            var entries: [CatalogAddEntry] = []
            var addCount = 0
            var existingCount = 0
            var needAgainCount = 0
            var archivedCount = 0
            var ineligibleCount = 0
            for itemID in itemIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
                guard let item = itemsByID[itemID] else { continue }
                do { try self.validate(item: item, belongsTo: household) } catch { continue }
                let needs = needsByItemID[itemID] ?? []
                guard needs.count < 2 else {
                    throw NeedServiceError.activeRememberedNeedDuplicates(
                        try self.duplicateGroup(itemID: itemID, needs: needs)
                    )
                }
                let need = needs.first
                let disposition: CatalogAddDisposition
                if item.isArchived {
                    disposition = .archived
                    archivedCount += 1
                } else if !self.catalogItem(item, isEligibleFor: selectedStore) {
                    disposition = .ineligible
                    ineligibleCount += 1
                } else if let scopeConstraint,
                          !self.catalogItem(
                            item,
                            need: need,
                            matches: scopeConstraint,
                            activeStoreIDs: activeStoreIDs
                          ) {
                    disposition = .outsideFilters
                    ineligibleCount += 1
                } else if let need, try self.isHiddenByOwnHeldCheckout(need, fulfilled: fulfilled) {
                    disposition = .add
                    addCount += 1
                } else if let need, self.legacyCartFlagIsLive(need) {
                    disposition = .needAgain
                    needAgainCount += 1
                } else if need != nil {
                    disposition = .focusExisting
                    existingCount += 1
                } else {
                    disposition = .add
                    addCount += 1
                }
                entries.append(CatalogAddEntry(
                    itemID: itemID, itemRevision: item.revision,
                    needID: need?.id, needRevision: need?.revision,
                    disposition: disposition
                ))
            }
            return CatalogAddPreview(
                token: CatalogAddToken(
                    id: UUID(), householdID: householdID, listID: listID,
                    selectedStoreID: selectedStoreID, entries: entries
                ),
                addCount: addCount, existingCount: existingCount,
                needAgainCount: needAgainCount, archivedCount: archivedCount,
                ineligibleCount: ineligibleCount
            )
        }
    }

    func applyCatalogAdd(
        _ token: CatalogAddToken,
        renewCarted: Bool,
        scopeConstraint: CatalogAddScopeConstraint? = nil,
        personID: UUID? = nil
    ) throws -> CatalogAddResult {
        let signpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
        os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Catalog add apply", signpostID: signpostID)
        defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Catalog add apply", signpostID: signpostID) }
        return try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: token.householdID, listID: token.listID, in: context
            )
            let list = try self.list(id: token.listID, in: context)
            guard let list, list.household == household else { throw NeedServiceError.scopeChanged }
            let selectedPerson = try self.validatedPerson(
                id: personID, household: household, in: context
            )
            let selectedStore = try self.validatedCatalogAddStore(
                id: token.selectedStoreID, household: household, in: context
            )
            let entryIDs = token.entries.map(\.itemID)
            guard Set(entryIDs).count == entryIDs.count else { throw NeedServiceError.scopeChanged }
            let itemIDs = Set(entryIDs)
            let itemRequest = Item.fetchRequest()
            itemRequest.relationshipKeyPathsForPrefetching = ["stores"]
            let itemsByID = try self.fetchBatch(
                ids: itemIDs, request: itemRequest, id: \.id, in: context,
                identityError: .invalidCatalogIdentity
            )
            let fulfilled = self.commandFulfilledNeeds(in: context)
            let needsByItemID = try self.activeRememberedNeeds(
                itemIDs: itemIDs, listID: token.listID, in: context, fulfilled: fulfilled
            )
            let activeStoreIDs = try self.activeStoreIDs(household: household, in: context)
            var added: [UUID] = []
            var existing: [UUID] = []
            var renewed: [UUID] = []
            var archived = 0
            var ineligible = 0
            var changed = 0
            var missing = 0
            for entry in token.entries {
                guard let item = itemsByID[entry.itemID] else { missing += 1; continue }
                do { try self.validate(item: item, belongsTo: household) } catch {
                    changed += 1; continue
                }
                let needs = needsByItemID[entry.itemID] ?? []
                guard needs.count < 2 else { changed += 1; continue }
                let need = needs.first
                guard item.revision == entry.itemRevision,
                      need?.id == entry.needID,
                      need?.revision == entry.needRevision else {
                    changed += 1; continue
                }
                if item.isArchived { archived += 1; continue }
                guard self.catalogItem(item, isEligibleFor: selectedStore) else {
                    ineligible += 1; continue
                }
                if let scopeConstraint,
                   !self.catalogItem(
                    item,
                    need: need,
                    matches: scopeConstraint,
                    activeStoreIDs: activeStoreIDs
                   ) {
                    ineligible += 1; continue
                }
                switch entry.disposition {
                case .add:
                    if let need {
                        guard try self.isHiddenByOwnHeldCheckout(need, fulfilled: fulfilled) else { changed += 1; continue }
                        try self.renewHiddenNeed(need, urgency: scopeConstraint?.newNeedUrgency ?? .normal,
                                                 person: selectedPerson)
                        added.append(need.id)
                        continue
                    }
                    let created = self.makeNeed(title: item.name, kind: .remembered, list: list, context: context)
                    created.item = item
                    created.urgency = (scopeConstraint?.newNeedUrgency ?? .normal).rawValue
                    created.person = selectedPerson
                    added.append(created.id)
                case .focusExisting:
                    guard let need, !self.legacyCartFlagIsLive(need) else { changed += 1; continue }
                    existing.append(need.id)
                case .needAgain:
                    guard let need, self.legacyCartFlagIsLive(need) else { changed += 1; continue }
                    if renewCarted {
                        try self.recordEdit(of: need)
                        self.renewLegacyCartFlag(for: need)
                        need.urgency = NeedUrgency.normal.rawValue
                        need.person = selectedPerson
                        renewed.append(need.id)
                    } else {
                        existing.append(need.id)
                    }
                case .archived:
                    archived += 1
                case .ineligible, .outsideFilters:
                    ineligible += 1
                }
            }
            return CatalogAddResult(
                addedNeedIDs: added, existingNeedIDs: existing, renewedNeedIDs: renewed,
                archivedCount: archived, ineligibleCount: ineligible,
                changedCount: changed, missingCount: missing
            )
        }
    }

    @discardableResult
    func createItem(
        name: String,
        notes: String = "",
        categoryID: UUID? = nil,
        storeIDs: Set<UUID> = [],
        householdID: UUID,
        anyStore: Bool = true
    ) throws -> UUID {
        let name = try validatedName(name)
        return try write { context in
            guard let household = try self.household(id: householdID, in: context) else {
                throw NeedServiceError.householdNotFound
            }
            let stores = try self.validatedStores(
                ids: storeIDs,
                household: household,
                requiringActiveStoreUnless: anyStore,
                in: context
            )
            let category = try self.validatedCategory(id: categoryID, household: household, in: context)
            let item: Item = self.insert("Item", in: context)
            item.id = UUID()
            item.name = name
            item.notes = self.trimmedNotes(notes)
            item.anyStore = anyStore
            item.isArchived = false
            self.route(item, with: household, in: context)
            item.household = household
            item.category = category
            item.stores = stores
            return item.id
        }
    }

    @discardableResult
    func createCatalogItem(
        values: CatalogItemValues,
        householdID: UUID,
        listID: UUID? = nil,
        allowingNameCollision: Bool = false
    ) throws -> UUID {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            let validated = try self.validatedCatalogValues(values, household: household, in: context)
            let collisions = try self.catalogNameCollisions(
                name: validated.name,
                household: household,
                excluding: nil,
                in: context
            )
            if !allowingNameCollision {
                guard collisions.isEmpty else { throw NeedServiceError.catalogNameCollision(collisions) }
            }
            let item = self.insertCatalogItem(validated, household: household, in: context)
            return item.id
        }
    }


    func saveCatalogItem(
        itemID: UUID,
        householdID: UUID,
        listID: UUID? = nil,
        values: CatalogItemValues,
        allowingNameCollision: Bool = false
    ) throws {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            guard let item = try self.item(id: itemID, in: context) else {
                throw NeedServiceError.itemNotFound
            }
            try self.validate(item: item, belongsTo: household)
            let validated = try self.validatedCatalogValues(
                values, household: household,
                allowingArchivedCategoryID: item.category?.id,
                keepingStoreIDs: Self.keptStoreIDs(anyStore: item.anyStore, storeIDs: item.stores?.map(\.id)),
                in: context
            )
            let normalizedNameChanged = CatalogProjection.normalizedName(item.name) !=
                CatalogProjection.normalizedName(validated.name)
            if normalizedNameChanged {
                let collisions = try self.catalogNameCollisions(
                    name: validated.name,
                    household: household,
                    excluding: item.id,
                    in: context
                )
                if !allowingNameCollision && !collisions.isEmpty {
                    throw NeedServiceError.catalogNameCollision(collisions)
                }
            }
            item.name = validated.name
            item.notes = validated.notes
            item.category = validated.category
            item.anyStore = validated.anyStore
            item.stores = validated.stores
            try self.advanceRevision(of: item)
        }
    }

    @discardableResult
    func setCatalogItemArchived(
        itemID: UUID,
        householdID: UUID,
        listID: UUID? = nil,
        archived: Bool
    ) throws -> ManagementOutcome {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            guard let item = try self.item(id: itemID, in: context) else {
                throw NeedServiceError.itemNotFound
            }
            try self.validate(item: item, belongsTo: household)
            return try self.setArchived(archived, item: item)
        }
    }

    func catalogItemRemovalPreview(
        itemID: UUID,
        householdID: UUID,
        listID: UUID
    ) throws -> CatalogRemovalPreview {
        try readOnWriter { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            guard let item = try self.item(id: itemID, in: context) else {
                throw NeedServiceError.itemNotFound
            }
            try self.validate(item: item, belongsTo: household)
            let hasReferences = self.catalogItemHasReferences(item)
            let action: CatalogRemovalAction = hasReferences
                ? (item.isArchived ? .keepArchived : .archive)
                : .delete
            return CatalogRemovalPreview(
                action: action,
                values: self.catalogValues(for: item),
                isArchived: item.isArchived,
                revision: item.revision
            )
        }
    }

    @discardableResult
    func removeCatalogItem(
        itemID: UUID,
        householdID: UUID,
        listID: UUID,
        preview: CatalogRemovalPreview
    ) throws -> CatalogRemovalAction {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            guard let item = try self.item(id: itemID, in: context) else {
                throw NeedServiceError.itemNotFound
            }
            try self.validate(item: item, belongsTo: household)
            guard self.catalogValues(for: item) == preview.values,
                  item.isArchived == preview.isArchived,
                  item.revision == preview.revision else {
                throw NeedServiceError.scopeChanged
            }
            switch try self.remove(item, reviewedAsArchive: preview.action != .delete, in: context) {
            case .deleted: return .delete
            case .unchanged: return .keepArchived
            case .archived, .archivedInsteadOfDeletion, .restored: return .archive
            }
        }
    }

    func catalogSuggestionNames(householdID: UUID) throws -> [String] {
        try readOnWriter { context in
            guard try self.household(id: householdID, in: context) != nil else {
                throw NeedServiceError.householdNotFound
            }
            let request = Item.fetchRequest()
            request.predicate = NSPredicate(format: "household.id == %@", householdID as CVarArg)
            let items = try self.validCatalogItems(try context.fetch(request))
            return CatalogProjection.suggestionNames(
                from: items.map { ($0.name, $0.isArchived) }
            )
        }
    }

    func applyCatalogSuggestion(
        itemID: UUID,
        itemRevision: Int64,
        expectedNeedID: UUID?,
        expectedNeedRevision: Int64?,
        listID: UUID,
        householdID: UUID,
        purchaseFilter: PurchaseFilter,
        categoryID: UUID?,
        expectedCategoryRevision: Int64? = nil,
        textFilter: String,
        urgentOnly: Bool,
        renewCarted: Bool,
        personID: UUID? = nil,
        applyPersonToFocusedNeed: Bool = false,
        newNeedUrgency: NeedUrgency = .normal
    ) throws -> CatalogSuggestionSelectionResult {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            guard let list = try self.list(id: listID, in: context), list.household == household else {
                throw NeedServiceError.scopeChanged
            }
            let selectedPerson = try self.validatedPerson(
                id: personID, household: household, in: context
            )
            let selectedStore = try self.validatedCatalogAddStore(
                id: purchaseFilter.selectedStoreID, household: household, in: context
            )
            let category = try self.validatedCategory(
                id: categoryID, household: household, in: context
            )
            if let expectedCategoryRevision,
               category?.revision != expectedCategoryRevision {
                throw NeedServiceError.scopeChanged
            }
            guard let item = try self.item(id: itemID, in: context) else {
                throw NeedServiceError.itemNotFound
            }
            try self.validate(item: item, belongsTo: household)
            guard item.id != Self.unsetImportedID,
                  item.revision == itemRevision else { throw NeedServiceError.scopeChanged }
            guard !item.isArchived else { throw NeedServiceError.itemArchived }
            let activeStoreIDs = try self.activeStoreIDs(household: household, in: context)
            guard self.catalogItem(item, isEligibleFor: selectedStore),
                  purchaseFilter.matches(item.purchaseRule, activeStoreIDs: activeStoreIDs),
                  CatalogProjection.textMatches(item.name, query: textFilter),
                  categoryID == nil || item.category?.id == categoryID else {
                throw NeedServiceError.scopeChanged
            }

            let fulfilled = self.commandFulfilledNeeds(in: context)
            let active = try self.activeRememberedNeeds(itemID: itemID, listID: listID, in: context,
                                                        fulfilled: fulfilled)
            guard active.count < 2 else {
                throw NeedServiceError.activeRememberedNeedDuplicates(
                    try self.duplicateGroup(itemID: itemID, needs: active)
                )
            }
            if let hidden = active.first, try self.isHiddenByOwnHeldCheckout(hidden, fulfilled: fulfilled) {
                // The shopper never saw this grocery, so no displayed need can name it.
                guard expectedNeedID == nil, expectedNeedRevision == nil else {
                    throw NeedServiceError.scopeChanged
                }
                try self.renewHiddenNeed(hidden, urgency: newNeedUrgency, person: selectedPerson)
                return .added(hidden.id)
            }
            if urgentOnly,
               active.first?.urgency != NeedUrgency.urgent.rawValue {
                throw NeedServiceError.scopeChanged
            }
            if let need = active.first {
                let displayedNeedIsCurrent = need.id == expectedNeedID &&
                    need.revision == expectedNeedRevision
                guard renewCarted, displayedNeedIsCurrent, self.legacyCartFlagIsLive(need) else {
                    if applyPersonToFocusedNeed, displayedNeedIsCurrent {
                        try self.recordEdit(of: need)
                        need.person = selectedPerson
                    }
                    return .focusExisting(need.id)
                }
                try self.recordEdit(of: need)
                self.renewLegacyCartFlag(for: need)
                need.urgency = NeedUrgency.normal.rawValue
                need.person = selectedPerson
                return .renewed(need.id)
            }

            guard expectedNeedID == nil, expectedNeedRevision == nil else {
                throw NeedServiceError.scopeChanged
            }
            let need = self.makeNeed(title: item.name, kind: .remembered, list: list, context: context)
            need.item = item
            need.urgency = newNeedUrgency.rawValue
            need.person = selectedPerson
            return .added(need.id)
        }
    }

    private func validatedCatalogAddStore(
        id: UUID?,
        household: Household,
        in context: NSManagedObjectContext
    ) throws -> Store? {
        guard let id else { return nil }
        guard let store = try store(id: id, in: context),
              belongs(store, to: household), !store.isArchived else {
            throw NeedServiceError.scopeChanged
        }
        return store
    }

    private func catalogValues(for item: Item) -> CatalogItemValues {
        CatalogItemValues(
            name: item.name,
            notes: item.notes,
            categoryID: item.category?.id,
            anyStore: item.anyStore,
            storeIDs: Set(item.stores?.map(\.id) ?? [])
        )
    }

    /// A grocery the household still counts outstanding while the shopper's own held
    /// checkout already hides it from their list (SHOPPING-356).
    private func isHiddenByOwnHeldCheckout(_ need: Need, fulfilled: CommandFulfilledNeeds) throws -> Bool {
        guard persistence.personalCartsEnabled else { return false }
        return try outstanding([need], rule: .shopper, fulfilled: fulfilled).isEmpty
    }

    /// A re-add of a hidden grocery renews it, as `addRememberedNeed` does: the edit is
    /// new demand evidence, so it returns to the shopper's list and the held checkout's
    /// later receipt no longer fulfils it. One grocery, never two.
    private func renewHiddenNeed(_ need: Need, urgency: NeedUrgency, person: Person?) throws {
        try recordEdit(of: need)
        renewLegacyCartFlag(for: need)
        need.urgency = urgency.rawValue
        need.person = person
    }
}
