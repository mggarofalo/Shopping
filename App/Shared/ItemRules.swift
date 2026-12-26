import ShoppingCore
import ShoppingStore
import SwiftUI

/// The category of an item, for a form row.
struct CategoryPicker: View {
    @Binding var selection: String?

    @Environment(HomeState.self) private var state

    var body: some View {
        Picker("Category", selection: $selection) {
            Text(RowSection.uncategorizedTitle).tag(String?.none)
            ForEach(state.categories) { Text($0.name).tag(String?.some($0.id)) }
        }
        .accessibilityIdentifier("Item category")
    }
}

/// The stores an item may be bought at, as a form section with the rule they add up to.
struct StoresSection: View {
    @Binding var stores: [String]

    @Environment(HomeState.self) private var state

    var body: some View {
        Section {
            ForEach(state.stores) { Toggle($0.name, isOn: chosen([$0.id])) }
            if !unknownStores.isEmpty {
                Toggle("Unknown store", isOn: chosen(unknownStores))
            }
        } header: {
            Text("Stores")
        } footer: {
            Text(rule)
        }
    }

    /// Stores the item names that Settings no longer has, as an import can leave behind.
    private var unknownStores: [String] {
        stores.filter { id in !state.stores.contains { $0.id == id } }
    }

    private var rule: String {
        switch stores.count {
        case 0: "Any store: shown whichever store is selected."
        case 1: "Only buy here: shown at this store, hidden at the others."
        default: "Can buy here: shown at these stores, hidden at the others."
        }
    }

    private func chosen(_ ids: [String]) -> Binding<Bool> {
        Binding {
            ids.allSatisfy(stores.contains)
        } set: { isOn in
            stores.removeAll(where: ids.contains)
            if isOn { stores += ids }
        }
    }
}

#Preview {
    @Previewable @State var category: String?
    @Previewable @State var stores: [String] = []
    Form {
        CategoryPicker(selection: $category)
        StoresSection(stores: $stores)
    }
    .previewHome()
}
