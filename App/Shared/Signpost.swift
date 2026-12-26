import Foundation
import OSLog

/// The three intervals openspec/specs/responsiveness sets budgets for, as signposts that
/// Instruments and `UITests/ResponsivenessTests` read. An interval ends when the frame that
/// shows its result is committed, not when the code that asked for it returns.
@MainActor
enum Signpost {
    /// From the app's first code to the list's first frame. Time before that is the system's.
    case launch
    /// From the tap on the add field to the keyboard starting to rise.
    case keyboard
    /// From Return in the add field to the frame with the new row.
    case add

    private static let signposter = OSSignposter(
        subsystem: Bundle.main.bundleIdentifier ?? "", category: "responsiveness"
    )
    private static var open: [Signpost: OSSignpostIntervalState] = [:]

    private var name: StaticString {
        switch self {
        case .launch: "launch"
        case .keyboard: "keyboard"
        case .add: "add"
        }
    }

    func begin() {
        Self.open[self] = Self.signposter.beginInterval(name)
    }

    /// Does nothing unless the interval is open, so a call site need not know.
    func end() {
        guard let state = Self.open.removeValue(forKey: self) else { return }
        let name = name
        // Core Animation commits the frame in a before-waiting observer; this one runs after it.
        let afterCommit = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, .max) { _, _ in
            MainActor.assumeIsolated { Self.signposter.endInterval(name, state) }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), afterCommit, .commonModes)
    }
}
