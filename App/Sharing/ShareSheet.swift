import SwiftUI
import UIKit

/// The system share sheet for an invitation link, presented by the app. It is UIKit's
/// because SwiftUI's `ShareLink` presents only from a tap on itself, and the link exists
/// only after iCloud has answered the tap that asked for it. Replace this with `ShareLink`
/// when SwiftUI can present one from state.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    /// Called when the sheet is finished with, whichever way: it can dismiss itself.
    let done: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in done() }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
