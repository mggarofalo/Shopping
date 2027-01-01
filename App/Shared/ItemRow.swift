import ShoppingCore
import SwiftUI
#if DEBUG
import ShoppingFixtures
#endif

/// One item as the list, In my cart and the catalog show it: name, quantity, notes, person,
/// a one-time marking, who else has it in their cart, and, for an item that names stores,
/// the store summary, trailing or, at accessibility text sizes, underneath.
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
            if row.storeRestricted {
                Text(row.storeSummary)
                    .lineLimit(stacked ? 2 : 1)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.name)
        .accessibilityValue(spoken)
    }

    /// The second line: the notes, the person, other members' carts.
    private var details: String {
        (row.notes + [row.person ?? ""] + row.cartedBy.map { "In \($0)’s cart" })
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private var spoken: String {
        let parts = [
            row.oneTime ? "One-time" : "",
            row.quantity.map { "Quantity \($0)" } ?? "",
            details,
            row.storeSummary,
        ]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// The icon of the button that leads a row. Its frame is the row's height, so the row is
/// no taller than a finger needs; the row itself has no vertical insets. Only an icon that
/// is `on` takes the accent: an empty circle is furniture, a filled one is the signal. Off is
/// the label grey itself, not a shade of the button's tint, which all but vanishes in dark mode.
struct RowControlIcon: View {
    let systemName: String
    let on: Bool

    var body: some View {
        Image(systemName: systemName)
            .font(.title3)
            .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary))
            .frame(minWidth: 32, minHeight: 44)
    }
}

extension View {
    /// How the list, In my cart and the catalog show their rows: on one left edge, with no card
    /// around a category, and in one column when the window is wide. The style is `grouped` on a ground the colour of its
    /// rows, not `plain`: a plain list took about 9 ms longer to show an added row (Debug,
    /// simulator; SHOPPING-571).
    func itemListStyle() -> some View {
        listStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Color(.secondarySystemGroupedBackground))
            .listSectionSpacing(.compact)
            .scrollEdgeEffectStyle(.hard, for: .bottom)
            .environment(\.defaultMinListRowHeight, 44)
            .readableColumn()
    }
}

extension ItemRow {
    /// Every listed row of the preview Home, for previewing row layouts.
    @ViewBuilder static var previewRows: some View {
        #if DEBUG
        ForEach(Fixture.typical.home.listContent().sections.flatMap(\.rows)) { ItemRow(row: $0) }
        #endif
    }
}

#Preview {
    List { ItemRow.previewRows }.previewHome()
}
