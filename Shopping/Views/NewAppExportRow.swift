import SwiftUI
import UIKit

/// The Settings row that hands the active Home to the rewritten app (SHOPPING-562): it builds
/// the export file off the main actor and presents the system share sheet. It changes nothing.
struct NewAppExportRow: View {
    @Environment(\.needService) private var service
    @Environment(\.persistenceSelection) private var selection
    @State private var exporting = false
    @State private var share: NewAppExportShare?
    @State private var failed = false

    var body: some View {
        Button(action: export) {
            Label("Export for the new app", systemImage: "square.and.arrow.up")
        }
        .disabled(exporting || service == nil || selection.householdID == nil || selection.listID == nil)
        .accessibilityIdentifier("shopping.settings.newAppExport")
        .sheet(item: $share) { NewAppExportActivityView(share: $0) }
        .alert("Export failed", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The export file could not be created. Try again.")
        }
    }

    private func export() {
        guard let service, let householdID = selection.householdID, let listID = selection.listID else { return }
        let home = selection
        exporting = true
        Task {
            defer { exporting = false }
            do {
                let url = try await BlockingWriterWork.run {
                    try service.newAppExport(householdID: householdID, listID: listID)
                        .write(to: FileManager.default.temporaryDirectory.appendingPathComponent("NewAppExport"))
                }
                // A file built for a Home that is no longer active is not offered.
                guard selection == home else { return }
                share = NewAppExportShare(url: url)
            } catch {
                failed = true
            }
        }
    }
}

private struct NewAppExportShare: Identifiable {
    let id = UUID()
    let url: URL
}

private struct NewAppExportActivityView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let share: NewAppExportShare

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [share.url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            Task { @MainActor in dismiss() }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

#Preview {
    ShoppingPreviewHost(.archivedStore) { List { NewAppExportRow() } }
}
