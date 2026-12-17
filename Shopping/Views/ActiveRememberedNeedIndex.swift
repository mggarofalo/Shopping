import Foundation

/// The single active remembered need of each Catalog item on the current list.
///
/// A normal flow keeps one active remembered need per item. When a replica produces two or
/// more, the item is ambiguous: no need is chosen for it, and each screen decides what an
/// ambiguous item means for it.
struct ActiveRememberedNeedIndex {
    private(set) var needsByItemID: [UUID: Need] = [:]
    private(set) var ambiguousItemIDs: Set<UUID> = []

    /// Indexes the outstanding remembered needs of the canonical list whose item passes `includesItem`.
    init(
        needs: [Need],
        canonicalList: GroceryList?,
        outstandingNeedIDs: Set<UUID>?,
        includesItem: (Item) -> Bool = { _ in true }
    ) {
        self.init(activeNeeds: GroceryRowScope.validNeeds(needs, canonicalList: canonicalList).filter { need in
            GroceryRowScope.isOutstanding(need, outstandingNeedIDs: outstandingNeedIDs) &&
                need.kind == NeedKind.remembered.rawValue && need.item.map(includesItem) == true
        })
    }

    /// Indexes needs that are already known to be active and remembered.
    private init(activeNeeds: [Need]) {
        for need in activeNeeds {
            guard let itemID = need.item?.id, !ambiguousItemIDs.contains(itemID) else { continue }
            guard needsByItemID.removeValue(forKey: itemID) == nil else {
                ambiguousItemIDs.insert(itemID)
                continue
            }
            needsByItemID[itemID] = need
        }
    }

    /// The item's active need, or nil when it has none or is ambiguous.
    subscript(itemID: UUID) -> Need? { needsByItemID[itemID] }

    func isAmbiguous(_ itemID: UUID) -> Bool { ambiguousItemIDs.contains(itemID) }
}
