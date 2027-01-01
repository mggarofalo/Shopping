import ShoppingCore
import ShoppingStore
import SwiftUI

/// One catalog item: a leading button that shows whether it is on the list and adds or
/// removes it, then the item itself, which opens the form.
struct CatalogRow: View {
    let row: Row
    let toggle: () -> Void
    let edit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: toggle) {
                RowControlIcon(systemName: row.onList ? "checkmark.circle.fill" : "plus.circle", on: row.onList)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(row.onList ? "Remove \(row.name) from the list" : "Add \(row.name) to the list")

            Button(action: edit) {
                ItemRow(row: row).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(row.onList ? "On the list. Opens the item." : "Opens the item.")
        }
        .listRowInsets(.vertical, 0)
    }
}

#Preview {
    CatalogRowPreview().previewHome()
}

private struct CatalogRowPreview: View {
    @Environment(HomeState.self) private var state

    var body: some View {
        List(state.catalog.flatMap(\.rows).prefix(8)) { CatalogRow(row: $0, toggle: {}, edit: {}) }
    }
}
