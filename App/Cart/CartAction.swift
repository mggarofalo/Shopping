import ShoppingCore
import ShoppingStore
import SwiftUI

extension View {
    /// The grocery list calls this on every row. It puts a control at the row's leading edge
    /// that moves the item to my cart, and the same action on the leading swipe. The row's
    /// tap and its trailing swipe edge are left to the list.
    func cartAction(for row: Row) -> some View {
        modifier(CartControl(row: row, inCart: false))
    }
}

/// The leading control and leading swipe of a row: into my cart from the list, back to the
/// list from my cart.
struct CartControl: ViewModifier {
    let row: Row
    let inCart: Bool

    @Environment(HomeState.self) private var state
    @State private var refusal: Refusal?

    func body(content: Content) -> some View {
        HStack(spacing: 12) {
            Button(action: move) {
                Image(systemName: inCart ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .frame(minWidth: 32, minHeight: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(inCart ? "Move \(row.name) back to the list" : "Add \(row.name) to my cart")
            content
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button(
                inCart ? "Back to list" : "Add to my cart",
                systemImage: inCart ? "cart.badge.minus" : "cart.badge.plus",
                action: move
            )
            .tint(inCart ? .gray : .accentColor)
        }
        .refusalAlert($refusal)
    }

    private func move() {
        do {
            try state.run(inCart ? .uncart(item: row.id) : .cart(item: row.id))
        } catch {
            refusal = error
        }
    }
}

#Preview {
    List { ItemRow.previewRows }.previewHome()
}
