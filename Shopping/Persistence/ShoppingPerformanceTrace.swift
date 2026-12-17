import os

enum ShoppingPerformanceTrace {
    static let log = OSLog(subsystem: "com.mggarofalo.shopping", category: .pointsOfInterest)
    private static let signposter = OSSignposter(logHandle: log)
    private static let launchLog = Logger(subsystem: "com.mggarofalo.shopping", category: "Launch")

    /// Marks one step on the path from launch to visible rows, for Instruments and `log`.
    static func launchEvent(_ name: StaticString, _ detail: String = "") {
        signposter.emitEvent(name, "\(detail, privacy: .public)")
        launchLog.info("\(String(describing: name), privacy: .public) \(detail, privacy: .public)")
    }
}
