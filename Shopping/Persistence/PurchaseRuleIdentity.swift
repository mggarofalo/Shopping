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
    /// The rule this grocery is bought under. A remembered need uses its catalog item's rule and a
    /// one-time need its own stores. A remembered need without its item has no resolved rule, so it
    /// never becomes Any store.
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
