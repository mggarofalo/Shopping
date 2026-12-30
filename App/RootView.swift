import ShoppingStore
import SwiftUI

/// The three tabs. Each feature view is the content of a navigation stack this view owns.
struct RootView: View {
    @Environment(HomeState.self) private var state
    @Environment(Invitations.self) private var invitations
    @Environment(Navigation.self) private var navigation
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var invitations = invitations
        @Bindable var navigation = navigation
        TabView(selection: $navigation.tab) {
            Tab("Groceries", systemImage: "list.bullet", value: .groceries) {
                NavigationStack { GroceriesTab() }
            }
            Tab("Catalog", systemImage: "books.vertical", value: .catalog) {
                NavigationStack { CatalogView() }
            }
            Tab("Settings", systemImage: "gearshape", value: .settings) {
                NavigationStack { SettingsView() }
            }
        }
        .onChange(of: scenePhase) {
            // Launch already discards expired one-time items; this covers a return from the background.
            guard scenePhase == .active else { return }
            state.discardExpiredOneTimeItems()
            // The other members' changes. A failure is in the log; pull to refresh says it.
            Task { try? await state.refresh() }
        }
        .sharingFailureAlert($invitations.failure)
        .saveErrorAlert()
    }
}

/// The Groceries tab: the list, or In my cart, one tap apart. The store, the category filter
/// and the search narrow both, so their controls sit here, in the bar above whichever is showing.
struct GroceriesTab: View {
    @Environment(HomeState.self) private var state
    @Environment(Navigation.self) private var navigation

    var body: some View {
        @Bindable var state = state
        @Bindable var navigation = navigation
        let showsCart = navigation.showsCart
        Group {
            if showsCart {
                CartView()
            } else {
                GroceryListView()
            }
        }
        .searchable(text: $state.filter.search, prompt: showsCart ? "Search my cart" : "Search the list")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Show", selection: $navigation.showsCart) {
                    Image(systemName: "list.bullet").accessibilityLabel("List").tag(false)
                    Image(systemName: state.cart.total > 0 ? "cart.fill" : "cart")
                        .accessibilityLabel("In my cart").tag(true)
                }
                .pickerStyle(.segmented)
            }
            ToolbarItem(placement: .topBarTrailing) { FilterMenu() }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    RootView().previewHome().environment(Invitations()).environment(Navigation())
}
