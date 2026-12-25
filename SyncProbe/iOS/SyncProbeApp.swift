import CloudKit
import SwiftUI
import os

@main
struct SyncProbeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Launch.begin()
        _ = Model.shared
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("List", systemImage: "list.bullet") { ListScreen() }
                Tab("Scenarios", systemImage: "testtube.2") { ScenariosScreen() }
                Tab("Log", systemImage: "text.alignleft") { LogScreen() }
            }
            .environment(Model.shared)
        }
        .onChange(of: scenePhase) { _, phase in
            Log.add("app", "scenePhase \(phase)")
            if phase == .active { Model.shared.becameActive() }
        }
    }
}

/// Measures process start to the list's rows appearing: a log line and a signpost interval.
@MainActor
enum Launch {
    private static let signposter = OSSignposter(subsystem: "com.mggarofalo.milkandbananas", category: "launch")
    private static var interval: OSSignpostIntervalState?

    static func begin() {
        interval = signposter.beginInterval("ColdLaunchToRows")
    }

    static func rowsAppeared(count: Int) {
        guard let interval else { return }
        self.interval = nil
        signposter.endInterval("ColdLaunchToRows", interval)
        Log.add("launch", "COLD LAUNCH to rows: \(msSinceProcessStart()) ms from process start, \(count) rows")
    }

    private static func msSinceProcessStart() -> Int {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return -1 }
        let start = info.kp_proc.p_starttime
        let startSeconds = Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
        return Int((Date.now.timeIntervalSince1970 - startSeconds) * 1000)
    }
}

/// SwiftUI has no hook for an accepted share, so the scene delegate receives it.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let metadata = options.cloudKitShareMetadata {
            accept(metadata, how: "cold launch")
        }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        accept(metadata, how: "running app")
    }

    private func accept(_ metadata: CKShare.Metadata, how: String) {
        Model.shared.run("JOIN: the system handed over an accepted share (\(how))") { try await $0.accept(metadata) }
    }
}
