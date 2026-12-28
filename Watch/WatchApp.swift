import ShoppingStore
import ShoppingSync
import SwiftUI

/// The Watch app's composition root. The store and the snapshot are built once, here, and
/// reach every view through the environment.
@main
struct WatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: WatchDelegate
    private let launch = WatchLaunch()

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .ready(let state, let iCloud):
                WatchRootView(iCloud: iCloud).environment(state)
            case .noHome:
                SetUpOnIPhone()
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
/// comes from: its own file, which holds the Home that sync last brought from iCloud.
enum WatchLaunch {
    /// The Watch's file has been read, so a Home it holds has rows for the first frame.
    /// `iCloud` ends once iCloud is attached, which happens after the read and never holds
    /// up a frame. A fixture has none: its Home is on the Watch only and is shown as it is.
    case ready(HomeState, iCloud: Task<Void, Never>?)
    /// The `empty` fixture: a Watch with no Home and no iCloud to find one in.
    case noHome
    case failed(String)

    init() {
        do {
            #if DEBUG
            if let fixture = try FixtureLaunch() {
                // `home.json` is the file HomeStore reads.
                guard FileManager.default.fileExists(atPath: fixture.directory.appending(path: "home.json").path) else {
                    self = .noHome
                    return
                }
                self = .ready(HomeState(store: try HomeStore(directory: fixture.directory), defaults: fixture.defaults), iCloud: nil)
                return
            }
            #endif
            // With no file yet `HomeStore` starts an empty Home that is on the Watch only.
            // It is never shown and never saved: a Watch's Home is made on the iPhone.
            let state = HomeState(store: try HomeStore(directory: URL.applicationSupportDirectory.appending(path: "Home")))
            let cloud = CloudHome(state: state)
            self = .ready(state, iCloud: Task { await state.attach(cloud) })
        } catch {
            self = .failed(error.localizedDescription)
        }
    }
}
