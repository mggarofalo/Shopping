import Foundation
import Observation

/// The probe's log: every engine event and every local action, stamped to the millisecond
/// at the moment it happened, shown on screen and appended to a file that can be shared.
enum Log {
    static let url = URL.documentsDirectory.appending(path: "probe-log.txt")

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    static func stamp(_ date: Date) -> String {
        formatter.string(from: date)
    }

    static func ms(since start: ContinuousClock.Instant) -> Int {
        let elapsed = ContinuousClock.now - start
        return Int(elapsed.components.seconds * 1000 + elapsed.components.attoseconds / 1_000_000_000_000_000)
    }

    /// Safe from any thread. The time is taken here, not when the line reaches the screen.
    static func add(_ tag: String, _ text: String) {
        let line = "\(stamp(.now)) [\(tag)] \(text)"
        DispatchQueue.main.async {
            MainActor.assumeIsolated { LogStore.shared.append(line) }
        }
    }
}

@MainActor
@Observable
final class LogStore {
    static let shared = LogStore()

    private(set) var lines: [String] = []
    /// Milliseconds between another device stamping an edit and this device receiving it.
    private(set) var lags: [Int] = []
    private let handle: FileHandle?

    private init() {
        if !FileManager.default.fileExists(atPath: Log.url.path) {
            FileManager.default.createFile(atPath: Log.url.path, contents: nil)
        }
        handle = try? FileHandle(forWritingTo: Log.url)
        _ = try? handle?.seekToEnd()
    }

    var medianLag: Int? {
        lags.isEmpty ? nil : lags.sorted()[lags.count / 2]
    }

    func append(_ line: String) {
        lines.append(line)
        try? handle?.write(contentsOf: Data((line + "\n").utf8))
        if let range = line.range(of: " lag="), let lag = Int(line[range.upperBound...].prefix { $0.isNumber || $0 == "-" }) {
            lags.append(lag)
        }
    }

    /// Empties the screen, the lag list and the file.
    func clear() {
        lines = []
        lags = []
        try? handle?.truncate(atOffset: 0)
    }
}
