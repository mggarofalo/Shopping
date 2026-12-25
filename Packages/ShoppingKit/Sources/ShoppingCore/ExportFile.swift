import Foundation

/// The file the old app exports and the new app imports. Fixtures use the same format.
/// Every field is described in `docs/import-format.md`.
public struct ExportFile: Codable, Equatable, Sendable {
    public static let formatName = "shopping-export-1"

    public var format: String
    /// Names, in Settings order.
    public var stores: [String]
    public var categories: [String]
    public var people: [String]
    public var items: [ExportItem]

    public init(stores: [String] = [], categories: [String] = [], people: [String] = [], items: [ExportItem] = []) {
        format = Self.formatName
        self.stores = stores
        self.categories = categories
        self.people = people
        self.items = items
    }

    public static func decode(_ data: Data) throws(ImportError) -> ExportFile {
        guard let file = try? JSONDecoder().decode(ExportFile.self, from: data),
              file.format == formatName else { throw .notAnExport }
        return file
    }
}

public struct ExportItem: Codable, Equatable, Sendable {
    public var name: String
    /// A name from `categories`. Absent is Uncategorized.
    public var category: String?
    /// Names from `stores`. One store is Only buy here; several are Can buy here.
    public var stores: [String]?
    /// Absent means: Any store exactly when `stores` is empty.
    public var anyStore: Bool?
    public var note: String?
    public var oneTime: Bool?
    /// Present when the item is on the list.
    public var listed: ExportListing?

    public init(
        name: String, category: String? = nil, stores: [String]? = nil, anyStore: Bool? = nil,
        note: String? = nil, oneTime: Bool? = nil, listed: ExportListing? = nil
    ) {
        self.name = name
        self.category = category
        self.stores = stores
        self.anyStore = anyStore
        self.note = note
        self.oneTime = oneTime
        self.listed = listed
    }
}

public struct ExportListing: Codable, Equatable, Sendable {
    public var quantity: Int?
    public var note: String?
    public var urgent: Bool?
    /// A name from `people`.
    public var person: String?

    public init(quantity: Int? = nil, note: String? = nil, urgent: Bool? = nil, person: String? = nil) {
        self.quantity = quantity
        self.note = note
        self.urgent = urgent
        self.person = person
    }
}

public enum ImportError: Error, Equatable, Sendable {
    case notAnExport
    /// The file is an export, and something in it cannot be imported.
    case invalid(String)

    public var message: String {
        switch self {
        case .notAnExport: "This file is not a Shopping export."
        case .invalid(let reason): "This export cannot be imported: \(reason)"
        }
    }
}

extension Home {
    /// The record name given to a restriction whose store the file does not name, so the
    /// item stays restricted and shows `Unknown store`. No store can get this record name:
    /// `Names.recordName` always percent-encodes `_`.
    static let missingStoreID = "store-_missing"

    /// Replaces the stores, categories, people, catalog and list with the file's. Keeps the
    /// Home's name and members. Every cart ends empty.
    public func importing(
        _ file: ExportFile, at now: Date = Date(), newID: () -> String = { UUID().uuidString.lowercased() }
    ) throws(ImportError) -> Home {
        var home = Home(name: name)
        home.members = members
        let uncategorized = Names.key(RowSection.uncategorizedTitle)
        var ids: [SettingsKind: [String: String]] = [:]
        for (kind, names) in [(SettingsKind.store, file.stores), (.category, file.categories), (.person, file.people)] {
            for name in names where ids[kind]?[Names.key(name)] == nil {
                if kind == .category, Names.key(name) == uncategorized { continue }
                guard !Names.key(name).isEmpty else { throw .invalid("a \(kind.rawValue) has no name.") }
                var id = Names.recordName(kind.rawValue, name)
                if home[keyPath: kind.table][id] != nil { id += "-\(newID())" }
                home[keyPath: kind.table][id] = SettingsEntry(name: Names.display(name), order: home[keyPath: kind.table].count)
                ids[kind, default: [:]][Names.key(name)] = id
            }
        }
        func id(_ kind: SettingsKind, _ name: String, for item: String) throws(ImportError) -> String {
            guard let id = ids[kind]?[Names.key(name)] else {
                throw .invalid("“\(item)” names the \(kind.rawValue) “\(name)”, which is not in the file.")
            }
            return id
        }
        var catalogNames = Set<String>()
        for source in file.items {
            let name = Names.display(source.name)
            let oneTime = source.oneTime ?? false
            guard !name.isEmpty else { throw .invalid("an item has no name.") }
            guard oneTime || catalogNames.insert(Names.key(name)).inserted else {
                throw .invalid("two catalog items are named “\(name)”.")
            }
            var storeRefs: [String] = []
            if !(source.anyStore ?? (source.stores ?? []).isEmpty) {
                for store in source.stores ?? [] {
                    let ref = try id(.store, store, for: name)
                    if !storeRefs.contains(ref) { storeRefs.append(ref) }
                }
                if storeRefs.isEmpty { storeRefs = [Self.missingStoreID] }
            }
            var listing: Listing?
            if let listed = source.listed {
                if let quantity = listed.quantity, !Listing.quantityRange.contains(quantity) {
                    throw .invalid("“\(name)” has the quantity \(quantity).")
                }
                listing = Listing(
                    id: newID(), quantity: listed.quantity, note: Names.display(listed.note ?? ""),
                    urgent: listed.urgent ?? false,
                    personRef: try listed.person.map { person throws(ImportError) in try id(.person, person, for: name) },
                    addedAt: now
                )
            }
            guard !oneTime || listing != nil else { continue }
            var recordID = oneTime ? "once-\(newID())" : Names.recordName("item", name)
            if home.items[recordID] != nil { recordID += "-\(newID())" }
            home.items[recordID] = Item(
                name: name,
                categoryRef: try source.category.flatMap { category throws(ImportError) in
                    Names.key(category) == uncategorized ? nil : try id(.category, category, for: name)
                },
                storeRefs: storeRefs, note: Names.display(source.note ?? ""), oneTime: oneTime,
                listing: listing, purchasedAt: nil, purchasedBy: nil
            )
        }
        return home
    }
}
