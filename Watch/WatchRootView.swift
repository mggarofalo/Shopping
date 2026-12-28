import ShoppingStore
import SwiftUI

/// The list once the Watch has the Home from iCloud, and `Set up on iPhone` until then.
/// Each time the app becomes active it looks for the Home this iCloud account owns or has
/// joined, or fetches the other members' changes to the one it has. Neither holds up the
/// rows already on the Watch, and a failure is only in the log: the next activation tries again.
struct WatchRootView: View {
    @Environment(HomeState.self) private var state
    @Environment(\.scenePhase) private var scenePhase
    /// See `WatchLaunch.ready`.
    let iCloud: Task<Void, Never>?

    var body: some View {
        Group {
            if iCloud == nil || state.role != nil {
                WatchListView()
            } else {
                SetUpOnIPhone()
            }
        }
        .onChange(of: scenePhase, initial: true) {
            guard scenePhase == .active, let iCloud else { return }
            // Not tied to the view: a wrist that drops mid-fetch does not cancel it.
            Task {
                await iCloud.value
                if state.role == nil {
                    _ = try? await state.findHome()
                } else {
                    try? await state.refresh()
                }
            }
        }
    }
}

/// A Watch never makes a Home: it is created or joined on the iPhone.
struct SetUpOnIPhone: View {
    var body: some View {
        ContentUnavailableView("Set up on iPhone", systemImage: "iphone")
    }
}

#Preview("Home") {
    WatchRootView(iCloud: nil).previewHome()
}

#Preview("No Home") {
    SetUpOnIPhone()
}
