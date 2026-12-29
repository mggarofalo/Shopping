import ShoppingCore
import ShoppingStore
import SwiftUI

extension View {
    /// The grocery list calls this on every row. It puts a control at the row's leading edge
    /// that moves the item to my cart, and the same action on the leading swipe. The row's
    /// tap and its trailing swipe edge are left to the list.
    func cartAction(for row: Row) -> some View {
        modifier(CartControl(row: row))
    }
}

/// The leading control and leading swipe of a list row: into my cart.
private struct CartControl: ViewModifier {
    let row: Row

    @Environment(HomeState.self) private var state
    @State private var refusal: Refusal?

    func body(content: Content) -> some View {
        HStack(spacing: 12) {
            Button(action: cart) {
                RowControlIcon(systemName: "circle", on: false)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Add \(row.name) to my cart")
            content
        }
        .listRowInsets(.vertical, 0)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button("Add to my cart", systemImage: "cart.badge.plus", action: cart).tint(.accentColor)
        }
        .refusalAlert($refusal)
    }

    private func cart() {
        do {
            try state.run(.cart(item: row.id))
        } catch {
            refusal = error
        }
    }
}

#Preview {
    List { ItemRow.previewRows }.previewHome()
}
