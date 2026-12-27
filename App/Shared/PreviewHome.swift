import ShoppingCore
import ShoppingStore
import SwiftUI
#if DEBUG
import ShoppingFixtures
#endif

extension View {
    /// For `#Preview` blocks: puts the typical fixture Home in the environment. Nothing is saved.
    /// Release builds hold no fixtures, so there it is an empty Home.
    func previewHome() -> some View {
        #if DEBUG
        environment(HomeState(home: Fixture.typical.home)).environment(Invitations())
        #else
        environment(HomeState(home: Home(name: "Home"))).environment(Invitations())
        #endif
    }
}

extension ItemRow {
    /// Every listed row of the preview Home, for previewing row layouts.
    @ViewBuilder static var previewRows: some View {
        #if DEBUG
        ForEach(Fixture.typical.home.listContent().sections.flatMap(\.rows)) { ItemRow(row: $0) }
        #endif
    }
}
