import CoreData
import Foundation

struct WatchPersistentProjection: Sendable {
    let scope: PersonalCartScopeSnapshot
    let homeName: String?
    let stores: [WatchStore]
    let needs: [PersonalCartEntrySnapshot]
    let oneTimeIDs: Set<UUID>
    let archivedCategoryIDs: Set<UUID>
    let writable: Bool

    /// Durable ledger facts plus the last finished native observation. CloudKit share
    /// metadata, missing share imports and pending or failed verification never
    /// withdraw access; a finished read-only or lost observation does.
    static func mayPublish(_ repository: PersonalCartRepository, household: Household?,
                           scope: PersonalCartScopeSnapshot) -> Bool {
        guard let household,
              let access = try? repository.homeEffectAccess(householdID: scope.householdID, listID: scope.listID),
              access.permitsPublication(access.capturedAuthority) else { return false }
        let native = try? repository.nativeCommandAccess(for: household)
        return native != .readOnly && native != .lost
    }

    static func read(cart: PersonalCartService, preferredHouseholdID: UUID?) throws -> WatchPersistentProjection? {
        let retained = try cart.retainedScopes()
        // The iPhone's rules: complete, unique roots that are not deleted, left or lost.
        let usableIDs = Set(try HomeDiscoveryService(persistence: cart.persistence).discover().homes
            .filter { $0.access != .unresolved }.map(\.graph.householdID))
        return try cart.transact(save: false) { repository in
            let households = try repository.context.fetch(Household.fetchRequest())
                .filter { $0.id != PersistenceModel.unsetID && $0.groceryList?.id != PersistenceModel.unsetID && $0.groceryList != nil }
                .sorted { $0.id.uuidString < $1.id.uuidString }
            let presentationSources = households.compactMap { home -> HomePresentationSource? in
                guard let list = home.groceryList, let store = home.objectID.persistentStore,
                      list.objectID.persistentStore == store else { return nil }
                let role: HomePresentationSource.Role
                switch repository.persistence.role(of: store) {
                case .local: role = .local
                case .ownerPrivate: role = .owner
                case .participantShared:
                    if let cloud = repository.persistence.container as? NSPersistentCloudKitContainer {
                        role = cloud.canUpdateRecord(forManagedObjectWith: home.objectID) ? .member : .readOnly
                    } else { role = .unknown }
                case nil: role = .unknown
                }
                return HomePresentationSource(scope: PersonalCartScopeSnapshot(householdID: home.id,
                    listID: list.id), name: home.name, role: role)
            }
            let presentedNames = HomePresentationNames.resolve(presentationSources)
            // Keep the saved home while it is usable; otherwise move to another usable one.
            let usable = households.filter { usableIDs.contains($0.id) }
            let household = usable.first { $0.id == preferredHouseholdID } ?? usable.first
            // With no usable home, the saved home's retained cart or history comes first.
            func retainedRank(_ scope: PersonalCartScopeSnapshot) -> (Int, String) {
                (scope.householdID == preferredHouseholdID ? 0 : 1, scope.householdID.uuidString)
            }
            let retainedOrder = retained.sorted { retainedRank($0) < retainedRank($1) }
            guard let scope = household.map({ PersonalCartScopeSnapshot(householdID: $0.id, listID: $0.groceryList!.id) })
                ?? retainedOrder.first else { return nil }
            let stores = (household?.stores ?? []).filter { !$0.isArchived && $0.id != PersistenceModel.unsetID }
                .sorted { $0.displayOrder == $1.displayOrder ? $0.id.uuidString < $1.id.uuidString : $0.displayOrder < $1.displayOrder }
                .map { WatchStore(id: $0.id, name: $0.name) }
            // A partially imported need has no identity yet; it appears once it arrives.
            let needs = (household?.groceryList?.needs ?? []).filter { !$0.archived && $0.id != PersistenceModel.unsetID }
            return try WatchPersistentProjection(scope: scope,
                homeName: presentedNames[scope]?.title ?? household?.name, stores: stores,
                needs: needs.map { try PersonalCartSnapshotBuilder.make(need: $0, session: repository.session,
                    generation: $0.id, evidence: [], quantity: $0.quantity) },
                oneTimeIDs: Set(needs.filter { $0.kind == NeedKind.oneTime.rawValue }.map(\.id)),
                archivedCategoryIDs: Set((household?.categories ?? []).filter(\.isArchived).map(\.id)), writable: mayPublish(repository, household: household, scope: scope))
        }
    }

    func sections(_ entries: [PersonalCartEntrySnapshot], make: (PersonalCartEntrySnapshot) throws -> WatchShoppingItem) rethrows -> [WatchItemSection] {
        let grouped = Dictionary(grouping: entries) { $0.categoryID?.uuidString ?? "uncategorized" }
        return try grouped.values.map { entries -> WatchItemSection in
            let ordered = entries.sorted {
                let comparison = $0.title.localizedStandardCompare($1.title)
                return comparison == .orderedSame ? $0.needID.uuidString < $1.needID.uuidString : comparison == .orderedAscending
            }
            var section = self.section(for: ordered[0])
            section.items = try ordered.map(make)
            return section
        }.sorted { a, b in
            if a.categoryRank != b.categoryRank { return a.categoryRank < b.categoryRank }
            if a.categoryOrder != b.categoryOrder { return a.categoryOrder < b.categoryOrder }
            return a.id < b.id
        }
    }

    /// The empty category section an entry belongs to, in Settings order.
    func section(for entry: PersonalCartEntrySnapshot) -> WatchItemSection {
        WatchItemSection(id: entry.categoryID?.uuidString ?? "uncategorized",
            title: entry.categoryName ?? "Uncategorized", items: [],
            categoryRank: entry.categoryID == nil ? 2 : archivedCategoryIDs.contains(entry.categoryID!) ? 1 : 0,
            categoryOrder: entry.categoryOrder)
    }
}
