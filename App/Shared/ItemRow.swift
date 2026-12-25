import ShoppingCore
import SwiftUI

/// One item as the list, In my cart and the catalog show it: name, quantity, notes, person,
/// an Urgent marking, who else has it in their cart, and the trailing store summary.
/// VoiceOver reads it as one element: the name as the label and everything else as the value.
struct ItemRow: View {
    let row: Row

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if row.urgent {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
                    }
                    Text(row.name)
                    if let quantity = row.quantity {
                        Text("× \(quantity)").foregroundStyle(.secondary)
                    }
                }
                if !details.isEmpty {
                    Text(details).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            HStack(spacing: 4) {
                if row.padlock {
                    Image(systemName: "lock.fill")
                }
                Text(row.storeSummary).lineLimit(1)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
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
