import SwiftUI
import UIKit

/// The system share sheet for an invitation link, presented by the app. It is UIKit's
/// because SwiftUI's `ShareLink` presents only from a tap on itself, and the link exists
/// only after iCloud has answered the tap that asked for it. Replace this with `ShareLink`
/// when SwiftUI can present one from state.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
