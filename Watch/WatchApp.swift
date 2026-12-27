import ShoppingStore
import SwiftUI

/// The Watch app's composition root. The store and the snapshot are built once, here, and
/// reach every view through the environment.
@main
struct WatchApp: App {
    private let launch = WatchLaunch()

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .ready(let state):
                WatchListView().environment(state)
            case .noHome:
                ContentUnavailableView("Set up on iPhone", systemImage: "iphone")
            case .failed(let reason):
                ContentUnavailableView {
                    Label("Can’t open the Home", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(reason)
                }
            }
        }
    }
}

/// What the launch read produced. This is the one place that decides where the Watch's Home
/// comes from: today the file on the Watch, later the Home that sync brings from the iPhone.
enum WatchLaunch {
    case ready(HomeState)
    /// No Home has reached this Watch.
    case noHome
    case failed(String)

    init() {
        do {
            var directory = URL.applicationSupportDirectory.appending(path: "Home")
            var defaults = UserDefaults.standard
            #if DEBUG
            if let fixture = try FixtureLaunch() {
                directory = fixture.directory
                defaults = fixture.defaults
            }
            #endif
            // `HomeStore` starts an empty Home where there is no file. A Watch never starts
            // one: its Home is made on the iPhone. `home.json` is the file HomeStore reads.
            guard FileManager.default.fileExists(atPath: directory.appending(path: "home.json").path) else {
                self = .noHome
                return
            }
            self = .ready(HomeState(store: try HomeStore(directory: directory), defaults: defaults))
        } catch {
            self = .failed(error.localizedDescription)
        }
    }
}
