import Foundation

/// Every value the grocery editor's form holds, as one value.
///
/// It seeds itself from the editor's target, keeps the last valid quantity while the field
/// holds text that is not one, and round-trips through `GroceryEditorDraft`. The editor's
/// lifecycle, including whether it is promoting, stays in `GroceryEditorMode`.
struct GroceryEditorForm: Equatable {
    var remembered: Bool
    var name: String
    var catalogNotes: String
    var purchaseNotes: String
    var quantityText: String
    /// The quantity the field last held as a valid value; kept while the field holds invalid text.
    private(set) var lastValidQuantity: Int?
    var urgency: NeedUrgency
    var categoryID: UUID?
    var storeIDs: Set<UUID>
    var anyStore: Bool
    var personID: UUID?
    var catalogSearch = ""
    var selectedCatalogItemID: UUID?

    /// The form a target opens with: its need's values when editing, else the target's prefills.
    init(target: GroceryEditorTarget) {
        let need = target.need
        let item = need?.item
        remembered = need.map { $0.kind != NeedKind.oneTime.rawValue } ?? target.initiallyRemembered
        name = item?.name ?? need?.title ?? target.prefilledName
        catalogNotes = item?.notes ?? ""
        purchaseNotes = need?.notes ?? ""
        quantityText = need?.quantity.map(String.init) ?? ""
        lastValidQuantity = need?.quantity.map(Int.init)
        urgency = NeedUrgency(rawValue: need?.urgency ?? "") ?? .normal
        personID = need?.person?.id ?? target.prefilledPersonID
        if let need {
            if let item {
                categoryID = item.category?.id
                storeIDs = Set(item.stores?.map(\.id) ?? [])
                anyStore = item.anyStore
            } else {
                categoryID = need.oneTimeCategory?.id
                storeIDs = Set(need.oneTimeStores?.map(\.id) ?? [])
                anyStore = need.oneTimeAnyStore
            }
        } else {
            categoryID = nil
            storeIDs = Set(target.scope.selectedStoreID.map { [$0] } ?? [])
            anyStore = target.scope.selectedStoreID == nil
        }
    }

    var isQuantityValid: Bool { ShoppingQuantityField.isValid(quantityText) }

    /// The field's quantity when valid, else the last valid one. Setting it sets the field.
    var quantity: Int? {
        get { isQuantityValid ? Int(quantityText) : lastValidQuantity }
        set {
            lastValidQuantity = newValue
            quantityText = newValue.map(String.init) ?? ""
        }
    }

    /// Records the field's text as the last valid quantity when it is one. Call after the text changes.
    mutating func quantityTextChanged() {
        if isQuantityValid { lastValidQuantity = Int(quantityText) }
    }

    func draft(mode: GroceryEditorMode) -> GroceryEditorDraft {
        GroceryEditorDraft(remembered: remembered, name: name, catalogNotes: catalogNotes,
            purchaseNotes: purchaseNotes, quantity: quantity, urgency: urgency.rawValue, categoryID: categoryID,
            storeIDs: storeIDs, anyStore: anyStore, personID: personID, isPromotingOneTime: mode.isPromoting,
            promotionChoice: (mode.promotion ?? .create).rawValue, catalogSearch: catalogSearch,
            selectedCatalogItemID: selectedCatalogItemID)
    }

    /// Takes a restored draft's field values. The draft's promotion is restored through `GroceryEditorMode`.
    mutating func restore(_ draft: GroceryEditorDraft) {
        remembered = draft.remembered; name = draft.name; catalogNotes = draft.catalogNotes
        purchaseNotes = draft.purchaseNotes; quantity = draft.quantity
        urgency = NeedUrgency(rawValue: draft.urgency) ?? .normal
        categoryID = draft.categoryID; storeIDs = draft.storeIDs; anyStore = draft.anyStore; personID = draft.personID
        catalogSearch = draft.catalogSearch; selectedCatalogItemID = draft.selectedCatalogItemID
    }
}
