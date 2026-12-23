import CoreData
import SwiftUI

enum GroceryCatalogAddCompletion: Equatable {
    case added(UUID)
    case focusExisting(UUID)
}

struct GroceryCatalogAddView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hapticFeedback) private var hapticFeedback
    @Environment(\.needService) private var service
    @Environment(\.personalCart) private var personalCart
    @Environment(\.persistenceSelection) private var selection
    @FetchRequest(fetchRequest: NavigationFetchRequests.items()) private var items: FetchedResults<Item>
    @FetchRequest(fetchRequest: NavigationFetchRequests.needs()) private var needs: FetchedResults<Need>
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores: FetchedResults<Store>
    @FetchRequest(fetchRequest: NavigationFetchRequests.categories()) private var categories: FetchedResults<Category>
    @FetchRequest(fetchRequest: NavigationFetchRequests.people()) private var people: FetchedResults<Person>
    @FetchRequest(fetchRequest: NavigationFetchRequests.lists()) private var lists: FetchedResults<GroceryList>
    @FetchRequest(fetchRequest: NavigationFetchRequests.households()) private var households: FetchedResults<Household>
    @State private var searchText: String
    @State private var searchPresented = false
    @State private var catalogEditor: CatalogEditSession?
    @State private var pendingCompletion: GroceryCatalogAddCompletion?
    @State private var isSelecting = false
    @State private var errorMessage: String?
    @State private var personID: UUID?
    @State private var personSelectionWasChanged = false
    let scope: GroceryAddScope
    let initialCreationName: String?
    @State private var deliveredInitialPresentation = false
    let onCompleted: (GroceryCatalogAddCompletion) -> Void
    let onOneTime: (String, UUID?) -> Void

    init(
        scope: GroceryAddScope,
        initialCreationName: String? = nil,
        onCompleted: @escaping (GroceryCatalogAddCompletion) -> Void,
        onOneTime: @escaping (String, UUID?) -> Void
    ) {
        self.scope = scope
        self.initialCreationName = initialCreationName
        self.onCompleted = onCompleted
        self.onOneTime = onOneTime
        _searchText = State(initialValue: initialCreationName ?? scope.textFilter)
    }

    private var canonicalList: GroceryList? {
        GroceryRowScope.canonicalList(Array(lists), households: Array(households), selection: selection)
    }

    private var scopedItems: [Item] {
        GroceryRowScope.validItems(Array(items), canonicalList: canonicalList)
    }

    private var scopedCategories: [Category] {
        GroceryRowScope.validCategories(Array(categories), canonicalList: canonicalList)
    }

    private var validStores: [Store] {
        GroceryRowScope.validStores(Array(stores), canonicalList: canonicalList)
    }

    private var activeStores: [Store] { validStores.filter { !$0.isArchived } }

    private var scopedPeople: [Person] {
        GroceryRowScope.validPeople(Array(people), canonicalList: canonicalList)
    }

    private var activePeople: [Person] { scopedPeople.filter { !$0.isArchived } }

    private var personSelectionValid: Bool {
        personID == nil || activePeople.contains(where: { $0.id == personID })
    }

    private var purchaseFilter: PurchaseFilter {
        PurchaseFilter(
            selectedStoreID: scope.selectedStoreID,
            includedStoreIDs: scope.includedStoreIDs,
            excludedStoreIDs: scope.excludedStoreIDs
        )
    }

#if DEBUG
    /// Counts need-index builds and body evaluations, so a test can prove the sheet builds
    /// the index once per body rather than once per item (SHOPPING-543).
    @MainActor static var needIndexBuildCount = 0
    @MainActor static var bodyEvaluationCount = 0
