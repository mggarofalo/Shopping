import CloudKit
import OSLog
import UIKit

/// What only UIKit's delegates are told. The app registers for the silent pushes that tell
/// the sync engine the Home changed, and names the scene delegate that receives invitations.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        application.registerForRemoteNotifications()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Logger.sync.notice("registered for remote notifications")
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        Logger.sync.notice("registering for remote notifications FAILED: \(String(describing: error), privacy: .public)")
    }

    func application(
        _ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

/// Receives an invitation the person opened and a quick action they chose from the app
/// icon: at launch when the app was not running, or while it runs. The system makes this
/// object itself, so the composition root sets `opened` and `chosen` before any scene connects.
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    @MainActor static var opened: (CKShare.Metadata) -> Void = { _ in
        Logger.sync.notice("an invitation was opened and nothing was there to take it")
    }

    @MainActor static var chosen: (QuickAction) -> Void = { _ in }

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        // Its absence from the log means the system reused a scene made by a build without this delegate.
        Logger.sync.notice("the scene delegate is connected")
        if let action = connectionOptions.shortcutItem.flatMap({ QuickAction(rawValue: $0.type) }) {
            Self.chosen(action)
        }
        guard let metadata = connectionOptions.cloudKitShareMetadata else { return }
        Logger.sync.notice("invitation opened at launch")
        Self.opened(metadata)
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem) async -> Bool {
        guard let action = QuickAction(rawValue: shortcutItem.type) else { return false }
        Self.chosen(action)
        return true
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        Logger.sync.notice("invitation opened while running")
        Self.opened(cloudKitShareMetadata)
    }
}
