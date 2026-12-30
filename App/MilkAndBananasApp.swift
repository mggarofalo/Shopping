import AppIntents
import ShoppingStore
import ShoppingSync
import SwiftUI

/// The composition root. The store and the snapshot are built once, in `init`, and reach
/// every view through the environment. Nothing else constructs them.
@main
struct MilkAndBananasApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    private let launch: Launch
    private let navigation: Navigation

    init() {
        Signpost.launch.begin()
        let navigation = Navigation()
        let launch = Launch(navigation: navigation)
        self.navigation = navigation
        self.launch = launch
        if case .ready(_, let invitations) = launch {
            SceneDelegate.opened = { invitations.open(.share($0)) }
        }
        // The system makes these objects itself, so what they act on is handed over here:
        // the scene delegate gets a quick action, and a Shortcuts action finds its dependencies.
        SceneDelegate.chosen = navigation.perform
        AppDependencyManager.shared.add(dependency: launch)
        AppDependencyManager.shared.add(dependency: navigation)
    }

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .ready(let state, let invitations):
                RootView().environment(state).environment(invitations).environment(navigation)
            case .failed(let reason):
                LoadFailureView(reason: reason)
            }
        }
    }
}

/// What the launch read produced: rows ready for the first frame, or the reason there are none.
/// iCloud is attached afterwards and does nothing until the Home on this iPhone is one in iCloud.
enum Launch: Sendable {
    case ready(HomeState, Invitations)
    case failed(String)

    init(navigation: Navigation) {
        do {
            #if DEBUG
            if let fixture = try FixtureLaunch() {
                let state = HomeState(store: try HomeStore(directory: fixture.directory), defaults: fixture.defaults)
                let invitations = Invitations(state: state, cloud: FixtureCloud(state: state, mode: fixture.cloud.flatMap(FixtureCloud.Mode.init) ?? .works))
                if let link = fixture.invitation { invitations.open(.link(link)) }
                if let search = fixture.search { navigation.showCatalog(matching: search, in: state) }
                if let action = fixture.quickAction.flatMap(QuickAction.init) { navigation.perform(action) }
                self = .ready(state, invitations)
                return
            }
            #endif
            let directory = URL.applicationSupportDirectory.appending(path: "Home")
            let state = HomeState(store: try HomeStore(directory: directory))
            self = .ready(state, Invitations(state: state, cloud: CloudHome(state: state)))
        } catch {
            self = .failed(error.localizedDescription)
        }
    }
}
