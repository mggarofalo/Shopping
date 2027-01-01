import ShoppingCore
import ShoppingStore
import SwiftUI

/// One entry of my cart: the item, which a tap takes back out of the cart, or the Already
/// purchased notice when someone else's checkout took it first.
struct CartRow: View {
    let row: Row

    @Environment(HomeState.self) private var state
    @State private var refusal: Refusal?

    var body: some View {
        if let buyer = row.alreadyPurchasedBy {
            notice(buyer: buyer)
        } else {
            Button {
                run(.uncart(item: row.id))
            } label: {
                HStack(spacing: 12) {
                    RowControlIcon(systemName: "checkmark.circle.fill", on: true)
                        .accessibilityHidden(true)
                    ItemRow(row: row)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .listRowInsets(.vertical, 0)
            .accessibilityHint("Moves it back to the list")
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

    private func run(_ command: Command) {
        do {
            try state.run(command)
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
