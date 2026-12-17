import SwiftUI
import UIKit

/// What a toast reports. Severity is independent of how long the toast stays on screen.
enum ShoppingToastSeverity: Equatable {
    /// The requested change completed as asked.
    case success
    /// The change completed only in part, or needs the shopper's attention.
    case notice
    /// The requested change did not happen.
    case failure

    /// Success reads at a glance; anything else needs time to read.
    var defaultDuration: ShoppingToastDuration {
        self == .success ? .short : .long
    }
}

enum ShoppingToastDuration: TimeInterval {
    case short = 3
    case long = 5
    case undo = 10
}

struct ShoppingToastAction {
    let title: String
    let accessibilityIdentifier: String
    /// True when the action succeeded and the toast should close. It may await
    /// writer work, which must not run on the main actor (SHOPPING-371).
    let perform: @MainActor () async -> Bool
}

/// Consecutive toasts with the same key merge into one counted summary.
struct ShoppingToastCoalescing {
    let key: String
    let summary: (Int) -> String
}

struct ShoppingToast: Identifiable {
    let id: UUID
    let message: String
    let severity: ShoppingToastSeverity
    let duration: ShoppingToastDuration
    let action: ShoppingToastAction?
    var coalescing: ShoppingToastCoalescing? = nil
    var count = 1
}

@MainActor
final class ShoppingToastCenter: ObservableObject {
    typealias Sleeper = (TimeInterval) async throws -> Void
    typealias Announcer = @MainActor (String) -> Void

    @Published private(set) var toasts: [ShoppingToast] = []
    /// Screens with a bottom bar host toasts inside their safe area; the app-wide host yields to them.
    @Published private(set) var screenHostIDs: Set<UUID> = []
    private var dismissalTasks: [UUID: Task<Void, Never>] = [:]
    private var performingToastIDs: Set<UUID> = []
    private let sleeper: Sleeper
    private let announce: Announcer

    init(sleeper: @escaping Sleeper = { duration in
        try await Task.sleep(for: .seconds(duration))
    }, announce: @escaping Announcer = { message in
        UIAccessibility.post(notification: .announcement, argument: message)
    }) {
        self.sleeper = sleeper
        self.announce = announce
    }

    /// `duration` defaults to the severity's; pass it only to override, as Undo does.
    @discardableResult
    func show(
        _ message: String,
        severity: ShoppingToastSeverity,
        duration: ShoppingToastDuration? = nil,
        action: ShoppingToastAction? = nil
    ) -> UUID {
        let toast = ShoppingToast(
            id: UUID(),
            message: message,
            severity: severity,
            duration: duration ?? severity.defaultDuration,
            action: action
        )
        toasts.append(toast)
        present(toast)
        return toast.id
    }

    /// Shows actionless feedback, or replaces the newest toast with a counted summary when it has the same key.
    /// Toasts with actions never coalesce, because each action belongs to one change.
    @discardableResult
    func show(
        _ message: String,
        severity: ShoppingToastSeverity,
        coalescing: ShoppingToastCoalescing
    ) -> UUID {
        let duration = severity.defaultDuration
        guard let last = toasts.last, last.coalescing?.key == coalescing.key else {
            let toast = ShoppingToast(id: UUID(), message: message, severity: severity, duration: duration,
                action: nil, coalescing: coalescing)
            toasts.append(toast)
            present(toast)
            return toast.id
        }
        let count = last.count + 1
        let toast = ShoppingToast(id: last.id, message: coalescing.summary(count), severity: severity,
            duration: duration, action: nil, coalescing: coalescing, count: count)
        toasts[toasts.count - 1] = toast
        present(toast)
        return toast.id
    }

    /// Announces once per new or changed message; hosts may re-render a toast as screens change.
    private func present(_ toast: ShoppingToast) {
        announce(toast.message)
        scheduleDismissal(toast)
    }

    private func scheduleDismissal(_ toast: ShoppingToast) {
        dismissalTasks[toast.id]?.cancel()
        // Actionable feedback needs time to read and act, including while an
        // editor is dismissing. Use the same bounded window as Undo.
        let delay = toast.action == nil ? toast.duration.rawValue
            : max(toast.duration.rawValue, ShoppingToastDuration.undo.rawValue)
        dismissalTasks[toast.id] = Task { [weak self, sleeper] in
            do {
                try await sleeper(delay)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.dismiss(toast.id)
        }
    }

    func dismiss(_ id: UUID) {
        dismissalTasks[id]?.cancel()
        dismissalTasks[id] = nil
        toasts.removeAll { $0.id == id }
    }

    /// Ignores taps on an action that is still running, so one change is undone once. The toast
    /// stays while its action runs; if the action keeps it, a fresh window starts so it can be
    /// tried again and still ends (SHOPPING-521).
    func performAction(for toast: ShoppingToast) async {
        guard let action = toast.action, performingToastIDs.insert(toast.id).inserted else { return }
        defer { performingToastIDs.remove(toast.id) }
        dismissalTasks[toast.id]?.cancel()
        dismissalTasks[toast.id] = nil
        guard await action.perform() else {
            if let shown = toasts.first(where: { $0.id == toast.id }) { scheduleDismissal(shown) }
            return
        }
        dismiss(toast.id)
    }

    /// True while any screen hosts toasts above its own bottom bar.
    var hasScreenHost: Bool { !screenHostIDs.isEmpty }

    /// Each screen host claims under its own identity, so a repeated appear or a
    /// missed disappear cannot leave the count unbalanced.
    func claimScreenHost(_ id: UUID) { screenHostIDs.insert(id) }

    func releaseScreenHost(_ id: UUID) { screenHostIDs.remove(id) }
}

extension ShoppingToastCenter {
    /// UI tests can hold toasts until dismissed, so swipe and placement proof never depends on the timer.
    static func forLaunch(environment: [String: String] = ProcessInfo.processInfo.environment) -> ShoppingToastCenter {
        guard environment["SHOPPING_UI_TEST_STORE_PATH"] != nil,
              environment["SHOPPING_UI_TEST_HOLD_TOASTS"] == "1" else { return ShoppingToastCenter() }
        return ShoppingToastCenter { _ in try await Task.sleep(for: .seconds(3600)) }
    }
}

private struct ShoppingToastCenterKey: EnvironmentKey {
    static let defaultValue: ShoppingToastCenter? = nil
}

extension EnvironmentValues {
    var shoppingToastCenter: ShoppingToastCenter? {
        get { self[ShoppingToastCenterKey.self] }
        set { self[ShoppingToastCenterKey.self] = newValue }
    }
}
