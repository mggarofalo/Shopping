import ShoppingCore
import ShoppingStore
import SwiftUI

/// What the form opens on: a new item, or an existing one with its current values.
struct ItemDraft: Identifiable {
    /// The item's record name. `nil` is a new item.
    let item: String?
    let edit: ItemEdit

    var id: String { item ?? "" }
}

/// Creates or edits a catalog item: name, category, stores and note. Nothing changes until Save.
struct ItemForm: View {
    @Environment(HomeState.self) private var state
    @Environment(\.dismiss) private var dismiss
    private let item: String?
    @State private var edit: ItemEdit
    @State private var deletion: ItemDeletion?
    @State private var refusal: Refusal?
    @FocusState private var nameFocused: Bool

    init(draft: ItemDraft) {
        item = draft.item
        _edit = State(initialValue: draft.edit)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $edit.name)
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .onSubmit(save)
                    Picker("Category", selection: $edit.category) {
                        Text(RowSection.uncategorizedTitle).tag(String?.none)
                        ForEach(state.categories) { Text($0.name).tag(String?.some($0.id)) }
                    }
                }
                Section {
                    ForEach(state.stores) { Toggle($0.name, isOn: chosen([$0.id])) }
                    if !unknownStores.isEmpty {
                        Toggle("Unknown store", isOn: chosen(unknownStores))
                    }
                } header: {
                    Text("Stores")
                } footer: {
                    Text(rule)
                }
                Section("Note") {
                    TextField("Note", text: $edit.note, axis: .vertical)
                }
                if let item {
                    Section {
                        Button("Delete Item", role: .destructive) {
                            deletion = ItemDeletion(item: item, name: state.home.items[item]?.name ?? edit.name)
                        }
                    }
                }
            }
            .navigationTitle(item == nil ? "New Item" : "Edit Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!canSave)
                }
            }
            .deleteConfirmation($deletion) { dismiss() }
            .refusalAlert($refusal)
            .onAppear { nameFocused = item == nil }
        }
    }

    private var canSave: Bool {
        !edit.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Stores the item names that Settings no longer has, as an import can leave behind.
    private var unknownStores: [String] {
        edit.stores.filter { id in !state.stores.contains { $0.id == id } }
    }

    private var rule: String {
        switch edit.stores.count {
        case 0: "Any store: on the list whichever store is selected."
        case 1: "Only buy here: on the list only when this store is selected."
        default: "Can buy here: on the list when any of these stores is selected."
        }
    }

    private func chosen(_ stores: [String]) -> Binding<Bool> {
        Binding {
            stores.allSatisfy(edit.stores.contains)
        } set: { isOn in
            edit.stores.removeAll(where: stores.contains)
            if isOn { edit.stores += stores }
        }
    }

    private func save() {
        guard canSave else { return }
        do {
            if let item {
                try state.run(.editItem(item: item, edit))
            } else {
                try state.run(.createItem(edit))
            }
            dismiss()
        } catch {
            refusal = error
        }
    }
}

#Preview("New") {
    ItemForm(draft: ItemDraft(item: nil, edit: ItemEdit(name: ""))).previewHome()
}

#Preview("Edit") {
    ItemForm(draft: ItemDraft(item: "item-milk", edit: ItemEdit(name: "Milk", note: "whole"))).previewHome()
}
