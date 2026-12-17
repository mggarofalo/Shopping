import SwiftUI

struct PersonalRetainedCartsView: View {
    let service: PersonalCartService
    var includedScopes: [PersonalCartScopeSnapshot]? = nil
    @State private var rows: [SavedCartRow] = []
    @State private var error: String?

    var body: some View {
        List {
            ForEach(rows) { row in
                NavigationLink {
                    RetainedCartDetail(service: service, home: row.home)
                } label: {
                    VStack(alignment: .leading) {
                        Label(row.home.displayName, systemImage: "cart")
                        Text(row.summary).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .accessibilityLabel("Saved personal cart, \(row.home.displayName), \(row.summary)")
            }
            if let error { Text(error).foregroundStyle(.secondary) }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Saved carts")
        .task {
            do {
                let includedScopes = includedScopes
                let loaded = try await Task.detached(priority: .userInitiated) {
                    try await service.savedCartRows(includedScopes: includedScopes)
                }.value
                guard !Task.isCancelled else { return }
                rows = loaded
            } catch { self.error = error.localizedDescription }
        }
    }
}

private struct RetainedCartDetail: View {
    let service: PersonalCartService
    let home: SavedCartHomeDisplay
    @State private var cart: PersonalCartPresentation?
    /// A saved cart keeps its own search, separate from the current home's Groceries search.
    @StateObject private var navigation = GroceryNavigationState()

    var body: some View {
        Group {
            if let cart {
                PersonalCartView(cart: cart, navigation: navigation, savedHome: home)
                    .toolbar {
                        NavigationLink("My purchases") { PersonalPurchaseHistoryView(cart: cart) }
                    }
            } else { ProgressView("Opening saved cart…") }
        }
        .task {
            cart = PersonalCartPresentation(service: service, householdID: home.scope.householdID,
                listID: home.scope.listID)
        }
    }
}

#if DEBUG
#Preview { PersonalCartPreviewHost { cart in NavigationStack { PersonalRetainedCartsView(service: cart.service) } } }
#endif
