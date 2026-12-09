import CoreData
import SwiftUI
import UIKit

struct GroceriesView: View {
    private struct StoreCountSnapshot: Equatable {
        let scope: PersonalCartScopeSnapshot
        let presentationID: UUID?
        let values: [UUID: StorePurchaseCounts]
        let selectedStoreID: UUID?
        let shareableNeedIDs: Set<UUID>
    }

    /// Which projection read was requested last and which one last published. It is
    /// bookkeeping, not view state: a request must not re-render the screen, because every
    /// CloudKit merge requests one and re-rendering rebuilt every row (SHOPPING-272).
    private final class ProjectionRevision {
        var requested = 0
        var published = 0
        /// A share tapped while a newer read ran; that read presents it when it publishes.
        var shareWhenPublished = false
        /// Save feedback waiting for the read that includes the save (SHOPPING-414).
        var saveFeedback = AwaitingRead<PendingSavedNeed>()
    }

    private struct VisibleNeedRows: Equatable {
        let householdID: UUID?
        let listID: UUID?
        let presentationID: UUID?
        let objectIDs: Set<NSManagedObjectID>
    }

    private enum ContentState { case loading, failed, empty, rows }

    @Environment(\.persistencePresentation) private var presentation
    @Environment(\.needService) private var service
    @Environment(\.personalCart) private var personalCart
    @Environment(\.hapticFeedback) private var hapticFeedback
    @Environment(\.persistenceSelection) private var selection
    @Environment(\.shoppingToastCenter) private var toastCenter
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores: FetchedResults<Store>
    @FetchRequest(fetchRequest: NavigationFetchRequests.needs()) private var needs: FetchedResults<Need>
    @FetchRequest(fetchRequest: NavigationFetchRequests.categories()) private var categories: FetchedResults<Category>
    @FetchRequest(fetchRequest: NavigationFetchRequests.lists()) private var lists: FetchedResults<GroceryList>
    @FetchRequest(fetchRequest: NavigationFetchRequests.households()) private var households: FetchedResults<Household>
    @FetchRequest(fetchRequest: NavigationFetchRequests.people()) private var people: FetchedResults<Person>
    /// Rows show catalog names and purchase rules from items, which no request here observes.
    /// An item change re-renders the screen; rows whose models are unchanged skip.
    @State private var itemRevision = 0
    @ObservedObject var navigation: GroceryNavigationState
    @State private var visibleRows: ProjectionLoad<VisibleNeedRows> = .loading
    @State private var projectionRefresh = CoalescedRefresh()
    @State private var projectionRevision = ProjectionRevision()
    @State private var storeCountSnapshot: StoreCountSnapshot?
    /// Why the latest read failed while the last loaded rows stay on screen.
    @State private var staleProjectionMessage: String?
    @State private var pendingCartActionNeedIDs: Set<UUID> = []
    @State private var pendingNeedQuantityIDs: Set<UUID> = []
    @State private var pendingNeedAgainIDs: Set<UUID> = []
    @State private var sheets = GrocerySheetQueue()
    @State private var pendingSavedNeed: PendingSavedNeed?
    @State private var failure: GroceryActionFailure?

    private var activeStores: [Store] {
        guard presentation?.isActive != false else { return [] }
        return GroceryRowScope.validStores(
            Array(stores), canonicalList: canonicalList
        ).filter { !$0.isArchived }
    }

    private var activeCategories: [Category] {
        guard presentation?.isActive != false else { return [] }
        return GroceryRowScope.validCategories(Array(categories), canonicalList: canonicalList).filter { !$0.isArchived }
    }

    private var canonicalList: GroceryList? {
        guard presentation?.isActive != false else { return nil }
        return GroceryRowScope.canonicalList(Array(lists), households: Array(households), selection: selection)
    }

    /// Rows read for the current scope; `nil` until that read completes.
    private var visibleNeedObjectIDs: Set<NSManagedObjectID>? {
        guard case .loaded(let rows) = visibleRows,
              rows.householdID == selection.householdID, rows.listID == selection.listID,
              rows.presentationID == presentation?.id else { return nil }
        return rows.objectIDs
    }

    private var visibleNeeds: [Need] {
        guard presentation?.isActive != false, let visibleNeedObjectIDs else { return [] }
        return needs.filter {
            visibleNeedObjectIDs.contains($0.objectID) && GroceryRowScope.matches($0, canonicalList: canonicalList) &&
                isOutstanding($0) && !isInMyCart($0)
        }
    }

    private var contentState: ContentState {
        if case .failed = visibleRows { return .failed }
        if let load = personalCart?.load {
            if load == .loading { return .loading }
            // Without a complete household read, outstanding needs are unknown, so rows would read as empty.
            if !load.hasHouseholdProjection { return .failed }
        }
        guard visibleNeedObjectIDs != nil else { return .loading }
        return visibleNeeds.isEmpty ? .empty : .rows
    }

