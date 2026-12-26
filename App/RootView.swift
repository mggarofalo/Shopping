import ShoppingStore
import SwiftUI

/// The three tabs. Each feature view is the content of a navigation stack this view owns.
struct RootView: View {
    @Environment(HomeState.self) private var state
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var state = state
        TabView {
            Tab("Groceries", systemImage: "list.bullet") {
                NavigationStack { GroceriesTab() }
            }
            Tab("Catalog", systemImage: "books.vertical") {
                NavigationStack { CatalogView() }
            }
            Tab("Settings", systemImage: "gearshape") {
                NavigationStack { SettingsView() }
            }
        }
        .onChange(of: scenePhase) {
            // Launch already discards expired one-time items; this covers a return from the background.
            if scenePhase == .active { state.discardExpiredOneTimeItems() }
        }
        .alert("That change could not be saved", isPresented: $state.saveError.isPresent()) {
            Button("OK") {}
        } message: {
            Text(state.saveError ?? "")
        }
    }
}

/// The Groceries tab: the list, or In my cart, one tap apart.
struct GroceriesTab: View {
    @State private var showsCart = false

    var body: some View {
        Group {
            if showsCart {
                CartView()
            } else {
                GroceryListView()
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Show", selection: $showsCart) {
                    Text("List").tag(false)
                    Text("In my cart").tag(true)
                }
                .pickerStyle(.segmented)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .undoToolbar()
    }
}

#Preview {
    RootView().previewHome()
}
