import ShoppingStore
import SwiftUI

/// The three tabs. Each feature view is the content of a navigation stack this view owns.
struct RootView: View {
    @Environment(HomeState.self) private var state
    @Environment(Invitations.self) private var invitations
    @Environment(Navigation.self) private var navigation
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = AppTab.groceries

    var body: some View {
        @Bindable var invitations = invitations
        TabView(selection: $tab) {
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
        .onChange(of: navigation.arrivals, initial: true) {
            switch navigation.destination {
            case .addField: tab = .groceries
            case .catalogSearch, .catalogMatches: tab = .catalog
            case nil: break
            }
        }
        .onChange(of: scenePhase) {
            // Launch already discards expired one-time items; this covers a return from the background.
            guard scenePhase == .active else { return }
            state.discardExpiredOneTimeItems()
            // The other members' changes or, in no Home, the Home this iCloud account is in.
            // A failure is in the log; pull to refresh says it.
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
    @Environment(\.isWide) private var isWide
    @State private var showsCart = false

    var body: some View {
        @Bindable var state = state
        Group {
            if showsCart {
                CartView()
            } else {
                GroceryListView()
            }
        }
        .searchable(text: $state.filter.search, prompt: showsCart ? "Search my cart" : "Search the list")
        .toolbar {
            // A wide window's bar has the tabs in its middle, and would put the switch on a row of its own.
            ToolbarItem(placement: isWide ? .topBarLeading : .principal) {
                Picker("Show", selection: $showsCart) {
                    Image(systemName: "list.bullet").accessibilityLabel("List").tag(false)
                    Image(systemName: state.cart.total > 0 ? "cart.fill" : "cart")
                        .accessibilityLabel("In my cart").tag(true)
                }
                .pickerStyle(.segmented)
                // At the bar's edge a segmented control is given a button's room unless it keeps its own.
                .fixedSize()
            }
            ToolbarItem(placement: .topBarTrailing) { FilterMenu() }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: navigation.arrivals, initial: true) {
            if navigation.destination == .addField { showsCart = false }
        }
    }
}

private enum AppTab: Hashable {
    case groceries, catalog, settings
}

#Preview {
    RootView().previewHome().environment(Invitations()).environment(Navigation())
}
