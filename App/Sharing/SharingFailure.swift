import ShoppingCore
import ShoppingStore
import SwiftUI

/// What to say when creating, inviting, joining, leaving, removing or refreshing did not
/// happen: what failed, and why. The same action can be tried again.
struct SharingFailure: Equatable {
    let title: String
    let reason: String

    init(_ title: String, _ error: any Error, notAllowed: String = "That is not possible for this Home.") {
        self.title = title
        reason = switch error {
        case let refusal as Refusal: refusal.message
        case CloudFailure.signedOut: "This iPhone is not signed in to iCloud."
        case CloudFailure.unreachable: "There is no connection to iCloud."
        case CloudFailure.invitationInvalid: "The invitation is no longer valid."
        case CloudFailure.notAllowed: notAllowed
        case CloudFailure.failed(let reason): reason
        default: error.localizedDescription
        }
    }
}

extension View {
    /// The one way to say a `SharingFailure`. Attach it to the row or screen that asked.
    func sharingFailureAlert(_ failure: Binding<SharingFailure?>) -> some View {
        alert(failure.wrappedValue?.title ?? "", isPresented: failure.isPresent()) {
            Button("OK") {}
        } message: {
            Text(failure.wrappedValue?.reason ?? "")
        }
    }
}

extension SyncStatus {
    /// Why the Home cannot sync, in plain words. `nil` when it can, or is on this iPhone only.
    var trouble: String? {
        switch self {
        case .local, .ok: nil
        case .signedOut: "iCloud is signed out"
        case .otherAccount: "Signed in to a different iCloud account"
        case .storageFull: "iCloud storage is full"
        case .accessLost: "You are no longer in the Home"
        }
    }
}
