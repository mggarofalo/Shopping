import CoreData
import SwiftUI

struct CatalogSaveResult: Sendable {
    let itemID: UUID
    let itemName: String
    let wasCreated: Bool
}

enum CatalogEditorAddOutcome {
    case completed
    case confirmation(CatalogAddConfirmation)
    case failed(String)
}

struct CatalogEditorView: View {
    private enum Field: Hashable { case name, notes }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.needService) private var service
    @Environment(\.hapticFeedback) private var hapticFeedback
    @Environment(\.persistenceSelection) private var selection
    @Environment(\.homeEditorDraftStore) private var draftStore
    @Environment(\.persistencePresentation) private var presentation
    @State private var draftScope: (any EditorDraftScope)?
    @State private var draftLease: HomeEditorDraftStore.Lease?
    /// The values this editor opened with; a draft is restored only over the same values.
    @State private var draftBase: CatalogEditorDraft?
    @State private var draftLoaded = false
    @State private var draftFinished = false
    @FetchRequest(fetchRequest: NavigationFetchRequests.items()) private var items: FetchedResults<Item>
    @FetchRequest(fetchRequest: NavigationFetchRequests.categories()) private var categories: FetchedResults<Category>
    @FetchRequest(fetchRequest: PurchaseRulesStoreScope.listsRequest()) private var lists: FetchedResults<GroceryList>
    @FetchRequest(fetchRequest: NavigationFetchRequests.households()) private var households: FetchedResults<Household>
    @State private var itemID: UUID?
    @State private var values: CatalogItemValues
    @State private var allowingNameCollision = false
    @State private var errorMessage: String?
    @State private var showingArchiveConfirmation = false
    @State private var showingCategoryCreation = false
    @State private var showingStoreCreation = false
    @State private var requestedArchived = true
    @State private var mode = CatalogEditorMode.editing
    @FocusState private var focusedField: Field?
    let session: CatalogEditSession
    let allowsSaveWithoutAdding: Bool
    let onSaved: (CatalogSaveResult) -> Void
    let onAddToList: (CatalogSaveResult) async -> CatalogEditorAddOutcome
    /// Applies a confirmed add. Returns nil when it completed, otherwise the failure to show.
    let onConfirmAdd: (CatalogAddToken) async -> String?

    init(
        session: CatalogEditSession,
        allowsSaveWithoutAdding: Bool = true,
        onSaved: @escaping (CatalogSaveResult) -> Void,
        onAddToList: @escaping (CatalogSaveResult) async -> CatalogEditorAddOutcome = { _ in .completed },
        onConfirmAdd: @escaping (CatalogAddToken) async -> String? = { _ in nil }
    ) {
        self.session = session
        self.allowsSaveWithoutAdding = allowsSaveWithoutAdding
        self.onSaved = onSaved
        self.onAddToList = onAddToList
        self.onConfirmAdd = onConfirmAdd
        _itemID = State(initialValue: session.itemID)
        _values = State(initialValue: session.values)
    }

    private var canonicalList: GroceryList? {
        GroceryRowScope.canonicalList(Array(lists), households: Array(households), selection: session.selection)
    }
    private var household: Household? { canonicalList?.household }
    private var scopedItems: [Item] { GroceryRowScope.validItems(Array(items), canonicalList: canonicalList) }
    private var scopedCategories: [Category] {
        GroceryRowScope.validCategories(Array(categories), canonicalList: canonicalList)
    }
    private var currentItem: Item? { scopedItems.first { $0.id == itemID } }
    private var scopeAvailable: Bool { selection == session.selection && household != nil && service != nil }
    private var matches: [Item] {
        guard !CatalogProjection.normalizedName(values.name).isEmpty else { return [] }
        if let currentItem, CatalogProjection.normalizedName(currentItem.name) == CatalogProjection.normalizedName(values.name) { return [] }
        let others = scopedItems.filter { $0.id != itemID }
        let containing = others.filter { CatalogProjection.textMatches($0.name, query: values.name) }
        // Close spellings follow, so a misspelled name still offers the saved item (SHOPPING-377).
        let byID = Dictionary(others.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let close = CatalogSuggestionMatcher.closeMatchIDs(
            for: values.name,
            candidates: others.map {
                CatalogSuggestionCandidate(id: $0.id, name: $0.name, isArchived: $0.isArchived)
            }
        ).compactMap { byID[$0] }
        return containing + close
    }
    private var hasExactMatch: Bool {
        matches.contains { CatalogProjection.normalizedName($0.name) == CatalogProjection.normalizedName(values.name) }
    }
    /// The edited item was deleted elsewhere, which is why Save is disabled (SHOPPING-407).
    private var itemUnavailable: Bool {
        scopeAvailable && !mode.isInFlight && itemID != nil && currentItem == nil
    }
    private var canSave: Bool {
        !mode.isInFlight && scopeAvailable && !CatalogProjection.normalizedName(values.name).isEmpty &&
            (itemID == nil || currentItem != nil) && (!hasExactMatch || allowingNameCollision)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Remembered item") {
                    TextField("Item name", text: $values.name)
                        .accessibilityIdentifier("shopping.catalog.name")
                        .focused($focusedField, equals: .name)
                        .submitLabel(.done)
                        .onSubmit { focusedField = nil }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Item notes")
                            .font(.subheadline).fontWeight(.semibold)
                            .shoppingMultilineText()
                            .accessibilityIdentifier("shopping.catalog.notesHeading")
                        TextField(
                            "Saved for future needs",
                            text: $values.notes,
                            axis: .vertical
                        )
                        .lineLimit(2...4)
                        .focused($focusedField, equals: .notes)
                        .accessibilityIdentifier("shopping.catalog.notes")
                    }
                }
                if !matches.isEmpty {
                    Section("Existing items") {
                        ForEach(matches, id: \.objectID) { item in
                            Button(
                                "Edit \(item.name)\(item.isArchived ? " (archived)" : "")",
                                systemImage: "pencil"
                            ) {
                                focusedField = nil
                                itemID = item.id
                                values = item.catalogValues
                                allowingNameCollision = false
                                errorMessage = nil
                            }
                        }
                        if hasExactMatch {
                            Toggle("Create a distinct item", isOn: $allowingNameCollision)
                            Text("Use this for an intentional brand or size variant. Existing items stay separate.")
                                .font(.footnote).foregroundStyle(.secondary)
                                .shoppingMultilineText()
                        }
                    }
                }
                IntelligentCategoryPicker(
                    selection: $values.categoryID,
                    itemName: values.name,
                    categories: scopedCategories,
                    householdID: session.selection.householdID,
                    listID: session.selection.listID,
                    includeUnavailable: true,
                    onAddCategory: { showingCategoryCreation = true }
                )
                PurchaseRulesPicker(
                    storeIDs: $values.storeIDs,
                    anyStore: $values.anyStore,
                    householdID: session.selection.householdID,
                    listID: session.selection.listID,
                    onAddStore: { showingStoreCreation = true }
                )
                if let item = currentItem {
                    Section {
                        Button(
                            item.isArchived ? "Restore item" : "Archive item",
                            systemImage: item.isArchived ? "arrow.uturn.backward" : "archivebox"
                        ) {
                            // Only edits are lost here, so an unchanged form applies at once (SHOPPING-408).
                            if values == item.catalogValues { archive(!item.isArchived) }
                            else { requestedArchived = !item.isArchived; showingArchiveConfirmation = true }
                        }
                        .accessibilityIdentifier("shopping.catalog.archive")
                        .disabled(!scopeAvailable)
                        Text("Archiving hides this catalog item. Groceries already on your list stay there.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if !scopeAvailable {
                    Text("This household is unavailable. Your draft is still here.")
                }
                if itemUnavailable, errorMessage != CatalogErrorCopy.itemUnavailable {
                    Text(CatalogErrorCopy.itemUnavailable)
                        .foregroundStyle(.secondary)
                        .shoppingMultilineText()
                        .accessibilityIdentifier("shopping.catalog.itemUnavailable")
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .scrollDismissesKeyboard(.interactively)
            .disabled(mode.isInFlight)
            .navigationTitle(itemID == nil ? "New catalog item" : "Edit catalog item")
            .onAppear {
                restoreDraft()
                guard session.itemID == nil else { return }
                DispatchQueue.main.async { focusedField = .name }
            }
            .onChange(of: draftValues) { _, _ in retainDraft() }
            // Drafts are crash and home-switch recovery only: any dismissal in the open home ends it.
            .onDisappear { if presentation?.isActive == false { retainDraft() } else { clearDraft() } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { finishEditing() }.disabled(mode.isInFlight)
                }
                ToolbarItem(placement: .confirmationAction) {
                    HStack {
                        Button("Save and Add to List", systemImage: "note.text.badge.plus") {
                            save(addToList: true)
                        }
                        .labelStyle(.iconOnly)
                        .disabled(!canSave || currentItem?.isArchived == true)
                        .accessibilityLabel("Save and Add to List")
                        .accessibilityIdentifier("shopping.catalog.saveAndAddToList")
                        .confirmationDialog(
                            mode.confirmation?.itemName.map { "Need \($0) again?" }
                                ?? "Add item to list?",
                            isPresented: Binding(
                                get: { mode.confirmation != nil },
                                set: { if !$0 { dialogDismissed() } }
                            ),
                            titleVisibility: .visible
                        ) {
                            if let confirmation = mode.confirmation {
                                Button(confirmation.itemName == nil ? "Add to list" : "Need again") {
                                    confirmAdd()
                                }
                            }
                            Button("Cancel", role: .cancel) {
                                mode.cancel()
                                finishEditing()
                            }
                        } message: {
                            if let confirmation = mode.confirmation {
                                Text(CatalogAddCopy.preview(confirmation.preview))
                            }
                        }
                        if allowsSaveWithoutAdding {
                            Button("Save", systemImage: "checkmark") { save() }
                                .disabled(!canSave)
                                .accessibilityIdentifier("shopping.catalog.save")
                        }
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil }
                        .accessibilityIdentifier("shopping.catalog.keyboardDone")
                }
            }
            .onChange(of: values.name) { _, _ in allowingNameCollision = false }
            .alert(requestedArchived ? "Archive this catalog item?" : "Restore this catalog item?", isPresented: $showingArchiveConfirmation) {
                Button(requestedArchived ? "Archive item" : "Restore item") { archive(requestedArchived) }
                    .accessibilityIdentifier("shopping.catalog.confirmArchiveState")
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text("Current groceries and saved purchase rules are preserved. Unsaved edits in this form will be discarded.")
            }
            .sheet(isPresented: $showingCategoryCreation) {
                CategoryCreationView(
                    householdID: session.selection.householdID,
                    listID: session.selection.listID
                ) { values.categoryID = $0 }
            }
            .sheet(isPresented: $showingStoreCreation) {
                StoreCreationView(
                    householdID: session.selection.householdID,
                    listID: session.selection.listID
                ) { id in
                    if values.storeIDs.isEmpty { values.anyStore = false }
                    values.storeIDs.insert(id)
                }
            }
            .interactiveDismissDisabled(mode.isInFlight)
            .environment(\.homeEditorParentKey, draftKey)
        }
    }

    private func save(addToList: Bool = false) {
        guard canSave, let service, let householdID = session.selection.householdID,
              let listID = session.selection.listID, mode.beginSave() else { return }
        let values = self.values, itemID = self.itemID
        let allowingNameCollision = self.allowingNameCollision
        Task {
            defer { mode.writeFinished() }
            do {
                let savedItemID = try await BlockingWriterWork.run {
                    if let itemID {
                        try service.saveCatalogItem(itemID: itemID, householdID: householdID,
                            listID: listID, values: values, allowingNameCollision: allowingNameCollision)
                        return itemID
                    }
                    return try service.createCatalogItem(values: values, householdID: householdID,
                        listID: listID, allowingNameCollision: allowingNameCollision)
                }
                // A second Save after a create edits the created item instead of creating another.
                self.itemID = savedItemID
                retainDraft()
                if !addToList { clearDraft() }
                // The save stands, so the editor ends even when the home changed meanwhile;
                // it only skips the add, toast and haptic that belong to the old home.
                guard presentation?.isActive != false, selection.householdID == householdID, selection.listID == listID else {
                    finishEditing()
                    return
                }
                let result = CatalogSaveResult(itemID: savedItemID,
                    itemName: values.name.trimmingCharacters(in: .whitespacesAndNewlines),
                    wasCreated: itemID == nil)
                onSaved(result)
                if addToList {
                    switch await onAddToList(result) {
                    case .completed: break
                    case .confirmation(let confirmation):
                        mode.review(confirmation)
                        return
                    case .failed(let addError):
                        errorMessage = "Saved to Catalog, but couldn’t add to the list. \(addError)"
                        hapticFeedback.play(.warning)
                        return
                    }
                }
                hapticFeedback.play(.success)
                finishEditing()
            } catch { errorMessage = CatalogErrorCopy.message(error) }
        }
    }

    private func dialogDismissed() {
        mode.dialogDismissed()
        // Let a button action from the same event claim the review first.
        Task { @MainActor in
            if mode.dismissalSettled() { finishEditing() }
        }
    }

    private func confirmAdd() {
        guard let token = mode.confirm() else { return }
        Task {
            let failure = await onConfirmAdd(token)
            if mode.addFinished(added: failure == nil) { finishEditing() }
            else if let failure {
                errorMessage = "Saved to Catalog, but couldn’t add to the list. \(failure)"
                hapticFeedback.play(.warning)
            }
        }
    }

    private var draftKey: String { "catalog." + (session.itemID?.uuidString ?? "new") }

    private var draftValues: CatalogEditorDraft {
        CatalogEditorDraft(itemID: itemID, name: values.name, notes: values.notes,
            categoryID: values.categoryID, anyStore: values.anyStore, storeIDs: values.storeIDs)
    }

    private func restoreDraft() {
        guard !draftLoaded else { return }
        draftLoaded = true
        draftScope = selection.draftScope
        guard let draftScope, let draftStore else { return }
        let lease = draftStore.open(scope: draftScope, editor: draftKey), base = draftValues
        draftLease = lease
        draftBase = base
        do {
            guard let value = try draftStore.restore(CatalogEditorDraft.self, base: base, lease: lease),
                  value.restores(into: session.itemID) else { return }
            itemID = value.itemID
            values = CatalogItemValues(name: value.name, notes: value.notes, categoryID: value.categoryID,
                anyStore: value.anyStore, storeIDs: value.storeIDs)
        } catch { errorMessage = error.localizedDescription }
    }

    private func retainDraft() {
        guard draftLoaded, !draftFinished, let draftLease, let draftBase, let draftStore else { return }
        do { try draftStore.save(draftValues, base: draftBase, lease: draftLease) }
        catch { errorMessage = error.localizedDescription }
    }

    private func clearDraft() {
        draftFinished = true
        if let draftLease { draftStore?.finish(draftLease) }
    }

    private func finishEditing() {
        clearDraft()
        dismiss()
    }

    private func archive(_ archived: Bool) {
        guard scopeAvailable, let service, let householdID = session.selection.householdID,
              let listID = session.selection.listID, let itemID, mode.beginArchive() else { return }
        let name = values.name
        Task {
            defer { mode.writeFinished() }
            do {
                try await BlockingWriterWork.run {
                    try service.setCatalogItemArchived(itemID: itemID, householdID: householdID,
                        listID: listID, archived: archived)
                }
                // The archive stands, so the editor ends even when the home changed meanwhile;
                // it only skips the refresh that belongs to the old home (SHOPPING-490).
                guard presentation?.isActive != false, selection.householdID == householdID, selection.listID == listID else {
                    finishEditing()
                    return
                }
                onSaved(CatalogSaveResult(itemID: itemID, itemName: name, wasCreated: false))
                finishEditing()
            } catch { errorMessage = CatalogErrorCopy.message(error) }
        }
    }
}

