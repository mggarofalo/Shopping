import ShoppingCore
import ShoppingStore
import SwiftUI

/// My cart on the Watch. A tap on a row moves the item back to the list. One `Check out`
/// takes everything the cart holds off the list; right after it, and only then, the bar
/// offers to undo it.
struct WatchCartView: View {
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
                        if let buyer = row.alreadyPurchasedBy {
                            notice(row, buyer: buyer)
                        } else {
                            Button {
                                run(.uncart(item: row.id))
                            } label: {
                                WatchRow(row: row, inCart: true)
                            }
                            .accessibilityHint("Moves it back to the list")
                        }
                    }
                }
            }
        }
        .overlay {
            switch state.cart.empty {
            case .nothingHere:
                ContentUnavailableView("Your cart is empty", systemImage: "cart")
            case .nothingMatches:
                ContentUnavailableView("Nothing from this store", systemImage: "storefront")
            case nil:
                EmptyView()
            }
        }
        .toolbar {
            if let checkedOut, state.undoTitle == checkedOut {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Undo \(checkedOut)", systemImage: "arrow.uturn.backward") {
                        state.undo()
                        self.checkedOut = nil
                    }
                }
            }
            // The chosen store narrows the rows above, never what is checked out.
            if state.checkoutCount > 0 {
                ToolbarItem(placement: .bottomBar) {
                    Button("Check out (\(state.checkoutCount))", action: checkOut)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .onDisappear { checkedOut = nil }
        .refusalAlert($refusal)
    }

    /// The only place the app says who bought an item.
    private func notice(_ row: Row, buyer: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(row.name)
            Text("Already purchased by \(buyer)").font(.footnote).foregroundStyle(.secondary)
            // Bordered buttons each take their own tap inside a list row. The two do not fit side by side.
            Button("Remove") { run(.uncart(item: row.id)) }
            Button("Buy anyway") { run(.buyAnyway(item: row.id)) }
        }
        .buttonStyle(.bordered)
    }

    private func checkOut() {
        do {
            try state.run(.checkout)
            checkedOut = state.undoTitle
        } catch {
            refusal = error
        }
    }

    private func run(_ command: Command) {
        do {
            try state.run(command)
        } catch {
            refusal = error
        }
    }
}

#Preview("Cart") {
    NavigationStack { WatchCartView() }.previewHome()
}

#if DEBUG
#Preview("Already purchased") {
    NavigationStack { WatchCartView() }.environment(CartPreview.alreadyPurchased)
}
#endif
