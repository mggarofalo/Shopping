import ShoppingCore
import ShoppingStore
import SwiftUI

/// The Home's grocery list, read from the snapshot: rows by category, the filters above,
/// the add field pinned below. Tapping a row opens its editor.
struct GroceryListView: View {
    @Environment(HomeState.self) private var state
    @State private var editing: Row?
    @State private var lastAdded: String?
    @State private var refusal: Refusal?

    var body: some View {
        @Bindable var state = state
        ScrollViewReader { proxy in
            List {
                ForEach(state.list.sections) { section in
                    Section(section.title) {
                        ForEach(section.rows) { row in
                            Button {
                                editing = row
                            } label: {
                                ItemRow(row: row)
                            }
                            .tint(.primary)
                            .swipeActions(edge: .trailing) {
                                Button("Remove", systemImage: "trash", role: .destructive) {
                                    run(.unlist(item: row.id))
                                }
                                Button(row.urgent ? "Not urgent" : "Urgent", systemImage: "exclamationmark.circle") {
                                    toggleUrgent(row)
                                }
                                .tint(.orange)
                            }
                            .cartAction(for: row)
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: lastAdded) {
                if let lastAdded { proxy.scrollTo(lastAdded, anchor: .center) }
            }
        }
        .overlay {
            switch state.list.empty {
            case .nothingHere:
                ContentUnavailableView {
                    Label("The list is empty", systemImage: "checklist")
                } description: {
                    Text("Type below to add something.")
                } actions: {
                    // A Home with nothing in it yet: the old app's export is the quick way to fill it.
                    if state.home.items.isEmpty { ImportButton() }
                }
            case .nothingMatches:
                ContentUnavailableView {
                    Label("Nothing matches", systemImage: "line.3.horizontal.decrease")
                } description: {
                    Text("The store, search or filters hide everything on the list.")
                } actions: {
                    Button("Show everything") { state.filter = Filter() }
                }
            case nil:
                EmptyView()
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { FilterBar() }
        .safeAreaInset(edge: .bottom, spacing: 0) { AddBar(added: reveal) }
        .searchable(text: $state.filter.search, placement: .navigationBarDrawer, prompt: "Search the list")
        .sheet(item: $editing) { row in
            if let listing = state.home.items[row.id]?.listing {
                ListingEditor(row: row, listing: ListingEdit(listing))
            }
        }
        .refusalAlert($refusal)
        .onAppear { Signpost.launch.end() }
    }

    /// Brings a row that was just added into view. Search and the filters are dropped when
    /// they would hide it; the store stays, because it is where the shopper is.
    private func reveal(_ item: String) {
        if !shows(item), state.home.items[item]?.listing != nil {
            state.filter = Filter(store: state.filter.store)
        }
        lastAdded = item
        Signpost.add.end()
    }

    private func shows(_ item: String) -> Bool {
        state.list.sections.contains { $0.rows.contains { $0.id == item } }
    }

    private func toggleUrgent(_ row: Row) {
        guard let listing = state.home.items[row.id]?.listing else { return }
        var edit = ListingEdit(listing)
        edit.urgent.toggle()
        run(.editListing(item: row.id, edit))
    }

    private func run(_ command: Command) {
        do {
            try state.run(command)
        } catch {
            refusal = error
        }
    }
}

#Preview {
    NavigationStack { GroceryListView() }.previewHome()
}
