import ShoppingStore
import SwiftUI

extension View {
    /// Pull to refresh for a list of the Home's rows: fetches the other members' changes
    /// and says when the Home could not be reached. A Home on this iPhone only has nothing
    /// to fetch, so its lists offer no pull.
    func refreshesHome() -> some View {
        modifier(RefreshesHome())
    }
}

private struct RefreshesHome: ViewModifier {
    @Environment(HomeState.self) private var state
    @State private var failure: SharingFailure?

    func body(content: Content) -> some View {
        if state.role == nil {
            content
        } else {
            content
                .refreshable {
                    do {
                        try await state.refresh()
                    } catch {
                        failure = SharingFailure("The Home could not be reached", error)
                    }
                }
                .sharingFailureAlert($failure)
        }
    }
}
