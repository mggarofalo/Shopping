import SwiftUI

/// Explains why checkout and restore are unavailable while cart edits are unresolved.
struct WatchCartEditsNotice: View {
    let session: WatchShoppingSession

    var body: some View {
        switch session.commandAvailability {
        case .savingEdits:
            HStack(spacing: 6) {
                ProgressView()
                Text("Cart updates still finishing…").font(.footnote)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("watch.cartEdits.saving")
        case .unconfirmedEdits:
            Text("A cart update could not be confirmed.").font(.footnote)
            Button("Check cart") { Task { await session.reload() } }
                .disabled(session.isBusy)
                .accessibilityIdentifier("watch.cartEdits.check")
        case .available, .busy:
            EmptyView()
        }
    }
}

#if DEBUG
#Preview { List { WatchCartEditsNotice(session: WatchPreviewService.previewSession()) } }
#endif
