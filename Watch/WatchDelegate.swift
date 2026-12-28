import OSLog
import ShoppingSync
import WatchKit

/// What only WatchKit's delegate is told. The Watch registers for the silent pushes that
/// tell the sync engine the Home changed.
final class WatchDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        WKApplication.shared().registerForRemoteNotifications()
    }

    func didRegisterForRemoteNotifications(withDeviceToken deviceToken: Data) {
        CloudHome.logger.notice("registered for remote notifications")
    }

    func didFailToRegisterForRemoteNotificationsWithError(_ error: any Error) {
        CloudHome.logger.notice("registering for remote notifications FAILED: \(String(describing: error), privacy: .public)")
    }
}
