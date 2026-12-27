import Foundation

/// What narrows the list and the cart. The store decides eligibility; the rest only remove.
public struct Filter: Equatable, Sendable {
    public var store: String?
    public var search: String
    /// A category's record name, or `RowSection.uncategorizedID`.
    public var category: String?

    public init(store: String? = nil, search: String = "", category: String? = nil) {
        self.store = store
        self.search = search
        self.category = category
    }
}

/// One item as a list, cart or catalog row shows it.
public struct Row: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let quantity: Int?
    public let listingNote: String
    public let itemNote: String
    public let person: String?
    /// `Any store`, or the item's store names in Settings order.
    public let storeSummary: String
    /// Whether the item names stores. A row shows the summary only then; `Any store` is spoken, not drawn.
    public let storeRestricted: Bool
    public let onList: Bool
    public let oneTime: Bool
    /// Names of the other members who have it in their carts.
    public let cartedBy: [String]
    /// Set on a cart row whose item was checked out since I carted it.
    public let alreadyPurchasedBy: String?

    /// The listing's note, then the item's. A note both hold, ignoring case and surrounding
    /// spaces, is given once: an import writes the same text to both.
    public var notes: [String] {
        let listing = Names.display(listingNote)
        let item = Names.display(itemNote)
        return [listing, Names.key(item) == Names.key(listing) ? "" : item].filter { !$0.isEmpty }
    }
}

public struct RowSection: Identifiable, Equatable, Sendable {
    public static let uncategorizedID = "uncategorized"
    public static let uncategorizedTitle = "Uncategorized"

    public let id: String
    public let title: String
    public let rows: [Row]
}

/// The list or the cart, ready to draw.
public struct ListContent: Equatable, Sendable {
    public enum Empty: Equatable, Sendable {
        /// Nothing is there at all.
        case nothingHere
        /// Something is there and the store, search or filters hide all of it.
        case nothingMatches
    }

    public let sections: [RowSection]
    public let empty: Empty?
    /// Rows before the store, search and filters are applied.
    public let total: Int
}

public struct SettingsRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    /// How many items name this store or category, or are assigned to this person.
    public let itemCount: Int
}

/// Why a store is worth a visit: the listed items in nobody's cart that name it.
public struct StoreNeed: Equatable, Sendable {
    /// Items that name this store and no other the Home has.
    public internal(set) var only: Int
    /// Items that name this store and at least one other.
    public internal(set) var shared: Int

    public init(only: Int = 0, shared: Int = 0) {
        self.only = only
        self.shared = shared
    }
}

/// Where a row is shown. A cart row can carry the Already purchased notice. A catalog row says
/// whether its item is listed and nothing else about the listing.
private enum RowKind {
    case list, cart, catalog
}

extension Home {
    /// Every listed item that is not in `me`'s cart.
    public func listContent(_ filter: Filter = Filter(), me: String = Member.localID, names: NameIndex? = nil) -> ListContent {
        let mine = Set(cart.values.filter { $0.memberRef == me && !isStale($0) }.map(\.itemRef))
        let ids = items.filter { $0.value.listing != nil && !mine.contains($0.key) }.map(\.key)
        return content(ids, filter, me, names, .list)
    }

    /// The items in `me`'s cart, including entries showing the Already purchased notice.
    public func cartContent(_ filter: Filter = Filter(), me: String = Member.localID, names: NameIndex? = nil) -> ListContent {
        let ids = cart.values.filter { $0.memberRef == me && items[$0.itemRef] != nil }.map(\.itemRef)
        return content(ids, filter, me, names, .cart)
    }

    /// Every catalog item by category, then by name. One-time items are left out. A row carries
    /// no quantity, listing note, person or carts.
    public func catalogSections(search: String = "", names: NameIndex? = nil) -> [RowSection] {
        let ids = items.filter { !$0.value.oneTime }.map(\.key)
        return sections(ids, Filter(search: search), Member.localID, names, .catalog)
    }

