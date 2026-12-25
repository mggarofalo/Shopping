import Foundation

/// Every item's name in the form search compares, computed once and kept up to date, so a
/// keystroke only scans ready strings.
public struct NameIndex: Sendable {
    private var keys: [String: String]

    public init(_ home: Home) {
        keys = home.items.mapValues { Names.searchKey($0.name) }
    }

    public mutating func update(_ changes: [RecordChange], in home: Home) {
        for change in changes where change.kind == .item {
            keys[change.id] = home.items[change.id].map { Names.searchKey($0.name) }
        }
    }

    func key(_ id: String) -> String? { keys[id] }
}

/// A catalog item offered while typing in the add field.
public struct Match: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let onList: Bool
    public let storeSummary: String
}

extension Home {
    /// Catalog items whose names contain `text`: names that start with it first, then by name.
    /// One-time items are never offered. Empty text offers nothing.
    public func matches(for text: String, names: NameIndex? = nil, limit: Int = 8) -> [Match] {
        let query = Names.searchKey(text)
        guard !query.isEmpty else { return [] }
        var found: [(rank: Int, key: String, id: String)] = []
        for (id, item) in items where !item.oneTime {
            let key = names?.key(id) ?? Names.searchKey(item.name)
            guard key.contains(query) else { continue }
            found.append((key == query ? 0 : key.hasPrefix(query) ? 1 : 2, key, id))
        }
        return found.sorted { ($0.rank, $0.key, $0.id) < ($1.rank, $1.key, $1.id) }.prefix(limit).compactMap { hit in
            items[hit.id].map {
                Match(id: hit.id, name: $0.name, onList: $0.listing != nil, storeSummary: storeSummary($0))
            }
        }
    }
}
