import CoreData
import os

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
    /// The reviewed delete archives this record because it was in use. Applying the batch
    /// never escalates that archive to a deletion, even if the references disappear.
    let removalArchives: Bool

    init(id: UUID, revision: Int64, removalArchives: Bool = false) {
        self.id = id
        self.revision = revision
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

// Batch archive, restore and delete for stores, categories and people.
extension NeedService {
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
        precondition(entity != .category || action != .delete, "Categories are deleted through the category merge commands")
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
                    entries.append(ManagementBatchEntry(id: id, revision: category.revision))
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
        precondition(token.entity != .category || token.action != .delete, "Categories are deleted through the category merge commands")
        return try write { context in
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
                    outcome = try self.setArchived(archive, category: category, household: household)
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
}
