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
        environment(HomeState(home: Fixture.typical.home))
        #else
        environment(HomeState(home: Home(name: "Home")))
        #endif
    }
}
