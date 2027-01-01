#if DEBUG
import Foundation
import ShoppingFixtures
import ShoppingStore

/// Debug builds only: `-fixture <name>` starts the app on a fixture Home in a fresh temporary
/// directory, with its own settings, so a run never touches the real Home. `<name>` is a
/// `Fixture` raw value (`small`, `typical`, `items-500`, `items-1000`), `empty` for a Home
/// with nothing in it, or `unreadable`, a Home file that cannot be read. With `-fixture-run <token>` as well, a later launch with the
/// same token opens what the earlier one saved, so a test can quit and relaunch.
struct FixtureLaunch {
    static let unreadable = "unreadable"
    static let empty = "empty"

    let directory: URL
    let defaults: UserDefaults
    /// `-cloud <mode>`: how the iPhone app's stand-in for iCloud behaves. See `FixtureCloud.Mode`.
    let cloud: String?
    /// `-invitation <link>`: an invitation link opened as the app launches.
    let invitation: URL?
    /// `-search <text>`: the catalog search a `Search catalog` shortcut would open the app on.
    let search: String?
    /// `-quick-action <type>`: the app icon's quick action the launch came from, `add` or `search`.
    let quickAction: String?

    init?() throws {
        guard let name = UserDefaults.standard.string(forKey: "fixture") else { return nil }
        let run = UserDefaults.standard.string(forKey: "fixture-run")
        cloud = UserDefaults.standard.string(forKey: "cloud")
        invitation = UserDefaults.standard.string(forKey: "invitation").flatMap(URL.init)
        search = UserDefaults.standard.string(forKey: "search")
        quickAction = UserDefaults.standard.string(forKey: "quick-action")
        directory = FileManager.default.temporaryDirectory.appending(path: "fixture-\(run ?? UUID().uuidString)")
        // `home.json` is the file HomeStore reads; see docs/design.md §9.
        let file = directory.appending(path: "home.json")
        // With no file there, HomeStore starts an empty Home.
        if name != Self.empty, !FileManager.default.fileExists(atPath: file.path) {
            let data: Data
            if name == Self.unreadable {
                data = Data("not a Home".utf8)
            } else if let fixture = Fixture(rawValue: name) {
                data = try JSONEncoder().encode(HomeStore.Contents(home: fixture.home))
            } else {
                preconditionFailure("-fixture \(name): no such fixture.")
            }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: file)
        }
        let suite = "fixture"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite) ?? .standard
    }
}
#endif
