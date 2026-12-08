import Foundation

struct WatchSyncStatus: Equatable {
    enum State: Equatable { case waiting, working, recentActivity, attention }
    let state: State
    let details: String

    /// Information messages appear in details without making the button ask for attention.
    init(cloud: CloudSyncStatus = CloudSyncStatus(), attentionMessages: [String] = [], informationMessages: [String] = []) {
        let attention = attentionMessages.filter { !$0.isEmpty }
        let messages = attention + informationMessages.filter { !$0.isEmpty }
        if cloud.hasFailure || !attention.isEmpty { state = .attention }
        else if cloud.isWorking { state = .working }
        else if cloud.lastUpload != nil || cloud.lastDownload != nil { state = .recentActivity }
        else { state = .waiting }
        var unique: [String] = []
        for message in (cloud.hasFailure ? [cloud.message] + messages : messages + [cloud.message]) {
            if !unique.contains(message) { unique.append(message) }
        }
        details = unique.joined(separator: "\n\n")
    }

    var symbol: String {
        switch state {
        case .waiting: return "icloud"
        case .working: return "arrow.triangle.2.circlepath.icloud"
        case .recentActivity: return "checkmark.icloud"
        case .attention: return "exclamationmark.icloud"
        }
    }

    var title: String {
        switch state {
        case .waiting: return "Waiting for iCloud"
        case .working: return "iCloud working"
        case .recentActivity: return "Recent activity completed"
        case .attention: return "Sync needs attention"
        }
    }
}

/// The one history-refresh, invitation or store message sync details hold.
/// A newer note replaces the older; each says when what it reports has passed.
struct WatchSyncNote: Equatable {
    enum Kind: Equatable {
        case historyRefreshFailed, invitationAccepted, invitationAcceptedWithWarning, invitationRefused, storeCloseFailed
    }
    let kind: Kind
    let text: String

    static let historyRefreshFailed = WatchSyncNote(kind: .historyRefreshFailed,
        text: "Saved data is available. Recent changes could not be refreshed.")
    static let invitationAccepted = WatchSyncNote(kind: .invitationAccepted,
        text: "Invitation accepted. Waiting for your household to arrive.")
    static let storeCloseFailed = WatchSyncNote(kind: .storeCloseFailed,
        text: "The previous account store could not be closed. Relaunch Shopping to retry.")
    static func invitationRefused(_ text: String) -> WatchSyncNote { WatchSyncNote(kind: .invitationRefused, text: text) }
    /// CloudKit accepted the share, but a check after acceptance failed. Never reads as a refusal.
    static func invitationAccepted(warning: String) -> WatchSyncNote {
        WatchSyncNote(kind: .invitationAcceptedWithWarning, text: "Invitation accepted. \(warning)")
    }

    /// Success is information; it never makes the button read `Sync needs attention`.
    var needsAttention: Bool { kind != .invitationAccepted }

    /// A successful import ends a refresh failure; one that brought changes ends the wait after acceptance.
    func remains(afterImportWithChanges changed: Bool) -> Bool {
        switch kind {
        case .historyRefreshFailed: return false
        case .invitationAccepted, .invitationAcceptedWithWarning: return !changed
        case .invitationRefused, .storeCloseFailed: return true
        }
    }
}
