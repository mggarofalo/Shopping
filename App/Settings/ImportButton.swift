import OSLog
import ShoppingCore
import ShoppingStore
import SwiftUI
import UniformTypeIdentifiers
#if DEBUG
import ShoppingFixtures
#endif

/// Imports the old app's export file: the system file picker, one confirmation that says the
/// Home's contents are replaced, then what was imported. A file that cannot be imported is
/// reported straight after it is chosen, and changes nothing.
struct ImportButton: View {
    @Environment(HomeState.self) private var state
    @State private var picking = false
    @State private var chosen: Data?
    @State private var report: Report?

    /// What the shopper is told once: the counts imported, or why nothing was.
    struct Report {
        let title: String
        let detail: String
    }

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "import")

    var body: some View {
        Button("Import from the old app", systemImage: "square.and.arrow.down") {
            #if DEBUG
            if let data = Self.launchPick {
                check(data)
                return
            }
            #endif
            picking = true
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { result in
            do {
                check(try Self.read(try result.get()))
            } catch {
                fail(error.localizedDescription)
            }
        }
        .alert("Replace this Home’s contents?", isPresented: $chosen.isPresent(), presenting: chosen) { data in
            Button("Replace", role: .destructive) { replace(with: data) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The stores, categories, people, catalog and list here are replaced with the file’s. This cannot be undone.")
        }
        .alert(report?.title ?? "", isPresented: $report.isPresent(), presenting: report) { _ in
            Button("OK") {}
        } message: { report in
            Text(report.detail)
        }
    }

    /// Asks for confirmation when the file can be imported, and says why when it cannot.
    private func check(_ data: Data) {
        do {
            _ = try state.home.importing(try ExportFile.decode(data))
            chosen = data
        } catch {
            fail(error.message)
        }
    }

    private func replace(with data: Data) {
        do {
            try state.importFile(data)
        } catch {
            fail(error.message)
            return
        }
        let items = state.home.items.values
        let counts = [
            Self.count(state.stores.count, "store", "stores"),
            Self.count(state.categories.count, "category", "categories"),
            Self.count(state.people.count, "person", "people"),
            Self.count(items.count { !$0.oneTime }, "catalog item", "catalog items"),
        ]
        let detail = "\(counts.joined(separator: ", ")) and \(Self.count(items.count { $0.listing != nil }, "listed item", "listed items"))."
        Self.logger.notice("Imported \(detail, privacy: .public)")
        report = Report(title: "Imported", detail: detail)
    }

    private func fail(_ reason: String) {
        Self.logger.error("Import failed: \(reason, privacy: .public)")
        report = Report(title: "Nothing was imported", detail: reason)
    }

    private static func count(_ number: Int, _ one: String, _ many: String) -> String {
        "\(number) \(number == 1 ? one : many)"
    }

    /// The chosen file's bytes. A file from the picker is outside the app's sandbox, so it is
    /// readable only between these two calls.
    private static func read(_ url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try Data(contentsOf: url)
    }

    #if DEBUG
    /// Debug builds only: `-importPick <name>` makes the button act as if this file had been
    /// chosen in the picker, which a UI test cannot drive. `<name>` is a fixture, or anything
    /// else for a file that is not an export.
    private static var launchPick: Data? {
        UserDefaults.standard.string(forKey: "importPick").map { Fixture(rawValue: $0)?.data ?? Data("not an export".utf8) }
    }
    #endif
}

#Preview {
    Form { ImportButton() }.previewHome()
}
