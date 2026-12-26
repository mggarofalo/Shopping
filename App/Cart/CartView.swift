import ShoppingCore
import ShoppingStore
import SwiftUI

/// In my cart: my carted items by category, under the list's store and search, with one
/// `Check out` action for everything the cart holds.
struct CartView: View {
    @Environment(HomeState.self) private var state
    @State private var refusal: Refusal?

    var body: some View {
        @Bindable var state = state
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
                ContentUnavailableView("Nothing matches", systemImage: "line.3.horizontal.decrease")
            case nil:
                EmptyView()
            }
        }
        .searchable(text: $state.filter.search)
        .safeAreaInset(edge: .bottom) {
            // The store and the search narrow the rows above, never what is checked out.
            if state.cart.total > 0 {
                Button(action: checkOut) {
                    Text("Check out (\(state.checkoutCount))").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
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
