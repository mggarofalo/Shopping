import CoreData

enum PersonalCartSnapshotBuilder {
    static func make(need: Need, session: ShopperSession, generation: UUID,
                     evidence: Set<UUID>, quantity: Int64?, homeEffectAuthority: HomeEffectAuthority? = nil) throws -> PersonalCartEntrySnapshot {
        guard let list = need.list, let household = list.household,
              need.id != PersistenceModel.unsetID else { throw PersonalCartError.unavailable }
        let oneTime = need.kind == NeedKind.oneTime.rawValue
        let item = need.item
        let category = oneTime ? need.oneTimeCategory : item?.category
        let stores = oneTime ? need.oneTimeStores ?? [] : item?.stores ?? []
        var resolved = oneTime || (item != nil && item?.id != PersistenceModel.unsetID
            && item?.household == household && item?.objectID.persistentStore == need.objectID.persistentStore)
        resolved = resolved && PurchaseRuleIdentity.storesAreResolved(stores, household: household)
        if !oneTime, let item, let context = need.managedObjectContext {
            let request = Item.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", item.id as CVarArg)
            request.fetchLimit = 2
            resolved = try resolved && context.cartFetch(request).count == 1
        }
        let anyStore = resolved && ((oneTime ? need.oneTimeAnyStore : item?.anyStore ?? false) || stores.isEmpty)
        return PersonalCartEntrySnapshot(
            title: oneTime ? need.title : item?.name ?? need.title, quantity: quantity, notes: need.notes,
            categoryID: category?.id, categoryName: category?.name,
            categoryOrder: category?.displayOrder ?? Int64.max, urgency: need.urgency,
            anyStore: anyStore, storeIDs: Set(stores.map(\.id)), purchaseRulesResolved: resolved,
            token: PersonalCartEntryToken(accountBinding: session.accountBinding, householdID: household.id,
                                          listID: list.id, needID: need.id, generation: generation, evidence: evidence, homeEffectAuthority: homeEffectAuthority),
            purchaseNotices: [], demandAvailable: !need.archived && resolved
        )
    }

    static func ruleEvidence(_ need: Need) -> String {
        let oneTime = need.kind == NeedKind.oneTime.rawValue
        let stores = oneTime ? need.oneTimeStores ?? [] : need.item?.stores ?? []
        let parts = stores.map { "\($0.id.uuidString):\($0.isArchived):\($0.revision)" }.sorted()
        return [need.kind, need.item?.id.uuidString ?? "missing", String(need.item?.revision ?? -1),
                String(oneTime ? need.oneTimeAnyStore : need.item?.anyStore ?? false), parts.joined(separator: ",")].joined(separator: "|")
    }

    /// Compares only purchase-rule content. Receipts keep the original evidence format, which also
    /// carries item and store revision counters; those advance for store order, names, catalog
    /// category and archive bookkeeping, none of which may reopen a purchased need (SHOPPING-295).
    static func rulesMatch(captured: String, current: String) -> Bool {
        ruleContent(captured) == ruleContent(current)
    }

    /// `kind|item|itemRevision|anyStore|store:archived:revision,...` without its revision counters.
    /// Evidence in any other shape (for example `retained`) compares verbatim.
    private static func ruleContent(_ evidence: String) -> String {
        let fields = evidence.components(separatedBy: "|")
        guard fields.count == 5 else { return evidence }
        var stores: [String] = []
        for part in fields[4].split(separator: ",", omittingEmptySubsequences: false) where !part.isEmpty {
            let store = part.split(separator: ":", omittingEmptySubsequences: false)
            guard store.count == 3 else { return evidence }
            stores.append("\(store[0]):\(store[1])")
        }
        return [fields[0], fields[1], fields[3], stores.sorted().joined(separator: ",")].joined(separator: "|")
    }

    static func rulesMatch(captured: String, need: Need?) -> Bool {
        rulesMatch(captured: captured, current: need.map(ruleEvidence) ?? "retained")
    }

    static func eligible(_ entry: PersonalCartEntrySnapshot, storeID: UUID?) -> Bool {
        guard entry.purchaseRulesResolved else { return false }
        guard let storeID else { return true }
        return entry.anyStore || entry.storeIDs.contains(storeID)
    }
}
