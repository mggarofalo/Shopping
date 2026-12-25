import ShoppingStore
import SwiftUI

/// In my cart. A placeholder until the cart and checkout work lands.
struct CartView: View {
    var body: some View {
        ContentUnavailableView("In my cart", systemImage: "cart", description: Text("Not built yet."))
    }
}

#Preview {
    NavigationStack { CartView() }.previewHome()
}
