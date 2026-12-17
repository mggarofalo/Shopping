import CoreData
import os
import SwiftUI

private struct CatalogRowSource: Hashable {
    let groupID: CatalogCollectionSectionID
    let itemID: UUID
}

struct CatalogView: View {
    @Environment(\.persistencePresentation) private var presentation
    @Environment(\.needService) private var service
    @Environment(\.hapticFeedback) private var hapticFeedback
    @Environment(\.persistenceSelection) private var selection
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.shoppingToastCenter) private var toastCenter
    @FetchRequest(fetchRequest: NavigationFetchRequests.items()) private var items: FetchedResults<Item>
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores: FetchedResults<Store>
    @FetchRequest(fetchRequest: NavigationFetchRequests.categories()) private var categories: FetchedResults<Category>
    @FetchRequest(fetchRequest: NavigationFetchRequests.needs()) private var needs: FetchedResults<Need>
    @FetchRequest(fetchRequest: PurchaseRulesStoreScope.listsRequest()) private var lists: FetchedResults<GroceryList>
    @FetchRequest(fetchRequest: NavigationFetchRequests.households()) private var households: FetchedResults<Household>
    @State private var searchText = ""
    @State private var searchPresented = false
    @State private var filters = CatalogFilterState()
    @State private var projectedIDs: ProjectionLoad<Set<UUID>> = .loading
    @State private var catalogRefresh = CoalescedRefresh()
    @State private var removalTargets: [UUID: CatalogNeedRemovalTarget] = [:]
    @State private var membershipConflicts: Set<UUID> = []
    @State private var membershipAvailable = false
    /// The list and items the membership values above were read for.
    @State private var membershipRead: CatalogMembershipRead?
    @State private var showingFilters = false
    @State private var renderedGroups: [ItemCollectionSection<CatalogCollectionSectionID, Item>] = []
    @State private var editor: CatalogEditSession?
    @State private var actions = CatalogActionsModel()
    @State private var selectedIDs: Set<UUID> = []
    @State private var editMode: EditMode = .inactive
    @State private var addConfirmation: CatalogAddConfirmation?
    @State private var pendingRevealID: UUID?
    @State private var highlightedItemID: UUID?
    @State private var highlightTask: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject var navigation: GroceryNavigationState

    private var canonicalList: GroceryList? {
        CatalogScope.canonicalList(
            lists: Array(lists), households: Array(households), selection: selection
        )
    }
    private var household: Household? { canonicalList?.household }
    private var scopedItems: [Item] { CatalogScope.items(Array(items), household: household) }
    private var scopedCategories: [Category] { CatalogScope.categories(Array(categories), household: household) }
    private var activeCategories: [Category] { scopedCategories.filter { !$0.isArchived } }
    private var validStores: [Store] {
        GroceryRowScope.validStores(Array(stores), canonicalList: canonicalList)
    }
    private var activeStores: [Store] {
        validStores.filter { !$0.isArchived }
    }
    private var visibleItems: [Item] {
        guard let ids = projectedIDs.value else { return [] }
        return scopedItems.filter { ids.contains($0.id) && $0.isArchived == filters.showArchived }
    }
    private var catalogRefreshKeys: [CatalogRefreshKey] {
        scopedItems.map { CatalogRefreshKey(id: $0.id, revision: $0.revision, archived: $0.isArchived) }
            .sorted { $0.id.uuidString < $1.id.uuidString }
    }
    private func makeVisibleGroups(
        from items: [Item]
    ) -> [ItemCollectionSection<CatalogCollectionSectionID, Item>] {
        let signpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
        os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Catalog grouping", signpostID: signpostID)
        defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Catalog grouping", signpostID: signpostID) }
        return CatalogCollectionProjection.sections(
            items: items,
            categories: scopedCategories,
            household: household
        )
    }

    private func presentSystemSearch() {
        guard navigation.systemCatalogRequestID != nil else { return }
        navigation.systemCatalogRequestID = nil
        clearSelection()
        filters = CatalogFilterState()
        searchText = navigation.systemCatalogQuery
        searchPresented = true
    }

    private var hasNarrowing: Bool {
        !searchText.isEmpty || filters.selectedStoreID != nil || filters.count > 0
    }
    private var removalAction: CatalogRemovalAction? { actions.removalTarget?.preview.action }
    private var removalNoticePresented: Binding<Bool> {
        Binding(get: { actions.removalNotice != nil }, set: { if !$0 { actions.removalNotice = nil } })
    }
    private var removalDialogTitle: String {
        guard let target = actions.removalTarget else { return "Remove catalog item?" }
        switch target.preview.action {
        case .archive: return "Archive \(target.name)?"
        case .keepArchived: return "Can’t delete \(target.name)"
        case .delete: return "Delete \(target.name)?"
        }
    }

    private var batchAddConfirmation: Binding<CatalogAddConfirmation?> {
        Binding(
            get: { addConfirmation?.itemName == nil ? addConfirmation : nil },
            set: { if $0 == nil, addConfirmation?.itemName == nil { addConfirmation = nil } }
        )
    }

    var body: some View {
        if presentation?.isActive != false { activeBody }
    }

    private var activeBody: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List(selection: $selectedIDs) {
                    catalogListRows
                }
                .shoppingItemList()
                .contentMargins(.top, 0, for: .scrollContent)
                .accessibilityIdentifier("shopping.catalog.list")
                .onChange(of: pendingRevealID) { _, _ in revealPendingItem(with: proxy) }
                .onChange(of: renderedItemIDs) { _, _ in revealPendingItem(with: proxy) }
            }
            .environment(\.editMode, $editMode)
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(editMode.isEditing ? "\(selectedIDs.count) Selected" : "Catalog")
            .shoppingSearchable(text: $searchText, isPresented: $searchPresented, prompt: "Search catalog")
            .toolbar {
                ShoppingCollectionToolbar(
                    isSelecting: editMode.isEditing, allSelected: selectedIDs == visibleItemIDs,
                    selectAvailable: household != nil && service != nil && !visibleItems.isEmpty, addAvailable: household != nil && service != nil,
                    addTitle: "New catalog item", identifierPrefix: "shopping.catalog",
                    select: { editMode = .active }, add: create, done: clearSelection,
                    toggleAll: {
                        let visible = visibleItemIDs
                        selectedIDs = selectedIDs == visible ? [] : visible
                    }
                )
            }
            .shoppingToastHost()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    if editMode.isEditing {
                        Divider()
                        HStack(spacing: 4) {
                            Button("Delete", systemImage: "trash", role: .destructive) { prepareBatch(.delete) }
                                .tint(.red)
                                .disabled(selectedIDs.isEmpty)
                                .accessibilityIdentifier("shopping.catalog.batchDelete")
                                .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                                .modifier(CatalogBatchDialogs(preview: $actions.batchPreview, apply: applyBatch))
                        Button("Archive", systemImage: "archivebox") { prepareBatch(.archive) }
                        .disabled(!selectedItems.contains(where: { !$0.isArchived }))
                        .accessibilityIdentifier("shopping.catalog.batchArchive")
                        .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                        Button("Restore", systemImage: "arrow.uturn.backward") { prepareBatch(.restore) }
                            .disabled(!selectedItems.contains(where: \.isArchived))
                            .accessibilityIdentifier("shopping.catalog.batchRestore")
                            .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                            Button("Add", systemImage: "note.text.badge.plus") { prepareBatchAdd() }
                                .disabled(!selectedItems.contains(where: { !$0.isArchived }))
                                .accessibilityIdentifier("shopping.catalog.batchAdd")
                                .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                                .modifier(CatalogAddDialogs(
                                    confirmation: batchAddConfirmation,
                                    apply: applyCatalogAdd
                                ))
                        }
                        .labelStyle(.iconOnly)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.bar)
                    }
                }
            }
            .sheet(isPresented: $showingFilters) {
                CatalogFiltersView(filters: $filters, stores: activeStores, categories: activeCategories)
            }
            .sheet(item: $editor) { session in
                CatalogEditorView(session: session, onSaved: { result in
                    catalogItemSaved(result.itemID, wasCreated: result.wasCreated)
                }) { result in
                    switch await prepareIndividualAdd(itemID: result.itemID, itemName: result.itemName) {
                    case .handled: break
                    case .refused(let message), .failed(let message):
                        // The editor shows the reason, so the parent doesn't alert.
                        actions.errorMessage = nil
                        return .failed(message)
                    }
                    guard let confirmation = addConfirmation else { return .completed }
                    addConfirmation = nil
                    return .confirmation(confirmation)
                } onConfirmAdd: { token in
                    // A nil result without an error means the household or list changed
                    // around the add; the editor's item no longer belongs to the shown list.
                    guard await applyCatalogAddResult(token, renewCarted: true) == nil,
                          let message = actions.errorMessage else {
                        editor = nil
                        return nil
                    }
                    // The editor stays open and shows the failure, so the parent doesn't alert.
                    actions.errorMessage = nil
                    return message
                }
            }
            .alert("Catalog item archived", isPresented: removalNoticePresented) {
                Button("OK", role: .cancel) { actions.removalNotice = nil }
            } message: {
                Text(actions.removalNotice ?? "")
            }
            .alert(
                removalDialogTitle,
                isPresented: Binding(
                    get: { actions.removalTarget != nil },
                    set: { if !$0 { actions.removalTarget = nil } }
                )
            ) {
                if removalAction == .archive {
                    Button("Archive item", action: applyRemoval)
                } else if removalAction == .delete {
                    Button("Delete item", role: .destructive, action: applyRemoval)
                }
                Button(removalAction == .keepArchived ? "OK" : "Cancel", role: .cancel) {
                    actions.removalTarget = nil
                }
            } message: {
                if removalAction == .archive {
                    Text("A grocery still uses this catalog item. Archiving keeps that grocery and its saved details available for recovery.")
                } else if removalAction == .keepArchived {
                    Text("A grocery still uses this archived item, so its saved details must remain available for recovery.")
                } else {
                    Text("This item has no grocery history and will be permanently removed from Catalog.")
                }
            }
            .alert(
                "Couldn’t update Catalog",
                isPresented: Binding(
                    get: { actions.errorMessage != nil },
                    set: { if !$0 { actions.errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { actions.errorMessage = nil }
            } message: {
                Text(actions.errorMessage ?? "Unknown error")
            }
            .onAppear { refresh(); presentSystemSearch() }
            .onChange(of: navigation.systemCatalogRequestID) { _, _ in presentSystemSearch() }
            .onChange(of: searchText) { _, _ in refreshAndSanitizeSelection() }
            .onChange(of: filters) { _, _ in refreshAndSanitizeSelection() }
            .onChange(of: catalogRefreshKeys) { _, _ in refreshAndSanitizeSelection() }
            .onChange(of: selection) { _, _ in
                // Items read for the previous Home are not this Home's catalog.
                projectedIDs = .loading
                clearSelection()
                resetFilters()
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSManagedObjectContextObjectsDidChange, object: viewContext)) { _ in
                guard presentation?.isActive != false else { return }
                sanitizeFilters()
                refreshAndSanitizeSelection()
            }
            .onDisappear {
                clearSelection()
                highlightTask?.cancel()
                highlightTask = nil
                pendingRevealID = nil
                highlightedItemID = nil
            }
        }
    }

    @ViewBuilder
    private var catalogListRows: some View {
        // Like Groceries, the home and scope controls share one section above the items.
        Section {
            HomeScopeControl(allowsSwitching: false)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            filterHeader
                .buttonStyle(.borderless)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        switch projectedIDs {
        case .loading:
            Section {
                ProgressView("Loading catalog…")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("shopping.catalog.loading")
                    .onAppear { ShoppingPerformanceTrace.launchEvent("Catalog loading shown") }
            }
        case .failed:
            Section {
                ContentUnavailableView {
                    Label("Couldn’t load catalog", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Try Again", action: refresh)
                }
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("shopping.catalog.loadFailed")
            }
        case .loaded where visibleItems.isEmpty:
            Section {
                ContentUnavailableView {
                    Label(hasNarrowing ? "No matching items" : "No remembered items", systemImage: "books.vertical")
                } description: {
                    Text(hasNarrowing ? "Your filters may hide saved items." : "Save items here to reuse their purchase rules.")
                } actions: {
                    if hasNarrowing { Button("Reset filters", action: resetFilters) }
                    else { Button("New catalog item", action: create).disabled(household == nil) }
                }
                .listRowBackground(Color.clear)
                .onAppear { ShoppingPerformanceTrace.launchEvent("Catalog empty state shown", hasNarrowing ? "narrowed" : "") }
            }
        case .loaded:
            ItemCollectionSections(
                sections: renderedGroups,
                itemID: \.objectID
            ) { groupID, item in
                let source = CatalogRowSource(groupID: groupID, itemID: item.id)
                Group {
                    if editMode.isEditing {
                        CatalogItemRow(model: CatalogRowModel(item: item, validStores: validStores))
                            .equatable()
                            .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight, alignment: .leading)
                            .contentShape(Rectangle())
                            .shoppingListRowInsets()
                            .tag(item.id)
                            .accessibilityIdentifier("shopping.catalog.item.\(item.id.uuidString)")
                    } else {
                        catalogRow(item)
                            .tag(item.id)
                        }
                }
                .id(source)
                .listRowBackground(
                    highlightedItemID == item.id ? Color.accentColor.opacity(0.2) : nil
                )
                .accessibilityValue(highlightedItemID == item.id ? "Recently added" : "")
            }
            .onAppear { ShoppingPerformanceTrace.launchEvent("Catalog rows shown", "\(visibleItems.count)") }
        }
    }

    private var visibleItemIDs: Set<UUID> { Set(visibleItems.map(\.id)) }
    private var renderedItemIDs: [UUID] { renderedGroups.flatMap(\.items).map(\.id) }
    private var selectedItems: [Item] { visibleItems.filter { selectedIDs.contains($0.id) } }

    private var filterHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                HStack(spacing: 0) {
                    Menu {
                        ForEach(activeStores, id: \.objectID) { store in
                            Button {
                                filters.selectedStoreID = store.id
                            } label: {
                                if filters.selectedStoreID == store.id {
                                    Label(store.name, systemImage: "checkmark")
                                } else {
                                    Text(store.name)
                                }
                            }
                        }
                    } label: {
                        ShoppingScopeLabel(title: filters.selectedStoreID == nil ? "Store" : selectedStoreName,
                                           systemImage: "storefront")
                    }
                    .menuStyle(.button)
                    .accessibilityIdentifier("shopping.catalog.store.menu")
                    if filters.selectedStoreID != nil {
                        Button {
                            filters.selectedStoreID = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .frame(minWidth: 44, minHeight: ShoppingListMetrics.minimumRowHeight)
                        }
                        .accessibilityLabel("Clear selected store")
                        .accessibilityIdentifier("shopping.catalog.store.clear")
                    }
                }
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 8) }
                Button {
                    showingFilters = true
                } label: {
                    ShoppingScopeLabel(title: "Filters\(filters.count == 0 ? "" : " \(filters.count)")",
                        systemImage: "line.3.horizontal.decrease.circle")
                }
                .accessibilityIdentifier("shopping.catalog.filters")
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil,
                       alignment: .trailing)
            }
            if filters.count > 0 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(activeStores.filter { filters.includedStoreIDs.contains($0.id) }, id: \.objectID) { store in
                            chip("Includes: \(store.name)") { filters.includedStoreIDs.remove(store.id) }
                        }
                        ForEach(activeStores.filter { filters.excludedStoreIDs.contains($0.id) }, id: \.objectID) { store in
                            chip("Excludes: \(store.name)") { filters.excludedStoreIDs.remove(store.id) }
                        }
                        ForEach(activeCategories.filter { filters.categoryIDs.contains($0.id) }, id: \.objectID) { category in
                            chip(category.name) { filters.categoryIDs.remove(category.id) }
                        }
                        if filters.showArchived { chip("Archived") { filters.showArchived = false } }
                    }
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 4)
    }

    private var selectedStoreName: String {
        guard let id = filters.selectedStoreID else { return "Choose store" }
        return activeStores.first(where: { $0.id == id })?.name ?? "Choose store"
    }

    private func catalogRow(_ item: Item) -> some View {
        Button { edit(item) } label: {
            CatalogItemRow(model: CatalogRowModel(item: item, validStores: validStores))
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("shopping.catalog.item.\(item.id.uuidString)")
        .shoppingListRowInsets()
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !item.isArchived && membershipAvailable {
                if membershipConflicts.contains(item.id) {
                    Button("Review duplicates", systemImage: "exclamationmark.triangle") {
                        actions.errorMessage = "This item has multiple grocery entries. Review them in Groceries before removing it here."
                    }
                    .tint(.orange)
                } else if let target = removalTargets[item.id] {
                    Button { removeFromList(target) } label: {
                        Label("Remove from list", systemImage: "minus.circle").labelStyle(.iconOnly)
                    }
                    .tint(.orange)
                    .accessibilityIdentifier("shopping.catalog.removeFromList.\(item.id.uuidString)")
                } else {
                    Button { prepareIndividualAdd(item) } label: {
                        Label("Add to list", systemImage: "note.text.badge.plus").labelStyle(.iconOnly)
                    }
                    .tint(.groceryAccentFill)
                    .accessibilityIdentifier("shopping.catalog.addToList.\(item.id.uuidString)")
                }
            }
            Button { prepareArchive(item) } label: {
                Label(item.isArchived ? "Restore" : "Archive", systemImage: item.isArchived ? "arrow.uturn.backward" : "archivebox").labelStyle(.iconOnly)
            }
            .tint(item.isArchived ? .groceryAccentFill : .orange)
            .accessibilityLabel(item.isArchived ? "Restore" : "Archive")
            .accessibilityIdentifier("shopping.catalog.swipeArchive.\(item.id.uuidString)")
            Button(role: .destructive) { prepareRemoval(item) } label: {
                Label("Delete", systemImage: "trash").labelStyle(.iconOnly)
            }
            .tint(.red)
            .accessibilityIdentifier("shopping.catalog.swipeDelete.\(item.id.uuidString)")
        }
        .contextMenu {
            Button("Select", systemImage: "checkmark.circle") { beginSelection(with: item.id) }
                .accessibilityIdentifier("shopping.catalog.contextSelect.\(item.id.uuidString)")
            if !item.isArchived && membershipAvailable {
                if membershipConflicts.contains(item.id) {
                    Button("Review duplicates", systemImage: "exclamationmark.triangle") {
                        actions.errorMessage = "This item has multiple grocery entries. Review them in Groceries before removing it here."
                    }
                    .tint(.orange)
                } else if let target = removalTargets[item.id] {
                    Button("Remove from list", systemImage: "minus.circle") {
                        removeFromList(target)
                    }
                } else {
                    Button("Add to list", systemImage: "note.text.badge.plus") {
                        prepareIndividualAdd(item)
                    }
                }
            }
            Button(item.isArchived ? "Restore" : "Archive",
                   systemImage: item.isArchived ? "arrow.uturn.backward" : "archivebox") {
                prepareArchive(item)
            }
            Button("Delete", systemImage: "trash", role: .destructive) {
                prepareRemoval(item)
            }
        }
        .accessibilityAction(named: Text(item.isArchived ? "Restore" : "Archive")) {
            prepareArchive(item)
        }
        .catalogListAccessibilityAction(
            enabled: !editMode.isEditing && !item.isArchived && membershipAvailable && !membershipConflicts.contains(item.id),
            title: removalTargets[item.id] == nil ? "Add \(item.name) to list" : "Remove \(item.name) from list"
        ) {
            if let target = removalTargets[item.id] { removeFromList(target) }
            else { prepareIndividualAdd(item) }
        }
        .accessibilityAction(named: Text("Delete \(item.name)")) {
            prepareRemoval(item)
        }
    }

    private func beginSelection(with itemID: UUID) {
        guard !editMode.isEditing, household != nil, service != nil,
              visibleItemIDs.contains(itemID) else { return }
        selectedIDs = [itemID]
        editMode = .active
    }

    private func chip(_ title: String, remove: @escaping () -> Void) -> some View {
        SelectionPill(title: title, isSelected: true, systemImage: "xmark", action: remove)
            .accessibilityLabel("Remove filter: \(title)")
    }

    /// Runs on every store change, including CloudKit merges, so it writes `filters` only when
    /// a filter actually became invalid; any write would re-render the whole list (SHOPPING-272).
    private func sanitizeFilters() {
        guard presentation?.isActive != false else { return }
        let ids = Set(activeStores.map(\.id))
        var sanitized = filters
        if let selectedStoreID = sanitized.selectedStoreID, !ids.contains(selectedStoreID) {
            sanitized.selectedStoreID = nil
        }
        sanitized.includedStoreIDs.formIntersection(ids)
        sanitized.excludedStoreIDs.formIntersection(ids)
        sanitized.categoryIDs.formIntersection(Set(activeCategories.map(\.id)))
        if sanitized != filters { filters = sanitized }
    }

    private func refresh() {
        guard presentation?.isActive != false else { return }
        guard let service, let householdID = selection.householdID else {
            projectedIDs = .loaded([])
            membershipRead = nil
            clearMembership()
            renderedGroups = []
            return
        }
        let query = filters.query(text: searchText)
        let showArchived = filters.showArchived
        let listID = canonicalList?.id
        catalogRefresh.request {
            let isCurrent = {
                selection.householdID == householdID && canonicalList?.id == listID &&
                    filters.query(text: searchText) == query && filters.showArchived == showArchived &&
                    presentation?.isActive != false
            }
            do {
                let refreshedIDs = try await BlockingWriterWork.run {
                    Set(try service.filteredCatalogItemIDs(
                        householdID: householdID, filter: query, includeArchived: showArchived))
                }
                guard isCurrent() else { return }
                ShoppingPerformanceTrace.launchEvent("Catalog projection published", "matches=\(refreshedIDs.count)")
                // Store changes reread the catalog; republishing equal results would re-render every row.
                if projectedIDs != .loaded(refreshedIDs) { projectedIDs = .loaded(refreshedIDs) }
                rebuildRenderedGroups(projectedIDs: refreshedIDs)
                await refreshMembership(itemIDs: refreshedIDs, service: service,
                    householdID: householdID, listID: listID, isCurrent: isCurrent)
            } catch {
                guard isCurrent() else { return }
                projectedIDs = .failed
                removalTargets = [:]
                renderedGroups = []
                actions.errorMessage = CatalogErrorCopy.actionMessage(error)
            }
        }
    }

    private func refreshMembership(itemIDs: Set<UUID>, service: NeedService, householdID: UUID,
                                   listID: UUID?, isCurrent: @escaping () -> Bool) async {
        // Another Home or list must never show this list's targets, and newly shown items
        // have none yet, so a different read clears them first. Rereading the same items keeps
        // them while the read runs: every store change rereads, and clearing re-rendered every
        // row (SHOPPING-272). Each target carries its revision, so removing one that changed
        // meanwhile is rejected rather than misapplied.
        let read = listID.map { CatalogMembershipRead(householdID: householdID, listID: $0, itemIDs: itemIDs) }
        if read != membershipRead {
            membershipRead = read
            clearMembership()
        }
        guard let listID else { return }
        do {
            let memberships = try await BlockingWriterWork.run {
                try service.catalogListMembership(itemIDs: itemIDs, householdID: householdID, listID: listID)
            }
            guard isCurrent() else { return }
            var targets: [UUID: CatalogNeedRemovalTarget] = [:]
            var conflicts: Set<UUID> = []
            for (itemID, membership) in memberships {
                switch membership {
                case .absent: break
                case .ambiguous: conflicts.insert(itemID)
                case .present(let needID, let revision):
                    targets[itemID] = CatalogNeedRemovalTarget(
                        needID: needID, revision: revision, householdID: householdID, listID: listID
                    )
                }
            }
            if removalTargets != targets { removalTargets = targets }
            if membershipConflicts != conflicts { membershipConflicts = conflicts }
            if !membershipAvailable { membershipAvailable = true }
        } catch {
            guard isCurrent() else { return }
            clearMembership()
            // Keep catalog editing available even if grocery membership cannot be read safely.
            actions.errorMessage = CatalogErrorCopy.actionMessage(error)
        }
    }

    private func clearMembership() {
        if !removalTargets.isEmpty { removalTargets = [:] }
        if !membershipConflicts.isEmpty { membershipConflicts = [] }
        if membershipAvailable { membershipAvailable = false }
    }

    private func rebuildRenderedGroups(projectedIDs ids: Set<UUID>? = nil) {
        guard let ids = ids ?? projectedIDs.value else { return }
        let items = scopedItems.filter {
            ids.contains($0.id) && $0.isArchived == filters.showArchived
        }
        let groups = makeVisibleGroups(from: items)
        if renderedGroups != groups { renderedGroups = groups }
    }

    private func refreshAndSanitizeSelection() {
        guard presentation?.isActive != false else { return }
        refresh()
        let selected = selectedIDs.intersection(visibleItemIDs)
        if selected != selectedIDs { selectedIDs = selected }
    }

    private func resetFilters() { searchText = ""; filters = CatalogFilterState(); refresh() }

    private func catalogItemSaved(_ itemID: UUID, wasCreated: Bool) {
        guard wasCreated else {
            refresh()
            return
        }
        pendingRevealID = itemID
        resetFilters()
    }

    private func revealPendingItem(with proxy: ScrollViewProxy) {
        guard let itemID = pendingRevealID,
              let source = renderedGroups.lazy.compactMap({ group in
                  group.items.contains(where: { $0.id == itemID })
                      ? CatalogRowSource(groupID: group.id, itemID: itemID)
                      : nil
              }).first
        else { return }
        pendingRevealID = nil
        if reduceMotion {
            proxy.scrollTo(source, anchor: .center)
        } else {
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo(source, anchor: .center)
            }
        }
        highlightedItemID = itemID
        let itemName = scopedItems.first(where: { $0.id == itemID })?.name ?? "Item"
        UIAccessibility.post(notification: .announcement, argument: "Added \(itemName) to Catalog")
        highlightTask?.cancel()
        highlightTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, highlightedItemID == itemID else { return }
            if reduceMotion {
                highlightedItemID = nil
            } else {
                withAnimation(.easeOut(duration: 0.25)) { highlightedItemID = nil }
            }
        }
    }

    private func create() {
        guard household != nil else { return }
        editor = CatalogEditSession(selection: selection, itemID: nil, values: CatalogItemValues(
            name: searchText, notes: "", categoryID: nil,
            anyStore: true, storeIDs: []
        ))
    }

    private func edit(_ item: Item) {
        editor = CatalogEditSession(selection: selection, itemID: item.id, values: item.catalogValues)
    }

    /// The screen's environment and list, captured for one command.
    private var actionContext: CatalogCommandContext {
        CatalogCommandContext(service: service, presentation: presentation, selection: selection,
            householdID: canonicalList?.household?.id, listID: canonicalList?.id)
    }

    /// Carries out what a command decided the screen should do next.
    private func apply(_ feedback: CatalogActionFeedback) {
        if feedback.clearsSelection { clearSelection() }
        if feedback.refreshes { refresh() }
        if let toast = feedback.toast {
            toastCenter?.show(toast.message, severity: toast.severity, duration: toast.duration,
                              action: toast.action.map(toastAction))
        }
        if let haptic = feedback.haptic { hapticFeedback.play(haptic) }
    }

    private func toastAction(_ action: CatalogActionFeedback.Toast.Action) -> ShoppingToastAction {
        switch action {
        case .undoRemoval(let undo):
            ShoppingToastAction(title: "Undo", accessibilityIdentifier: "shopping.catalog.undoRemove") {
                guard actions.canUndo(undo, context: actionContext) else { return false }
                let context = actionContext
                Task { apply(await actions.restore(undo, context: context)) }
                return true
            }
        }
    }

    private func prepareArchive(_ item: Item) {
        guard scopedItems.contains(item) else { return }
        let itemID = item.id, archived = !item.isArchived, context = actionContext
        Task { apply(await actions.setArchived(itemID: itemID, archived: archived, context: context)) }
    }

    private func prepareRemoval(_ item: Item) {
        guard scopedItems.contains(item) else { return }
        let itemID = item.id, itemName = item.name, context = actionContext
        Task { await actions.prepareRemoval(itemID: itemID, itemName: itemName, context: context) }
    }

    private func applyRemoval() {
        guard let target = actions.removalTarget else {
            actions.errorMessage = CatalogActionsModel.returnToHousehold
            return
        }
        let context = actionContext
        Task { apply(await actions.applyRemoval(target, context: context)) }
    }

    private func prepareBatch(_ action: ManagementBatchAction) {
        let ids = selectedIDs, context = actionContext
        Task { apply(await actions.prepareBatch(action, ids: ids, context: context)) }
    }

    private func removeFromList(_ target: CatalogNeedRemovalTarget) {
        let context = actionContext
        Task { apply(await actions.removeFromList(target, context: context)) }
    }

    private enum IndividualAddOutcome {
        case handled
        /// The add was not attempted; the reason has not been shown yet.
        case refused(String)
        /// The add failed; the reason may already be in `actions.errorMessage`.
        case failed(String)
    }

    private func prepareIndividualAdd(_ item: Item) {
        let itemID = item.id, itemName = item.name
        Task {
            if case .refused(let reason) = await prepareIndividualAdd(
                itemID: itemID, itemName: itemName, opensExisting: false) {
                showCatalogNotice(reason, severity: .notice)
            }
        }
    }

    private func prepareIndividualAdd(itemID: UUID, itemName: String, opensExisting: Bool = true) async -> IndividualAddOutcome {
        guard let preview = await captureCatalogAdd(ids: [itemID]) else {
            return .failed(actions.errorMessage ?? "The catalog item or household is no longer available.")
        }
        switch CatalogIndividualAddStep(entry: preview.token.entries.first, opensExisting: opensExisting) {
        case .apply:
            guard await applyCatalogAddResult(preview.token, renewCarted: false) != nil else {
                return .failed(actions.errorMessage ?? "The catalog item could not be added.")
            }
        case .openExisting:
            let result = await applyCatalogAddResult(preview.token, renewCarted: false)
            guard let result else {
                return .failed(actions.errorMessage ?? "The existing grocery could not be opened.")
            }
            if let id = result.existingNeedIDs.first { viewNeed(id) }
        case .confirmNeedAgain:
            addConfirmation = CatalogAddConfirmation(preview: preview, itemName: itemName)
        case .refuse(let reason):
            refresh()
            return .refused(reason)
        }
        return .handled
    }

    private func prepareBatchAdd() {
        let ids = selectedIDs
        Task {
            guard let preview = await captureCatalogAdd(ids: ids) else { return }
            addConfirmation = CatalogAddConfirmation(preview: preview, itemName: nil)
        }
    }

    private func captureCatalogAdd(ids: Set<UUID>) async -> CatalogAddPreview? {
        guard let service, let list = canonicalList, let householdID = list.household?.id else { return nil }
        let listID = list.id
        do {
            let preview = try await BlockingWriterWork.run {
                try service.captureCatalogAdd(itemIDs: ids, householdID: householdID,
                    listID: listID, selectedStoreID: nil)
            }
            guard selection.householdID == householdID, selection.listID == listID else { return nil }
            return preview
        } catch {
            actions.errorMessage = CatalogErrorCopy.actionMessage(error)
            return nil
        }
    }

    private func applyCatalogAdd(_ token: CatalogAddToken) {
        Task { _ = await applyCatalogAddResult(token, renewCarted: true) }
    }

    private func applyCatalogAddResult(_ token: CatalogAddToken, renewCarted: Bool) async -> CatalogAddResult? {
        guard let service, selection.householdID == token.householdID,
              selection.listID == token.listID else {
            addConfirmation = nil
            clearSelection()
            showCatalogNotice(
                "The household changed. Select the items again.",
                severity: .notice
            )
            return nil
        }
        do {
            let result = try await BlockingWriterWork.run {
                try service.applyCatalogAdd(token, renewCarted: renewCarted)
            }
            guard selection.householdID == token.householdID, selection.listID == token.listID else { return nil }
            addConfirmation = nil
            clearSelection()
            let addedItemIDs = Set(result.addedItemIDs(from: token))
            ShoppingApplicationRuntime.shared.donations.userAdded(
                scopedItems.filter { addedItemIDs.contains($0.id) }.map(\.name),
                householdID: token.householdID, listID: token.listID)
            let visibleNeedID = result.addedNeedIDs.first ?? result.renewedNeedIDs.first
            showCatalogNotice(
                CatalogAddCopy.result(result),
                needID: visibleNeedID,
                severity: result.archivedCount > 0 || result.ineligibleCount > 0
                    || result.changedCount > 0 || result.missingCount > 0
                    ? .notice : .success
            )
            hapticFeedback.play(result.addedNeedIDs.isEmpty && result.renewedNeedIDs.isEmpty ? .lightImpact : .success)
            return result
        } catch {
            addConfirmation = nil
            actions.errorMessage = CatalogErrorCopy.actionMessage(error)
            return nil
        }
    }

    private func viewNeed(_ id: UUID) {
        navigation.requestNeedFocus(id)
    }

    private func showCatalogNotice(
        _ message: String,
        needID: UUID? = nil,
        severity: ShoppingToastSeverity
    ) {
        let action = needID.map { id in
            ShoppingToastAction(
                title: "View",
                accessibilityIdentifier: "shopping.catalog.viewNeed"
            ) {
                viewNeed(id)
                return true
            }
        }
        toastCenter?.show(message, severity: severity, action: action)
    }

    private func applyBatch(_ token: ManagementBatchToken) {
        let context = actionContext
        Task { apply(await actions.applyBatch(token, context: context)) }
    }

    private func clearSelection() { selectedIDs = []; editMode = .inactive }

}

private extension View {
    @ViewBuilder
    func catalogListAccessibilityAction(
        enabled: Bool,
        title: String,
        action: @escaping () -> Void
    ) -> some View {
        if enabled {
            accessibilityAction(named: Text(title), action)
        } else {
            self
        }
    }
}

#Preview("Catalog · populated") { ShoppingPreviewHost(.populated) { CatalogView(navigation: GroceryNavigationState()) } }
#Preview("Catalog · empty") { ShoppingPreviewHost(.empty) { CatalogView(navigation: GroceryNavigationState()) } }
#Preview("Catalog · large text") {
    ShoppingPreviewHost(.largeText) {
        CatalogView(navigation: GroceryNavigationState()).environment(\.dynamicTypeSize, .accessibility3)
    }
}
