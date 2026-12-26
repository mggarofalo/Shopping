import ShoppingCore
import ShoppingStore
import SwiftUI

/// One entry of my cart: the item, with a quantity stepper shown by a tap, or the Already
/// purchased notice when someone else's checkout took it first.
struct CartRow: View {
    let row: Row

    @Environment(HomeState.self) private var state
    @State private var refusal: Refusal?
    @State private var showsQuantity = false
    /// Whether the quantity has been stepped since the control was shown: the later steps
    /// of that run join the first one's undo step.
    @State private var stepped = false

    var body: some View {
        if let buyer = row.alreadyPurchasedBy {
            notice(buyer: buyer)
        } else {
            VStack(alignment: .leading) {
                // A tap on the row shows its quantity control in place; a row has no room to keep one out.
                Button {
                    showsQuantity.toggle()
                    stepped = false
                } label: {
                    ItemRow(row: row).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint(row.onList ? "Shows or hides the quantity control" : "")
                // An entry kept by Buy anyway while the item is off the list has no quantity to change.
                if showsQuantity, row.onList {
                    Stepper("Quantity", value: quantity, in: Listing.quantityRange)
                        .accessibilityValue("\(quantity.wrappedValue)")
                }
            }
            .modifier(CartControl(row: row, inCart: true))
            // The edge a list row uses for removing: here that is leaving the cart.
            .swipeActions(edge: .trailing) {
                Button("Back to list", systemImage: "cart.badge.minus") { run(.uncart(item: row.id)) }
            }
            .refusalAlert($refusal)
        }
    }

    /// The only place the app says who bought an item.
    private func notice(buyer: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ItemRow(row: row)
            Label("Already purchased by \(buyer)", systemImage: "bag")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button("Remove") { run(.uncart(item: row.id)) }
                Button("Buy anyway") { run(.buyAnyway(item: row.id)) }
            }
            // Bordered buttons each take their own tap inside a list row.
            .buttonStyle(.bordered)
        }
        .refusalAlert($refusal)
    }

    /// No quantity reads as 1, so the first step up gives 2.
    private var quantity: Binding<Int> {
        Binding {
            row.quantity ?? 1
        } set: { new in
            guard let listing = state.home.items[row.id]?.listing else { return }
            var edit = ListingEdit(listing)
            edit.quantity = new
            run(.editListing(item: row.id, edit), extendingUndo: stepped)
            stepped = true
        }
    }

    private func run(_ command: Command, extendingUndo: Bool = false) {
        do {
            try state.run(command, extendingUndo: extendingUndo)
        } catch {
            refusal = error
        }
    }
}

#if DEBUG
#Preview {
    List {
        ForEach(CartPreview.alreadyPurchased.cart.sections.flatMap(\.rows)) { CartRow(row: $0) }
    }
    .environment(CartPreview.alreadyPurchased)
}
#endif
