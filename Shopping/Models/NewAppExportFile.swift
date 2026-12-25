import Foundation

/// The `shopping-export-1` file the rewritten app imports (SHOPPING-562). The format is
/// owned by that app: `docs/import-format.md` on its branch describes every field.
struct NewAppExportFile: Codable, Equatable, Sendable {
    static let formatName = "shopping-export-1"
    static let fileName = "Shopping export.json"
    /// The quantities the import accepts.
    static let quantityRange: ClosedRange<Int64> = 1...99

    var format = NewAppExportFile.formatName
    /// Names, in Settings order.
    var stores: [String] = []
    var categories: [String] = []
    var people: [String] = []
    var items: [Entry] = []

    struct Entry: Codable, Equatable, Sendable {
        var name: String
        /// A name from `categories`. Absent is Uncategorized.
        var category: String?
        /// Names from `stores`. Absent is Any store, unless `anyStore` is false.
        var stores: [String]?
        /// False with no stores keeps the item restricted with no store.
        var anyStore: Bool?
        var note: String?
        var oneTime: Bool?
        /// Present when the item is on the list.
        var listed: Listing?
    }

    struct Listing: Codable, Equatable, Sendable {
        var quantity: Int?
        var note: String?
        var urgent: Bool?
        /// A name from `people`.
        var person: String?
    }

    func jsonData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Writes the file into `directory`, replacing an earlier export there.
    func write(to directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(Self.fileName)
        try jsonData().write(to: url, options: .atomic)
        return url
    }
}
