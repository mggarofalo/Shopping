import CoreData
import SwiftUI

struct PersonalCartView: View {
    let cart: PersonalCartPresentation
    @ObservedObject var navigation: GroceryNavigationState
    var savedHome: SavedCartHomeDisplay? = nil
    @Environment(\.persistenceSelection) private var selection
    @Environment(\.shoppingToastCenter) private var toastCenter
    @Environment(\.hapticFeedback) private var hapticFeedback
    @Environment(\.persistencePresentation) private var presentation
    @FetchRequest(fetchRequest: NavigationFetchRequests.categories()) private var categories: FetchedResults<Category>
    @FetchRequest(fetchRequest: NavigationFetchRequests.needs()) private var needs: FetchedResults<Need>
    @FetchRequest(fetchRequest: NavigationFetchRequests.people()) private var people: FetchedResults<Person>
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores: FetchedResults<Store>
    @State private var sheet: PersonalCartSheet?
    @State private var error: String?
    @State private var isPreparingCheckout = false

    private var visibleEntries: [PersonalCartEntrySnapshot] {
        cart.visibleEntries(matching: navigation.searchText)
    }

    private var sections: [ItemCollectionSection<String, PersonalCartRow>] {
        let scoped = categories.filter { $0.household?.id == cart.householdID }
        let settingsOrder = CategoryGrouping.ordered(Array(scoped), household: scoped.first?.household)
        let ordered = settingsOrder.filter { !$0.isArchived } + settingsOrder.filter(\.isArchived)
        return Self.sections(rows, categories: ordered.map { (id: $0.id, name: $0.name) })
    }

