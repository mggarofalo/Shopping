import ShoppingCore
import SwiftUI

/// One item as the list, In my cart and the catalog show it: name, quantity, notes, person,
/// a one-time marking, who else has it in their cart, and the store summary,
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
        .padding(.vertical, 6)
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
            row.oneTime ? "One-time" : "",
            row.quantity.map { "Quantity \($0)" } ?? "",
            details,
            row.padlock ? "Only at \(row.storeSummary)" : row.storeSummary,
        ]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// The icon of the button that leads a row. Its frame is the row's height, so the row is
/// no taller than a finger needs; the row itself has no vertical insets.
struct RowControlIcon: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.title2)
            .frame(minWidth: 32, minHeight: 44)
    }
}

extension View {
    /// How the list, In my cart and the catalog show their rows: close together, under bars with a firm edge.
    func itemListStyle() -> some View {
        listSectionSpacing(.compact)
            .environment(\.defaultMinListRowHeight, 44)
            .scrollEdgeEffectStyle(.hard, for: .all)
    }
}

#Preview {
    List { ItemRow.previewRows }.previewHome()
}
