import CoreData

enum PurchaseRuleIdentity {
    static func storesAreResolved(_ stores: Set<Store>, household: Household?) -> Bool {
        guard let household else { return false }
        return stores.allSatisfy {
            $0.id != PersistenceModel.unsetID && $0.household == household
        }
    }
}

extension Item {
    /// The item's saved purchase rule: its explicit stores, or Any store.
    var purchaseRule: PurchaseRuleValue {
        PurchaseRuleValue(explicitStoreIDs: Set(stores?.map(\.id) ?? []), anyStore: anyStore)
    }
}

extension Need {
    /// The rule this grocery is bought under. A need with an item uses the item's rule, whatever
    /// its kind; otherwise a one-time need uses its own stores. A remembered need without its item
    /// has no resolved rule, so it never becomes Any store. `PersonalCartSnapshotBuilder` still
    /// builds the rule itself and puts a one-time need's own stores first (SHOPPING-193).
    var purchaseRule: PurchaseRuleValue {
        if let item { return item.purchaseRule }
        let oneTime = kind == NeedKind.oneTime.rawValue
        return PurchaseRuleValue(
            explicitStoreIDs: oneTime ? Set(oneTimeStores?.map(\.id) ?? []) : [],
            anyStore: oneTime && oneTimeAnyStore,
            hasResolvedIdentity: oneTime
        )
    }
}
