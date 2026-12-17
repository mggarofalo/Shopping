import CoreData
import SwiftUI

enum StoreManagementScope {
    /// Stores whose name contains the typed name, ignoring case, accents, width and repeated spaces.
    static func nameMatches(_ stores: [Store], name: String) -> [Store] {
        let query = CatalogProjection.normalizedName(name)
        guard !query.isEmpty else { return [] }
        return stores.filter { CatalogProjection.normalizedName($0.name).contains(query) }
    }
}

struct StoreManagementView: View {
    @Environment(\.needService) private var service
    @Environment(\.hapticFeedback) private var hapticFeedback
    @Environment(\.persistenceSelection) private var selection
    @Environment(\.persistencePresentation) private var presentation
    @Environment(\.homeEditorDraftStore) private var draftStore
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores:
        FetchedResults<Store>
    @FetchRequest(fetchRequest: PurchaseRulesStoreScope.listsRequest()) private var lists:
        FetchedResults<GroceryList>
    @FetchRequest(fetchRequest: NavigationFetchRequests.households()) private var households:
        FetchedResults<Household>
    @State private var model = ManagementListModel(entity: .stores)

    private var canonicalList: GroceryList? {
        GroceryRowScope.canonicalList(Array(lists), households: Array(households), selection: selection)
    }

    private var householdStores: [Store] { GroceryRowScope.validStores(Array(stores), canonicalList: canonicalList) }
    private var activeStores: [Store] { householdStores.filter { !$0.isArchived } }
    private var archivedStores: [Store] { householdStores.filter(\.isArchived) }

    private var selectionAvailable: Bool {
        service != nil && canonicalList != nil
    }

    private var commandScope: ManagementCommandScope? { ManagementCommandScope(canonicalList: canonicalList) }

    private var commandContext: ManagementCommandContext? {
        service.map {
            ManagementCommandContext(service: $0, presentation: presentation, haptics: hapticFeedback,
                drafts: draftStore, draftScope: selection.draftScope)
        }
    }

