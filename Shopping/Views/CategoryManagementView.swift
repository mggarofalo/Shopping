import CoreData
import SwiftUI

struct CategoryManagementView: View {
    @Environment(\.needService) private var service
    @Environment(\.hapticFeedback) private var hapticFeedback
    @Environment(\.persistenceSelection) private var selection
    @Environment(\.homeEditorDraftStore) private var draftStore
    @Environment(\.shoppingToastCenter) private var toastCenter
    @FetchRequest(fetchRequest: NavigationFetchRequests.categories()) private var categories: FetchedResults<Category>
    @FetchRequest(fetchRequest: PurchaseRulesStoreScope.listsRequest()) private var lists: FetchedResults<GroceryList>
    @FetchRequest(fetchRequest: NavigationFetchRequests.households()) private var households: FetchedResults<Household>
    @Environment(\.persistencePresentation) private var presentation
    @State private var model: ManagementListModel
    @State private var mergeModel: CategoryMergeModel

    init() {
        let model = ManagementListModel(entity: .categories)
        _model = State(initialValue: model)
        _mergeModel = State(initialValue: CategoryMergeModel(list: model))
    }

    private var canonicalList: GroceryList? {
        GroceryRowScope.canonicalList(
            Array(lists), households: Array(households), selection: selection
        )
    }

    private var householdCategories: [Category] {
        GroceryRowScope.validCategories(Array(categories), canonicalList: canonicalList)
    }
    private var activeCategories: [Category] { householdCategories.filter { !$0.isArchived } }
    private var archivedCategories: [Category] { householdCategories.filter(\.isArchived) }

    private var selectionAvailable: Bool {
        service != nil && canonicalList != nil
    }

