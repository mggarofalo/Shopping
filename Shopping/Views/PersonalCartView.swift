import CoreData
import SwiftUI

struct PersonalCartView: View {
    let cart: PersonalCartPresentation
    @ObservedObject var navigation: GroceryNavigationState
    var savedHome: SavedCartHomeDisplay? = nil
    @Environment(\.persistenceSelection) private var selection
    @Environment(\.shoppingToastCenter) private var toastCenter
    @Environment(\.persistencePresentation) private var presentation
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores: FetchedResults<Store>
    @FetchRequest(fetchRequest: NavigationFetchRequests.categories()) private var categories: FetchedResults<Category>
    @State private var sheet: PersonalCartSheet?
    @State private var error: String?
    @State private var isPreparingCheckout = false

    private var visibleEntries: [PersonalCartEntrySnapshot] {
        let activeIDs = Set(stores.filter { !$0.isArchived && $0.household?.id == cart.householdID }.map(\.id))
        let filter = PurchaseFilter(selectedStoreID: navigation.selectedStoreID,
            includedStoreIDs: navigation.includedStoreIDs, excludedStoreIDs: navigation.excludedStoreIDs)
        return cart.visibleEntries(filter: GroceryNeedFilter(purchase: filter, text: navigation.searchText,
            categoryID: navigation.categoryID, urgency: navigation.urgentOnly ? NeedUrgency.urgent.rawValue : nil),
            activeStoreIDs: activeIDs)
    }

    private var sections: [ItemCollectionSection<String, PersonalCartEntrySnapshot>] {
        let scoped = categories.filter { $0.household?.id == cart.householdID }
        let settingsOrder = CategoryGrouping.ordered(Array(scoped), household: scoped.first?.household)
        let ordered = settingsOrder.filter { !$0.isArchived } + settingsOrder.filter(\.isArchived)
        var remaining = visibleEntries
        var result: [ItemCollectionSection<String, PersonalCartEntrySnapshot>] = []
        for category in ordered {
            let entries = remaining.filter { $0.categoryID == category.id }
            if !entries.isEmpty { result.append(.init(id: category.id.uuidString, title: category.name, items: sorted(entries))) }
            remaining.removeAll { $0.categoryID == category.id }
        }
        for key in Set(remaining.map { $0.categoryID?.uuidString ?? "uncategorized" }).sorted() {
            let entries = remaining.filter { ($0.categoryID?.uuidString ?? "uncategorized") == key }
            result.append(.init(id: key, title: entries.first?.categoryName ?? "Uncategorized", items: sorted(entries)))
        }
        return result
    }

