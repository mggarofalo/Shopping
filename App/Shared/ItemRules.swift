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

/// The stores an item may be bought at: a menu of the Home's stores, any number of them
/// chosen, labelled with what they add up to (`Any store`, or the chosen names). A form row
/// and the add bar's options both hold one.
struct StoresMenu: View {
    @Binding var stores: [String]

    @Environment(HomeState.self) private var state

    var body: some View {
        Menu {
            ForEach(state.stores) { Toggle($0.name, isOn: chosen([$0.id])) }
            if !unknownStores.isEmpty {
                Toggle("Unknown store", isOn: chosen(unknownStores))
            }
        } label: {
            LabeledContent("Stores", value: state.home.storeSummary(of: stores))
        }
        // Choosing several stores is one visit to the menu.
        .menuActionDismissBehavior(.disabled)
        .tint(.primary)
        .accessibilityLabel("Stores")
        .accessibilityValue(state.home.storeSummary(of: stores))
        .accessibilityIdentifier("Item stores")
    }

    /// Stores the item names that Settings no longer has, as an import can leave behind.
    private var unknownStores: [String] {
        stores.filter { id in !state.stores.contains { $0.id == id } }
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
        StoresMenu(stores: $stores)
    }
    .previewHome()
}