    var body: some View {
        @Bindable var model = model
        Group {
            if model.editMode.isEditing {
                selectableList
            } else {
                standardList
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.editMode, $model.editMode)
        .navigationTitle(model.editMode.isEditing ? "\(model.selectedIDs.count) Selected" : "Stores")
        .toolbar {
            ShoppingCollectionToolbar(
                isSelecting: model.editMode.isEditing, allSelected: model.selectedIDs == Set(householdStores.map(\.id)),
                selectAvailable: selectionAvailable && !householdStores.isEmpty, addAvailable: selectionAvailable,
                addTitle: "Add store", identifierPrefix: "shopping.stores",
                select: { model.editMode = .active }, add: beginCreate, done: model.clearSelection,
                toggleAll: { model.toggleAll(visible: Set(householdStores.map(\.id))) }
            )
        }
        .shoppingToastHost()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.editMode.isEditing {
                Divider()
                HStack(spacing: 4) {
                    Button("Delete", systemImage: "trash", role: .destructive) { prepareBatch(.delete) }
                        .tint(.red)
                        .disabled(model.selectedIDs.isEmpty)
                        .accessibilityIdentifier("shopping.stores.batchDelete")
                        .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                        .confirmationDialog(
                            model.batchPreview.map(ManagementBatchCopy.title) ?? "Delete selected stores?",
                            isPresented: Binding(get: { model.batchPreview != nil }, set: { if !$0 { model.batchPreview = nil } }),
                            titleVisibility: .visible
                        ) {
                            if let preview = model.batchPreview {
                                Button("Delete", role: .destructive) { applyBatch(preview.token) }
                            }
                            Button("Cancel", role: .cancel) { model.batchPreview = nil }
                        } message: {
                            if let preview = model.batchPreview { Text(ManagementBatchCopy.message(preview)) }
                        }
                    Button("Archive", systemImage: "archivebox") { prepareBatch(.archive) }
                        .disabled(!selectedStores.contains(where: { !$0.isArchived }))
                        .accessibilityIdentifier("shopping.stores.batchArchive")
                        .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                    Button("Restore", systemImage: "arrow.uturn.backward") { prepareBatch(.restore) }
                        .disabled(!selectedStores.contains(where: \.isArchived))
                        .accessibilityIdentifier("shopping.stores.batchRestore")
                        .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                    Button("Edit", systemImage: "pencil", action: editSelectedStore)
                        .disabled(selectedStores.count != 1)
                        .accessibilityIdentifier("shopping.stores.batchEdit")
                        .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                }
                .labelStyle(.iconOnly)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.bar)
            }
        }
        .sheet(item: $model.editor, onDismiss: { model.editorError = nil }) { session in
            let available = isCurrent(session)
            ManagementNameEditor(
                title: session.isCreating ? "Add store" : "Rename store",
                name: $model.editorName,
                fieldTitle: "Store name",
                fieldIdentifier: "shopping.stores.name",
                saveLabel: "Save store",
                initiallyFocused: session.isCreating,
                unavailableMessage: session.isCreating
                    ? "This household is unavailable. Your draft is still here."
                    : "This store is no longer available. Your draft is still here.",
                available: available,
                busy: model.isSaving,
                onSave: { save(session) },
                onCancel: { model.editor = nil },
                draftIdentity: model.entity.draftIdentity(session.targetID),
                suggestionsTitle: "Existing stores",
                suggestions: session.isCreating && available ? existingStoreSuggestions(session) : [],
                errorMessage: model.editorError?.localizedDescription
            )
        }
        .alert("Store archived", isPresented: Binding(
            get: { model.removalNotice != nil }, set: { if !$0 { model.removalNotice = nil } }
        )) {
            Button("OK", role: .cancel) { model.removalNotice = nil }
        } message: {
            Text(model.removalNotice ?? "")
        }
        .alert(
            removalTitle,
            isPresented: Binding(
                get: { model.removal != nil },
                set: { if !$0 { model.removal = nil } }
            )
        ) {
            if let removal = model.removal {
                switch removal.action {
                case .archive: Button("Archive store") { remove(removal) }
                case .delete: Button("Delete store", role: .destructive) { remove(removal) }
                case .keepArchived: EmptyView()
                }
            }
            Button(model.removal?.action == .keepArchived ? "OK" : "Cancel", role: .cancel) { model.removal = nil }
        } message: {
            if model.removal?.action == .keepArchived {
                Text("Saved items or groceries still use this archived store, so it must stay archived to keep their purchase rules recoverable.")
            } else if model.removal?.action == .archive {
                Text("This store is still used by saved items or groceries, so it cannot be permanently deleted. You can archive it instead and keep those purchase rules recoverable.")
            } else {
                Text("This store has no catalog or one-time grocery references and will be removed.")
            }
        }
        .alert(
            "Couldn’t update stores",
            isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.error?.localizedDescription ?? "Unknown error")
        }
        .alert("Batch update complete", isPresented: Binding(
            get: { model.batchNotice != nil }, set: { if !$0 { model.batchNotice = nil } }
        )) { Button("OK", role: .cancel) {} } message: { Text(model.batchNotice ?? "") }
        .onChange(of: householdStores.map(\.id)) { _, ids in
            model.keepSelection(in: ids)
        }
        .onDisappear(perform: model.clearSelection)
    }

    private var standardList: some View {
        List {
            storeSection(nil, stores: activeStores, canReorder: true)
            if !archivedStores.isEmpty { storeSection("Archived", stores: archivedStores) }
        }
    }

    private var selectableList: some View {
        @Bindable var model = model
        return List(selection: $model.selectedIDs) {
            storeSection(nil, stores: activeStores, canReorder: true)
            if !archivedStores.isEmpty { storeSection("Archived", stores: archivedStores) }
        }
    }

    private var selectedStores: [Store] { householdStores.filter { model.selectedIDs.contains($0.id) } }

    @ViewBuilder
    private func storeSection(
        _ title: String?,
        stores: [Store],
        canReorder: Bool = false
    ) -> some View {
        Section {
            if canReorder {
                ForEach(stores, id: \.objectID) { store in
                    storeListRow(store)
                }
                .onMove(perform: reorder)
            } else {
                ForEach(stores, id: \.objectID) { store in
                    storeListRow(store)
                }
            }
        } header: { if let title { Text(title) } }
    }

    @ViewBuilder
    private func storeListRow(_ store: Store) -> some View {
        if model.editMode.isEditing {
            storeRow(store)
                .shoppingListRowInsets()
                .tag(store.id)
        } else {
            storeRow(store)
                .shoppingListRowInsets()
        }
    }

    @ViewBuilder
    private func storeRow(_ store: Store) -> some View {
        if model.editMode.isEditing {
            storeRowActions(storeRowLabel(store), store: store)
        } else {
            storeRowActions(
                Button { beginRename(store) } label: {
                    storeRowLabel(store)
                        .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight, alignment: .leading)
                        .contentShape(Rectangle())
                }
                    .buttonStyle(.plain),
                store: store
            )
        }
    }

    private func storeRowActions<Content: View>(_ content: Content, store: Store) -> some View {
        content
        .frame(maxWidth: .infinity, alignment: .leading)
        .shoppingItemRow()
        .contentShape(Rectangle())
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { store.isArchived ? restore(store) : archive(store) } label: {
                Label(store.isArchived ? "Restore" : "Archive", systemImage: store.isArchived ? "arrow.uturn.backward" : "archivebox")
                    .labelStyle(.iconOnly)
            }
            .tint(store.isArchived ? .groceryAccentFill : .orange)
            .disabled(!selectionAvailable)
            .accessibilityIdentifier("shopping.stores.archive.\(store.id.uuidString)")
            Button(role: .destructive) { beginDeletion(store) } label: {
                Label("Delete", systemImage: "trash").labelStyle(.iconOnly)
            }
            .tint(.red)
            .disabled(!selectionAvailable)
            .accessibilityIdentifier("shopping.stores.delete.\(store.id.uuidString)")
        }
        .contextMenu {
            if !model.editMode.isEditing {
                Button("Select", systemImage: "checkmark.circle") { beginSelection(with: store.id) }
                    .accessibilityIdentifier("shopping.stores.contextSelect.\(store.id.uuidString)")
                Button(store.isArchived ? "Restore" : "Archive",
                       systemImage: store.isArchived ? "arrow.uturn.backward" : "archivebox") {
                    if store.isArchived { restore(store) } else { archive(store) }
                }
                Button("Delete", systemImage: "trash", role: .destructive) { beginDeletion(store) }
            }
        }
        .accessibilityAction(named: Text("Edit \(store.name)")) { beginRename(store) }
        .accessibilityAction(named: Text("\(store.isArchived ? "Restore" : "Archive") \(store.name)")) {
            if store.isArchived { restore(store) } else { archive(store) }
        }
        .accessibilityAction(named: Text("Delete \(store.name)")) { beginDeletion(store) }
    }

    private func storeRowLabel(_ store: Store) -> some View {
        ShoppingStatusRowLabel(name: store.name, status: store.isArchived ? "Archived" : nil)
    }

    /// The editor's scope still matches the screen, and a renamed store is still listed.
    private func isCurrent(_ session: ManagementEditorSession) -> Bool {
        session.scope.matches(canonicalList: canonicalList)
            && (session.targetObjectID.map { id in householdStores.contains { $0.objectID == id } } ?? true)
    }

    private func beginCreate() {
        guard let scope = commandScope else { return }
        model.beginCreate(scope: scope)
    }

    private func beginSelection(with storeID: UUID) {
        guard !model.editMode.isEditing, selectionAvailable,
              householdStores.contains(where: { $0.id == storeID }) else { return }
        model.beginSelection(with: storeID)
    }

    private func editSelectedStore() {
        guard selectedStores.count == 1, let store = selectedStores.first else { return }
        model.clearSelection()
        beginRename(store)
    }

    private func beginRename(_ store: Store) {
        guard selectionAvailable, householdStores.contains(store), let scope = commandScope else { return }
        model.beginRename(id: store.id, objectID: store.objectID, name: store.name, scope: scope)
    }

    private func save(_ session: ManagementEditorSession) {
        guard let context = commandContext else { return }
        model.save(session, isCurrent: session.scope.matches(canonicalList: canonicalList), context: context)
    }

    private func existingStoreSuggestions(_ session: ManagementEditorSession) -> [ManagementNameSuggestion] {
        StoreManagementScope.nameMatches(householdStores, name: model.editorName).map { store in
            ManagementNameSuggestion(
                id: store.objectID,
                title: store.isArchived ? "Restore \(store.name)" : "Use \(store.name)"
            ) { useExisting(store, session: session) }
        }
    }

    /// Settles an Add store draft on a store the home already has instead of creating a duplicate.
    private func useExisting(_ store: Store, session: ManagementEditorSession) {
        guard let context = commandContext else { return }
        model.useExisting(id: store.id, archived: store.isArchived, session: session,
            isCurrent: householdStores.contains(store) && session.scope.matches(canonicalList: canonicalList),
            context: context)
    }

    private func reorder(from offsets: IndexSet, to destination: Int) {
        guard let context = commandContext, let scope = commandScope else { return }
        var ids = activeStores.map(\.id)
        ids.move(fromOffsets: offsets, toOffset: destination)
        model.reorder(ids, scope: scope, context: context)
    }

    private var removalTitle: String {
        let name = model.removal?.name ?? "store"
        // Removal starts only from Delete, so an archive outcome means the store is in use.
        return model.removal?.action == .delete ? "Delete \(name)?" : "Can’t delete \(name)"
    }

    private func archive(_ store: Store) {
        setArchived(true, store)
    }

    private func restore(_ store: Store) {
        setArchived(false, store)
    }

    private func setArchived(_ archived: Bool, _ store: Store) {
        guard selectionAvailable, householdStores.contains(store),
              let context = commandContext, let scope = commandScope else { return }
        model.setArchived(archived, id: store.id, scope: scope, context: context)
    }

    private func beginDeletion(_ store: Store) {
        guard selectionAvailable, householdStores.contains(store),
              let context = commandContext, let scope = commandScope else { return }
        model.beginRemoval(id: store.id, objectID: store.objectID, name: store.name, scope: scope, context: context)
    }

    private func remove(_ removal: ManagementRemoval) {
        guard let context = commandContext else { return }
        model.remove(removal, isCurrent: removal.scope.matches(canonicalList: canonicalList), context: context)
    }

    private func prepareBatch(_ action: ManagementBatchAction) {
        guard let context = commandContext else { return }
        model.prepareBatch(action, scope: commandScope, context: context)
    }

    private func applyBatch(_ token: ManagementBatchToken) {
        guard let context = commandContext else { return }
        model.applyBatch(token, context: context)
    }
}

#Preview("Stores") {
    ShoppingPreviewHost(.populated) { NavigationStack { StoreManagementView() } }
}
