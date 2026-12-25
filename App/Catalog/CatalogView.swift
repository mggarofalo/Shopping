import ShoppingStore
import SwiftUI

/// The catalog. A placeholder until the catalog work lands.
struct CatalogView: View {
    var body: some View {
        ContentUnavailableView("Catalog", systemImage: "books.vertical", description: Text("Not built yet."))
            .navigationTitle("Catalog")
            .undoToolbar()
    }
}

#Preview {
    NavigationStack { CatalogView() }.previewHome()
}
