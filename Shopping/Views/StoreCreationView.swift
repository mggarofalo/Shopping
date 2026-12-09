import CoreData
import SwiftUI

/// What the `Add store` sheet allows: a running save blocks new commands but never reads as an unavailable home.
struct StoreCreationAvailability: Equatable {
    let scopeAvailable: Bool
    let isSaving: Bool

    var showsUnavailableNote: Bool { !scopeAvailable }
    var canChoose: Bool { scopeAvailable && !isSaving }

    /// Save store, from the button or the keyboard's Done, needs a non-blank name.
    func canSave(name: String) -> Bool { canChoose && !CatalogProjection.normalizedName(name).isEmpty }
}

struct StoreCreationView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.needService) private var service
    @Environment(\.persistenceSelection) private var selection
    @Environment(\.homeEditorParentKey) private var parentDraftKey
    @Environment(\.homeEditorDraftStore) private var draftStore
    @Environment(\.persistencePresentation) private var presentation
    @Environment(\.hapticFeedback) private var hapticFeedback
    @FetchRequest(fetchRequest: NavigationFetchRequests.stores()) private var stores: FetchedResults<Store>
    @FetchRequest(fetchRequest: PurchaseRulesStoreScope.listsRequest()) private var lists: FetchedResults<GroceryList>
    @FetchRequest(fetchRequest: NavigationFetchRequests.households()) private var households: FetchedResults<Household>
    @State private var name = ""
    @State private var error: Error?
    @State private var isSaving = false
    @State private var capturedScope: StoreManagementCommandScope?
    @State private var didCaptureScope = false
    @FocusState private var nameIsFocused: Bool
    let householdID: UUID?
    let listID: UUID?
    let onSelected: (UUID) -> Void

    private var availability: StoreCreationAvailability {
        StoreCreationAvailability(
            scopeAvailable: service != nil && StoreManagementScope.permits(capturedScope, canonicalList: canonicalList),
            isSaving: isSaving)
    }

    private var canonicalList: GroceryList? {
        guard householdID != nil, listID != nil,
            selection.householdID == householdID, selection.listID == listID else { return nil }
        return GroceryRowScope.canonicalList(Array(lists), households: Array(households), selection: selection)
    }

    private var matches: [Store] {
        StoreManagementScope.nameMatches(
            GroceryRowScope.validStores(Array(stores), canonicalList: canonicalList), name: name)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Store name", text: $name)
                    .accessibilityIdentifier("shopping.tags.storeName")
                    .focused($nameIsFocused)
                    .submitLabel(.done)
                    .onSubmit(save)
                if !matches.isEmpty {
                    Section("Existing stores") {
                        ForEach(matches, id: \.objectID) { store in
                            Button(store.isArchived ? "Restore and use \(store.name)" : "Use \(store.name)") {
                                select(store)
                            }
                            .disabled(!availability.canChoose)
                        }
                    }
                }
                Text("Save store adds it to your household. The item is saved separately.")
                    .font(.footnote).foregroundStyle(.secondary)
                if availability.showsUnavailableNote { Text("This household is unavailable. Your store draft is still here.") }
                if let error { Text(error.localizedDescription).foregroundStyle(.red) }
            }
            .navigationTitle("Add store")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                guard !didCaptureScope else { return }
                capturedScope = StoreManagementCommandScope(canonicalList: canonicalList)
                didCaptureScope = true
                DispatchQueue.main.async { nameIsFocused = true }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(isSaving)
                        .accessibilityIdentifier("shopping.tags.storeCancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save store", systemImage: "checkmark", action: save)
                        .disabled(!availability.canSave(name: name))
                        .accessibilityIdentifier("shopping.tags.storeSave")
                }
            }
            .interactiveDismissDisabled(isSaving)
        }
        .retainedHomeNameDraft($name, editor: parentDraftKey.map { $0 + ".new-store" })
    }

    private func select(_ store: Store) {
        guard availability.canChoose, matches.contains(store), let service, let capturedScope else { return }
        let draftLease = parentDraftKey.flatMap { draftStore?.currentLease(scope: selection.draftScope, editor: $0 + ".new-store") }
        isSaving = true
        let storeID = store.id, archived = store.isArchived
        let householdID = capturedScope.householdID, listID = capturedScope.listID
        Task {
            defer { isSaving = false }
            do {
                if archived {
                    try await Task.detached(priority: .userInitiated) {
                        try service.setStoreArchived(false, storeID: storeID,
                            householdID: householdID, listID: listID)
                    }.value
                }
                if let draftLease { draftStore?.finish(draftLease) }
                guard presentation?.isActive != false, selection.householdID == householdID, selection.listID == listID else { return }
                if archived { hapticFeedback.play(.success) }
                onSelected(storeID)
                dismiss()
            } catch { self.error = error }
        }
    }

    private func save() {
        guard availability.canSave(name: name), let service, let capturedScope else { return }
        let draftLease = parentDraftKey.flatMap { draftStore?.currentLease(scope: selection.draftScope, editor: $0 + ".new-store") }
        isSaving = true
        let name = self.name
        let householdID = capturedScope.householdID, listID = capturedScope.listID
        Task {
            defer { isSaving = false }
            do {
                let id = try await Task.detached(priority: .userInitiated) {
                    try service.createStore(name: name, householdID: householdID, listID: listID)
                }.value
                if let draftLease { draftStore?.finish(draftLease) }
                guard presentation?.isActive != false, selection.householdID == householdID, selection.listID == listID else { return }
                hapticFeedback.play(.success)
                onSelected(id)
                dismiss()
            } catch { self.error = error }
        }
    }
}