    var body: some View {
        List {
            if let savedHome {
                SavedCartHomeHeader(home: savedHome)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                HomeScopeControl(allowsSwitching: false)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            if cart.isSelected(in: selection), !cart.pendingLegacyReview.isEmpty {
                NavigationLink("Review old cart entries") { LegacyCartReviewView(cart: cart) }
                    .accessibilityIdentifier("shopping.personalCart.legacyReview")
            }
            if cart.isSelected(in: selection),
               let scopes = cart.recovery?.otherSavedScopes, !scopes.isEmpty {
                NavigationLink("Carts from other homes") {
                    PersonalRetainedCartsView(service: cart.service, includedScopes: scopes)
                }
                .accessibilityIdentifier("shopping.personalCart.otherHomes")
            }
            if cart.load == .loading {
                ProgressView("Loading cart…")
                    .accessibilityIdentifier("shopping.personalCart.loading")
            }
            if let message = cart.load.message { Text(message).foregroundStyle(.secondary) }
            if cart.load.hasReadCart, visibleEntries.isEmpty {
                Text("Your cart is empty in this view").foregroundStyle(.secondary)
            }
            CompactGrocerySections(sections: sections, itemID: \.id) { _, entry in
                Button { present(.item(entry)) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(entry.title).foregroundStyle(Color.primary)
                            Spacer()
                            if let quantity = entry.quantity {
                                Text("\(quantity)×").monospacedDigit().foregroundStyle(Color.secondary).fixedSize()
                                    .accessibilityLabel("Quantity \(quantity)")
                            }
                        }
                        if !entry.notes.isEmpty {
                            Text(entry.notes).font(.caption).foregroundStyle(Color.grocerySecondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .shoppingItemRow()
                }
                .disabled(isPending(entry))
                .accessibilityIdentifier("shopping.personalCart.item.\(entry.needID.uuidString)")
                .swipeActions {
                    // Destructive, so a full swipe collapses the row, which the presentation drops at once.
                    Button("Remove from cart", systemImage: "cart.badge.minus", role: .destructive) { remove(entry) }
                        .tint(.orange)
                        .disabled(isPending(entry))
                }
                .accessibilityAction(named: "Remove from cart") { remove(entry) }
            }
        }
        .shoppingItemList()
        .navigationTitle("My cart")
        .navigationBarTitleDisplayMode(.inline)
        .shoppingSearchable(text: $navigation.searchText, prompt: "Search groceries")
        .shoppingToastHost()
        // A pushed screen with a primary bottom action hides the tab bar; iOS 26 floats it over a bottom toolbar.
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if !visibleEntries.isEmpty {
                ToolbarItem(placement: .bottomBar) {
                    Button("Check out (\(visibleEntries.count))") { prepare(visibleEntries) }
                        .buttonStyle(.borderedProminent)
                        // Only local pending edits disable checkout; household sync state never does.
                        .disabled(isPreparingCheckout || visibleEntries.isEmpty ||
                            visibleEntries.contains(where: isPending))
                        .accessibilityIdentifier("shopping.personalCart.checkout")
                }
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .item(let entry):
                PersonalCartItemView(cart: cart, entry: entry, storeID: navigation.selectedStoreID,
                    storeName: stores.first { $0.id == navigation.selectedStoreID }?.name)
            case .checkout(let checkout):
                PersonalCheckoutView(cart: cart, token: checkout.token, storeName: checkout.storeName)
            }
        }
        .onAppear { cart.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .NSManagedObjectContextDidSave).receive(on: RunLoop.main)) { _ in cart.refresh() }
        .alert("Couldn’t update cart", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private func sorted(_ entries: [PersonalCartEntrySnapshot]) -> [PersonalCartEntrySnapshot] {
        entries.sorted {
            let comparison = $0.title.localizedStandardCompare($1.title)
            return comparison == .orderedSame ? $0.id.uuidString < $1.id.uuidString : comparison == .orderedAscending
        }
    }

    private func isPending(_ entry: PersonalCartEntrySnapshot) -> Bool {
        cart.isQuantityTransitionPending(entry.id) || cart.isCartTransitionPending(entry.needID)
    }

    private func remove(_ entry: PersonalCartEntrySnapshot) {
        guard !isPending(entry) else { return }
        let commit = cart.uncart(entry)
        Task {
            do { try await commit.value }
            catch { toastCenter?.show("Couldn’t remove \(entry.title) from your cart. \(error.localizedDescription)", duration: .attention) }
        }
    }

    /// One sheet at a time: a request while another is presented, or while a checkout is
    /// being prepared, is ignored.
    private func present(_ request: PersonalCartSheet) {
        guard sheet == nil, !isPreparingCheckout else { return }
        sheet = request
    }

    private func prepare(_ entries: [PersonalCartEntrySnapshot]) {
        guard sheet == nil, !isPreparingCheckout, !entries.contains(where: isPending) else { return }
        isPreparingCheckout = true
        let tokens = entries.map(\.token)
        let storeID = navigation.selectedStoreID
        let storeName = stores.first { $0.id == storeID }?.name
        let cart = self.cart, navigation = self.navigation, presentation = self.presentation
        Task {
            defer { isPreparingCheckout = false }
            do {
                // The store can change while the capture is read; that capture is dropped.
                guard let token = try await cart.prepareCheckout(tokens: tokens, in: cart.checkoutScope(storeID: storeID),
                    currentScope: { presentation?.isActive == false ? nil : cart.checkoutScope(storeID: navigation.selectedStoreID) })
                else { return }
                isPreparingCheckout = false
                present(.checkout(PersonalCheckoutSheet(token: token, storeName: storeName)))
            } catch { self.error = error.localizedDescription }
        }
    }
}

private struct SavedCartHomeHeader: View {
    let home: SavedCartHomeDisplay

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "house")
            Text(home.displayName)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Saved cart home")
        .accessibilityValue(home.displayName)
        .accessibilityIdentifier("shopping.personalCart.savedHome")
    }
}

/// The cart screen's only sheet.
enum PersonalCartSheet: Identifiable {
    case item(PersonalCartEntrySnapshot)
    case checkout(PersonalCheckoutSheet)

    var id: String {
        switch self {
        case .item(let entry): "item.\(entry.id.uuidString)"
        case .checkout(let checkout): "checkout.\(checkout.id.uuidString)"
        }
    }
}

struct PersonalCheckoutSheet: Identifiable {
    let token: PersonalCheckoutToken
    var storeName: String? = nil
    var id: UUID { token.id }
}

#if DEBUG
#Preview { PersonalCartPreviewHost { cart in NavigationStack { PersonalCartView(cart: cart, navigation: GroceryNavigationState()) } } }
#endif
