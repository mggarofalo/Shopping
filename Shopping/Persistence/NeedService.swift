import CoreData
import os

struct CategoryMergeToken: Codable, Equatable {
    let id: UUID
    let householdID: UUID
    let listID: UUID
    let sourceCategoryID: UUID
    let destinationCategoryID: UUID?
    let sourceName: String
    let sourceDisplayOrder: Int64
    let sourceIsArchived: Bool
    let sourceRevision: Int64
    let references: [ManagementBatchReference]
    let archivedOneTimeNeedIDs: Set<UUID>
}

struct CategoryMergePreview: Equatable {
    let token: CategoryMergeToken
    let catalogItemCount: Int
    let oneTimeNeedCount: Int

    var referenceCount: Int { catalogItemCount + oneTimeNeedCount }
}

struct CategoryMergeResult: Equatable {
    let catalogItemCount: Int
    let oneTimeNeedCount: Int
}

struct CategoryMergeUndoResult: Equatable {
    let restoredCatalogItemCount: Int
    let restoredOneTimeNeedCount: Int
    let changedCount: Int
    let missingCount: Int
}

enum ShoppingPerformanceTrace {
    static let log = OSLog(subsystem: "com.mggarofalo.shopping", category: .pointsOfInterest)
    private static let signposter = OSSignposter(logHandle: log)
    private static let launchLog = Logger(subsystem: "com.mggarofalo.shopping", category: "Launch")

    /// Marks one step on the path from launch to visible rows, for Instruments and `log`.
    static func launchEvent(_ name: StaticString, _ detail: String = "") {
        signposter.emitEvent(name, "\(detail, privacy: .public)")
        launchLog.info("\(String(describing: name), privacy: .public) \(detail, privacy: .public)")
    }
}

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

enum NeedServiceError: Error, Equatable {
    case householdNotFound
    case listNotFound
    case itemNotFound
    case itemArchived
    case needNotFound
    case storeNotFound
    case categoryNotFound
    case personNotFound
    case scopeChanged
    case invalidQuantity
    case invalidName
    case catalogNameCollision([UUID])
    case activeRememberedNeedConflict(UUID)
    case activeRememberedNeedDuplicates(RememberedDuplicateGroup)
    case invalidOccurrenceIdentity
    case invalidCatalogIdentity
    case invalidStoreIdentity
    case invalidPersonIdentity
    case invalidClearOperationIdentity
    case incompleteRecoveryData
    /// Personal carts own cart state; the legacy `Need.carted` flag is review evidence only.
    case legacyCartRetired
}

/// User-facing text for alerts that show `localizedDescription`. Editors may add draft-specific copy.
extension NeedServiceError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .householdNotFound: "This home is no longer available."
        case .listNotFound: "This grocery list is no longer available."
        case .itemNotFound: "This item is no longer available."
        case .itemArchived: "This item is archived in Catalog. Restore it there first."
        case .needNotFound: "This grocery is no longer on the list."
        case .storeNotFound: "A selected store is unavailable. Choose an active store or Any store."
        case .categoryNotFound: "This category is unavailable. Choose another category or Uncategorized."
        case .personNotFound: "This person is no longer available."
        case .scopeChanged: "The home or item changed while this was in progress. Try again."
        case .invalidQuantity: "Enter a quantity from 1 to 99, or clear it."
        case .invalidName: "Enter a name."
        case .catalogNameCollision: "An item with this name already exists."
        case .activeRememberedNeedConflict: "This item is already on the grocery list."
        case .activeRememberedNeedDuplicates: "This item is on the grocery list more than once. Remove one and try again."
        case .invalidOccurrenceIdentity: "This grocery has conflicting saved copies. Nothing was changed."
        case .invalidCatalogIdentity: "A catalog item has conflicting saved copies. Nothing was changed."
        case .invalidStoreIdentity: "A store has conflicting saved copies. Nothing was changed."
        case .invalidPersonIdentity: "A person has conflicting saved copies. Nothing was changed."
        case .invalidClearOperationIdentity: "These removed groceries have conflicting saved records and can’t be restored."
        case .incompleteRecoveryData: "Some details haven’t finished syncing. Try again later."
        case .legacyCartRetired: "Carts are now personal. Use My cart instead."
        }
    }
}

enum StoreEligibility: Equatable {
    case anyStore
    case activeStores([UUID])
    case needsStore
}

/// What removing a store or person does.
enum StoreRemovalAction: Equatable {
    case delete
    case archive
    /// Already archived and still referenced: nothing can change.
    case keepArchived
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

enum ManagementEntityKind: String, Codable, Equatable, Sendable {
    case person
    case store
    case category
    case catalogItem
}

enum ManagementBatchAction: String, Codable, Equatable, Sendable {
    case archive
    case restore
    case delete
}

struct ManagementBatchEntry: Codable, Equatable, Hashable, Sendable {
    let id: UUID
    let revision: Int64
    let references: [ManagementBatchReference]
    /// The reviewed delete archives this record because it was in use. Applying the batch
    /// never escalates that archive to a deletion, even if the references disappear.
    let removalArchives: Bool

    init(
        id: UUID, revision: Int64,
        references: [ManagementBatchReference] = [], removalArchives: Bool = false
    ) {
        self.id = id
        self.revision = revision
        self.references = references
        self.removalArchives = removalArchives
    }
}

struct ManagementBatchReference: Codable, Equatable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case catalogItem
        case oneTimeNeed
    }

    let kind: Kind
    let id: UUID
    let revision: Int64
}

struct ManagementBatchToken: Codable, Equatable, Sendable {
    let id: UUID
    let householdID: UUID
    let listID: UUID
    let entity: ManagementEntityKind
    let action: ManagementBatchAction
    let entries: [ManagementBatchEntry]
}

struct ManagementBatchPreview: Equatable, Sendable {
    let token: ManagementBatchToken
    let archiveCount: Int
    let restoreCount: Int
    let deleteCount: Int
    let retainedCount: Int
}

struct ManagementBatchResult: Equatable, Sendable {
    let archivedCount: Int
    /// Records a delete archived instead because they were, or were reviewed as, still in use.
    let archivedInsteadOfDeletionCount: Int
    let restoredCount: Int
    let deletedCount: Int
    let retainedCount: Int
    let changedCount: Int
    let missingCount: Int
}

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

