import ShoppingCore
import ShoppingStore
import SwiftUI

/// The catalog: every reusable item by category, searchable, with one tap to put an item on
/// the list or take it off, and a form to create, edit or delete an item.
struct CatalogView: View {
    @Environment(HomeState.self) private var state
    @Environment(Navigation.self) private var navigation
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
        .itemListStyle()
        .refreshesHome()
        .overlay {
            if state.catalog.isEmpty {
                if state.catalogSearch.isEmpty {
                    ContentUnavailableView("No items yet", systemImage: "books.vertical")
                } else {
                    ContentUnavailableView("No results", systemImage: "magnifyingglass")
                }
            }
        }
        .searchable(
            text: $state.catalogSearch, isPresented: $searching, prompt: "Search the catalog"
        )
        .navigationTitle("Catalog")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Item", systemImage: "plus") {
                    draft = ItemDraft(item: nil, edit: ItemEdit(name: ""))
                }
            }
        }
        // An active search covers New Item, so a save from the form closes it.
        .sheet(item: $draft) { ItemForm(draft: $0) { searching = false } }
        .deleteConfirmation($deletion)
        .refusalAlert($refusal)
        .onChange(of: navigation.arrivals, initial: true) {
            switch navigation.destination {
            case .catalogSearch: searching = true
            case .catalogMatches: searching = false
            case .addField, nil: break
            }
        }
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
    NavigationStack { CatalogView() }.previewHome().environment(Navigation())
}
