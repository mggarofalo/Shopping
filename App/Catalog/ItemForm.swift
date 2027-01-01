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
    private let saved: () -> Void
    @State private var edit: ItemEdit
    @State private var deletion: ItemDeletion?
    @State private var refusal: Refusal?
    @FocusState private var nameFocused: Bool

    /// `saved` is called after Save changes the catalog, before the form goes.
    init(draft: ItemDraft, saved: @escaping () -> Void = {}) {
        item = draft.item
        self.saved = saved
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
                    CategoryPicker(selection: $edit.category)
                    StoresMenu(stores: $edit.stores)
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
            .listSectionSpacing(.compact)
            .contentMargins(.top, 8, for: .scrollContent)
            .navigationTitle(item == nil ? "New Item" : "Edit Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }.accessibilityLabel("Cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save).disabled(!canSave).accessibilityLabel("Save")
                }
            }
            .deleteConfirmation($deletion) { dismiss() }
            .refusalAlert($refusal)
            .saveErrorAlertInSheet()
            .onAppear { nameFocused = item == nil }
        }
    }

    private var canSave: Bool {
        !edit.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        guard canSave else { return }
        do {
            if let item {
                try state.run(.editItem(item: item, edit))
            } else {
                try state.run(.createItem(edit))
            }
            saved()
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