enum CatalogAddDestination: Sendable { case list, cart }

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

private struct ValidatedCatalogItemValues {
    let name: String
    let notes: String
    let category: Category?
    let stores: Set<Store>
    let anyStore: Bool
}

// Core Data work and the JSON coders are accessed only from the serial writer context.
final class NeedService: @unchecked Sendable {
    private static let unsetImportedID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    private let persistence: PersistenceController
    private let commandAuthority: UICommandAuthority?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(persistence: PersistenceController, commandAuthority: UICommandAuthority? = nil) {
        self.persistence = persistence
        self.commandAuthority = commandAuthority
    }

    func scoped(to authority: UICommandAuthority) -> NeedService {
        NeedService(persistence: persistence, commandAuthority: authority)
    }

    func captureManagementBatch(
        entity: ManagementEntityKind,
        action: ManagementBatchAction,
        ids: Set<UUID>,
        householdID: UUID,
        listID: UUID
    ) throws -> ManagementBatchPreview {
        let signpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
        os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Management batch preview", signpostID: signpostID)
        defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Management batch preview", signpostID: signpostID) }
        return try readOnWriter { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            var entries: [ManagementBatchEntry] = []
            var archiveCount = 0
            var restoreCount = 0
            var deleteCount = 0
            var retainedCount = 0
            // Mirrors the outcome the shared archive and removal helpers will produce.
            func countPreview(isArchived: Bool, removalArchives: Bool) {
                switch action {
                case .archive:
                    if isArchived { retainedCount += 1 } else { archiveCount += 1 }
                case .restore:
                    if isArchived { restoreCount += 1 } else { retainedCount += 1 }
                case .delete:
                    if !removalArchives { deleteCount += 1 }
                    else if isArchived { retainedCount += 1 } else { archiveCount += 1 }
                }
            }
            let sortedIDs = ids.sorted(by: { $0.uuidString < $1.uuidString })
            let storeRequest = Store.fetchRequest()
            let categoryRequest = Category.fetchRequest()
            let itemRequest = Item.fetchRequest()
            if action == .delete {
                storeRequest.relationshipKeyPathsForPrefetching = ["items", "oneTimeNeeds"]
                itemRequest.relationshipKeyPathsForPrefetching = ["needs"]
            }
            categoryRequest.relationshipKeyPathsForPrefetching = ["items", "oneTimeNeeds"]
            let storesByID = entity == .store ? try self.fetchBatch(
                ids: ids, request: storeRequest, id: \.id, in: context, identityError: .invalidStoreIdentity
            ) : [:]
            let categoriesByID = entity == .category ? try self.fetchBatch(
                ids: ids, request: categoryRequest, id: \.id, in: context
            ) : [:]
            let personRequest = Person.fetchRequest()
            personRequest.relationshipKeyPathsForPrefetching = ["needs"]
            let peopleByID = entity == .person ? try self.fetchBatch(
                ids: ids, request: personRequest, id: \.id, in: context
            ) : [:]
            let itemsByID = entity == .catalogItem ? try self.fetchBatch(
                ids: ids, request: itemRequest, id: \.id, in: context, identityError: .invalidCatalogIdentity
            ) : [:]
            for id in sortedIDs {
                switch entity {
                case .person:
                    guard let person = peopleByID[id], self.belongs(person, to: household) else { continue }
                    let removalArchives = action == .delete && self.personIsReferenced(person)
                    entries.append(ManagementBatchEntry(
                        id: id, revision: person.revision, removalArchives: removalArchives
                    ))
                    countPreview(isArchived: person.isArchived, removalArchives: removalArchives)
                case .store:
                    guard let store = storesByID[id],
                          self.belongs(store, to: household) else { continue }
                    let removalArchives = action == .delete && self.storeHasReferences(store)
                    entries.append(ManagementBatchEntry(
                        id: id, revision: store.revision, removalArchives: removalArchives
                    ))
                    countPreview(isArchived: store.isArchived, removalArchives: removalArchives)
                case .category:
                    guard let category = categoriesByID[id],
                          self.belongs(category, to: household) else { continue }
                    entries.append(ManagementBatchEntry(
                        id: id,
                        revision: category.revision,
                        references: action == .delete ? self.categoryReferences(category) : []
                    ))
                    countPreview(isArchived: category.isArchived, removalArchives: false)
                case .catalogItem:
                    guard let item = itemsByID[id] else { continue }
                    do { try self.validate(item: item, belongsTo: household) } catch { continue }
                    let removalArchives = action == .delete && self.catalogItemHasReferences(item)
                    entries.append(ManagementBatchEntry(
                        id: id, revision: item.revision, removalArchives: removalArchives
                    ))
                    countPreview(isArchived: item.isArchived, removalArchives: removalArchives)
                }
            }
            return ManagementBatchPreview(
                token: ManagementBatchToken(
                    id: UUID(), householdID: householdID, listID: listID,
                    entity: entity, action: action, entries: entries
                ),
                archiveCount: archiveCount, restoreCount: restoreCount,
                deleteCount: deleteCount, retainedCount: retainedCount
            )
        }
    }

