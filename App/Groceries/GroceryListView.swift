import ShoppingCore
import ShoppingStore
import SwiftUI

/// The Home's grocery list, read from the snapshot: rows by category, the filters above,
/// the add field pinned below. Tapping a row opens its editor.
struct GroceryListView: View {
    @Environment(HomeState.self) private var state
    @Environment(\.isWide) private var isWide
    @State private var editing: Row?
    @State private var lastAdded: String?
    @State private var refusal: Refusal?

    var body: some View {
        ScrollViewReader { proxy in
            List {
                HomeNotices()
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
                            }
                            .cartAction(for: row)
                        }
                    }
                }
            }
            .itemListStyle()
            .refreshesHome()
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: lastAdded) {
                if let lastAdded { proxy.scrollTo(lastAdded, anchor: .center) }
            }
        }
        .overlay {
            switch state.hasNotices ? nil : state.list.empty {
            case .nothingHere:
                ContentUnavailableView {
                    Label("The list is empty", systemImage: "checklist")
                } actions: {
                    // A Home with nothing in it yet: the old app's export is the quick way to fill it.
                    if state.home.items.isEmpty { ImportButton() }
                }
            case .nothingMatches:
                NothingMatches()
            case nil:
                EmptyView()
            }
        }
        .safeAreaBar(edge: .bottom, spacing: 0) { AddBar(added: reveal) }
        .sheet(item: $editing) { row in
            if let item = state.home.items[row.id], let listing = item.listing {
                ListingEditor(row: row, item: ItemEdit(item), listing: ListingEdit(listing))
                    // Half the height on an iPhone. A wide window gets the sheet the item form has;
                    // the sheet itself is narrow, so the width is read out here.
                    .presentationDetents(isWide ? [.large] : [.medium, .large])
            }
        }
        .refusalAlert($refusal)
        .onAppear { Signpost.launch.end() }
    }

    /// Brings a row that was just added into view. Search and the filters are dropped when
    /// they would hide it; the store stays, because it is where the shopper is. The add bar
    /// says so when the store hides the row.
    private func reveal(_ item: String) {
        if !shows(item), let record = state.home.items[item], record.listing != nil,
           record.isEligible(at: state.filter.store) {
            state.filter = Filter(store: state.filter.store)
        }
        lastAdded = item
        Signpost.add.end()
    }

    private func shows(_ item: String) -> Bool {
        state.list.sections.contains { $0.rows.contains { $0.id == item } }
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
    NavigationStack { GroceryListView() }.previewHome().environment(Navigation())
}
