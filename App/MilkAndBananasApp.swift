import ShoppingStore
import SwiftUI

/// The composition root. The store and the snapshot are built once, in `init`, and reach
/// every view through the environment. Nothing else constructs them.
@main
struct MilkAndBananasApp: App {
    private let launch: Launch

    init() {
        Signpost.launch.begin()
        launch = Launch()
    }

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .ready(let state):
                RootView().environment(state)
            case .failed(let reason):
                LoadFailureView(reason: reason)
            }
        }
    }
}

/// What the launch read produced: rows ready for the first frame, or the reason there are none.
enum Launch {
    case ready(HomeState)
    case failed(String)

    init() {
        do {
            #if DEBUG
            if let fixture = try FixtureLaunch() {
                self = .ready(HomeState(store: try HomeStore(directory: fixture.directory), defaults: fixture.defaults))
                return
            }
            #endif
            let directory = URL.applicationSupportDirectory.appending(path: "Home")
            self = .ready(HomeState(store: try HomeStore(directory: directory)))
        } catch {
            self = .failed(error.localizedDescription)
        }
    }
}
