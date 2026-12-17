import CoreData
import SwiftUI
#if DEBUG
import Darwin
#endif

struct CartedGroceriesView: View {
    @Environment(\.persistencePresentation) private var presentation
    @Environment(\.needService) private var service
    @Environment(\.hapticFeedback) private var hapticFeedback
    @Environment(\.persistenceSelection) private var selection
    @Environment(\.shoppingToastCenter) private var toastCenter
    @Environment(\.managedObjectContext) private var viewContext
    @FetchRequest(fetchRequest: NavigationFetchRequests.needs()) private var needs: FetchedResults<Need>
    @FetchRequest(fetchRequest: NavigationFetchRequests.lists()) private var lists:
        FetchedResults<GroceryList>
    @FetchRequest(fetchRequest: NavigationFetchRequests.households()) private var households:
        FetchedResults<Household>
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores: FetchedResults<Store>
    @FetchRequest(fetchRequest: NavigationFetchRequests.categories()) private var categories:
        FetchedResults<Category>
    @FetchRequest(fetchRequest: NavigationFetchRequests.people()) private var people: FetchedResults<Person>
    /// Rows show catalog names and purchase rules from items, which no request here observes.
    /// An item change re-renders the screen; rows whose models are unchanged skip.
    @State private var itemRevision = 0
    @ObservedObject var navigation: GroceryNavigationState
    @State private var projection: ProjectionLoad<CartProjection> = .loading
    @State private var projectionRefresh = CoalescedRefresh()
    @State private var rowCommands = GroceryRowCommands()
    @State private var isPreparingCheckout = false
    @State private var isConfirmingCheckout = false
    @State private var showingFilters = false
    /// In cart has no sheet queue; it presents its store picker and quantity sheet itself.
    @State private var showingStores = false
    @State private var quantityRequest: GroceryQuantityRequest?
    @State private var checkoutDraft: CheckoutDraft?
    /// The one error channel: shown inside the checkout sheet while a draft is open, as an alert otherwise.
    @State private var failureMessage: String?
    var onEdit: ((Need) -> Void)?
    var onUncarted: ((UUID, UUID, UUID) -> Void)?
    var onRemoved: ((UUID, UUID, UUID) -> Void)?

    init(
        navigation: GroceryNavigationState,
        onEdit: ((Need) -> Void)? = nil,
        onUncarted: ((UUID, UUID, UUID) -> Void)? = nil,
        onRemoved: ((UUID, UUID, UUID) -> Void)? = nil
    ) {
        self.navigation = navigation
        self.onEdit = onEdit
        self.onUncarted = onUncarted
        self.onRemoved = onRemoved
    }

    var body: some View {
        if presentation?.isActive != false { activeBody }
    }

