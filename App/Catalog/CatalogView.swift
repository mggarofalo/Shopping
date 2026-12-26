import ShoppingCore
import ShoppingStore
import SwiftUI

/// The catalog: every reusable item by category, searchable, with one tap to put an item on
/// the list or take it off, and a form to create, edit or delete an item.
struct CatalogView: View {
    @Environment(HomeState.self) private var state
    @State private var draft: ItemDraft?
    @State private var deletion: ItemDeletion?
    @State private var refusal: Refusal?
    @State private var searching = false

    var body: some View {
        @Bindable var state = state
        List {
            ForEach(state.catalog) { section in
                Section(section.title) {
                    ForEach(section.rows) { row in
                        CatalogRow(row: row, toggle: { toggle(row) }, edit: { edit(row) })
                            .swipeActions {
                                Button("Delete", systemImage: "trash") {
                                    deletion = ItemDeletion(item: row.id, name: row.name)
                                }
                                .tint(.red)
                            }
                    }
                }
            }
        }
        .overlay {
            if state.catalog.isEmpty {
                if state.catalogSearch.isEmpty {
                    ContentUnavailableView(
                        "No items yet", systemImage: "books.vertical",
                        description: Text("Items you add to the list are kept here.")
                    )
                } else {
                    ContentUnavailableView.search(text: state.catalogSearch)
                }
            }
        }
        .searchable(
            text: $state.catalogSearch, isPresented: $searching,
            placement: .navigationBarDrawer(displayMode: .always), prompt: "Search the catalog"
        )
        .navigationTitle("Catalog")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Item", systemImage: "plus") {
                    draft = ItemDraft(item: nil, edit: ItemEdit(name: ""))
                }
            }
        }
        .undoToolbar()
        // An active search covers Undo and New Item, so a save from the form closes it.
        .sheet(item: $draft) { ItemForm(draft: $0) { searching = false } }
        .deleteConfirmation($deletion)
        .refusalAlert($refusal)
    }

    private func toggle(_ row: Row) {
        do {
            try state.run(row.onList ? .unlist(item: row.id) : .list(item: row.id))
        } catch {
            refusal = error
        }
    }

    private func edit(_ row: Row) {
        guard let item = state.home.items[row.id] else { return }
        draft = ItemDraft(item: row.id, edit: ItemEdit(item))
    }
}

#Preview {
    NavigationStack { CatalogView() }.previewHome()
}