    /// Each visible entry with the row Groceries would show for it (SHOPPING-426).
    private var rows: [PersonalCartRow] {
        let homeStores = stores.filter { $0.household?.id == cart.householdID }
        // A saved cart, or a cart of another home, has no Groceries store selection.
        let storeID = savedHome == nil && cart.isSelected(in: selection) ? navigation.selectedStoreID : nil
        let context = GroceryRowContext(commandScope: nil, people: Array(people), selectedStoreID: storeID,
            activeStores: homeStores.filter { !$0.isArchived })
        let storeNames = Dictionary(homeStores.map { ($0.id, $0.isArchived ? "\($0.name) (archived)" : $0.name) },
            uniquingKeysWith: { first, _ in first })
        let entries = visibleEntries
        let wanted = Set(entries.map(\.needID))
        let liveNeeds = Dictionary(needs.filter { wanted.contains($0.id) && $0.list?.id == cart.listID }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        return entries.map { entry in
            PersonalCartRow(entry: entry, model: context.model(forCartEntry: entry, need: liveNeeds[entry.needID],
                otherCartCount: cart.presence.filter { $0.needID == entry.needID }.count, storeNames: storeNames))
        }
    }

    /// The displayed grouping: `categories` in display order, then categories the home no
    /// longer has, then `Uncategorized`; within a group, the Groceries order. Checkout captures
    /// entries in this order too.
    static func sections(_ rows: [PersonalCartRow],
                         categories: [(id: UUID, name: String)]) -> [ItemCollectionSection<String, PersonalCartRow>] {
        var remaining = rows
        var result: [ItemCollectionSection<String, PersonalCartRow>] = []
        for category in categories {
            let rows = remaining.filter { $0.entry.categoryID == category.id }
            if !rows.isEmpty { result.append(.init(id: category.id.uuidString, title: category.name, items: sorted(rows))) }
            remaining.removeAll { $0.entry.categoryID == category.id }
        }
        for key in Set(remaining.map { $0.entry.categoryID?.uuidString ?? "uncategorized" }).sorted() {
            let rows = remaining.filter { ($0.entry.categoryID?.uuidString ?? "uncategorized") == key }
            result.append(.init(id: key, title: rows.first?.entry.categoryName ?? "Uncategorized", items: sorted(rows)))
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
            CompactGrocerySections(sections: sections, itemID: \.id) { _, row in
                let entry = row.entry
                Button { present(.item(entry)) } label: {
                    PersonalCartRowLabel(model: row.model).equatable()
                }
                .buttonStyle(.plain)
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
                    Button("Check out (\(visibleEntries.count))") { prepare(sections.flatMap(\.items).map(\.entry)) }
                        .buttonStyle(.borderedProminent)
                        .tint(.groceryAccentFill)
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
                PersonalCartItemView(cart: cart, entry: entry)
            case .checkout(let checkout):
                PersonalCheckoutView(cart: cart, token: checkout.token)
            }
        }
        .onAppear { cart.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .NSManagedObjectContextDidSave).receive(on: RunLoop.main)) { _ in cart.refresh() }
        .alert("Couldn’t update cart", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private static func sorted(_ rows: [PersonalCartRow]) -> [PersonalCartRow] {
        rows.sorted { GroceryRowContext.shoppingOrder($0.model, $1.model) }
    }

    private func isPending(_ entry: PersonalCartEntrySnapshot) -> Bool {
        cart.isQuantityTransitionPending(entry.id) || cart.isCartTransitionPending(entry.needID)
    }

    private func remove(_ entry: PersonalCartEntrySnapshot) {
        guard !isPending(entry) else { return }
        let commit = cart.uncart(entry)
        Task {
            do {
                try await commit.value
                hapticFeedback.play(.lightImpact)
            } catch { toastCenter?.show("Couldn’t remove \(entry.title) from your cart. \(error.localizedDescription)", severity: .failure) }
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
        let cart = self.cart, presentation = self.presentation
        Task {
            defer { isPreparingCheckout = false }
            do {
                guard let token = try await cart.prepareCheckout(tokens: tokens,
                    isActive: { presentation?.isActive != false }) else { return }
                isPreparingCheckout = false
                present(.checkout(PersonalCheckoutSheet(token: token)))
            } catch { self.error = error.localizedDescription }
        }
    }
}

/// A My cart row: its entry and the Groceries row content for it.
struct PersonalCartRow: Identifiable {
    let entry: PersonalCartEntrySnapshot
    let model: GroceryRowModel
    var id: UUID { entry.id }
}

/// The Groceries row content, read-only: tapping opens the Cart item sheet instead of the editor.
/// Equatable on its model, so a screen update that leaves the row's data unchanged skips it
/// (docs/ui-responsiveness.md).
struct PersonalCartRowLabel: View, Equatable {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let model: GroceryRowModel

#if DEBUG
    /// Records each body evaluation, so tests can prove unchanged rows are skipped.
    @MainActor static var renderedNeedIDs: [UUID] = []
#endif

    static func == (lhs: PersonalCartRowLabel, rhs: PersonalCartRowLabel) -> Bool {
        lhs.model == rhs.model
    }

    var body: some View {
#if DEBUG
        let _ = Self.renderedNeedIDs.append(model.needID)
#endif
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    GroceryRowDetails(model: model)
                    if model.hasSupportingDetails || model.quantity != nil {
                        HStack(alignment: .top, spacing: 8) {
                            GroceryRowSupportingDetails(model: model).accessibilityHidden(true)
                            quantity
                        }
                        .padding(.bottom, ShoppingListMetrics.itemTextVerticalPadding)
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    GroceryRowDetails(model: model)
                    quantity
                }
            }
        }
        .contentShape(Rectangle())
        .shoppingItemRow()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.title)
        .accessibilityValue(model.accessibilityDetails + (model.presenceText.map { ", \($0)" } ?? ""))
    }

    @ViewBuilder
    private var quantity: some View {
        if let quantity = model.quantity {
            Text("\(quantity)×").font(.subheadline.weight(.medium)).monospacedDigit()
                .foregroundStyle(Color.grocerySecondary).fixedSize()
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
    var id: UUID { token.id }
}

#if DEBUG
#Preview { PersonalCartPreviewHost { cart in NavigationStack { PersonalCartView(cart: cart, navigation: GroceryNavigationState()) } } }
#endif
