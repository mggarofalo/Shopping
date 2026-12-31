import CloudKit
import OSLog
import ShoppingStore
import ShoppingSync

/// An invitation the person opened: one the system handed the app, or a link they pasted.
enum OpenedInvitation: Sendable {
    case share(CKShare.Metadata)
    case link(URL)
}

/// iCloud as the app is put together with it: the Home's sync, and joining from an invitation.
protocol JoiningCloud: HomeCloud {
    func accept(_ invitation: OpenedInvitation) async throws(CloudFailure)
}

extension CloudHome: JoiningCloud {
    func accept(_ invitation: OpenedInvitation) async throws(CloudFailure) {
        switch invitation {
        case .share(let metadata): try await accept(metadata)
        case .link(let url): try await accept(url: url)
        }
    }
}

/// Joins a Home from an opened invitation and holds why the last one did not work, for the
/// root view to say. Made once, at the composition root, where it also attaches iCloud to
/// the Home and looks for the Home this iCloud account is already in: after the launch
/// read, so the first frame waits for none of it.
@MainActor @Observable
final class Invitations {
    var failure: SharingFailure?
    private(set) var isJoining = false
    @ObservationIgnored private let accept: (OpenedInvitation) async throws(CloudFailure) -> Void

    init(state: HomeState, cloud: some JoiningCloud) {
        let attached = Task { await state.attach(cloud) }
        // A device new to someone already in a Home, an iPad or a second iPhone, comes to
        // that Home with nothing asked. `RootView` looks again at each return to the
        // foreground. A failure is in the log and nothing says it.
        Task {
            await attached.value
            _ = try? await state.findHome()
        }
        accept = { invitation throws(CloudFailure) in
            await attached.value
            try await cloud.accept(invitation)
        }
    }

    /// For previews: there is no iCloud to join through.
    init() {
        accept = { _ throws(CloudFailure) in throw .notAllowed }
    }

    func open(_ invitation: OpenedInvitation) {
        guard !isJoining else { return }
        isJoining = true
        Task {
            do {
                try await accept(invitation)
            } catch {
                Logger.sync.notice("joining FAILED: \(String(describing: error), privacy: .public)")
                failure = SharingFailure("Could not join the Home", error, notAllowed: "This iPhone is already in a Home.")
            }
            isJoining = false
        }
    }
}

extension Logger {
    /// The category `CloudHome` logs under, so Send diagnostics tells one story.
    static let sync = Logger(subsystem: "com.mggarofalo.milkandbananas", category: "sync")
}