#endif

    /// Ambiguous items stay listed here, with no expected need.
    private var activeNeeds: ActiveRememberedNeedIndex {
#if DEBUG
        Self.needIndexBuildCount += 1
#endif
        return ActiveRememberedNeedIndex(needs: Array(needs), canonicalList: canonicalList,
            outstandingNeedIDs: personalCart?.outstandingNeedIDs)
    }

    /// The items the sheet lists: those its scope allows, then those matching its own search.
    static func catalogItems(
        _ scopedItems: [Item], activeNeeds: ActiveRememberedNeedIndex, activeStoreIDs: Set<UUID>,
        purchaseFilter: PurchaseFilter, scope: GroceryAddScope, search: String
    ) -> [Item] {
        let eligible = scopedItems.filter { item in
            guard !item.isArchived,
                  scope.categoryID == nil || item.category?.id == scope.categoryID,
                  !scope.urgentOnly || activeNeeds[item.id]?.urgency == NeedUrgency.urgent.rawValue
            else { return false }
            return purchaseFilter.matches(item.purchaseRule, activeStoreIDs: activeStoreIDs)
        }
        let shown = Set(resultIDs(for: search,
            among: eligible.map { CatalogSuggestionCandidate(id: $0.id, name: $0.name) }))
        return eligible.filter { shown.contains($0.id) }
    }

    /// Items whose names contain the sheet's own search, plus close spellings of it as a
    /// suggestion beside Create. The Groceries search only seeds the field (SHOPPING-376).
    static func resultIDs(for search: String, among candidates: [CatalogSuggestionCandidate]) -> [UUID] {
        let closeMatchIDs = Set(CatalogSuggestionMatcher.closeMatchIDs(for: search, candidates: candidates))
        return candidates.filter {
            CatalogProjection.textMatches($0.name, query: search) || closeMatchIDs.contains($0.id)
        }.map(\.id)
    }

    private func catalogSections(
        activeNeeds: ActiveRememberedNeedIndex
    ) -> [ItemCollectionSection<CatalogCollectionSectionID, Item>] {
        CatalogCollectionProjection.sections(
            items: Self.catalogItems(scopedItems, activeNeeds: activeNeeds,
                activeStoreIDs: Set(activeStores.map(\.id)), purchaseFilter: purchaseFilter,
                scope: scope, search: searchText),
            categories: scopedCategories,
            household: canonicalList?.household
        )
    }

    private var normalizedSearch: String { CatalogProjection.normalizedName(searchText) }

    var body: some View {
#if DEBUG
        let _ = Self.bodyEvaluationCount += 1
#endif
        let activeNeedIndex = activeNeeds
        let sections = catalogSections(activeNeeds: activeNeedIndex)
        let rowStores = validStores
        NavigationStack {
            List {
                if !activePeople.isEmpty || personID != nil {
                    Section("Person") {
                        Picker("For", selection: $personID) {
                            Text("No person").tag(UUID?.none)
                            ForEach(activePeople, id: \.objectID) { person in
                                Text(person.name).tag(Optional(person.id))
                            }
                            if let personID, !activePeople.contains(where: { $0.id == personID }) {
                                Text("Person unavailable").tag(Optional(personID))
                            }
                        }
                        .onChange(of: personID) { _, _ in
                            personSelectionWasChanged = true
                        }
                        .accessibilityIdentifier("shopping.grocery.catalogPerson")
                        if !personSelectionValid {
                            Text("This person is no longer available. Choose another person or No person.")
                                .font(.footnote).foregroundStyle(.secondary)
                                .shoppingMultilineText()
                        }
                    }
                }
                if canCreateNew {
                    Button(action: createCatalogItem) {
                        Label("Create “\(proposedCatalogName)”", systemImage: "plus.circle.fill")
                            .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight, alignment: .leading)
                    }
                    .disabled(!personSelectionValid)
                    .accessibilityHint("Opens a new catalog item and adds it to this grocery list after saving")
                    .accessibilityIdentifier("shopping.grocery.catalogAddNew")
                    .shoppingListRowInsets()
                }
                if sections.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                        .listRowBackground(Color.clear)
                } else {
                    ItemCollectionSections(
                        sections: sections,
                        itemID: \.objectID
                    ) { _, item in
                        let status = CatalogNeedStatus(activeNeed: activeNeedIndex[item.id], personalCart: personalCart)
                        let purchaseSummary = Self.purchaseSummary(for: item, validStores: rowStores)
                        Button { select(item) } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    ShoppingStatusRowLabel(name: item.name, status: status.label)
                                    Text(purchaseSummary)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: status == .notNeeded ? "plus.circle" : "pencil.circle")
                                    .foregroundStyle(.tint)
                                    .accessibilityHidden(true)
                            }
                            .contentShape(Rectangle())
                        }
                        .disabled(isSelecting)
                        .buttonStyle(.plain)
                        .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                        .disabled(!personSelectionValid)
                        .accessibilityLabel(status == .notNeeded ? "Add \(item.name)" : "Edit \(item.name)")
                        .accessibilityValue(status.accessibilityValue(details: purchaseSummary))
                        .accessibilityHint(status == .notNeeded
                                           ? "Adds this saved item to Groceries"
                                           : "Opens the grocery item editor")
                        .accessibilityIdentifier("shopping.grocery.catalogResult.\(item.id.uuidString)")
                        .shoppingListRowInsets()
                    }
                }
                Section("One-time") {
                    Button("Add One-Time Item", systemImage: "1.circle") {
                        onOneTime(displaySearch, personID)
                        dismiss()
                    }
                    .disabled(!personSelectionValid)
                    .accessibilityIdentifier("shopping.grocery.addOneTime")
                }
            }
            .listStyle(.insetGrouped)
            .task {
                guard !deliveredInitialPresentation else { return }
                deliveredInitialPresentation = true
                if initialCreationName != nil {
                    createCatalogItem()
                } else {
                    searchPresented = true
                }
            }
            .navigationTitle("Add to Groceries")
            .navigationBarTitleDisplayMode(.inline)
            .shoppingSearchable(text: $searchText, isPresented: $searchPresented, prompt: "Search catalog")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("shopping.grocery.catalogCancel")
                }
            }
            .sheet(item: $catalogEditor, onDismiss: finishPendingCompletion) { session in
                CatalogEditorView(
                    session: session,
                    allowsSaveWithoutAdding: false,
                    onSaved: { _ in }
                ) { result in
                    if let message = await addSavedCatalogItem(result) {
                        return .failed(message)
                    }
                    return .completed
                }
            }
            .alert(
                "Couldn’t add item",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "Unknown error")
            }
        }
    }

    private var displaySearch: String {
        searchText.split(whereSeparator: \Character.isWhitespace).joined(separator: " ")
    }

    private var proposedCatalogName: String {
        Self.proposedCatalogName(from: searchText)
    }

    static func proposedCatalogName(from searchText: String, locale: Locale = .current) -> String {
        let normalized = searchText.split(whereSeparator: \Character.isWhitespace).joined(separator: " ")
        guard !normalized.isEmpty else { return "" }
        let capitalized = normalized.prefix(1).uppercased(with: locale) + normalized.dropFirst()
        guard CatalogProjection.normalizedName(capitalized) == CatalogProjection.normalizedName(normalized) else {
            return normalized
        }
        return capitalized
    }

    private var canCreateNew: Bool { !normalizedSearch.isEmpty }

    private var addScopeConstraint: CatalogAddScopeConstraint {
        CatalogAddScopeConstraint(
            purchaseFilter: purchaseFilter,
            categoryID: scope.categoryID,
            urgentOnly: scope.urgentOnly,
            newNeedUrgency: scope.urgentOnly ? .urgent : .normal
        )
    }

    /// The same summary as the item's Catalog row, archived stores included.
    static func purchaseSummary(for item: Item, validStores: [Store]) -> String {
        CatalogRowModel(item: item, validStores: validStores).storeSummary
    }

    private func select(_ item: Item) {
        guard !isSelecting, let service, let householdID = scope.householdID,
              let listID = scope.listID else { return }
        isSelecting = true
        AddToListTrace.tapped()
        let expectedNeed = activeNeeds[item.id]
        let itemID = item.id, itemRevision = item.revision
        let expectedNeedID = expectedNeed?.id, expectedNeedRevision = expectedNeed?.revision
        let purchaseFilter = purchaseFilter, categoryID = scope.categoryID
        // The Groceries search only seeded the field; the row matched the sheet's own search,
        // or was a close spelling of it, which the item's revision check already guards.
        let textFilter = CatalogProjection.textMatches(item.name, query: searchText) ? searchText : ""
        let urgentOnly = scope.urgentOnly
        let personID = personID, applyPersonToFocusedNeed = personSelectionWasChanged
        Task {
            defer { isSelecting = false }
            do {
                let result = try await BlockingWriterWork.run {
                    try service.applyCatalogSuggestion(
                        itemID: itemID, itemRevision: itemRevision,
                        expectedNeedID: expectedNeedID, expectedNeedRevision: expectedNeedRevision,
                        listID: listID, householdID: householdID,
                        purchaseFilter: purchaseFilter, categoryID: categoryID,
                        textFilter: textFilter, urgentOnly: urgentOnly,
                        renewCarted: false, personID: personID,
                        applyPersonToFocusedNeed: applyPersonToFocusedNeed
                    )
                }
                guard selection.householdID == householdID, selection.listID == listID else {
                    AddToListTrace.endedWithoutAdding()
                    return
                }
                hapticFeedback.play(.success)
                let completion = completion(for: result)
                if case .added(let needID) = completion { AddToListTrace.added(needID) } else { AddToListTrace.endedWithoutAdding() }
                complete(with: completion)
            } catch {
                AddToListTrace.endedWithoutAdding()
                errorMessage = CatalogErrorCopy.actionMessage(error)
            }
        }
    }

    private func completion(for result: CatalogSuggestionSelectionResult) -> GroceryCatalogAddCompletion {
        switch result {
        case .added(let id), .renewed(let id): return .added(id)
        case .focusExisting(let id): return .focusExisting(id)
        }
    }

    private func createCatalogItem() {
        guard canCreateNew else { return }
        var contextualStoreIDs = scope.includedStoreIDs
        if let selectedStoreID = scope.selectedStoreID {
            contextualStoreIDs.insert(selectedStoreID)
        }
        contextualStoreIDs.subtract(scope.excludedStoreIDs)
        catalogEditor = CatalogEditSession(
            selection: selection,
            itemID: nil,
            values: CatalogItemValues(
                name: proposedCatalogName,
                notes: "",
                categoryID: scope.categoryID,
                anyStore: contextualStoreIDs.isEmpty,
                storeIDs: contextualStoreIDs
            )
        )
    }

    /// The add this sheet's Save and Add runs: its store, filter constraint and person.
    private var addCommand: CatalogAddCommand? {
        guard let service, let householdID = scope.householdID, let listID = scope.listID else { return nil }
        return CatalogAddCommand(service: service, householdID: householdID, listID: listID,
            selectedStoreID: scope.selectedStoreID, scopeConstraint: addScopeConstraint, personID: personID)
    }

    private func addSavedCatalogItem(_ result: CatalogSaveResult) async -> String? {
        guard let command = addCommand else {
            return "The household is no longer available."
        }
        do {
            let preview = try await command.capture(itemIDs: [result.itemID])
            if let refusal = Self.savedItemRefusal(preview) { return refusal }
            let applied = try await command.apply(preview.token, renewCarted: false)
            guard selection.householdID == command.householdID, selection.listID == command.listID else {
                return "The household changed. Select the item again."
            }
            guard let completion = Self.savedItemCompletion(applied) else {
                return CatalogAddCopy.result(applied)
            }
            pendingCompletion = completion
            return nil
        } catch {
            return CatalogErrorCopy.actionMessage(error)
        }
    }

    /// Why a newly saved item is not added from here, or nil to add it. Unlike Catalog,
    /// Add to Groceries never renews a carted grocery or adds one its filters would hide.
    static func savedItemRefusal(_ preview: CatalogAddPreview) -> String? {
        guard preview.needAgainCount == 0 else {
            return "This item is already in the cart. Choose it from the search results to view it."
        }
        guard !preview.token.entries.contains(where: { $0.disposition == .outsideFilters }) else {
            return "It doesn’t match the filters Groceries is showing."
        }
        return nil
    }

    /// The grocery the applied add leads to; nil when it added none, so the sheet shows the result.
    static func savedItemCompletion(_ result: CatalogAddResult) -> GroceryCatalogAddCompletion? {
        if let id = result.addedNeedIDs.first { return .added(id) }
        if let id = result.existingNeedIDs.first { return .focusExisting(id) }
        return nil
    }

    private func finishPendingCompletion() {
        guard let pendingCompletion else { return }
        self.pendingCompletion = nil
        complete(with: pendingCompletion)
    }

    private func complete(with completion: GroceryCatalogAddCompletion) {
        onCompleted(completion)
        dismiss()
    }
}

#Preview("Add to Groceries") {
    ShoppingPreviewHost(.populated) {
        GroceryCatalogAddView(
            scope: GroceryAddScope(
                householdID: nil,
                listID: nil,
                selectedStoreID: nil,
                selectedStoreName: nil
            ),
            onCompleted: { _ in },
            onOneTime: { _, _ in }
        )
    }
}
