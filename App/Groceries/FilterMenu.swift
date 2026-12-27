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
                ForEach(state.stores) { store in
                    // A menu draws the value under the name, and nothing when it is empty. It reads
                    // both to VoiceOver and ignores an accessibility label set here.
                    LabeledContent(store.name, value: need(state.storeNeeds[store.id]))
                        .tag(String?.some(store.id))
                }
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

    /// What is still to buy that names the store: `3 only here`, `1 here or elsewhere`, both on a line each, or nothing.
    private func need(_ need: StoreNeed?) -> String {
        guard let need else { return "" }
        return [need.only > 0 ? "\(need.only) only here" : nil, need.shared > 0 ? "\(need.shared) here or elsewhere" : nil]
            .compactMap(\.self).joined(separator: "\n")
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
