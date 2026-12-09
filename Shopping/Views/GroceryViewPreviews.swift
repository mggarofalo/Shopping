import CoreData
import SwiftUI
import UIKit

extension UIColor {
    /// Each custom colour has a stronger variant for Increase Contrast, as the accent asset does.
    static let grocerySecondary = UIColor { traits in
        let high = traits.accessibilityContrast == .high
        return traits.userInterfaceStyle == .dark
            ? UIColor(white: high ? 0.88 : 0.75, alpha: 1)
            : UIColor(white: high ? 0.22 : 0.35, alpha: 1)
    }

    static let groceryUrgent = UIColor { traits in
        let high = traits.accessibilityContrast == .high
        return traits.userInterfaceStyle == .dark
            ? (high ? UIColor(red: 1.00, green: 0.72, blue: 0.48, alpha: 1)
                    : UIColor(red: 0.95, green: 0.58, blue: 0.30, alpha: 1))
            : (high ? UIColor(red: 0.45, green: 0.12, blue: 0.03, alpha: 1)
                    : UIColor(red: 0.60, green: 0.20, blue: 0.07, alpha: 1))
    }
}

extension Color {
    static let grocerySecondary = Color(uiColor: .grocerySecondary)
    static let groceryUrgent = Color(uiColor: .groceryUrgent)

    // The app's global accent and explicit selection styling share this
    // adaptive asset so native controls never fall back to a separate blue.
    static let groceryAccent = Color("AccentColor")
}

private struct AddGroceryPreview: View {
    @Environment(\.persistenceSelection) private var selection
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores: FetchedResults<Store>

    var body: some View {
        let store = stores.first { $0.name == "Costco" && !$0.isArchived }
        OneTimeGrocerySheet(
            scope: GroceryAddScope(
                householdID: selection.householdID,
                listID: selection.listID,
                selectedStoreID: store?.id,
                selectedStoreName: store?.name
            ),
            onSaved: {}
        )
    }
}

private struct GroceryFiltersPreview: View {
    @Environment(\.persistenceSelection) private var selection
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores: FetchedResults<Store>
    @FetchRequest(fetchRequest: NavigationFetchRequests.categories()) private var categories: FetchedResults<Category>
    @StateObject private var navigation = GroceryNavigationState()

    var body: some View {
        GroceryFiltersView(
            navigation: navigation,
            stores: stores.filter { $0.household?.id == selection.householdID && !$0.isArchived },
            categories: categories.filter { $0.household?.id == selection.householdID },
            onReset: { navigation.resetFilters() }
        )
    }
}

private struct CompactCostcoPreview: View {
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores: FetchedResults<Store>
    @StateObject private var navigation = GroceryNavigationState()

    var body: some View {
        GroceriesView(navigation: navigation)
            .onAppear {
                if let costco = stores.first(where: { $0.name == "Costco" && !$0.isArchived }) {
                    navigation.selectStore(costco.id)
                }
            }
    }
}

#Preview("Add one-time item · Costco") { ShoppingPreviewHost(.populated) { AddGroceryPreview() } }
#Preview("Add one-time item · unavailable") {
    OneTimeGrocerySheet(
        scope: GroceryAddScope(householdID: nil, listID: nil, selectedStoreID: nil, selectedStoreName: nil),
        onSaved: {}
    )
}
#Preview("Grocery filters") { ShoppingPreviewHost(.populated) { GroceryFiltersPreview() } }
#Preview("Groceries in cart") {
    ShoppingPreviewHost(.populated) {
        NavigationStack { CartedGroceriesView(navigation: GroceryNavigationState()) }
    }
}
#Preview("Compact groceries · Costco") {
    ShoppingPreviewHost(.populated) { CompactCostcoPreview() }
}
#Preview("Recently cleared") { ShoppingPreviewHost(.populated) { NavigationStack { RecentlyClearedView() } } }
