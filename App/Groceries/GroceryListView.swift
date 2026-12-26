import ShoppingCore
import ShoppingStore
import SwiftUI

/// The Home's grocery list, read from the snapshot. Read-only until the grocery-list work lands.
struct GroceryListView: View {
    @Environment(HomeState.self) private var state

    var body: some View {
        List {
            ForEach(state.list.sections) { section in
                Section(section.title) {
                    ForEach(section.rows) { row in
                        ItemRow(row: row).cartAction(for: row)
                    }
                }
            }
        }
        .overlay {
            switch state.list.empty {
            case .nothingHere:
                ContentUnavailableView("The list is empty", systemImage: "checklist")
            case .nothingMatches:
                ContentUnavailableView("Nothing matches", systemImage: "line.3.horizontal.decrease")
            case nil:
                EmptyView()
            }
        }
    }
}

#Preview {
    NavigationStack { GroceryListView() }.previewHome()
}