    private var grocerySections: [ItemCollectionSection<GroceryCollectionSectionID, Need>] {
        guard presentation?.isActive != false else { return [] }
        return GroceryCollectionProjection.sections(
            needs: visibleNeeds,
            selectedStoreID: navigation.selectedStoreID,
            activeStores: activeStores,
            categories: Array(categories),
            household: canonicalList?.household
        )
    }

    /// The share sheet requires the latest read, so it can't share a store's list from counts
    /// that a newer change is replacing. The button's enabled state doesn't, because requests
    /// don't re-render the screen and it would otherwise stay disabled after an unchanged read.
    private func storeShareText(requiringLatestRead: Bool) -> String {
        guard let snapshot = storeCountSnapshot,
              snapshot.scope.householdID == selection.householdID,
              snapshot.scope.listID == selection.listID,
              snapshot.presentationID == presentation?.id,
              snapshot.selectedStoreID == navigation.selectedStoreID,
              !requiringLatestRead || projectionRevision.published == projectionRevision.requested,
              presentation?.isActive != false else { return "" }
        let outstanding = GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList).filter {
            snapshot.shareableNeedIDs.contains($0.id) && isOutstanding($0) && !isInMyCart($0)
        }
        return GroceryStoreShareText.text(
            outstandingNeeds: outstanding,
            selectedStoreID: navigation.selectedStoreID,
            activeStores: activeStores,
            categories: Array(categories),
            household: canonicalList?.household
        )
    }

    private var hasActiveUncartedNeeds: Bool {
        guard presentation?.isActive != false else { return false }
        return GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList).contains {
            isOutstanding($0) && !isInMyCart($0)
        }
    }

    private var hasViewNarrowing: Bool {
        navigation.selectedStoreID != nil || navigation.activeFilterCount > 0 || !navigation.searchText.isEmpty
    }

    var body: some View {
        Group {
            if presentation?.isActive != false { activeBody }
        }
    }

    private var activeBody: some View {
        NavigationStack(path: $navigation.groceryPath) {
            navigationContent
            .sheet(item: presentedSheet, onDismiss: sheetDismissed, content: sheetContent)
            .alert(failureTitle, isPresented: showingFailure) {
                Button("OK", role: .cancel) {}
            } message: { Text(failureMessage) }

            .onAppear {
                completeSaveFeedback()
                focusRequestedNeed()
                presentSystemAdd()
            }
            .task(id: "\(selection.householdID?.uuidString ?? "nil")-\(selection.listID?.uuidString ?? "nil")") {
                configureAndRefresh()
            }
            .onChange(of: stores.map { "\($0.id)-\($0.isArchived)" }) { _, _ in configureAndRefresh() }
            .onChange(of: navigation.selectedStoreID) { _, _ in
                // A share tapped for the previous store must not open for this one.
                projectionRevision.shareWhenPublished = false
                requestProjection()
            }
            .onChange(of: navigation.includedStoreIDs) { _, _ in requestProjection() }
            .onChange(of: navigation.excludedStoreIDs) { _, _ in requestProjection() }
            .onChange(of: navigation.urgentOnly) { _, _ in requestProjection() }
            .onChange(of: navigation.categoryID) { _, _ in requestProjection() }
            .onChange(of: needs.count) { _, _ in refreshProjection() }
            .onChange(of: canonicalList?.id) { _, _ in requestProjection() }
            .onChange(of: personalCart?.cartedNeedIDs) { _, _ in requestProjection() }
            .onChange(of: personalCart?.outstandingNeedIDs) { _, _ in requestProjection() }
            .onChange(of: navigation.systemAddRequestID) { _, _ in presentSystemAdd() }
            .onChange(of: navigation.pendingNeedFocusID) { _, _ in focusRequestedNeed() }
            .onReceive(NotificationCenter.default.publisher(
                for: .NSManagedObjectContextObjectsDidChange,
                object: viewContext
            )) { notification in
                guard presentation?.isActive != false else { return }
                if notification.changesItems { itemRevision &+= 1 }
                configureAndRefresh()
                completeSaveFeedback()
                focusRequestedNeed()
                presentSystemAdd()
            }
        }
    }

    private var presentedSheet: Binding<GrocerySheet?> {
        Binding(get: { sheets.current }, set: { if $0 == nil { sheets.close() } })
    }

    private var failureTitle: String { failure?.title ?? "" }
    private var failureMessage: String { failure?.message ?? "Unknown error" }

    private var showingFailure: Binding<Bool> {
        Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
    }

    @ViewBuilder
    private func sheetContent(_ sheet: GrocerySheet) -> some View {
        switch sheet {
        case .storeShare(let share):
            GroceryStoreActivityView(share: share)
        case .filters:
            GroceryFiltersView(
                navigation: navigation,
                stores: activeStores,
                categories: activeCategories,
                onReset: resetView
            )
        case .categoryFill:
            if let categoryID = navigation.categoryID,
               let category = activeCategories.first(where: { $0.id == categoryID }) {
                CategoryFillSuggestionsView(
                    categoryID: category.id,
                    categoryName: category.name,
                    purchaseFilter: currentPurchaseFilter,
                    newNeedUrgency: navigation.urgentOnly ? .urgent : .normal
                ) { titles in
                    let count = titles.count
                    toastCenter?.show(
                        "Added \(count) \(count == 1 ? "item" : "items")",
                        severity: .success
                    )
                    if let householdID = selection.householdID, let listID = selection.listID {
                        ShoppingApplicationRuntime.shared.donations.userAdded(
                            titles, householdID: householdID, listID: listID)
                    }
                    refreshProjection()
                }
            }
        case .editor(let target):
            GroceryEditorView(
                target: target,
                onSaved: saved,
                onFocusNeed: requestFocus,
                onRemoved: removed
            )
                .id(target.id)
        case .catalogAdd(let request):
            GroceryCatalogAddView(
                scope: request.scope,
                initialCreationName: request.initialCreationName,
                onCompleted: { sheets.catalogAddCompleted($0, scope: request.scope) },
                onOneTime: { name, personID in
                    sheets.catalogAddChoseOneTime(GroceryEditorTarget(
                        scope: request.scope,
                        need: nil,
                        prefilledName: name,
                        initiallyRemembered: false,
                        prefilledPersonID: personID
                    ))
                }
            )
        }
    }

    private var navigationContent: some View {
        groceryContent
        .navigationTitle("Groceries")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color(uiColor: .systemBackground), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .shoppingSearchable(text: $navigation.searchText, prompt: "Search groceries")
        .shoppingSearchKeepsToolbar()
        .onSubmit(of: .search, requestProjection)
        .onChange(of: navigation.searchText) { _, _ in requestProjection() }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink(value: GroceryDestination.recentlyCleared) {
                    Label("Recently cleared", systemImage: "clock.arrow.circlepath")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                recoveryLinks
                    .labelStyle(.iconOnly)
            }
            if categoryFillAvailable {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { present(.categoryFill) } label: {
                        Label("Suggest saved items for \(selectedCategoryName)", systemImage: "sparkles")
                            .labelStyle(.iconOnly)
                    }
                    .accessibilityHint("Choose saved items to add to this category")
                    .accessibilityIdentifier("shopping.category.fill")
                }
            }
            if navigation.selectedStoreID != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    let text = storeShareText(requiringLatestRead: false)
                    Button {
                        guard projectionRevision.published == projectionRevision.requested else {
                            projectionRevision.shareWhenPublished = true
                            return
                        }
                        let currentText = storeShareText(requiringLatestRead: true)
                        guard !currentText.isEmpty else { return }
                        present(.storeShare(GroceryStoreShare(text: currentText)))
                    } label: {
                        Label("Share store list", systemImage: "square.and.arrow.up")
                            .labelStyle(.iconOnly)
                    }
                    .disabled(text.isEmpty)
                    .accessibilityLabel("Share store list for \(selectedStoreName)")
                    .accessibilityHint("Shares all outstanding items for this store, ignoring search and other filters")
                    .accessibilityIdentifier("shopping.grocery.shareStore")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                ShoppingAddButton(title: "Add item", identifier: "shopping.addGrocery", action: presentAdd)
                    .disabled(canonicalList == nil)
            }
        }
        .navigationDestination(for: GroceryDestination.self) { destination in
            switch destination {
            case .carted:
                if let personalCart {
                    PersonalCartView(cart: personalCart, navigation: navigation)
                } else {
                CartedGroceriesView(
                    navigation: navigation,
                    onEdit: focus,
                    onUncarted: uncarted,
                    onRemoved: { operationID, householdID, listID in
                        removed(operationID, scope: GroceryAddScope(
                            householdID: householdID,
                            listID: listID,
                            selectedStoreID: nil,
                            selectedStoreName: nil
                        ))
                    }
                )
            }
            case .recentlyCleared:
                if let personalCart { PersonalPurchaseHistoryView(cart: personalCart) }
                else { RecentlyClearedView() }
            }
        }
    }

    /// One List in every state, so the search bar keeps its scroll view when rows arrive.
    private var groceryContent: some View {
        List {
            Section {
                homeControls
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                scopeControls
                    .buttonStyle(.borderless)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            if let message = staleListMessage, contentState != .failed, contentState != .loading {
                staleCartNotice(message)
            }
            switch contentState {
            case .loading:
                statusSection {
                    ProgressView("Loading groceries…")
                        .padding()
                        .accessibilityIdentifier("shopping.groceries.loading")
                        .onAppear { ShoppingPerformanceTrace.launchEvent("Grocery loading shown") }
                }
            case .failed:
                statusSection {
                    ContentUnavailableView {
                        Label("Couldn’t load groceries", systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button("Try Again", action: configureAndRefresh)
                    }
                    .accessibilityIdentifier("shopping.groceries.loadFailed")
                }
            case .empty:
                statusSection {
                    emptyState
                        .onAppear { ShoppingPerformanceTrace.launchEvent("Grocery empty state shown", emptyTitle) }
                }
            case .rows:
                // SwiftUI re-renders for state that body reads, so rows read the item revision.
                let _ = itemRevision
                let rowContext = GroceryRowContext(commandScope: presentation?.id, people: Array(people),
                    selectedStoreID: navigation.selectedStoreID, activeStores: activeStores)
                CompactGrocerySections(
                    sections: grocerySections,
                    itemID: \.objectID
                ) { _, need in
                    shoppingRow(need, context: rowContext)
                }
                .onAppear { ShoppingPerformanceTrace.launchEvent("Grocery rows shown", "\(visibleNeeds.count)") }
            }
        }
        .shoppingItemList()
        .accessibilityIdentifier("shopping.groceries.list")
        .scrollContentBackground(contentState == .rows ? .automatic : .hidden)
        .contentMargins(.top, 0, for: .scrollContent)
        .contentMargins(
            .bottom, dynamicTypeSize.isAccessibilitySize ? 96 : nil, for: .scrollContent
        )
    }

    private var staleListMessage: String? {
        if let staleProjectionMessage, visibleNeedObjectIDs != nil { return staleProjectionMessage }
        if case .stale(let message)? = personalCart?.load { return message }
        return nil
    }

    /// The last complete list stays visible when a later read fails; this says so and retries.
    private func staleCartNotice(_ message: String) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Label("Showing the last list that loaded", systemImage: "exclamationmark.triangle")
                    .font(.subheadline.weight(.semibold))
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Try Again", action: configureAndRefresh)
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("shopping.groceries.staleNotice.retry")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("shopping.groceries.staleNotice")
        }
    }

    private func statusSection(@ViewBuilder _ status: () -> some View) -> some View {
        Section {
            status()
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
    }

    private var homeControls: some View {
        HomeScopeControl(allowsSwitching: false)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: !hasActiveUncartedNeeds ? "cart" : "line.3.horizontal.decrease.circle")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(emptyTitle)
                .font(.title2.bold())
                .shoppingMultilineText()
            Text(emptyDescription)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .shoppingMultilineText()
                .accessibilityIdentifier("shopping.emptyState.description")
            if !hasActiveUncartedNeeds {
                Button("Add item") { presentAdd() }
                    .buttonStyle(.borderedProminent)
                    .disabled(canonicalList == nil)
            } else {
                Button("Reset filters", action: resetView)
            }
        }
        .padding()
        .accessibilityIdentifier("shopping.emptyState")
    }

    @ViewBuilder
    private var scopeControls: some View {
        GroceryScopeControls(
            navigation: navigation,
            stores: activeStores,
            categories: activeCategories,
            storeCounts: storeCounts,
            showFilters: { present(.filters) }
        )
    }

    @ViewBuilder
    private var recoveryLinks: some View {
        NavigationLink(value: GroceryDestination.carted) {
            Label("In cart (\(cartedCount))", systemImage: "cart.fill")
                .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
        }
    }

    private var storeCounts: [UUID: StorePurchaseCounts] {
        guard let snapshot = storeCountSnapshot,
              snapshot.scope.householdID == selection.householdID,
              snapshot.scope.listID == selection.listID,
              snapshot.presentationID == presentation?.id,
              presentation?.isActive != false else { return [:] }
        return snapshot.values
    }

    private var selectedStoreName: String {
        guard let id = navigation.selectedStoreID else { return "Choose store" }
        return activeStores.first(where: { $0.id == id })?.name ?? "Choose store"
    }

    private var selectedCategoryName: String {
        guard let categoryID = navigation.categoryID else { return "category" }
        return activeCategories.first(where: { $0.id == categoryID })?.name ?? "category"
    }

    private var categoryFillAvailable: Bool {
        FoundationModelCategoryClassifier.availability().allowsSuggestions &&
            navigation.categoryID.map { categoryID in
                activeCategories.contains(where: { $0.id == categoryID })
            } == true
    }

    private var currentPurchaseFilter: PurchaseFilter {
        PurchaseFilter(
            selectedStoreID: navigation.selectedStoreID,
            includedStoreIDs: navigation.includedStoreIDs,
            excludedStoreIDs: navigation.excludedStoreIDs
        )
    }

    private var cartedCount: Int {
        if let personalCart {
            return personalCart.entries.count
        }
        return GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList)
            .filter { !$0.archived && $0.carted && visibleNeedObjectIDs?.contains($0.objectID) == true }.count
    }

    private var emptyTitle: String {
        !hasActiveUncartedNeeds ? "Your grocery list" : "No matching groceries"
    }

    private var emptyDescription: String {
        !hasActiveUncartedNeeds
            ? "Add an item to get started."
            : Self.filteredEmptyHint(storeSelected: navigation.selectedStoreID != nil)
    }

    /// Names only controls that are on screen: the store's clear button exists only while a store is selected.
    static func filteredEmptyHint(storeSelected: Bool) -> String {
        storeSelected
            ? "Clear the selected store, or try another store, search, or filters. Your shared grocery list is unchanged."
            : "Try another search or filters. Your shared grocery list is unchanged."
    }

    private func presentSystemAdd() {
        guard navigation.systemAddRequestID != nil else { return }
        navigation.systemAddRequestID = nil
        present(.catalogAdd(GroceryCatalogAddRequest(
            scope: navigation.systemAddScope(householdID: selection.householdID, listID: selection.listID),
            initialCreationName: navigation.systemNewItemName
        )))
    }

    private func presentAdd() {
        guard let canonicalList, let householdID = canonicalList.household?.id else { return }
        let selectedStore = activeStores.first { $0.id == navigation.selectedStoreID }
        let scope = GroceryAddScope(
            householdID: householdID,
            listID: canonicalList.id,
            selectedStoreID: selectedStore?.id,
            selectedStoreName: selectedStore?.name,
            includedStoreIDs: navigation.includedStoreIDs,
            excludedStoreIDs: navigation.excludedStoreIDs,
            categoryID: navigation.categoryID,
            textFilter: navigation.searchText,
            urgentOnly: navigation.urgentOnly
        )
        present(.catalogAdd(GroceryCatalogAddRequest(scope: scope, initialCreationName: nil)))
    }

    private func present(_ sheet: GrocerySheet) {
        finish(sheets.present(sheet))
    }

    private func sheetDismissed() {
        finish(sheets.sheetDismissed())
    }

    /// Runs the follow-up for a sheet that finished closing.
    private func finish(_ dismissal: GrocerySheetQueue.Dismissal) {
        switch dismissal {
        case .editor:
            completeSaveFeedback()
        case .catalogAdd(let completion):
            // Ends any editor a system creation opened, so asking again is a new request.
            ShoppingApplicationRuntime.shared.actions.creationClosed()
            if let completion { completeCatalogAdd(completion.0, scope: completion.scope) }
        case .none, .other:
            break
        }
    }

    private func completeCatalogAdd(_ completion: GroceryCatalogAddCompletion, scope: GroceryAddScope) {
        switch completion {
        case .added(let id):
            pendingSavedNeed = .catalogAdd(id, scope: scope)
            refreshProjection()
            completeSaveFeedback()
        case .focusExisting(let id):
            requestFocus(id)
        }
    }

    private func focus(_ need: Need) {
        guard let canonicalList,
              GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList).contains(need),
              !need.archived else { return }
        present(.editor(GroceryEditorTarget(scope: GroceryAddScope(
            householdID: canonicalList.household?.id, listID: canonicalList.id,
            selectedStoreID: navigation.selectedStoreID, selectedStoreName: selectedStoreName
        ), need: need)))
    }

    private func requestFocus(_ needID: UUID) {
        navigation.requestNeedFocus(needID)
        focusRequestedNeed()
    }

    private func focusRequestedNeed() {
        guard let id = navigation.pendingNeedFocusID,
              let need = GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList)
                .first(where: { $0.id == id && !$0.archived }) else { return }
        navigation.consumeNeedFocus(id)
        focus(need)
    }

    private func saved(_ id: UUID, save: GroceryEditorSave, categoryID: UUID?) {
        if let editor = sheets.editorTarget {
            pendingSavedNeed = .editorSave(id, target: editor, save: save, savedCategoryID: categoryID,
                                           expectsUncarted: editor.need.map(isInMyCart) != true)
        }
        sheets.closeEditor()
        refreshProjection()
    }

    private func completeSaveFeedback() {
        guard let pending = pendingSavedNeed else { return }
        guard sheets.editorTarget == nil else { return }
        guard selection.householdID == pending.scope.householdID,
              selection.listID == pending.scope.listID, canonicalList != nil else {
            pendingSavedNeed = nil
            return }
        guard let need = GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList)
            .first(where: { $0.id == pending.id && !$0.archived }) else { return }
        // A writer save can precede its queued main-context merge. Retain the acknowledgement
        // until the renewed occurrence is actually visible to this context.
        guard !pending.expectsUncarted || !isInMyCart(need) else { return }
        guard !pending.wasEditing || categoryID(for: need) == pending.savedCategoryID else { return }
        pendingSavedNeed = nil
        refreshProjection()
        if pending.donatesAdd, let householdID = pending.scope.householdID, let listID = pending.scope.listID {
            let name = need.item?.name ?? need.title
            ShoppingApplicationRuntime.shared.donations.userAdded([name], householdID: householdID, listID: listID)
        }
        // Whether filters hide the need is decided from the read just requested, which
        // includes the save, never from the rows of an earlier read (SHOPPING-414).
        projectionRevision.saveFeedback.hold(pending, untilRead: projectionRevision.requested)
    }

    /// Shows the save's feedback once the read that includes it has published `visibleObjectIDs`.
    private func showSaveFeedback(_ pending: PendingSavedNeed, visibleObjectIDs: Set<NSManagedObjectID>) {
        guard selection.householdID == pending.scope.householdID, selection.listID == pending.scope.listID,
              let need = GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList)
                .first(where: { $0.id == pending.id && !$0.archived }) else { return }
        let savedWhileFiltered = !isInMyCart(need) && hasViewNarrowing &&
            !visibleObjectIDs.contains(need.objectID)
        let name = need.item?.name ?? need.title
        if pending.wasEditing, pending.originalCategoryID != pending.savedCategoryID {
            let message = "\(name) moved to \(categoryName(for: need))."
            if savedWhileFiltered {
                toastCenter?.show(
                    message + " Current filters hide this item.",
                    severity: .notice,
                    action: ShoppingToastAction(
                        title: "Show all",
                        accessibilityIdentifier: "shopping.grocery.showAll",
                        perform: {
                            resetView()
                            return true
                        }
                    )
                )
            } else {
                toastCenter?.show(message, severity: .success)
            }
        } else if savedWhileFiltered {
            toastCenter?.show(
                "Saved to groceries. Current filters hide this item.",
                severity: .notice,
                action: ShoppingToastAction(
                    title: "Show all",
                    accessibilityIdentifier: "shopping.grocery.showAll",
                    perform: {
                        resetView()
                        return true
                    }
                )
            )
        }
    }

    private func needAgain(_ need: Need) {
        guard let service, let canonicalList, let householdID = canonicalList.household?.id,
              GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList).contains(need),
              !need.archived else { return }
        let needID = need.id, itemID = need.item?.id, listID = canonicalList.id
        guard pendingNeedAgainIDs.insert(needID).inserted else { return }
        let isOneTime = need.kind == NeedKind.oneTime.rawValue
        let savedCategoryID = categoryID(for: need)
        let scope = GroceryAddScope(householdID: householdID, listID: listID,
            selectedStoreID: navigation.selectedStoreID, selectedStoreName: selectedStoreName)
        let personalCart = self.personalCart
        Task {
            defer { pendingNeedAgainIDs.remove(needID) }
            do {
                let id: UUID
                var addedToList = false
                if let personalCart, let entry = personalCart.entries.first(where: { $0.needID == needID }) {
                    try await personalCart.uncart(entry).value
                    id = needID
                } else if let itemID {
                    id = try await Task.detached(priority: .userInitiated) {
                        try service.addRememberedNeed(itemID: itemID, listID: listID, householdID: householdID)
                    }.value
                    addedToList = true
                } else if isOneTime {
                    try await Task.detached(priority: .userInitiated) {
                        try service.uncartNeed(needID: needID, householdID: householdID, listID: listID)
                    }.value
                    id = needID
                } else { return }
                guard presentation?.isActive != false,
                      selection.householdID == householdID, selection.listID == listID else { return }
                pendingSavedNeed = .needAgain(id, scope: scope, savedCategoryID: savedCategoryID,
                                              addedToList: addedToList)
                refreshProjection()
                completeSaveFeedback()
            } catch { failure = GroceryActionFailure(action: .needAgain, error: error) }
        }
    }

    private func uncarted(_ needID: UUID, householdID: UUID, listID: UUID) {
        pendingSavedNeed = .uncarted(needID, scope: GroceryAddScope(
            householdID: householdID, listID: listID,
            selectedStoreID: navigation.selectedStoreID, selectedStoreName: selectedStoreName
        ))
        completeSaveFeedback()
    }

    private func removed(_ operationID: UUID, scope: GroceryAddScope) {
        sheets.closeEditor()
        toastCenter?.show(
            "Item removed",
            severity: .success,
            duration: .undo,
            action: ShoppingToastAction(
                title: "Undo",
                accessibilityIdentifier: "shopping.grocery.undoRemove"
            ) {
                await undo(operationID, scope: scope)
            }
        )
        refreshProjection()
    }

    private func undo(_ operationID: UUID, scope: GroceryAddScope) async -> Bool {
        guard let service, let householdID = scope.householdID,
              let listID = scope.listID,
              selection.householdID == householdID, selection.listID == listID else {
            toastCenter?.show(
                "Return to the household where you removed the item to undo it.",
                severity: .failure
            )
            return false
        }
        guard canonicalList != nil else {
            toastCenter?.show("The list isn’t ready yet. Try Undo again in a moment.", severity: .notice)
            return false
        }
        do {
            // The writer can be held by sync; keep it off the main actor (docs/ui-responsiveness.md).
            let restored = try await BlockingWriterWork.run {
                try service.undoClear(operationID: operationID,
                    expectedHouseholdID: householdID, expectedListID: listID)
            }
            // The restore stands even if the home changed meanwhile; only report and refresh in its own list.
            if selection.householdID == householdID, selection.listID == listID {
                refreshProjection()
                toastCenter?.showRestoreNotice(restored: restored, expected: 1)
            }
            return true
        } catch {
            failure = GroceryActionFailure(action: .undoRemove, error: error)
            return false
        }
    }

    private func configureAndRefresh() {
        guard presentation?.isActive != false else { return }
        navigation.configure(
            householdID: selection.householdID,
            activeStoreIDs: canonicalList == nil ? nil : Set(activeStores.map(\.id)),
            activeCategoryIDs: Set(activeCategories.map(\.id)),
            scopeNamespace: selection.homeScope?.preferenceNamespace
        )
        refreshProjection()
    }

    /// Rereads the personal cart and the rows after the store may have changed.
    private func refreshProjection() {
        guard presentation?.isActive != false else { return }
        personalCart?.refresh()
        requestProjection()
    }

    /// Rereads the rows only; filter and cart changes do not change the cart snapshot.
    private func requestProjection() {
        guard presentation?.isActive != false else { return }
        projectionRevision.requested += 1
        let revision = projectionRevision.requested
        guard let householdID = selection.householdID, let listID = canonicalList?.id, let service else {
            // Without a selected list there are no groceries. A selected list this context
            // cannot resolve is a failure, not an empty list; resolving it requests a new read.
            visibleRows = selection.listID == nil ? .loaded(VisibleNeedRows(householdID: selection.householdID,
                listID: nil, presentationID: presentation?.id, objectIDs: [])) : .failed
            if storeCountSnapshot != nil { storeCountSnapshot = nil }
            return }
        let filter = currentNeedFilter
        let cartedNeedIDs = personalCart?.cartedNeedIDs ?? []
        let presentationID = presentation?.id
        projectionRefresh.request {
            let isCurrent = {
                selection.householdID == householdID && selection.listID == listID &&
                    presentation?.id == presentationID && presentation?.isActive != false &&
                    currentNeedFilter == filter
            }
            do {
                let projected = try await Task.detached(priority: .userInitiated) {
                    let projection = try service.groceryNeedProjection(
                        householdID: householdID, listID: listID, filter: filter
                    )
                    return (
                        ids: Set(projection.matchingNeedIDs),
                        counts: projection.storeCounts(excluding: cartedNeedIDs),
                        shareIDs: projection.shareableNeedIDs(for: filter.purchase.selectedStoreID, excluding: cartedNeedIDs)
                    )
                }.value
                guard isCurrent() else { return }
                ShoppingPerformanceTrace.launchEvent("Grocery projection published", "matches=\(projected.ids.count)")
                projectionRevision.published = revision
                let counts = StoreCountSnapshot(
                    scope: PersonalCartScopeSnapshot(householdID: householdID, listID: listID),
                    presentationID: presentationID, values: projected.counts,
                    selectedStoreID: filter.purchase.selectedStoreID, shareableNeedIDs: projected.shareIDs
                )
                if storeCountSnapshot != counts { storeCountSnapshot = counts }
                if projectionRevision.shareWhenPublished, revision == projectionRevision.requested {
                    projectionRevision.shareWhenPublished = false
                    let text = storeShareText(requiringLatestRead: true)
                    if !text.isEmpty { present(.storeShare(GroceryStoreShare(text: text))) }
                }
                let matchingIDs = projected.ids
                let rows = ProjectionLoad.loaded(VisibleNeedRows(
                    householdID: householdID, listID: listID, presentationID: presentationID,
                    objectIDs: Set(GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList)
                        .filter { matchingIDs.contains($0.id) }.map(\.objectID))
                ))
                // Republishing identical rows would still invalidate the list mid-navigation.
                if visibleRows != rows { visibleRows = rows }
                if let pending = projectionRevision.saveFeedback.take(published: revision),
                   case .loaded(let published) = rows {
                    showSaveFeedback(pending, visibleObjectIDs: published.objectIDs)
                }
                if staleProjectionMessage != nil { staleProjectionMessage = nil }
            } catch {
                guard isCurrent() else { return }
                projectionRevision.shareWhenPublished = false
                projectionRevision.saveFeedback.drop()
                // Rows this list already showed stay, with the stale notice, rather than blanking it.
                if visibleNeedObjectIDs != nil {
                    staleProjectionMessage = error.localizedDescription
                    return
                }
                failure = GroceryActionFailure(action: .load, error: error)
                visibleRows = .failed
                storeCountSnapshot = nil
            }
        }
    }

    private var currentNeedFilter: GroceryNeedFilter {
        GroceryNeedFilter(
            purchase: PurchaseFilter(
                selectedStoreID: navigation.selectedStoreID,
                includedStoreIDs: navigation.includedStoreIDs,
                excludedStoreIDs: navigation.excludedStoreIDs
            ),
            text: navigation.searchText,
            categoryID: navigation.categoryID,
            urgency: navigation.urgentOnly ? NeedUrgency.urgent.rawValue : nil
        )
    }

    private func resetView() {
        navigation.searchText = ""
        navigation.selectAll()
        navigation.resetFilters()
        refreshProjection()
    }

    private func shoppingRow(_ need: Need, context: GroceryRowContext) -> some View {
        GroceryNeedRow(
            need: need,
            model: context.model(for: need,
                personalCarted: personalCart.map { $0.contains(need.id) },
                otherCartCount: personalCart?.presence.filter { $0.needID == need.id }.count ?? 0,
                cartActionAvailable: !(personalCart?.isCartTransitionPending(need.id) ?? false) &&
                    !pendingCartActionNeedIDs.contains(need.id),
                quantityActionAvailable: !pendingNeedQuantityIDs.contains(need.id)),
            onEdit: focus,
            onCartedChange: setCarted,
            onQuantityChange: setQuantity,
            onRemoved: { operationID, householdID, listID in
                removed(operationID, scope: GroceryAddScope(
                    householdID: householdID, listID: listID,
                    selectedStoreID: nil, selectedStoreName: nil
                ))
            }
        )
        .equatable()
        .shoppingListRowInsets()
    }

    private func setCarted(_ need: Need, _ carted: Bool) {
        guard let service, let canonicalList, let householdID = canonicalList.household?.id,
              GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList).contains(need) else { return }
        let needID = need.id
        let name = need.item?.name ?? need.title
        let listID = canonicalList.id
        let personalCart = self.personalCart
        if personalCart?.isCartTransitionPending(needID) == true || pendingCartActionNeedIDs.contains(needID) { return }
        pendingCartActionNeedIDs.insert(needID)
        Task {
            defer { pendingCartActionNeedIDs.remove(needID) }
            do {
                if let personalCart {
                    if carted { try await personalCart.cart(needID) }
                    else if let entry = personalCart.entries.first(where: { $0.needID == needID }) {
                        try await personalCart.uncart(entry).value
                    }
                } else {
                    try await Task.detached(priority: .userInitiated) {
                        try service.setNeedCarted(needID: needID, householdID: householdID, listID: listID, carted: carted)
                    }.value
                }
                guard presentation?.isActive != false,
                      selection.householdID == householdID, selection.listID == listID else { return }
                hapticFeedback.play(.lightImpact)
                refreshProjection()
                // The toast host announces each change, including the coalesced count.
                if carted { toastCenter?.show("\(name) moved to In cart.", severity: .success, coalescing: .movedToInCart) }
            } catch { failure = GroceryActionFailure(action: carted ? .addToCart : .removeFromCart, error: error) }
        }
    }

    private func isInMyCart(_ need: Need) -> Bool {
        personalCart?.contains(need.id) ?? need.carted
    }

    private func isOutstanding(_ need: Need) -> Bool {
        GroceryRowScope.isOutstanding(need, outstandingNeedIDs: personalCart?.outstandingNeedIDs)
    }

    private func categoryID(for need: Need) -> UUID? {
        need.item?.category?.id ?? (need.kind == NeedKind.oneTime.rawValue ? need.oneTimeCategory?.id : nil)
    }

    private func categoryName(for need: Need) -> String {
        guard let id = categoryID(for: need),
              let category = activeCategories.first(where: { $0.id == id }) else { return "Uncategorized" }
        return category.name
    }

    private func setQuantity(_ need: Need, _ quantity: Int64?) {
        guard let service, let canonicalList, let householdID = canonicalList.household?.id,
              quantity.map({ (1...99).contains($0) }) ?? true,
              GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList).contains(need) else { return }
        let needID = need.id
        guard pendingNeedQuantityIDs.insert(needID).inserted else { return }
        let listID = canonicalList.id
        Task {
            defer { pendingNeedQuantityIDs.remove(needID) }
            do {
                try await Task.detached(priority: .userInitiated) {
                    try service.setNeedQuantity(
                        needID: needID, householdID: householdID, listID: listID, quantity: quantity)
                }.value
            } catch { failure = GroceryActionFailure(action: .changeQuantity, error: error) }
        }
    }
}

private extension ShoppingToastCoalescing {
    static var movedToInCart: ShoppingToastCoalescing {
        ShoppingToastCoalescing(key: "movedToInCart") { "\($0) items moved to In cart." }
    }
}
