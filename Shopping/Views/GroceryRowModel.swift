import CoreData

/// Everything a grocery row displays, read from Core Data once by its screen.
/// Rows compare these values, so a screen update that leaves a row's data unchanged
/// does not rebuild or re-lay out that row (SHOPPING-272). The model includes values
/// from related objects, such as the catalog name and stores, so their changes still update it.
struct GroceryRowModel: Equatable {
    /// The screen's presentation. A new presentation brings a new cart and services, so rows
    /// rebuild with its commands instead of keeping ones bound to the retired presentation.
    let commandScope: UUID?
    let needID: UUID
    let title: String
    let personLabel: String?
    let notes: String
    let isOneTime: Bool
    let isUrgent: Bool
    let quantity: Int64?
    let revision: Int64
    let isCarted: Bool
    /// Other shoppers with this grocery in their carts; never named (SHOPPING-359).
    let otherCartCount: Int
    let cartActionAvailable: Bool
    let quantityActionAvailable: Bool
    let anyStore: Bool
    let storeLabels: [String]
    let hasSavedStores: Bool
    let hasResolvedIdentity: Bool
    let storeIndicator: GroceryStoreScopeIndicator?

    fileprivate init(
        need: Need,
        context: GroceryRowContext,
        personalCarted: Bool?,
        otherCartCount: Int,
        cartActionAvailable: Bool,
        quantityActionAvailable: Bool,
        cartQuantity: Int64?? = nil
    ) {
        let isOneTime = need.kind == NeedKind.oneTime.rawValue
        let assignedStores = need.item?.stores ?? (isOneTime ? need.oneTimeStores : nil) ?? []
        commandScope = context.commandScope
        needID = need.id
        title = need.item?.name ?? need.title
        personLabel = GroceryPersonLabel.text(for: need.person, people: context.people, household: need.list?.household)
        notes = need.notes
        self.isOneTime = isOneTime
        isUrgent = need.urgency == NeedUrgency.urgent.rawValue
        quantity = cartQuantity ?? need.quantity
        revision = need.revision
        isCarted = personalCarted ?? need.carted
        self.otherCartCount = otherCartCount
        self.cartActionAvailable = cartActionAvailable
        self.quantityActionAvailable = quantityActionAvailable
        anyStore = need.item?.anyStore ?? (isOneTime && need.oneTimeAnyStore)
        storeLabels = CatalogSuggestionPurchaseSummary.sortedStoreLabels(
            assignedStores.map { $0.isArchived ? "\($0.name) (archived)" : $0.name })
        hasSavedStores = !assignedStores.isEmpty
        hasResolvedIdentity = isOneTime || need.item != nil
        storeIndicator = GroceryStoreScopeIndicator.value(
            for: need, selectedStoreID: context.selectedStoreID, activeStoreIDs: context.activeStoreIDs)
    }

    /// A My cart entry whose grocery is no longer in its home: its saved details only.
    fileprivate init(cartEntry entry: PersonalCartEntrySnapshot, context: GroceryRowContext,
                     storeNames: [UUID: String]) {
        let labels = entry.storeIDs.compactMap { storeNames[$0] }
        commandScope = context.commandScope
        needID = entry.needID
        title = entry.title
        personLabel = nil
        notes = entry.notes
        isOneTime = false
        isUrgent = entry.urgency == NeedUrgency.urgent.rawValue
        quantity = entry.quantity
        revision = 0
        isCarted = true
        otherCartCount = 0
        cartActionAvailable = false
        quantityActionAvailable = false
        anyStore = entry.anyStore
        storeLabels = CatalogSuggestionPurchaseSummary.sortedStoreLabels(labels)
        hasSavedStores = !entry.storeIDs.isEmpty
        hasResolvedIdentity = entry.purchaseRulesResolved && labels.count == entry.storeIDs.count
        storeIndicator = nil
    }

    var hasSupportingDetails: Bool { isOneTime || !notes.isEmpty || presenceText != nil }

    var presenceText: String? {
        switch otherCartCount {
        case 0: nil
        case 1: "In cart: Another shopper"
        default: "In cart: \(otherCartCount) other shoppers"
        }
    }

    var storeSummary: String {
        CatalogSuggestionPurchaseSummary.text(anyStore: anyStore, savedStoreLabels: storeLabels,
            hasSavedStores: hasSavedStores, hasResolvedIdentity: hasResolvedIdentity)
    }

    var accessibilityDetails: String {
        var values: [String] = []
        if isUrgent { values.append("Urgent") }
        if isOneTime { values.append("One-time") }
        if isCarted { values.append("In cart") }
        if let storeIndicator { values.append(storeIndicator.title) }
        values.append(storeSummary)
        if let quantity { values.append("Quantity \(quantity)") }
        if let personLabel { values.append("For \(personLabel)") }
        if !notes.isEmpty { values.append(notes) }
        return values.joined(separator: ", ")
    }
}

/// The inputs every row on a screen shares, read once per render rather than once per row.
struct GroceryRowContext {
    let commandScope: UUID?
    let people: [Person]
    let selectedStoreID: UUID?
    let activeStoreIDs: Set<UUID>

    init(commandScope: UUID?, people: [Person], selectedStoreID: UUID?, activeStores: [Store]) {
        self.commandScope = commandScope
        self.people = people
        self.selectedStoreID = selectedStoreID
        activeStoreIDs = Set(activeStores.map(\.id))
    }

    func model(for need: Need, personalCarted: Bool? = nil, otherCartCount: Int = 0,
               cartActionAvailable: Bool = true, quantityActionAvailable: Bool = true) -> GroceryRowModel {
        GroceryRowModel(need: need, context: self, personalCarted: personalCarted, otherCartCount: otherCartCount,
            cartActionAvailable: cartActionAvailable, quantityActionAvailable: quantityActionAvailable)
    }

    /// A My cart row (SHOPPING-426): the grocery's Groceries row, with the cart's own quantity,
    /// while `need` is the entry's grocery in this home; otherwise the entry's saved details.
    func model(forCartEntry entry: PersonalCartEntrySnapshot, need: Need?, otherCartCount: Int,
               storeNames: [UUID: String]) -> GroceryRowModel {
        guard let need, need.id == entry.needID, need.list?.id == entry.listID,
              need.list?.household?.id == entry.householdID else {
            return GroceryRowModel(cartEntry: entry, context: self, storeNames: storeNames)
        }
        return GroceryRowModel(need: need, context: self, personalCarted: true, otherCartCount: otherCartCount,
            cartActionAvailable: false, quantityActionAvailable: false, cartQuantity: .some(entry.quantity))
    }

    /// Groceries order within a category: Urgent first, then name, then grocery ID.
    static func shoppingOrder(_ lhs: GroceryRowModel, _ rhs: GroceryRowModel) -> Bool {
        if lhs.isUrgent != rhs.isUrgent { return lhs.isUrgent }
        let comparison = lhs.title.localizedCaseInsensitiveCompare(rhs.title)
        return comparison == .orderedSame ? lhs.needID.uuidString < rhs.needID.uuidString : comparison == .orderedAscending
    }
}

extension Notification {
    /// Whether an `NSManagedObjectContextObjectsDidChange` notification changed a catalog item.
    var changesItems: Bool {
        let keys = [NSInsertedObjectsKey, NSUpdatedObjectsKey, NSDeletedObjectsKey, NSRefreshedObjectsKey]
        return keys.contains { key in
            (userInfo?[key] as? Set<NSManagedObject>)?.contains { $0 is Item } ?? false
        }
    }
}
