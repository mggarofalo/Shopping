import ShoppingCore
import ShoppingStore
import SwiftUI

/// In my cart: my carted items by category, under the list's store and search, with one
/// `Check out` action for everything the cart holds. Right after a checkout, and only then,
/// the navigation bar offers to undo it.
struct CartView: View {
    @Environment(HomeState.self) private var state
    @State private var refusal: Refusal?
    /// The title of the checkout just made here. Undo is offered while it is still the newest
    /// change and this view has stayed on screen.
    @State private var checkedOut: String?

    var body: some View {
        List {
            ForEach(state.cart.sections) { section in
                Section(section.title) {
                    ForEach(section.rows) { row in
                        CartRow(row: row)
                    }
                }
            }
        }
        .itemListStyle()
        .refreshesHome()
        .overlay {
            switch state.cart.empty {
            case .nothingHere:
                ContentUnavailableView("Your cart is empty", systemImage: "cart")
            case .nothingMatches:
                NothingMatches()
            case nil:
                EmptyView()
            }
        }
        .safeAreaBar(edge: .bottom) {
            // The store, search and filters narrow the rows above, never what is checked out.
            // With nothing to take off the list there is no checkout: notices leave by Remove.
            if state.checkoutCount > 0 {
                Button(action: checkOut) {
                    Text("Check out (\(state.checkoutCount))").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                // The accent is light in dark mode, for text and icons; a fill needs white text to read.
                .tint(Color(.accentFill))
                .controlSize(.large)
                .padding(.horizontal)
                .padding(.bottom, 8)
                .readableWidth()
            }
        }
        .toolbar {
            if let checkedOut, state.undoTitle == checkedOut {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Undo \(checkedOut)", systemImage: "arrow.uturn.backward") {
                        state.undo()
                        self.checkedOut = nil
                    }
                    .accessibilityIdentifier("Undo")
                }
            }
        }
        .onDisappear { checkedOut = nil }
        .refusalAlert($refusal)
    }

    private func checkOut() {
        do {
            try state.run(.checkout)
            checkedOut = state.undoTitle
        } catch {
            refusal = error
        }
    }
}

#Preview("Cart") {
    NavigationStack { CartView() }.previewHome()
}

#if DEBUG
#Preview("Already purchased") {
    NavigationStack { CartView() }.environment(CartPreview.alreadyPurchased)
}
#endif
