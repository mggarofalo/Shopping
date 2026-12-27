import ShoppingCore
import SwiftUI

/// One item on the Watch: its name and quantity, and under them whatever else it has, on
/// one quiet line that wraps: notes, person, other members' carts, and its stores when it
/// names any. VoiceOver reads the name as the label and the rest as the value.
struct WatchRow: View {
    let row: Row
    let inCart: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: inCart ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(inCart ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            VStack(alignment: .leading, spacing: 2) {
                if let quantity = row.quantity {
                    Text("\(row.name) \(Text("× \(quantity)").foregroundStyle(.secondary))")
                } else {
                    Text(row.name)
                }
                if !details.isEmpty {
                    Text(details).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.name)
        .accessibilityValue(spoken)
    }

    private var details: String {
        let parts = row.notes + [row.person ?? ""] + row.cartedBy.map { "In \($0)’s cart" }
            + [row.storeRestricted ? row.storeSummary : ""]
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var spoken: String {
        let parts = [row.quantity.map { "Quantity \($0)" } ?? "", details, row.storeRestricted ? "" : row.storeSummary]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

#if DEBUG
#Preview {
    List {
        ForEach(CartPreview.alreadyPurchased.list.sections.flatMap(\.rows)) { WatchRow(row: $0, inCart: false) }
    }
}
#endif
