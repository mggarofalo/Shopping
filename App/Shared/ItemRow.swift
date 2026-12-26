import ShoppingCore
import SwiftUI

/// One item as the list, In my cart and the catalog show it: name, quantity, notes, person,
/// an Urgent and a one-time marking, who else has it in their cart, and the store summary,
/// trailing or, at accessibility text sizes, underneath.
/// VoiceOver reads it as one element: the name as the label and everything else as the value.
struct ItemRow: View {
    let row: Row

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Side by side, large text leaves the name a column one letter wide.
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if row.urgent {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
                    }
                    Text(row.name)
                    if let quantity = row.quantity {
                        Text("× \(quantity)").foregroundStyle(.secondary)
                    }
                    if row.oneTime {
                        Image(systemName: "1.circle").foregroundStyle(.secondary)
                    }
                }
                if !details.isEmpty {
                    Text(details).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if !stacked {
                Spacer(minLength: 12)
            }
            HStack(spacing: 4) {
                if row.padlock {
                    Image(systemName: "lock.fill")
                }
                Text(row.storeSummary).lineLimit(stacked ? 2 : 1)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.name)
        .accessibilityValue(spoken)
    }

    /// The second line: this listing's note, the item's note, the person, other members' carts.
    private var details: String {
        ([row.listingNote, row.itemNote, row.person ?? ""] + row.cartedBy.map { "In \($0)’s cart" })
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private var spoken: String {
        let parts = [
            row.urgent ? "Urgent" : "",
            row.oneTime ? "One-time" : "",
            row.quantity.map { "Quantity \($0)" } ?? "",
            details,
            row.padlock ? "Only at \(row.storeSummary)" : row.storeSummary,
        ]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

#Preview {
    List { ItemRow.previewRows }.previewHome()
}