    func applyManagementBatch(_ token: ManagementBatchToken) throws -> ManagementBatchResult {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: token.householdID, listID: token.listID, in: context
            )
            var archived = 0
            var archivedInstead = 0
            var restored = 0
            var deleted = 0
            var retained = 0
            var changed = 0
            var missing = 0
            let entryIDs = token.entries.map(\.id)
            guard Set(entryIDs).count == entryIDs.count else { throw NeedServiceError.scopeChanged }
            let ids = Set(entryIDs)
            let storeRequest = Store.fetchRequest()
            let categoryRequest = Category.fetchRequest()
            let itemRequest = Item.fetchRequest()
            if token.action == .delete {
                storeRequest.relationshipKeyPathsForPrefetching = ["items", "oneTimeNeeds"]
                itemRequest.relationshipKeyPathsForPrefetching = ["needs"]
            }
            categoryRequest.relationshipKeyPathsForPrefetching = ["items", "oneTimeNeeds"]
            let storesByID = token.entity == .store ? try self.fetchBatch(
                ids: ids, request: storeRequest, id: \.id, in: context, identityError: .invalidStoreIdentity
            ) : [:]
            let categoriesByID = token.entity == .category ? try self.fetchBatch(
                ids: ids, request: categoryRequest, id: \.id, in: context
            ) : [:]
            let personRequest = Person.fetchRequest()
            personRequest.relationshipKeyPathsForPrefetching = ["needs"]
            let peopleByID = token.entity == .person ? try self.fetchBatch(
                ids: ids, request: personRequest, id: \.id, in: context
            ) : [:]
            let itemsByID = token.entity == .catalogItem ? try self.fetchBatch(
                ids: ids, request: itemRequest, id: \.id, in: context, identityError: .invalidCatalogIdentity
            ) : [:]
            for entry in token.entries {
                let archive = token.action == .archive
                let outcome: ManagementOutcome
                switch token.entity {
                case .person:
                    guard let person = peopleByID[entry.id] else { missing += 1; continue }
                    guard self.belongs(person, to: household), person.revision == entry.revision else {
                        changed += 1; continue
                    }
                    outcome = token.action == .delete
                        ? try self.remove(person, reviewedAsArchive: entry.removalArchives, in: context)
                        : try self.setArchived(archive, person: person, household: household)
                case .store:
                    guard let store = storesByID[entry.id] else { missing += 1; continue }
                    guard self.belongs(store, to: household), store.revision == entry.revision else {
                        changed += 1; continue
                    }
                    outcome = token.action == .delete
                        ? try self.remove(store, reviewedAsArchive: entry.removalArchives, in: context)
                        : try self.setArchived(archive, store: store, household: household)
                case .category:
                    guard let category = categoriesByID[entry.id] else { missing += 1; continue }
                    guard self.belongs(category, to: household),
                          category.revision == entry.revision else {
                        changed += 1; continue
                    }
                    if token.action == .delete {
                        guard self.categoryReferences(category) == entry.references else {
                            changed += 1; continue
                        }
                        try self.detachAndDelete(category, in: context)
                        outcome = .deleted
                    } else {
                        outcome = try self.setArchived(archive, category: category, household: household)
                    }
                case .catalogItem:
                    guard let item = itemsByID[entry.id] else { missing += 1; continue }
                    do { try self.validate(item: item, belongsTo: household) } catch {
                        changed += 1; continue
                    }
                    guard item.revision == entry.revision else { changed += 1; continue }
                    outcome = token.action == .delete
                        ? try self.remove(item, reviewedAsArchive: entry.removalArchives, in: context)
                        : try self.setArchived(archive, item: item)
                }
                switch outcome {
                case .archived: archived += 1
                case .archivedInsteadOfDeletion: archivedInstead += 1
                case .restored: restored += 1
                case .deleted: deleted += 1
                case .unchanged: retained += 1
                }
            }
            return ManagementBatchResult(
                archivedCount: archived, archivedInsteadOfDeletionCount: archivedInstead,
                restoredCount: restored, deletedCount: deleted,
                retainedCount: retained, changedCount: changed, missingCount: missing
            )
        }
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
        destination: CatalogAddDestination = .list,
        scopeConstraint: CatalogAddScopeConstraint? = nil,
        personID: UUID? = nil
    ) throws -> CatalogAddResult {
        let signpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
        os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Catalog add apply", signpostID: signpostID)
        defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Catalog add apply", signpostID: signpostID) }
        if destination == .cart { try requireLegacyCartMode() }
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
                    if destination == .cart { self.setCartedState(true, for: created) }
                    added.append(created.id)
                case .focusExisting:
                    guard let need, !self.legacyCartFlagIsLive(need) else { changed += 1; continue }
                    if destination == .cart {
                        try self.recordEdit(of: need)
                        self.setCartedState(true, for: need)
                    }
                    existing.append(need.id)
                case .needAgain:
                    guard let need, self.legacyCartFlagIsLive(need) else { changed += 1; continue }
                    if destination == .cart {
                        existing.append(need.id)
                    } else if renewCarted {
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

    func setCategory(itemID: UUID, categoryID: UUID?) throws {
        try write { context in
            let itemRequest = Item.fetchRequest()
            itemRequest.relationshipKeyPathsForPrefetching = ["stores"]
            let itemsByID = try self.fetchBatch(
                ids: [itemID], request: itemRequest, id: \.id, in: context,
                identityError: .invalidCatalogIdentity
            )
            guard let item = itemsByID[itemID] else {
                throw NeedServiceError.itemNotFound
            }
            guard let itemHousehold = item.household else {
                throw NeedServiceError.scopeChanged
            }
            guard let categoryID else {
                item.category = nil
                try self.advanceRevision(of: item)
                return
            }
            guard let category = try self.category(id: categoryID, in: context) else {
                throw NeedServiceError.categoryNotFound
            }
            guard category.household == itemHousehold,
                  category.objectID.persistentStore == item.objectID.persistentStore else {
                throw NeedServiceError.scopeChanged
            }
            item.category = category
            try self.advanceRevision(of: item)
        }
    }

    func removeCategory(
        categoryID: UUID,
        householdID: UUID,
        listID: UUID? = nil
    ) throws {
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
            try self.detachAndDelete(category, in: context)
        }
    }

    func captureCategoryMerge(
        sourceCategoryID: UUID,
        destinationCategoryID: UUID?,
        householdID: UUID,
        listID: UUID
    ) throws -> CategoryMergePreview {
        try readOnWriter { context in
            let household = try self.validatedCommandHousehold(
                householdID: householdID, listID: listID, in: context
            )
            guard let source = try self.category(id: sourceCategoryID, in: context) else {
                throw NeedServiceError.categoryNotFound
            }
            guard self.belongs(source, to: household) else {
                throw NeedServiceError.scopeChanged
            }
            if let destinationCategoryID {
                guard destinationCategoryID != sourceCategoryID,
                      let destination = try self.category(id: destinationCategoryID, in: context),
                      self.belongs(destination, to: household) else {
                    throw NeedServiceError.scopeChanged
                }
            }
            let references = try self.validatedCategoryMergeReferences(
                source, household: household, in: context
            )
            return CategoryMergePreview(
                token: CategoryMergeToken(
                    id: UUID(), householdID: householdID, listID: listID,
                    sourceCategoryID: source.id,
                    destinationCategoryID: destinationCategoryID,
                    sourceName: source.name,
                    sourceDisplayOrder: source.displayOrder,
                    sourceIsArchived: source.isArchived,
                    sourceRevision: source.revision,
                    references: references,
                    archivedOneTimeNeedIDs: Set(
                        (source.oneTimeNeeds ?? []).filter(\.archived).map(\.id)
                    )
                ),
                catalogItemCount: references.count { $0.kind == .catalogItem },
                oneTimeNeedCount: references.count { $0.kind == .oneTimeNeed }
            )
        }
    }

    func applyCategoryMerge(_ token: CategoryMergeToken) throws -> CategoryMergeResult {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: token.householdID, listID: token.listID, in: context
            )
            guard let source = try self.category(id: token.sourceCategoryID, in: context) else {
                throw NeedServiceError.categoryNotFound
            }
            guard self.belongs(source, to: household),
                  source.revision == token.sourceRevision,
                  source.name == token.sourceName,
                  source.displayOrder == token.sourceDisplayOrder,
                  source.isArchived == token.sourceIsArchived,
                  try self.validatedCategoryMergeReferences(
                    source, household: household, in: context
                  ) == token.references,
                  Set((source.oneTimeNeeds ?? []).filter(\.archived).map(\.id)) ==
                    token.archivedOneTimeNeedIDs else {
                throw NeedServiceError.scopeChanged
            }
            let destination: Category?
            if let destinationID = token.destinationCategoryID {
                guard destinationID != source.id,
                      let resolved = try self.category(id: destinationID, in: context),
                      self.belongs(resolved, to: household) else {
                    throw NeedServiceError.scopeChanged
                }
                destination = resolved
            } else {
                destination = nil
            }
            guard token.references.allSatisfy({ $0.revision < Int64.max }) else {
                throw NeedServiceError.scopeChanged
            }
            for item in source.items ?? [] {
                item.category = destination
                try self.advanceRevision(of: item)
            }
            for need in source.oneTimeNeeds ?? [] {
                // Category bookkeeping is not demand: the need revision stays (SHOPPING-295).
                need.oneTimeCategory = destination
            }
            context.delete(source)
            return CategoryMergeResult(
                catalogItemCount: token.references.count { $0.kind == .catalogItem },
                oneTimeNeedCount: token.references.count { $0.kind == .oneTimeNeed }
            )
        }
    }

    func undoCategoryMerge(_ token: CategoryMergeToken) throws -> CategoryMergeUndoResult {
        try write { context in
            let household = try self.validatedCommandHousehold(
                householdID: token.householdID, listID: token.listID, in: context
            )
            guard try self.category(id: token.sourceCategoryID, in: context) == nil,
                  token.sourceRevision < Int64.max else {
                throw NeedServiceError.scopeChanged
            }
            let destination: Category?
            let destinationAvailable: Bool
            if let destinationID = token.destinationCategoryID {
                if let resolved = try self.category(id: destinationID, in: context),
                   self.belongs(resolved, to: household) {
                    destination = resolved
                    destinationAvailable = true
                } else {
                    destination = nil
                    destinationAvailable = false
                }
            } else {
                destination = nil
                destinationAvailable = true
            }
            let categoryRequest = Category.fetchRequest()
            let orderPeers = try context.fetch(categoryRequest).filter {
                $0.household == household &&
                    $0.objectID.persistentStore == household.objectID.persistentStore &&
                    $0.isArchived == token.sourceIsArchived &&
                    $0.displayOrder >= token.sourceDisplayOrder
            }
            guard !orderPeers.contains(where: { $0.id == PersistenceModel.unsetID }),
                  Set(orderPeers.map(\.id)).count == orderPeers.count else {
                throw NeedServiceError.scopeChanged
            }
            for category in orderPeers {
                guard let canonical = try self.category(id: category.id, in: context),
                      canonical === category else {
                    throw NeedServiceError.scopeChanged
                }
            }
            if orderPeers.contains(where: { $0.displayOrder == token.sourceDisplayOrder }) {
                guard orderPeers.allSatisfy({
                    $0.displayOrder < Int64.max && $0.revision < Int64.max
                }) else {
                    throw NeedServiceError.scopeChanged
                }
                for category in orderPeers {
                    category.displayOrder += 1
                    try self.advanceRevision(of: category)
                }
            }
            let source: Category = self.insert("Category", in: context)
            source.id = token.sourceCategoryID
            source.name = token.sourceName
            source.displayOrder = token.sourceDisplayOrder
            source.isArchived = token.sourceIsArchived
            source.revision = token.sourceRevision + 1
            self.route(source, with: household, in: context)
            source.household = household

            let itemReferences = token.references.filter { $0.kind == .catalogItem }
            let needReferences = token.references.filter { $0.kind == .oneTimeNeed }
            let items = try self.fetchBatch(
                ids: Set(itemReferences.map(\.id)), request: Item.fetchRequest(), id: \.id,
                in: context, identityError: .invalidCatalogIdentity
            )
            let needs = try self.fetchBatch(
                ids: Set(needReferences.map(\.id)), request: Need.fetchRequest(), id: \.id,
                in: context, identityError: .invalidOccurrenceIdentity
            )
            var restoredItems = 0
            var restoredNeeds = 0
            var changed = 0
            var missing = 0
            for reference in itemReferences {
                guard let item = items[reference.id] else { missing += 1; continue }
                guard item.household == household,
                      item.objectID.persistentStore == household.objectID.persistentStore,
                      destinationAvailable,
                      item.category == destination,
                      reference.revision < Int64.max - 1,
                      item.revision == reference.revision + 1 else {
                    changed += 1; continue
                }
                item.category = source
                try self.advanceRevision(of: item)
                restoredItems += 1
            }
            for reference in needReferences {
                guard let need = needs[reference.id] else { missing += 1; continue }
                let wasArchived = token.archivedOneTimeNeedIDs.contains(reference.id)
                guard need.list?.household == household,
                      need.objectID.persistentStore == household.objectID.persistentStore,
                      destinationAvailable,
                      need.oneTimeCategory == destination,
                      need.archived == wasArchived,
                      need.revision == reference.revision else {
                    changed += 1; continue
                }
                need.oneTimeCategory = source
                restoredNeeds += 1
            }
            return CategoryMergeUndoResult(
                restoredCatalogItemCount: restoredItems,
                restoredOneTimeNeedCount: restoredNeeds,
                changedCount: changed,
                missingCount: missing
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

    func uncartNeed(needID: UUID, householdID: UUID, listID: UUID) throws {
        try requireLegacyCartMode()
        try write { context in
            let resolved = try self.validatedActiveNeed(
                needID: needID, householdID: householdID, listID: listID, in: context
            )
            guard resolved.need.isUnpromotedOneTime,
                  resolved.need.carted else {
                throw NeedServiceError.scopeChanged
            }
            try self.recordEdit(of: resolved.need)
            self.setCartedState(false, for: resolved.need)
        }
    }

    func setStoreTags(itemID: UUID, storeIDs: Set<UUID>) throws {
        try setPurchaseRules(itemID: itemID, anyStore: nil, storeIDs: storeIDs)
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

    @discardableResult
    func copyCatalogItemAsOneTimeNeed(itemID: UUID, listID: UUID) throws -> UUID {
        try write { context in
            guard let item = try self.item(id: itemID, in: context) else { throw NeedServiceError.itemNotFound }
            guard !item.isArchived else { throw NeedServiceError.itemArchived }
            guard let list = try self.list(id: listID, in: context),
                  let household = list.household,
                  item.household == household,
                  item.objectID.persistentStore == list.objectID.persistentStore else {
                throw NeedServiceError.scopeChanged
            }
            let need = self.makeNeed(title: item.name, kind: .oneTime, list: list, context: context)
            need.notes = item.notes
            need.oneTimeAnyStore = item.anyStore
            need.oneTimeCategory = item.category
            need.oneTimeStores = item.stores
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

    func setPurchaseNote(_ notes: String, needID: UUID) throws {
        try editNeed(id: needID) { $0.notes = self.trimmedNotes(notes) }
    }

    func updateOneTimeNeed(
        needID: UUID,
        title: String,
        notes: String,
        categoryID: UUID?,
        storeIDs: Set<UUID>,
        anyStore: Bool
    ) throws {
        let title = try validatedName(title)
        try write { context in
            guard let need = try self.need(id: needID, in: context) else { throw NeedServiceError.needNotFound }
            guard need.lifecycle.isActive, need.isUnpromotedOneTime,
                  let household = need.list?.household else { throw NeedServiceError.scopeChanged }
            let stores = try self.validatedStores(
                ids: storeIDs, household: household, requiringActiveStoreUnless: anyStore,
                keeping: Self.keptStoreIDs(anyStore: need.oneTimeAnyStore, storeIDs: need.oneTimeStores?.map(\.id)),
                in: context
            )
            let category = try self.validatedCategory(
                id: categoryID, household: household,
                allowingArchivedID: need.oneTimeCategory?.id,
                in: context
            )
            try self.recordEdit(of: need)
            need.title = title
            need.notes = self.trimmedNotes(notes)
            need.oneTimeCategory = category
            need.oneTimeStores = stores
            need.oneTimeAnyStore = anyStore
        }
    }

    func rememberOneTimeNeed(needID: UUID, existingItemID: UUID) throws -> UUID {
        try write { context in
            let resolved = try self.validatedOneTimeNeedInferringScope(needID: needID, in: context)
            guard let item = try self.item(id: existingItemID, in: context) else {
                throw NeedServiceError.itemNotFound
            }
            guard !item.isArchived else { throw NeedServiceError.itemArchived }
            try self.validate(item: item, belongsTo: resolved.household)
            let conflicts = try self.activeRememberedNeeds(
                itemID: existingItemID,
                listID: resolved.list.id,
                in: context
            )
            if let conflict = conflicts.first {
                guard conflicts.count == 1 else {
                    throw NeedServiceError.activeRememberedNeedDuplicates(
                        try self.duplicateGroup(itemID: existingItemID, needs: conflicts)
                    )
                }
                throw NeedServiceError.activeRememberedNeedConflict(conflict.id)
            }
            try self.promote(
                resolved.need,
                to: item,
                values: RememberedNeedValues(
                    quantity: resolved.need.quantity,
                    purchaseNotes: resolved.need.notes,
                    urgency: NeedUrgency(rawValue: resolved.need.urgency) ?? .normal
                )
            )
            return item.id
        }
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

    func rememberOneTimeNeedCreatingItem(needID: UUID, itemNotes: String = "") throws -> UUID {
        try write { context in
            let resolved = try self.validatedOneTimeNeedInferringScope(needID: needID, in: context)
            let need = resolved.need
            let household = resolved.household
            let name = try self.validatedName(need.title)
            let normalized = CatalogProjection.normalizedName(name)
            let itemRequest = Item.fetchRequest()
            itemRequest.predicate = NSPredicate(format: "household.id == %@", household.id as CVarArg)
            let collisions = try context.fetch(itemRequest)
                .filter { CatalogProjection.normalizedName($0.name) == normalized }
                .map(\.id)
                .sorted { $0.uuidString < $1.uuidString }
            guard collisions.isEmpty else { throw NeedServiceError.catalogNameCollision(collisions) }
            let stores = try self.validatedStores(
                ids: Set(need.oneTimeStores?.map(\.id) ?? []),
                household: household,
                requiringActiveStoreUnless: need.oneTimeAnyStore,
                keeping: Self.keptStoreIDs(anyStore: need.oneTimeAnyStore, storeIDs: need.oneTimeStores?.map(\.id)),
                in: context
            )
            let category = try self.validatedCategory(id: need.oneTimeCategory?.id, household: household, in: context)

            let item: Item = self.insert("Item", in: context)
            item.id = UUID()
            item.name = name
            item.notes = self.trimmedNotes(itemNotes)
            // Same stored rule as every validated catalog save: no stores reads, and is saved, as Any store.
            item.anyStore = need.oneTimeAnyStore || stores.isEmpty
            item.isArchived = false
            self.route(item, with: household, in: context)
            item.household = household
            item.category = category
            item.stores = stores
            try self.promote(
                need,
                to: item,
                values: RememberedNeedValues(
                    quantity: need.quantity,
                    purchaseNotes: need.notes,
                    urgency: NeedUrgency(rawValue: need.urgency) ?? .normal
                )
            )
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
            let rows = CartedNeedOrdering.ordered(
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
                return 0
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

    private func editNeed(id: UUID, change: @escaping (Need) -> Void) throws {
        try write { context in
            guard let need = try self.need(id: id, in: context) else {
                throw NeedServiceError.needNotFound
            }
            try self.recordEdit(of: need)
            change(need)
        }
    }

    private func makeNeed(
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
    private func legacyCartFlagIsLive(_ need: Need) -> Bool {
        !persistence.personalCartsEnabled && need.carted
    }

    /// Legacy cart commands (carting, uncarting, Clear carted) exist only before personal-cart
    /// activation; afterwards the personal cart is the only cart and the flag must stay untouched.
    private func requireLegacyCartMode() throws {
        guard !persistence.personalCartsEnabled else { throw NeedServiceError.legacyCartRetired }
    }

    private func renewLegacyCartFlag(for need: Need) {
        guard legacyCartFlagIsLive(need) else { return }
        setCartedState(false, for: need)
    }

    private func setCartedState(_ carted: Bool, for need: Need) {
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

    private func household(id: UUID, in context: NSManagedObjectContext) throws -> Household? {
        try fetch(id: id, request: Household.fetchRequest(), in: context)
    }

    private func list(id: UUID, in context: NSManagedObjectContext) throws -> GroceryList? {
        try fetch(id: id, request: GroceryList.fetchRequest(), in: context)
    }

    private func item(id: UUID, in context: NSManagedObjectContext) throws -> Item? {
        try fetch(id: id, request: Item.fetchRequest(), in: context, identityError: .invalidCatalogIdentity)
    }

    private func store(id: UUID, in context: NSManagedObjectContext) throws -> Store? {
        try fetch(id: id, request: Store.fetchRequest(), in: context, identityError: .invalidStoreIdentity)
    }

    private func category(id: UUID, in context: NSManagedObjectContext) throws -> Category? {
        try fetch(id: id, request: Category.fetchRequest(), in: context)
    }

    private func person(id: UUID, in context: NSManagedObjectContext) throws -> Person? {
        try fetch(
            id: id, request: Person.fetchRequest(), in: context,
            identityError: .invalidPersonIdentity
        )
    }

    private func nextActivePersonOrder(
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

    private func nextActiveStoreOrder(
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

    private func validatedPerson(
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

    private func validatedPersonForManagement(
        personID: UUID, household: Household, in context: NSManagedObjectContext
    ) throws -> Person {
        guard let person = try person(id: personID, in: context) else {
            throw NeedServiceError.personNotFound
        }
        guard belongs(person, to: household) else { throw NeedServiceError.scopeChanged }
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

    private func validatedCategory(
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

    private func catalogItem(_ item: Item, isEligibleFor selectedStore: Store?) -> Bool {
        let stores = item.stores ?? []
        if item.anyStore || stores.isEmpty { return true }
        guard let selectedStore else { return true }
        return stores.contains(selectedStore)
    }

    private func catalogItem(
        _ item: Item,
        need: Need?,
        matches constraint: CatalogAddScopeConstraint,
        activeStoreIDs: Set<UUID>
    ) -> Bool {
        let purchaseRules = PurchaseRuleValue(
            explicitStoreIDs: Set(item.stores?.map(\.id) ?? []),
            anyStore: item.anyStore
        )
        guard constraint.purchaseFilter.matches(purchaseRules, activeStoreIDs: activeStoreIDs),
              constraint.categoryID == nil || item.category?.id == constraint.categoryID
        else { return false }
        guard constraint.urgentOnly else { return true }
        return need.map { $0.urgency == NeedUrgency.urgent.rawValue }
            ?? (constraint.newNeedUrgency == .urgent)
    }

    private func validatedStores(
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
    private static func keptStoreIDs(anyStore: Bool, storeIDs: [UUID]?) -> Set<UUID>? {
        anyStore ? nil : Set(storeIDs ?? [])
    }

    /// Every save's purchase-rule check: explicit stores with `Any store` off need an active one,
    /// unless they are the saved rule unchanged, as an archived category may be kept (SHOPPING-368).
    private static func requireUsableStoreRule(_ stores: Set<Store>, anyStore: Bool, keeping savedStoreIDs: Set<UUID>?) throws {
        guard anyStore || stores.isEmpty || stores.contains(where: { !$0.isArchived })
            || Set(stores.map(\.id)) == savedStoreIDs else { throw NeedServiceError.storeNotFound }
    }

    private func belongs(_ store: Store, to household: Household) -> Bool {
        store.household == household &&
            store.objectID.persistentStore == household.objectID.persistentStore
    }

    private func belongs(_ category: Category, to household: Household) -> Bool {
        category.household == household &&
            category.objectID.persistentStore == household.objectID.persistentStore
    }

    private func belongs(_ person: Person, to household: Household) -> Bool {
        person.household == household &&
            person.objectID.persistentStore == household.objectID.persistentStore
    }

    private func categoryReferences(_ category: Category) -> [ManagementBatchReference] {
        let items = (category.items ?? []).map {
            ManagementBatchReference(kind: .catalogItem, id: $0.id, revision: $0.revision)
        }
        let needs = (category.oneTimeNeeds ?? []).map {
            ManagementBatchReference(kind: .oneTimeNeed, id: $0.id, revision: $0.revision)
        }
        return (items + needs).sorted {
            if $0.kind.rawValue != $1.kind.rawValue { return $0.kind.rawValue < $1.kind.rawValue }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    private func validatedCategoryMergeReferences(
        _ category: Category,
        household: Household,
        in context: NSManagedObjectContext
    ) throws -> [ManagementBatchReference] {
        let references = categoryReferences(category)
        let itemIDs = Set(references.filter { $0.kind == .catalogItem }.map(\.id))
        let needIDs = Set(references.filter { $0.kind == .oneTimeNeed }.map(\.id))
        guard !itemIDs.contains(PersistenceModel.unsetID),
              !needIDs.contains(PersistenceModel.unsetID),
              itemIDs.count + needIDs.count == references.count else {
            throw NeedServiceError.scopeChanged
        }
        let items = try fetchBatch(
            ids: itemIDs, request: Item.fetchRequest(), id: \.id, in: context,
            identityError: .invalidCatalogIdentity
        )
        let needs = try fetchBatch(
            ids: needIDs, request: Need.fetchRequest(), id: \.id, in: context,
            identityError: .invalidOccurrenceIdentity
        )
        guard items.count == itemIDs.count,
              needs.count == needIDs.count,
              items.values.allSatisfy({
                  $0.household == household &&
                      $0.objectID.persistentStore == household.objectID.persistentStore &&
                      $0.category == category
              }),
              needs.values.allSatisfy({
                  $0.list?.household == household &&
                      $0.objectID.persistentStore == household.objectID.persistentStore &&
                      $0.oneTimeCategory == category
              }) else {
            throw NeedServiceError.scopeChanged
        }
        return references
    }

    /// Records an edit of an active need, refusing one that is no longer active.
    private func recordEdit(of need: Need) throws {
        try transition(need) { try $0.edited() }
    }

    /// Applies a lifecycle transition; a refused one means the caller's scope changed.
    private func transition(_ need: Need, _ change: (NeedLifecycle) throws -> NeedLifecycle) throws {
        do {
            need.lifecycle = try change(need.lifecycle)
        } catch is NeedLifecycle.Rejection {
            throw NeedServiceError.scopeChanged
        }
    }

    private func advanceRevision(of store: Store) throws {
        let (revision, overflow) = store.revision.addingReportingOverflow(1)
        guard !overflow else { throw NeedServiceError.scopeChanged }
        store.revision = revision
    }

    private func advanceRevision(of category: Category) throws {
        let (revision, overflow) = category.revision.addingReportingOverflow(1)
        guard !overflow else { throw NeedServiceError.scopeChanged }
        category.revision = revision
    }

    private func advanceRevision(of person: Person) throws {
        let (revision, overflow) = person.revision.addingReportingOverflow(1)
        guard !overflow else { throw NeedServiceError.scopeChanged }
        person.revision = revision
    }

    private func advanceRevision(of item: Item) throws {
        let (revision, overflow) = item.revision.addingReportingOverflow(1)
        guard !overflow else { throw NeedServiceError.scopeChanged }
        item.revision = revision
    }

    private func detachAndDelete(_ category: Category, in context: NSManagedObjectContext) throws {
        for item in category.items ?? [] {
            item.category = nil
            try advanceRevision(of: item)
        }
        for need in category.oneTimeNeeds ?? [] {
            // Category bookkeeping is not demand: the need revision stays (SHOPPING-295).
            need.oneTimeCategory = nil
        }
        context.delete(category)
    }

    private func validatedCatalogValues(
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

    private func insertCatalogItem(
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

    private func validate(needValues: RememberedNeedValues) throws {
        if let quantity = needValues.quantity, !(1...99).contains(quantity) {
            throw NeedServiceError.invalidQuantity
        }
    }

    private func validate(list: GroceryList, belongsTo household: Household) throws {
        guard list.household == household,
              list.objectID.persistentStore == household.objectID.persistentStore else {
            throw NeedServiceError.scopeChanged
        }
    }

    private func validatedCommandHousehold(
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

    private func setArchived(
        _ archived: Bool, person: Person, household: Household
    ) throws -> ManagementOutcome {
        guard person.isArchived != archived else { return .unchanged }
        person.isArchived = archived
        if !archived { person.displayOrder = nextActivePersonOrder(in: household, excluding: person) }
        try advanceRevision(of: person)
        return archived ? .archived : .restored
    }

    private func setArchived(
        _ archived: Bool, store: Store, household: Household
    ) throws -> ManagementOutcome {
        guard store.isArchived != archived else { return .unchanged }
        store.isArchived = archived
        if !archived { store.displayOrder = nextActiveStoreOrder(in: household, excluding: store) }
        try advanceRevision(of: store)
        return archived ? .archived : .restored
    }

    private func setArchived(
        _ archived: Bool, category: Category, household: Household
    ) throws -> ManagementOutcome {
        guard category.isArchived != archived else { return .unchanged }
        category.isArchived = archived
        if !archived { category.displayOrder = nextActiveCategoryOrder(in: household, excluding: category) }
        try advanceRevision(of: category)
        return archived ? .archived : .restored
    }

    private func setArchived(_ archived: Bool, item: Item) throws -> ManagementOutcome {
        guard item.isArchived != archived else { return .unchanged }
        item.isArchived = archived
        try advanceRevision(of: item)
        return archived ? .archived : .restored
    }

    /// Deletes an unreferenced person; a referenced one, or one reviewed as an archive, is archived.
    private func remove(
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
    private func remove(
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
    private func remove(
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

    private func personIsReferenced(_ person: Person) -> Bool {
        !(person.needs?.isEmpty ?? true)
    }

    private func storeHasReferences(_ store: Store) -> Bool {
        !(store.items?.isEmpty ?? true) || !(store.oneTimeNeeds?.isEmpty ?? true)
    }

    private func catalogItemHasReferences(_ item: Item) -> Bool {
        !(item.needs?.isEmpty ?? true)
    }

    private func validatedActiveNeed(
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

    private func validatedOneTimeNeedInferringScope(
        needID: UUID,
        in context: NSManagedObjectContext
    ) throws -> (need: Need, list: GroceryList, household: Household) {
        guard let need = try self.need(id: needID, in: context) else {
            throw NeedServiceError.needNotFound
        }
        guard need.lifecycle.isActive,
              need.isUnpromotedOneTime,
              let listID = need.list?.id,
              let householdID = need.list?.household?.id else {
            throw NeedServiceError.scopeChanged
        }
        let resolved = try validatedActiveNeed(
            needID: needID,
            householdID: householdID,
            listID: listID,
            in: context
        )
        guard resolved.need === need else { throw NeedServiceError.invalidOccurrenceIdentity }
        return resolved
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

    private func catalogNameCollisions(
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

    private func validate(item: Item, belongsTo household: Household) throws {
        guard item.household == household,
              item.objectID.persistentStore == household.objectID.persistentStore else {
            throw NeedServiceError.scopeChanged
        }
    }

    private func activeStoreIDs(householdID: UUID, in context: NSManagedObjectContext) throws -> Set<UUID> {
        let request = Store.fetchRequest()
        request.predicate = NSPredicate(
            format: "household.id == %@",
            householdID as CVarArg
        )
        return Set(try validActiveStores(try context.fetch(request)).filter { !$0.isArchived }.map(\.id))
    }

    private func activeStoreIDs(household: Household, in context: NSManagedObjectContext) throws -> Set<UUID> {
        let request = Store.fetchRequest()
        request.predicate = NSPredicate(format: "household.id == %@", household.id as CVarArg)
        let stores = try validActiveStores(try context.fetch(request)).filter {
            $0.household == household &&
                $0.objectID.persistentStore == household.objectID.persistentStore
        }
        return Set(stores.filter { !$0.isArchived }.map(\.id))
    }

    private func validCatalogItems(_ items: [Item]) throws -> [Item] {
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

    private func validActiveStores(_ stores: [Store]) throws -> [Store] {
        var seen: Set<UUID> = []
        return try stores.compactMap { store in
            guard store.id != PersistenceModel.unsetID else { return nil }
            guard seen.insert(store.id).inserted else { throw NeedServiceError.invalidStoreIdentity }
            return store
        }
    }

    private func validatedName(_ value: String) throws -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw NeedServiceError.invalidName }
        return trimmed
    }

    private func trimmedNotes(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func clearOperation(id: UUID, in context: NSManagedObjectContext) throws -> ClearOperation? {
        try fetch(
            id: id,
            request: ClearOperation.fetchRequest(),
            in: context,
            identityError: .invalidClearOperationIdentity
        )
    }

    private func need(id: UUID, in context: NSManagedObjectContext) throws -> Need? {
        guard id != PersistenceModel.unsetID else { throw NeedServiceError.invalidOccurrenceIdentity }
        let request = Need.fetchRequest()
        request.fetchLimit = 2
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        let matches = try context.fetch(request)
        guard matches.count < 2 else { throw NeedServiceError.invalidOccurrenceIdentity }
        return matches.first
    }

    private func fetch<T: NSManagedObject>(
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

    private func fetchBatch<T: NSManagedObject>(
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

    private func activeRememberedNeeds(
        itemID: UUID,
        listID: UUID,
        in context: NSManagedObjectContext
    ) throws -> [Need] {
        let request = Need.fetchRequest()
        request.predicate = NeedLifecycle.activeNeeds(matching: NSPredicate(
            format: "item.id == %@ AND list.id == %@",
            itemID as CVarArg,
            listID as CVarArg
        ))
        let needs = try context.fetch(request)
        try validateOccurrenceIdentities(needs)
        return try outstanding(needs, in: context).sorted { $0.id.uuidString < $1.id.uuidString }
    }

    private func activeRememberedNeeds(
        itemIDs: Set<UUID>,
        listID: UUID,
        in context: NSManagedObjectContext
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
        for need in try outstanding(needs, in: context) {
            guard let itemID = need.item?.id, itemIDs.contains(itemID) else {
                throw NeedServiceError.scopeChanged
            }
            grouped[itemID, default: []].append(need)
        }
        return grouped.mapValues { $0.sorted { $0.id.uuidString < $1.id.uuidString } }
    }

    /// Mutations and dedupe use the household rule, so a re-add agrees with the
    /// replacement lineage that `HouseholdDemandJournal` records in the same save.
    private func outstanding(_ needs: [Need], in context: NSManagedObjectContext) throws -> [Need] {
        try outstanding(needs, in: context, fulfilled: PersonalDemandProjection.fulfilledNeedIDs)
    }

    /// What this shopper sees: their own checkouts leave at once, verified or not.
    private func shopperOutstanding(_ needs: [Need], in context: NSManagedObjectContext) throws -> [Need] {
        try outstanding(needs, in: context, fulfilled: PersonalDemandProjection.shopperFulfilledNeedIDs)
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

    private func outstanding(
        _ needs: [Need], in context: NSManagedObjectContext,
        fulfilled rule: (UUID, PersistenceController, NSManagedObjectContext, ShopperSession?) throws -> Set<UUID>
    ) throws -> [Need] {
        guard persistence.personalCartsEnabled else { return needs }
        let householdIDs = Set(needs.compactMap { $0.list?.household?.id })
        var fulfilled: Set<UUID> = []
        for id in householdIDs {
            fulfilled.formUnion(try rule(id, persistence, context, nil))
        }
        return needs.filter { !fulfilled.contains($0.id) }
    }

    private func duplicateGroup(itemID: UUID, needs: [Need]) throws -> RememberedDuplicateGroup {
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

    /// The needs whose occurrence ID is set and not shared with another need in `needs`.
    private static func unambiguousOccurrences(_ needs: [Need]) -> [Need] {
        let counts = Dictionary(needs.map { ($0.id, 1) }, uniquingKeysWith: +)
        return needs.filter { $0.id != PersistenceModel.unsetID && counts[$0.id] == 1 }
    }

    private func validateOccurrenceIdentities(_ needs: [Need]) throws {
        var seen: Set<UUID> = []
        for need in needs {
            guard need.id != PersistenceModel.unsetID, seen.insert(need.id).inserted else {
                throw NeedServiceError.invalidOccurrenceIdentity
            }
        }
    }

    private func insert<T: NSManagedObject>(_ entityName: String, in context: NSManagedObjectContext) -> T {
        NSEntityDescription.insertNewObject(forEntityName: entityName, into: context) as! T
    }

    private func route(_ object: NSManagedObject, with household: Household, in context: NSManagedObjectContext) {
        guard let store = household.objectID.persistentStore else { return }
        context.assign(object, to: store)
    }

    private func readOnWriter<T>(_ body: @escaping (NSManagedObjectContext) throws -> T) throws -> T {
        var result: Result<T, Error>!
        persistence.writer.performAndWait {
            self.persistence.writer.reset()
            result = Result { try body(self.persistence.writer) }
        }
        return try result.get()
    }

    /// Screen projections read committed rows on their own context. They must not queue
    /// behind launch sync, history merges or commands that hold the writer.
    private func readCommitted<T>(_ body: @escaping (NSManagedObjectContext) throws -> T) throws -> T {
        let context = persistence.container.newBackgroundContext()
        var result: Result<T, Error>!
        context.performAndWait { result = Result { try body(context) } }
        return try result.get()
    }

    private func write<T>(_ body: @escaping (NSManagedObjectContext) throws -> T) throws -> T {
        let commandSignpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
        os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Persistence command", signpostID: commandSignpostID)
        defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Persistence command", signpostID: commandSignpostID) }
        var result: Result<T, Error>!
        persistence.writer.performAndWait {
            result = Result { try self.performWrite(body) }
        }
        return try result.get()
    }

    private func write<T>(_ body: @escaping (NSManagedObjectContext) throws -> T) async throws -> T {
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
