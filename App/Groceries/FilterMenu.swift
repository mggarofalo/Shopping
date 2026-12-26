import ShoppingCore
import ShoppingStore
import SwiftUI

/// The store picker and the category filter of the list and In my cart, as one menu in the
/// navigation bar: an icon until something is selected, then the names of what is.
struct FilterMenu: View {
    @Environment(HomeState.self) private var state

    var body: some View {
        @Bindable var state = state
        Menu {
            Picker("Store", selection: $state.filter.store) {
                Text("All stores").tag(String?.none)
                ForEach(state.stores) { Text($0.name).tag(String?.some($0.id)) }
            }
            Picker("Category", selection: $state.filter.category) {
                Text("All categories").tag(String?.none)
                ForEach(state.categories) { Text($0.name).tag(String?.some($0.id)) }
                Text(RowSection.uncategorizedTitle).tag(String?.some(RowSection.uncategorizedID))
            }
            .pickerStyle(.menu)
        } label: {
            // What is selected, by name: it decides which rows show. With nothing selected, the icon.
            if selected.isEmpty {
                Image(systemName: "storefront")
            } else {
                Text(selected.joined(separator: " · "))
            }
        }
        .accessibilityLabel(selected.isEmpty ? "All stores" : selected.joined(separator: ", "))
        .accessibilityIdentifier("Filters")
    }

    /// The selected store's name and the category filter's, whichever are set.
    private var selected: [String] {
        let category = state.filter.category == RowSection.uncategorizedID
            ? RowSection.uncategorizedTitle
            : state.categories.first { $0.id == state.filter.category }?.name
        return [state.stores.first { $0.id == state.filter.store }?.name, category].compactMap(\.self)
    }
}

#Preview {
    NavigationStack {
        Color.clear.toolbar { ToolbarItem(placement: .topBarTrailing) { FilterMenu() } }
    }
    .previewHome()
}
