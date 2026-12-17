import SwiftUI

/// A request to edit one grocery's quantity, captured from its row when `N×` was tapped.
struct GroceryQuantityRequest: Identifiable, Equatable {
    let id = UUID()
    let needID: UUID
    let itemName: String
    let quantity: Int64?
    let revision: Int64

    init(needID: UUID, itemName: String, quantity: Int64?, revision: Int64) {
        self.needID = needID
        self.itemName = itemName
        self.quantity = quantity
        self.revision = revision
    }

    /// Whether `Done` can write. `currentRevision` is the grocery's revision while it is still
    /// on the list and nil once it has left; the sheet stays open either way.
    func canSave(currentRevision: Int64?, writePending: Bool) -> Bool {
        currentRevision == revision && !writePending
    }

    /// The grocery changed or left the list since the sheet opened.
    func itemChanged(currentRevision: Int64?) -> Bool {
        currentRevision != revision
    }
}

/// The quick quantity sheet. Its screen presents it, so it outlives the row it came from.
struct GroceryQuantitySheet: View {
    let request: GroceryQuantityRequest
    /// The grocery's current revision on the list; nil once it has left the list.
    let currentRevision: Int64?
    let writePending: Bool
    let onSave: (Int64?) -> Void

    var body: some View {
        ShoppingQuantityEditor(
            itemName: request.itemName,
            quantity: request.quantity,
            actionAvailable: !writePending && currentRevision != nil,
            itemChanged: request.itemChanged(currentRevision: currentRevision),
            onSave: onSave
        )
    }
}

#Preview("Quantity") {
    GroceryQuantitySheet(
        request: GroceryQuantityRequest(needID: UUID(), itemName: "Eggs", quantity: 2, revision: 1),
        currentRevision: 1, writePending: false, onSave: { _ in }
    )
}

#Preview("Grocery left the list") {
    GroceryQuantitySheet(
        request: GroceryQuantityRequest(needID: UUID(), itemName: "Eggs", quantity: 2, revision: 1),
        currentRevision: nil, writePending: false, onSave: { _ in }
    )
}