    var body: some View {
        Group {
            if model.editMode.isEditing {
                selectableList
            } else {
                standardList
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.editMode, $model.editMode)
        .navigationTitle(model.editMode.isEditing ? "\(model.selectedIDs.count) Selected" : "Categories")
        .toolbar {
            ShoppingCollectionToolbar(
                isSelecting: model.editMode.isEditing, allSelected: model.selectedIDs == Set(householdCategories.map(\.id)),
                selectAvailable: selectionAvailable && !householdCategories.isEmpty, addAvailable: selectionAvailable,
                addTitle: "Add category", identifierPrefix: "shopping.categories",
                select: { model.editMode = .active }, add: beginCreate, done: model.clearSelection,
                toggleAll: { model.toggleAll(visible: Set(householdCategories.map(\.id))) }
            )
        }
        .shoppingToastHost()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.editMode.isEditing {
                Divider()
                HStack(spacing: 4) {
                    selectedCategoryDeleteControl
                    Button("Archive", systemImage: "archivebox") { prepareBatch(.archive) }
                        .disabled(!selectedCategories.contains(where: { !$0.isArchived }))
                        .accessibilityIdentifier("shopping.categories.batchArchive")
                        .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                    Button("Restore", systemImage: "arrow.uturn.backward") { prepareBatch(.restore) }
                        .disabled(!selectedCategories.contains(where: \.isArchived))
                        .accessibilityIdentifier("shopping.categories.batchRestore")
                        .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                    Button("Edit", systemImage: "pencil", action: editSelectedCategory)
                        .disabled(selectedCategories.count != 1)
                        .accessibilityIdentifier("shopping.categories.batchEdit")
                        .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                    Menu {
                        if let source = selectedCategories.first {
                            mergeDestinationButtons(for: source)
                        }
                    } label: {
                        Label("Merge Into", systemImage: "arrow.triangle.merge")
                    }
                    .disabled(selectedCategories.count != 1 || householdCategories.count < 2)
                    .accessibilityIdentifier("shopping.categories.merge")
                    .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
                }
                .labelStyle(.iconOnly)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.bar)
            }
        }
        .sheet(item: $model.editor, onDismiss: { model.editorError = nil }) { session in
            ManagementNameEditor(
                title: session.isCreating ? "Add category" : "Rename category",
                name: $model.editorName,
                fieldTitle: "Category name",
                fieldIdentifier: "shopping.categories.name",
                saveLabel: "Save category",
                initiallyFocused: session.isCreating,
                unavailableMessage: session.isCreating
                    ? "This household is unavailable. Your draft is still here."
                    : "This category is no longer available. Your draft is still here.",
                available: isCurrent(session),
                busy: model.isSaving,
                onSave: { save(session) },
                onCancel: { model.editor = nil },
                draftIdentity: model.entity.draftIdentity(session.targetID),
                errorMessage: model.editorError?.localizedDescription
            )
        }
        .alert("Couldn’t update categories", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.error?.localizedDescription ?? "Unknown error") }
        .alert("Batch update complete", isPresented: Binding(
            get: { model.batchNotice != nil }, set: { if !$0 { model.batchNotice = nil } }
        )) { Button("OK", role: .cancel) {} } message: { Text(model.batchNotice ?? "") }
        .onChange(of: householdCategories.map(\.id)) { _, ids in
            model.keepSelection(in: ids)
        }
        .onDisappear(perform: model.clearSelection)
    }

    private var standardList: some View {
        List {
            Section {
                ForEach(activeCategories, id: \.objectID) { category in
                    categoryRow(category).shoppingListRowInsets()
                }
                .onMove(perform: reorder)
            }
            if !archivedCategories.isEmpty {
                Section("Archived") {
                    ForEach(archivedCategories, id: \.objectID) { category in
                        categoryRow(category).shoppingListRowInsets()
                    }
                }
            }
        }
    }

    private var selectableList: some View {
        List(selection: $model.selectedIDs) {
            Section {
                ForEach(activeCategories, id: \.objectID) { category in
                    categoryRow(category).shoppingListRowInsets().tag(category.id)
                }
                .onMove(perform: reorder)
            }
            if !archivedCategories.isEmpty {
                Section("Archived") {
                    ForEach(archivedCategories, id: \.objectID) { category in
                        categoryRow(category).shoppingListRowInsets().tag(category.id)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func categoryRow(_ category: Category) -> some View {
        if model.editMode.isEditing {
            categoryRowActions(categoryRowLabel(category), category: category)
        } else {
            categoryRowActions(
                Button { beginRename(category) } label: {
                    categoryRowLabel(category)
                        .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight, alignment: .leading)
                        .contentShape(Rectangle())
                }
                    .buttonStyle(.plain),
                category: category
            )
        }
    }

    private func categoryRowActions<Content: View>(_ content: Content, category: Category) -> some View {
        content
        .frame(maxWidth: .infinity, alignment: .leading)
        .shoppingItemRow()
        .contentShape(Rectangle())
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { setArchived(category, !category.isArchived) } label: {
                Label(category.isArchived ? "Restore" : "Archive", systemImage: category.isArchived ? "arrow.uturn.backward" : "archivebox").labelStyle(.iconOnly)
            }
            .tint(category.isArchived ? .groceryAccentFill : .orange)
            .disabled(!selectionAvailable)
            .accessibilityIdentifier("shopping.categories.archive.\(category.id.uuidString)")
            if categoryHasReferences(category) {
                Menu {
                    deleteMigrationButtons(for: category)
                } label: {
                    Label("Delete", systemImage: "trash").labelStyle(.iconOnly)
                }
                .tint(.red)
                .disabled(!selectionAvailable)
                .accessibilityIdentifier("shopping.categories.delete.\(category.id.uuidString)")
            } else {
                Button(role: .destructive) { deleteUnused(category) } label: {
                    Label("Delete", systemImage: "trash").labelStyle(.iconOnly)
                }
                .tint(.red)
                .disabled(!selectionAvailable)
                .accessibilityIdentifier("shopping.categories.delete.\(category.id.uuidString)")
            }
        }
        .contextMenu {
            if !model.editMode.isEditing {
                Button("Select", systemImage: "checkmark.circle") { beginSelection(with: category.id) }
                    .accessibilityIdentifier("shopping.categories.contextSelect.\(category.id.uuidString)")
                Button(category.isArchived ? "Restore" : "Archive", systemImage: category.isArchived ? "arrow.uturn.backward" : "archivebox") {
                    setArchived(category, !category.isArchived)
                }
                if householdCategories.count > 1 {
                    Menu("Merge Into", systemImage: "arrow.triangle.merge") {
                        mergeDestinationButtons(for: category)
                    }
                }
                if categoryHasReferences(category) {
                    Menu("Delete", systemImage: "trash") {
                        deleteMigrationButtons(for: category)
                    }
                } else {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        deleteUnused(category)
                    }
                }
            }
        }
        .accessibilityActions {
            Button("Edit \(category.name)") { beginRename(category) }
            Button("\(category.isArchived ? "Restore" : "Archive") \(category.name)") {
                setArchived(category, !category.isArchived)
            }
            ForEach(householdCategories.filter { $0 != category }, id: \.objectID) { destination in
                Button(
                    destination.isArchived
                        ? "Merge into \(destination.name), Archived"
                        : "Merge into \(destination.name)"
                ) { merge(category, into: destination) }
            }
            if categoryHasReferences(category) {
                Button("Move items to Uncategorized and delete \(category.name)") {
                    merge(category, into: nil)
                }
            } else {
                Button("Delete \(category.name)") { deleteUnused(category) }
            }
        }
    }

    private func categoryRowLabel(_ category: Category) -> some View {
        ShoppingStatusRowLabel(name: category.name, status: category.isArchived ? "Archived" : nil)
    }

    /// The editor's scope still matches the screen, and a renamed category is still listed.
    private func isCurrent(_ session: ManagementEditorSession) -> Bool {
        session.scope.matches(canonicalList: canonicalList)
            && (session.targetObjectID.map { id in householdCategories.contains { $0.objectID == id } } ?? true)
    }

    private var commandScope: ManagementCommandScope? { ManagementCommandScope(canonicalList: canonicalList) }

    private var commandContext: ManagementCommandContext? {
        service.map {
            ManagementCommandContext(service: $0, presentation: presentation, haptics: hapticFeedback,
                drafts: draftStore, draftScope: selection.draftScope)
        }
    }

    private func beginCreate() {
        guard let scope = commandScope else { return }
        model.beginCreate(scope: scope)
    }

    private var selectedCategories: [Category] {
        householdCategories.filter { model.selectedIDs.contains($0.id) }
    }

    @ViewBuilder
    private var selectedCategoryDeleteControl: some View {
        if selectedCategories.count == 1, let source = selectedCategories.first {
            if categoryHasReferences(source) {
                Menu {
                    deleteMigrationButtons(for: source)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .tint(.red)
                .accessibilityIdentifier("shopping.categories.batchDelete")
                .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
            } else {
                Button("Delete", systemImage: "trash", role: .destructive) {
                    deleteUnused(source)
                }
                .tint(.red)
                .accessibilityIdentifier("shopping.categories.batchDelete")
                .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
            }
        } else {
            Button("Delete", systemImage: "trash", role: .destructive) {}
                .tint(.red)
                .disabled(true)
                .accessibilityIdentifier("shopping.categories.batchDelete")
                .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
        }
    }

    private func beginSelection(with categoryID: UUID) {
        guard !model.editMode.isEditing, selectionAvailable,
              householdCategories.contains(where: { $0.id == categoryID }) else { return }
        model.beginSelection(with: categoryID)
    }

    private func editSelectedCategory() {
        guard selectedCategories.count == 1, let category = selectedCategories.first else { return }
        model.clearSelection()
        beginRename(category)
    }

    private func beginRename(_ category: Category) {
        guard selectionAvailable, householdCategories.contains(category), let scope = commandScope else { return }
        model.beginRename(id: category.id, objectID: category.objectID, name: category.name, scope: scope)
    }

    private func save(_ session: ManagementEditorSession) {
        guard let context = commandContext else { return }
        model.save(session, isCurrent: session.scope.matches(canonicalList: canonicalList), context: context)
    }

    private func categoryHasReferences(_ category: Category) -> Bool {
        !(category.items ?? []).isEmpty || !(category.oneTimeNeeds ?? []).isEmpty
    }

    @ViewBuilder
    private func mergeDestinationButtons(for source: Category) -> some View {
        ForEach(householdCategories.filter { $0 != source }, id: \.objectID) { destination in
            Button(destination.isArchived ? "\(destination.name) (Archived)" : destination.name) {
                merge(source, into: destination)
            }
        }
    }

    @ViewBuilder
    private func deleteMigrationButtons(for source: Category) -> some View {
        Section("Move items to") {
            mergeDestinationButtons(for: source)
        }
        Button("Uncategorized", role: .destructive) { merge(source, into: nil) }
            .accessibilityIdentifier("shopping.categories.deleteUncategorized")
    }

    private func merge(_ source: Category, into destination: Category?) {
        guard selectionAvailable, let context = commandContext, let scope = commandScope else { return }
        mergeModel.merge(sourceID: source.id, into: destination?.id, destinationName: destination?.name,
            scope: scope, context: context, toasts: toastCenter, canUndo: { canonicalList != nil })
    }

    private func deleteUnused(_ source: Category) {
        guard selectionAvailable, let context = commandContext, let scope = commandScope else { return }
        mergeModel.deleteUnused(sourceID: source.id, scope: scope, context: context,
            toasts: toastCenter, canUndo: { canonicalList != nil })
    }

    private func reorder(from offsets: IndexSet, to destination: Int) {
        guard selectionAvailable, let context = commandContext, let scope = commandScope else { return }
        var ids = activeCategories.map(\.id)
        ids.move(fromOffsets: offsets, toOffset: destination)
        model.reorder(ids, scope: scope, context: context)
    }

    private func prepareBatch(_ action: ManagementBatchAction) {
        guard selectionAvailable, let context = commandContext else { return }
        model.prepareBatch(action, scope: commandScope, context: context)
    }

    private func setArchived(_ category: Category, _ archived: Bool) {
        guard selectionAvailable, householdCategories.contains(category),
              let context = commandContext, let scope = commandScope else { return }
        model.setArchived(archived, id: category.id, scope: scope, context: context)
    }
}

#Preview("Categories · populated") {
    ShoppingPreviewHost(.populated) { NavigationStack { CategoryManagementView() } }
}

#Preview("Categories · empty") {
    ShoppingPreviewHost(.empty) { NavigationStack { CategoryManagementView() } }
}
