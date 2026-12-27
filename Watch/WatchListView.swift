import ShoppingCore
import ShoppingStore
import SwiftUI

/// The Home's list for the store chosen on this Watch. A tap on a row moves the item to my
/// cart. The bar leads to the store picker and to my cart.
struct WatchListView: View {
    @Environment(HomeState.self) private var state
    @Environment(\.scenePhase) private var scenePhase
    @State private var refusal: Refusal?

    var body: some View {
        NavigationStack {
            List {
                ForEach(state.list.sections) { section in
                    Section(section.title) {
                        ForEach(section.rows) { row in
                            Button {
                                cart(row)
                            } label: {
                                WatchRow(row: row, inCart: false)
                            }
                            .accessibilityHint("Adds it to my cart")
                        }
                    }
                }
            }
            .overlay {
                switch state.list.empty {
                case .nothingHere:
                    ContentUnavailableView("The list is empty", systemImage: "checklist")
                case .nothingMatches:
                    ContentUnavailableView("Nothing to buy here", systemImage: "storefront")
                case nil:
                    EmptyView()
                }
            }
            .navigationTitle(storeName)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        StorePicker()
                    } label: {
                        Image(systemName: "storefront")
                    }
                    .accessibilityLabel("Store")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        WatchCartView()
                    } label: {
                        Image(systemName: state.cart.total > 0 ? "cart.fill" : "cart")
                    }
                    .accessibilityLabel("In my cart")
                }
            }
            .refusalAlert($refusal)
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { state.discardExpiredOneTimeItems() }
        }
        .saveErrorAlert()
    }

    private var storeName: String {
        state.stores.first { $0.id == state.filter.store }?.name ?? "All stores"
    }

    private func cart(_ row: Row) {
        do {
            try state.run(.cart(item: row.id))
        } catch {
            refusal = error
        }
    }
}

/// The stores of the Home and `All stores`. Choosing one goes back to the list.
struct StorePicker: View {
    @Environment(HomeState.self) private var state
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var state = state
        List {
            Picker("Store", selection: $state.filter.store) {
                Text("All stores").tag(String?.none)
                ForEach(state.stores) { Text($0.name).tag(String?.some($0.id)) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
        .onChange(of: state.filter.store) { dismiss() }
    }
}

#Preview("List") {
    WatchListView().previewHome()
}

#Preview("Stores") {
    NavigationStack { StorePicker() }.previewHome()
}
