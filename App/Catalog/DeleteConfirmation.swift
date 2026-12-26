import ShoppingStore
import SwiftUI

/// A catalog item the shopper asked to delete and has not yet confirmed.
struct ItemDeletion {
    let item: String
    let name: String
}

extension View {
    /// Asks before deleting a catalog item, then deletes it. Undo brings it back.
    func deleteConfirmation(_ deletion: Binding<ItemDeletion?>, then done: @escaping () -> Void = {}) -> some View {
        modifier(DeleteConfirmation(deletion: deletion, done: done))
    }
}

private struct DeleteConfirmation: ViewModifier {
    @Environment(HomeState.self) private var state
    @Binding var deletion: ItemDeletion?
    let done: () -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Delete “\(deletion?.name ?? "")”?", isPresented: $deletion.isPresent(), titleVisibility: .visible,
            presenting: deletion
        ) { deletion in
            Button("Delete Item", role: .destructive) {
                // The only refusal is that the item is already gone, which is what was asked for.
                _ = try? state.run(.deleteItem(item: deletion.item))
                done()
            }
        } message: { _ in
            Text("It leaves the catalog, the list and every cart.")
        }
    }
}
