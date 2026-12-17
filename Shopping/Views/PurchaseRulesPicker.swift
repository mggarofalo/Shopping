import CoreData
import SwiftUI

struct PurchaseRulesPicker: View {
    @Environment(\.persistenceSelection) private var selection
    @Binding var storeIDs: Set<UUID>
    @Binding var anyStore: Bool
    let householdID: UUID?
    let listID: UUID?
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores: FetchedResults<Store>
    @FetchRequest(fetchRequest: PurchaseRulesStoreScope.listsRequest()) private var lists: FetchedResults<GroceryList>
    @FetchRequest(fetchRequest: NavigationFetchRequests.households()) private var households: FetchedResults<Household>
    let onAddStore: () -> Void

    init(
        storeIDs: Binding<Set<UUID>>,
        anyStore: Binding<Bool>,
        householdID: UUID?,
        listID: UUID?,
        onAddStore: @escaping () -> Void
    ) {
        _storeIDs = storeIDs
        _anyStore = anyStore
        self.householdID = householdID
        self.listID = listID
        self.onAddStore = onAddStore
    }

    private var scopedListID: UUID? {
        listID ?? (selection.householdID == householdID ? selection.listID : nil)
    }

    private var validStores: [Store] {
        GroceryRowScope.validStores(Array(stores), canonicalList: canonicalList)
    }

    private var canonicalList: GroceryList? {
        guard selection.householdID == householdID, selection.listID == scopedListID else { return nil }
        return GroceryRowScope.canonicalList(Array(lists), households: Array(households), selection: selection)
    }

    private var choice: PurchaseRuleChoice { PurchaseRuleChoice(storeIDs: storeIDs, anyStore: anyStore) }

    private func update(_ change: (inout PurchaseRuleChoice) -> Void) {
        var updated = choice
        change(&updated)
        anyStore = updated.anyStore
        storeIDs = updated.storeIDs
    }

    var body: some View {
        Group {
            Section("Where to buy") {
                Button(action: onAddStore) { Label("Add store", systemImage: "plus") }
                    .accessibilityIdentifier("shopping.tags.addStore")
                    .disabled(canonicalList == nil)
                PillFlowLayout {
                    SelectionPill(
                        title: CatalogSuggestionPurchaseSummary.anyStoreLabel,
                        isSelected: choice.isAnyStoreSelected,
                        identifier: "shopping.purchase.anyStore"
                    ) { update { $0.toggleAnyStore() } }
                    ForEach(validStores.filter { !$0.isArchived || storeIDs.contains($0.id) }, id: \.objectID) { store in
                        SelectionPill(
                            title: store.isArchived ? "\(store.name) · Archived" : store.name,
                            isSelected: storeIDs.contains(store.id),
                            identifier: "shopping.purchase.store.\(store.id.uuidString)"
                        ) { update { $0.toggle(store.id) } }
                    }
                }
                let validStoreIDs = Set(validStores.map(\.id))
                ForEach(choice.hints(validStoreIDs: validStoreIDs,
                                     activeStoreIDs: Set(validStores.filter { !$0.isArchived }.map(\.id))), id: \.self) { hint in
                    Text(hint.text).font(.footnote).foregroundStyle(.secondary)
                    if hint == .removeUnavailableStores {
                        Button("Remove unavailable stores", systemImage: "xmark.circle") {
                            update { $0.removeStores(notIn: validStoreIDs) }
                        }
                    }
                }
            }
        }
    }
}

/// The editor's `Where to buy` choice and the rules its pills and hints follow.
struct PurchaseRuleChoice: Equatable {
    enum Hint: Hashable {
        case anyStoreKeepsSavedStores
        case removeUnavailableStores
        case chooseActiveStore

        var text: String {
            switch self {
            case .anyStoreKeepsSavedStores:
                "Can buy at any store; the saved stores remain available if you turn this off."
            case .removeUnavailableStores: "Remove unavailable stores, then choose where to buy."
            case .chooseActiveStore: "Choose an active store or turn on Any store."
            }
        }
    }

    var storeIDs: Set<UUID>
    var anyStore: Bool

    /// No store chosen means Any store, so the pill reads selected then too.
    var isAnyStoreSelected: Bool { anyStore || storeIDs.isEmpty }

    /// With no store chosen there is nothing to keep, so Any store stays implicit.
    mutating func toggleAnyStore() {
        anyStore = storeIDs.isEmpty ? false : !anyStore
    }

    /// Choosing the first store, or removing the last, turns the explicit Any store off.
    mutating func toggle(_ storeID: UUID) {
        if storeIDs.isEmpty { anyStore = false }
        if storeIDs.remove(storeID) == nil { storeIDs.insert(storeID) }
        if storeIDs.isEmpty { anyStore = false }
    }

    mutating func removeStores(notIn validStoreIDs: Set<UUID>) {
        storeIDs.formIntersection(validStoreIDs)
    }

    /// `validStoreIDs` are the home's stores, archived ones included; `activeStoreIDs` the unarchived ones.
    func hints(validStoreIDs: Set<UUID>, activeStoreIDs: Set<UUID>) -> [Hint] {
        var hints: [Hint] = []
        if anyStore && !storeIDs.isEmpty { hints.append(.anyStoreKeepsSavedStores) }
        if !storeIDs.isSubset(of: validStoreIDs) { hints.append(.removeUnavailableStores) }
        if !anyStore && !storeIDs.isEmpty && storeIDs.isDisjoint(with: activeStoreIDs) {
            hints.append(.chooseActiveStore)
        }
        return hints
    }
}

private struct PurchaseRulesPreview: View {
    @Environment(\.persistenceSelection) private var selection
    @State private var ids: Set<UUID> = []
    @State private var anyStore = true
    var body: some View {
        NavigationStack { Form {
            PurchaseRulesPicker(storeIDs: $ids, anyStore: $anyStore,
                                householdID: selection.householdID, listID: selection.listID,
                                onAddStore: {})
        } }
    }
}

#Preview("Purchase rules") { ShoppingPreviewHost(.populated) { PurchaseRulesPreview() } }
#Preview("Add store") {
    let fixture = try! ShoppingPreviewFixtures.make(.populated)
    NavigationStack { StoreCreationView(householdID: fixture.ids.householdID, listID: fixture.ids.listID, onSelected: { _ in })
        .environment(\.managedObjectContext, fixture.persistence.container.viewContext)
        .environment(\.needService, fixture.service)
        .environment(\.persistenceSelection, fixture.selection) }
}
