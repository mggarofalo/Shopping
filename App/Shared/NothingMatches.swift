import ShoppingCore
import ShoppingStore
import SwiftUI

/// The empty state of the list or the cart when the store, search or filters hide every
/// row, with the one control that resets them.
struct NothingMatches: View {
    /// Where the hidden rows are: `on the list`.
    let place: String

    @Environment(HomeState.self) private var state

    var body: some View {
        ContentUnavailableView {
            Label("Nothing matches", systemImage: "line.3.horizontal.decrease")
        } description: {
            Text("The store, search or filters hide everything \(place).")
        } actions: {
            Button("Show everything") { state.filter = Filter() }
        }
    }
}

#Preview {
    NothingMatches(place: "on the list").previewHome()
}