extension Item {
    var catalogValues: CatalogItemValues {
        CatalogItemValues(name: name, notes: notes, categoryID: category?.id,
            anyStore: anyStore, storeIDs: Set(stores?.map(\.id) ?? []))
    }

}

/// Catalog error text: `message` for the catalog editor, which keeps a draft; `actionMessage` elsewhere.
enum CatalogErrorCopy {
    static let itemUnavailable = "This catalog item is no longer available. Your draft has been kept."

    static func message(_ error: Error) -> String {
        switch error as? NeedServiceError {
        case .invalidName: return "Enter an item name."
        case .storeNotFound: return "Choose an active store or turn on Any store. Check for unavailable stores."
        case .categoryNotFound: return "Choose an available category or Uncategorized."
        case .catalogNameCollision: return "An item with this name already exists. Choose it or confirm a distinct item."
        case .scopeChanged, .householdNotFound, .listNotFound: return "The household or selected details changed. Review your draft and try again."
        case .itemNotFound: return itemUnavailable
        case .invalidCatalogIdentity, .invalidStoreIdentity: return "Some shared items have conflicting identities. Your draft has been kept."
        default: return error.localizedDescription
        }
    }

    /// For Catalog list actions and Add to Groceries, which have no draft to keep (SHOPPING-406).
    static func actionMessage(_ error: Error) -> String {
        switch error as? NeedServiceError {
        case .scopeChanged, .householdNotFound, .listNotFound:
            return "The household or selected details changed. Try again."
        case .itemNotFound: return "This catalog item is no longer available."
        case .invalidCatalogIdentity, .invalidStoreIdentity:
            return "Some shared items have conflicting identities."
        default: return message(error)
        }
    }
}