    @ViewBuilder
    private var activeBody: some View {
        let visibleCarted = visibleCartedNeeds
        let activeStores = validActiveStores
        // SwiftUI re-renders for state that body reads, so rows read the item revision.
        let _ = itemRevision
        // Read here, where Observation tracks it, so the quantity sheet's Done follows the write.
        let pendingQuantityNeedIDs = rowCommands.pendingQuantityNeedIDs
        let rowContext = GroceryRowContext(commandScope: presentation?.id, people: Array(people),
            selectedStoreID: navigation.selectedStoreID, activeStores: activeStores)
        List {
            HomeScopeControl(allowsSwitching: false)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            Section {
                GroceryScopeControls(
                    navigation: navigation,
                    stores: activeStores,
                    categories: activeCategories,
                    showStores: { showingStores = true },
                    showFilters: { showingFilters = true }
                )
                .buttonStyle(.borderless)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            switch contentState {
            case .loading:
                Section {
                    ProgressView("Loading cart…")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .listRowBackground(Color.clear)
                        .accessibilityIdentifier("shopping.cart.loading")
                }
            case .failed:
                Section {
                    ContentUnavailableView {
                        Label("Couldn’t load cart", systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button("Try Again", action: configureAndRefresh)
                    }
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("shopping.cart.loadFailed")
                }
            case .empty:
                Section {
                    ContentUnavailableView {
                        Label(navigation.isNarrowed ? "No matching cart items" : "Nothing in cart", systemImage: "cart")
                    } description: {
                        if navigation.isNarrowed {
                            Text("Your filters may hide items already in the cart.")
                        }
                    } actions: {
                        if navigation.isNarrowed {
                            Button("Reset filters", action: resetView)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
            case .rows:
                CompactGrocerySections(
                    sections: grocerySections,
                    itemID: \.objectID
                ) { _, need in
                    row(need, context: rowContext)
                }
            }
        }
        .shoppingItemList()
                .contentMargins(.top, 0, for: .scrollContent)
        .navigationTitle("In cart")
        .navigationBarTitleDisplayMode(.inline)
        .shoppingSearchable(text: $navigation.searchText, prompt: "Search groceries")
        .sheet(isPresented: $showingFilters) {
            GroceryFiltersView(
                navigation: navigation,
                stores: activeStores,
                categories: activeCategories,
                onReset: resetView
            )
        }
        .sheet(isPresented: $showingStores) {
            GroceryStorePicker(navigation: navigation, stores: validActiveStores, counts: [:])
        }
        .sheet(item: $quantityRequest) { request in
            // All carted groceries, not just the filtered rows: a filter or a failed read is not a change.
            let need = allScopedCartedNeeds.first { $0.id == request.needID }
            GroceryQuantitySheet(
                request: request,
                currentRevision: need?.revision,
                writePending: pendingQuantityNeedIDs.contains(request.needID)
            ) { quantity in
                guard let need = allScopedCartedNeeds.first(where: { $0.id == request.needID }),
                      request.canSave(currentRevision: need.revision,
                                      writePending: rowCommands.pendingQuantityNeedIDs.contains(need.id)) else { return }
                setQuantity(need, quantity)
            }
        }
        .sheet(item: Binding(get: { checkoutDraft }, set: { if $0 == nil { closeCheckout() } }),
            content: checkoutSheet)
        .shoppingToastHost()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !visibleCarted.isEmpty {
                HStack {
                    Spacer()
                    Button { prepareCheckout() } label: {
                        Label(checkoutLabel(count: visibleCarted.count), systemImage: "checkmark")
                            .labelStyle(.iconOnly)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.groceryAccentFill)
                    .disabled(isPreparingCheckout || isConfirmingCheckout)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel(checkoutLabel(count: visibleCarted.count))
                    .accessibilityIdentifier("shopping.checkout.start")
                    .padding(.trailing)
                    .padding(.bottom, 8)
                }
            }
        }
        .onAppear(perform: configureAndRefresh)
        .onChange(of: navigation.searchText) { _, _ in refreshProjection() }
        .onChange(of: navigation.selectedStoreID) { _, _ in refreshProjection() }
        .onChange(of: navigation.includedStoreIDs) { _, _ in refreshProjection() }
        .onChange(of: navigation.excludedStoreIDs) { _, _ in refreshProjection() }
        .onChange(of: navigation.urgentOnly) { _, _ in refreshProjection() }
        .onChange(of: navigation.categoryID) { _, _ in refreshProjection() }
        .onChange(of: needs.count) { _, _ in refreshProjection() }
        .onReceive(NotificationCenter.default.publisher(
            for: .NSManagedObjectContextObjectsDidChange,
            object: viewContext
        )) { notification in
            guard presentation?.isActive != false else { return }
            if notification.changesItems { itemRevision &+= 1 }
            configureAndRefresh()
        }
        .alert(
            "Couldn’t update groceries in cart",
            isPresented: Binding(
                // While the checkout sheet is open it shows the message itself.
                get: { failureMessage != nil && checkoutDraft == nil },
                set: { if !$0 { failureMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failureMessage ?? "Unknown error")
        }
    }

    private func row(_ need: Need, context: GroceryRowContext) -> some View {
        GroceryNeedRow(
            need: need,
            model: context.model(for: need,
                cartActionAvailable: !rowCommands.pendingCartNeedIDs.contains(need.id),
                quantityActionAvailable: !rowCommands.pendingQuantityNeedIDs.contains(need.id)),
            onEdit: onEdit,
            onCartedChange: setCarted, onQuantityEdit: { quantityRequest = $0 },
            onRemoved: onRemoved
        )
        .equatable()
        .shoppingListRowInsets()
    }

    private func checkoutSheet(_ draft: CheckoutDraft) -> some View {
        NavigationStack {
            List {
                Section("Items (\(draft.preview.rows.count))") {
                    ForEach(draft.preview.rows, id: \.needID) { row in
                        CheckoutPreviewRow(row: row)
                        .shoppingListRowInsets()
                    }
                }
                if let failureMessage {
                    Section("Couldn’t checkout") {
                        Text(failureMessage).foregroundStyle(.red)
                            .shoppingMultilineText()
                            .shoppingListRowInsets()
                        Button("Retry") { confirmCheckout(draft) }
                            .disabled(isConfirmingCheckout || !selectionMatches(draft))
                            .accessibilityIdentifier("shopping.checkout.retry")
                            .shoppingListRowInsets()
                    }
                } else if !selectionMatches(draft) {
                    Section {
                        Text("Return to the household and list where this preview was created to continue.")
                            .foregroundStyle(.secondary)
                            .shoppingMultilineText()
                            .shoppingListRowInsets()
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Checkout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: closeCheckout) {
                        Label("Cancel", systemImage: "xmark").labelStyle(.iconOnly)
                    }
                        .disabled(isConfirmingCheckout)
                        .accessibilityLabel("Cancel")
                        .accessibilityIdentifier("shopping.checkout.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        confirmCheckout(draft)
                    } label: {
                        Label(checkoutLabel(count: draft.preview.rows.count), systemImage: "checkmark")
                            .labelStyle(.iconOnly)
                    }
                    .disabled(isConfirmingCheckout || !selectionMatches(draft))
                    .accessibilityLabel(checkoutLabel(count: draft.preview.rows.count))
                    .accessibilityIdentifier("shopping.checkout.confirm")
                }
            }
            .interactiveDismissDisabled(isConfirmingCheckout)
        }
    }

    private var canonicalList: GroceryList? {
        GroceryRowScope.canonicalList(Array(lists), households: Array(households), selection: selection)
    }

    private var validActiveStores: [Store] {
        GroceryRowScope.validStores(Array(stores), canonicalList: canonicalList).filter {
            !$0.isArchived
        }
    }

    private var activeCategories: [Category] {
        GroceryRowScope.validCategories(Array(categories), canonicalList: canonicalList).filter {
            !$0.isArchived
        }
    }

    private var allScopedCartedNeeds: [Need] {
        GroceryRowScope.validNeeds(Array(needs), canonicalList: canonicalList).filter {
            $0.carted && !$0.archived
        }
    }

    /// Cart rows read for the current scope; `nil` until that read completes.
    private var visibleNeedObjectIDs: Set<NSManagedObjectID>? {
        guard let loaded = projection.value,
              loaded.householdID == selection.householdID, loaded.listID == canonicalList?.id else { return nil }
        return loaded.objectIDs
    }

    private var visibleCartedNeeds: [Need] {
        guard let visibleNeedObjectIDs else { return [] }
        return allScopedCartedNeeds.filter { visibleNeedObjectIDs.contains($0.objectID) }
    }

    /// Empty-state copy appears only after a read for this scope finished with no rows.
    private var contentState: ContentState {
        if case .failed = projection { return .failed }
        guard visibleNeedObjectIDs != nil else { return .loading }
        return visibleCartedNeeds.isEmpty ? .empty : .rows
    }

    private var grocerySections: [ItemCollectionSection<GroceryCollectionSectionID, Need>] {
        GroceryCollectionProjection.sections(
            needs: visibleCartedNeeds,
            selectedStoreID: navigation.selectedStoreID,
            activeStores: validActiveStores,
            categories: Array(categories),
            household: canonicalList?.household
        )
    }

    private var currentNeedFilter: GroceryNeedFilter { navigation.needFilter(carted: true) }

    private func configureAndRefresh() {
        guard presentation?.isActive != false else { return }
        navigation.configure(
            selection: selection,
            activeStoreIDs: canonicalList == nil ? nil : Set(validActiveStores.map(\.id)),
            activeCategoryIDs: Set(activeCategories.map(\.id))
        )
        refreshProjection()
    }

    private func refreshProjection() {
        guard presentation?.isActive != false else { return }
        guard let service, let householdID = selection.householdID, let listID = canonicalList?.id else {
            projection = .loaded(CartProjection(householdID: selection.householdID,
                listID: canonicalList?.id, objectIDs: []))
            return
        }
        let filter = currentNeedFilter
        projectionRefresh.request {
            let isCurrent = {
                selection.householdID == householdID && canonicalList?.id == listID
                    && currentNeedFilter == filter && presentation?.isActive != false
            }
            guard isCurrent() else { return }
            do {
                let matchingIDs = try await BlockingWriterWork.run {
                    Set(try service.filteredActiveNeedIDs(householdID: householdID, filter: filter))
                }
                guard isCurrent() else { return }
                let loaded = ProjectionLoad.loaded(CartProjection(householdID: householdID, listID: listID,
                    objectIDs: Set(allScopedCartedNeeds.filter { matchingIDs.contains($0.id) }.map(\.objectID))))
                if projection != loaded { projection = loaded }
            } catch {
                guard isCurrent() else { return }
                projection = .failed
            }
        }
    }

    private func resetView() {
        navigation.resetView()
        refreshProjection()
    }

    private func setCarted(_ need: Need, _ carted: Bool) {
        guard let service, let list = canonicalList, let householdID = list.household?.id,
              GroceryRowScope.validNeeds(Array(needs), canonicalList: list).contains(need) else { return }
        let needID = need.id, listID = list.id
        guard let write = rowCommands.setCarted(
            needID, carted: carted, householdID: householdID, listID: listID,
            service: service, personalCart: nil,
            isCurrent: { selection.householdID == householdID && selection.listID == listID }
        ) else { return }
        Task {
            switch await write.value {
            case .leftScope:
                break
            case .completed:
                if !carted { onUncarted?(needID, householdID, listID) }
                hapticFeedback.play(.lightImpact)
                refreshProjection()
            case .failed(let failure):
                failureMessage = failure.message
            }
        }
    }

    private func setQuantity(_ need: Need, _ quantity: Int64?) {
        guard let service, let list = canonicalList, let householdID = list.household?.id,
              GroceryRowScope.validNeeds(Array(needs), canonicalList: list).contains(need) else { return }
        guard let write = rowCommands.setQuantity(
            need.id, quantity: quantity, householdID: householdID, listID: list.id, service: service
        ) else { return }
        Task {
            if case .failed(let failure) = await write.value { failureMessage = failure.message }
        }
    }

    private func prepareCheckout() {
        guard !isPreparingCheckout, let service, let list = canonicalList,
              let householdID = list.household?.id else { return }
        isPreparingCheckout = true
        failureMessage = nil
        let listID = list.id, filter = currentNeedFilter
        let needIDs = Set(visibleCartedNeeds.map(\.id))
        Task {
            defer { isPreparingCheckout = false }
            do {
                let preview = try await BlockingWriterWork.run {
                    try service.prepareClearCarted(householdID: householdID, listID: listID,
                        filter: filter, restrictedToNeedIDs: needIDs)
                }
                guard selection.householdID == householdID, selection.listID == listID else { return }
                checkoutDraft = CheckoutDraft(preview: preview,
                    householdID: householdID, listID: listID)
            } catch { failureMessage = error.localizedDescription }
        }
    }

    /// Closing the draft retires its error in the same update, so the alert never shows it.
    private func closeCheckout() {
        failureMessage = nil
        checkoutDraft = nil
    }

    private func selectionMatches(_ draft: CheckoutDraft) -> Bool {
        selection.householdID == draft.householdID && selection.listID == draft.listID
            && canonicalList != nil
    }

    private func confirmCheckout(_ draft: CheckoutDraft) {
        guard !isConfirmingCheckout, let service, selectionMatches(draft) else { return }
        isConfirmingCheckout = true
        let token = draft.preview.token
        let rowCount = draft.preview.rows.count
        failureMessage = nil
        Task {
            defer { isConfirmingCheckout = false }
            do {
                let cleared = try await BlockingWriterWork.run {
                    try service.clearCarted(using: token)
                }
#if DEBUG
                // Exercise the committed-save / UI-acknowledgement boundary without graceful teardown.
                if ProcessInfo.processInfo.environment["SHOPPING_UI_TEST_STORE_PATH"] != nil,
                    ProcessInfo.processInfo.environment["SHOPPING_UI_TEST_EXIT_AFTER_CLEAR"] == "1" {
                    _exit(0)
                }
#endif
                // The clear is committed: always present its result and Undo, even if the
                // selection changed meanwhile. Undo checks the selection when tapped.
                let result = CheckoutResult(operationID: token.id,
                    householdID: draft.householdID, listID: draft.listID,
                    cleared: cleared, skipped: rowCount - cleared)
                let message = CountCopy.legacyCheckout(cleared: result.cleared, skipped: result.skipped)
                // A clear that cleared nothing recorded nothing to undo.
                toastCenter?.show(message, severity: result.skipped == 0 ? .success : .notice,
                    duration: cleared > 0 ? .undo : nil,
                    action: cleared > 0 ? ShoppingToastAction(title: "Undo",
                        accessibilityIdentifier: "shopping.checkout.undo") { await undo(result) } : nil)
                closeCheckout()
                if cleared > 0 { hapticFeedback.play(.success) }
            } catch { failureMessage = error.localizedDescription }
        }
    }

    /// Restores a checkout and waits for it, so the toast closes only once the restore returns and
    /// stays when it throws, ready for another try (SHOPPING-436).
    private func undo(_ result: CheckoutResult) async -> Bool {
        guard let service, selection.householdID == result.householdID,
            selection.listID == result.listID
        else { return false }
        let operationID = result.operationID, householdID = result.householdID, listID = result.listID
        do {
            let restored = try await BlockingWriterWork.run {
                try service.undoClear(operationID: operationID,
                    expectedHouseholdID: householdID, expectedListID: listID)
            }
            guard selection.householdID == householdID, selection.listID == listID else { return true }
            toastCenter?.showRestoreNotice(restored: restored, expected: result.cleared)
            return true
        } catch {
            failureMessage = error.localizedDescription
            return false
        }
    }

    private func checkoutLabel(count: Int) -> String {
        "Checkout \(CountCopy.items(count))"
    }

    private enum ContentState { case loading, failed, empty, rows }

    /// Carted rows matching the view's filter, stamped with the scope they were read for.
    private struct CartProjection: Equatable {
        let householdID: UUID?
        let listID: UUID?
        let objectIDs: Set<NSManagedObjectID>
    }
}

#Preview("Checklist") {
    ShoppingPreviewHost(.populated) {
        NavigationStack { CartedGroceriesView(navigation: GroceryNavigationState()) }
    }
}
