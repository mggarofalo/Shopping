import SwiftUI

/// Shown instead of the tabs when the Home on this device cannot be read. The file is left as it is.
struct LoadFailureView: View {
    let reason: String

    var body: some View {
        ContentUnavailableView {
            Label("The Home could not be opened", systemImage: "exclamationmark.triangle")
        } description: {
            Text("Nothing on this iPhone was changed.\n\(reason)")
        }
    }
}

#Preview {
    LoadFailureView(reason: "The data couldn’t be read because it isn’t in the correct format.")
}
