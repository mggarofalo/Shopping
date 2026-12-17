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

enum StoreEligibility: Equatable {
    case anyStore
    case activeStores([UUID])
    case needsStore
}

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

struct RememberedNeedValues: Equatable, Sendable {
    var quantity: Int64? = nil
    var purchaseNotes: String = ""
    var urgency: NeedUrgency = .normal
}

struct CreatedRememberedGrocery: Equatable, Sendable {
    let itemID: UUID
    let needID: UUID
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
            let needsByItemID = try self.activeRememberedNeeds(
                itemIDs: itemIDs, listID: listID, in: context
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
                } else if let need, try self.isHiddenByOwnHeldCheckout(need, in: context) {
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
            let needsByItemID = try self.activeRememberedNeeds(
                itemIDs: itemIDs, listID: token.listID, in: context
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
                        guard try self.isHiddenByOwnHeldCheckout(need, in: context) else { changed += 1; continue }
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
            let storeIDs = Set(item.stores?.map(\.id) ?? [])
            let activeStoreIDs = try self.activeStoreIDs(household: household, in: context)
            let purchaseRules = PurchaseRuleValue(
                explicitStoreIDs: storeIDs,
                anyStore: item.anyStore,
                hasResolvedIdentity: true
            )
            guard self.catalogItem(item, isEligibleFor: selectedStore),
                  purchaseFilter.matches(purchaseRules, activeStoreIDs: activeStoreIDs),
                  CatalogProjection.textMatches(item.name, query: textFilter),
                  categoryID == nil || item.category?.id == categoryID else {
                throw NeedServiceError.scopeChanged
            }

            let active = try self.activeRememberedNeeds(itemID: itemID, listID: listID, in: context)
            guard active.count < 2 else {
                throw NeedServiceError.activeRememberedNeedDuplicates(
                    try self.duplicateGroup(itemID: itemID, needs: active)
                )
            }
            if let hidden = active.first, try self.isHiddenByOwnHeldCheckout(hidden, in: context) {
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

    func setCarted(_ carted: Bool, needID: UUID) throws {
        try requireLegacyCartMode()
        try editNeed(id: needID) { self.setCartedState(carted, for: $0) }
    }

    func setQuantity(_ quantity: Int64?, needID: UUID) throws {
        if let quantity, !(1...99).contains(quantity) {
            throw NeedServiceError.invalidQuantity
        }
        try editNeed(id: needID) { $0.quantity = quantity }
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

    /// A grocery the household still counts outstanding while the shopper's own held
    /// checkout already hides it from their list (SHOPPING-356).
    private func isHiddenByOwnHeldCheckout(_ need: Need, in context: NSManagedObjectContext) throws -> Bool {
        guard persistence.personalCartsEnabled else { return false }
        return try shopperOutstanding([need], in: context).isEmpty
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