    public func settingsRows(_ kind: SettingsKind) -> [SettingsRow] {
        var counts: [String: Int] = [:]
        for item in items.values {
            for ref in Self.references(item, kind) { counts[ref, default: 0] += 1 }
        }
        return self[keyPath: kind.table]
            .sorted { ($0.value.order, $0.key) < ($1.value.order, $1.key) }
            .map { SettingsRow(id: $0.key, name: $0.value.name, itemCount: counts[$0.key] ?? 0) }
    }

    /// For each store, the listed items in nobody's cart that name it. A store with none has
    /// no entry. `Any store` items count nowhere, and neither does a store the Home lacks.
    public func storeNeeds() -> [String: StoreNeed] {
        let carted = Set(cart.values.filter { !isStale($0) }.map(\.itemRef))
        var needs: [String: StoreNeed] = [:]
        for (id, item) in items where item.listing != nil && !carted.contains(id) {
            let known = Set(item.storeRefs.filter { stores[$0] != nil })
            let figure = known.count == 1 ? \StoreNeed.only : \StoreNeed.shared
            for ref in known { needs[ref, default: StoreNeed()][keyPath: figure] += 1 }
        }
        return needs
    }

    public func storeSummary(_ item: Item) -> String {
        storeSummary(of: item.storeRefs)
    }

    /// `Any store` for no stores, otherwise their names in Settings order.
    public func storeSummary(of storeRefs: [String]) -> String {
        guard !storeRefs.isEmpty else { return "Any store" }
        let known = storeRefs.compactMap { stores[$0] }.sorted { $0.order < $1.order }.map(\.name)
        let missing = known.count < storeRefs.count ? ["Unknown store"] : []
        return (known + missing).joined(separator: ", ")
    }

    private func content(_ ids: [String], _ filter: Filter, _ me: String, _ names: NameIndex?, _ kind: RowKind) -> ListContent {
        let sections = sections(ids, filter, me, names, kind)
        let empty: ListContent.Empty? = ids.isEmpty ? .nothingHere : sections.isEmpty ? .nothingMatches : nil
        return ListContent(sections: sections, empty: empty, total: ids.count)
    }

    private func sections(
        _ ids: [String], _ filter: Filter, _ me: String, _ names: NameIndex?, _ kind: RowKind
    ) -> [RowSection] {
        let query = Names.searchKey(filter.search)
        var others: [String: [String]] = [:]
        for entry in cart.values where kind != .catalog && entry.memberRef != me && !isStale(entry) {
            others[entry.itemRef, default: []].append(members[entry.memberRef]?.name ?? "Someone")
        }
        var groups: [String: [(key: String, row: Row)]] = [:]
        for id in ids {
            guard let item = items[id], item.isEligible(at: filter.store) else { continue }
            let key = names?.key(id) ?? Names.searchKey(item.name)
            guard query.isEmpty || key.contains(query) else { continue }
            let category = item.categoryRef.flatMap { categories[$0] == nil ? nil : $0 } ?? RowSection.uncategorizedID
            if let wanted = filter.category, wanted != category { continue }
            var purchasedBy: String?
            if kind == .cart, let entry = cart[CartEntry.id(item: id, member: me)], isStale(entry) {
                purchasedBy = item.purchasedBy.flatMap { members[$0]?.name } ?? "someone"
            }
            let listing = kind == .catalog ? nil : item.listing
            let row = Row(
                id: id, name: item.name, quantity: listing?.quantity,
                listingNote: listing?.note ?? "", itemNote: item.note,
                person: listing?.personRef.flatMap { people[$0]?.name },
                storeSummary: storeSummary(item), storeRestricted: !item.storeRefs.isEmpty,
                onList: item.listing != nil, oneTime: item.oneTime,
                cartedBy: (others[id] ?? []).sorted(), alreadyPurchasedBy: purchasedBy
            )
            groups[category, default: []].append((key, row))
        }
        let order = settingsRows(.category).map { ($0.id, $0.name) }
            + [(RowSection.uncategorizedID, RowSection.uncategorizedTitle)]
        return order.compactMap { id, title in
            guard let rows = groups[id] else { return nil }
            let sorted = rows.sorted { ($0.key, $0.row.id) < ($1.key, $1.row.id) }
            return RowSection(id: id, title: title, rows: sorted.map(\.row))
        }
    }
}
