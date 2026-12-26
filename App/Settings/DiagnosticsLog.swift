import CoreTransferable
import OSLog
import UniformTypeIdentifiers

/// The app's log for the current run, as a text file for the share sheet. The log is read
/// only when a share destination asks for it, and it goes nowhere else.
struct DiagnosticsLog: Transferable {
    static let fileName = "Milk and Bananas log.txt"

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { _ in try currentRun() }
            .suggestedFileName(fileName)
    }

    /// Every log entry this process has written, oldest first, one per line.
    nonisolated static func currentRun() throws -> Data {
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let lines = try store.getEntries().compactMap { entry -> String? in
            guard let entry = entry as? OSLogEntryLog else { return nil }
            return "\(entry.date.formatted(.iso8601)) [\(entry.subsystem) \(entry.category)] \(entry.composedMessage)"
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let header = "Milk & Bananas \(version) (\(build)), \(lines.count) log entries"
        return Data(([header] + lines).joined(separator: "\n").utf8)
    }
}
