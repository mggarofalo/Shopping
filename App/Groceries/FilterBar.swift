import ShoppingCore
import ShoppingStore
import SwiftUI

/// The store picker and the filters, above the list and In my cart. They only narrow what
/// is shown; the search field is the navigation bar's.
struct FilterBar: View {
    @Environment(HomeState.self) private var state

    var body: some View {
        @Bindable var state = state
        ScrollView(.horizontal) {
            HStack {
                Menu {
                    Picker("Store", selection: $state.filter.store) {
                        Text("All stores").tag(String?.none)
                        ForEach(state.stores) { Text($0.name).tag(String?.some($0.id)) }
                    }
                } label: {
                    Label(title(of: state.filter.store, in: state.stores) ?? "All stores", systemImage: "storefront")
                }
                .accessibilityIdentifier("Store filter")
                Menu {
                    Picker("Category", selection: $state.filter.category) {
                        Text("All categories").tag(String?.none)
                        ForEach(state.categories) { Text($0.name).tag(String?.some($0.id)) }
                        Text(RowSection.uncategorizedTitle).tag(String?.some(RowSection.uncategorizedID))
                    }
                } label: {
                    Label(categoryTitle, systemImage: "tag")
                }
                .accessibilityIdentifier("Category filter")
                Toggle("Urgent", systemImage: "exclamationmark.circle", isOn: $state.filter.urgentOnly)
                    .toggleStyle(.button)
                    .accessibilityIdentifier("Urgent filter")
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
        }
        .scrollIndicators(.hidden)
        .buttonStyle(.bordered)
        .controlSize(.small)
        .background(.bar)
    }

    private var categoryTitle: String {
        if state.filter.category == RowSection.uncategorizedID { return RowSection.uncategorizedTitle }
        return title(of: state.filter.category, in: state.categories) ?? "All categories"
    }

    private func title(of id: String?, in rows: [SettingsRow]) -> String? {
        rows.first { $0.id == id }?.name
    }
}

#Preview {
    Color.clear.safeAreaInset(edge: .top) { FilterBar() }.previewHome()
}
