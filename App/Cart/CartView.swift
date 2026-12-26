import ShoppingCore
import ShoppingStore
import SwiftUI

/// In my cart: my carted items by category, under the list's store and search, with one
/// `Check out` action for everything the cart holds.
struct CartView: View {
    @Environment(HomeState.self) private var state
    @State private var refusal: Refusal?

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
        .overlay {
            switch state.cart.empty {
            case .nothingHere:
                ContentUnavailableView(
                    "Your cart is empty", systemImage: "cart",
                    description: Text("Items you add to your cart on the list show here.")
                )
            case .nothingMatches:
                NothingMatches(place: "in my cart")
            case nil:
                EmptyView()
            }
        }
        .safeAreaInset(edge: .bottom) {
            // The store, search and filters narrow the rows above, never what is checked out.
            // With nothing to take off the list there is no checkout: notices leave by Remove.
            if state.checkoutCount > 0 {
                Button(action: checkOut) {
                    Text("Check out (\(state.checkoutCount))").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                // The accent is light in dark mode, for text and icons; a fill needs white text to read.
                .tint(Color(.accentFill))
                .controlSize(.large)
                .padding()
            }
        }
        .refusalAlert($refusal)
    }

    private func checkOut() {
        do {
            try state.run(.checkout)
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
