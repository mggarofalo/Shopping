import Foundation

/// What narrows the list and the cart. The store decides eligibility; the rest only remove.
public struct Filter: Equatable, Sendable {
    public var store: String?
    public var search: String
    /// A category's record name, or `RowSection.uncategorizedID`.
    public var category: String?
    public var urgentOnly: Bool

    public init(store: String? = nil, search: String = "", category: String? = nil, urgentOnly: Bool = false) {
        self.store = store
        self.search = search
        self.category = category
        self.urgentOnly = urgentOnly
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
    public let urgent: Bool
    /// `Any store`, or the item's store names in Settings order.
    public let storeSummary: String
    /// The selected store is the only store this item may be bought at.
    public let padlock: Bool
    public let onList: Bool
    public let oneTime: Bool
    /// Names of the other members who have it in their carts.
    public let cartedBy: [String]
    /// Set on a cart row whose item was checked out since I carted it.
    public let alreadyPurchasedBy: String?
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

extension Home {
    /// Every listed item that is not in `me`'s cart.
    public func listContent(_ filter: Filter = Filter(), me: String = Member.localID, names: NameIndex? = nil) -> ListContent {
        let mine = Set(cart.values.filter { $0.memberRef == me && !isStale($0) }.map(\.itemRef))
        let ids = items.filter { $0.value.listing != nil && !mine.contains($0.key) }.map(\.key)
        return content(ids, filter, me, names, notices: false)
    }

    /// The items in `me`'s cart, including entries showing the Already purchased notice.
    public func cartContent(_ filter: Filter = Filter(), me: String = Member.localID, names: NameIndex? = nil) -> ListContent {
        let ids = cart.values.filter { $0.memberRef == me && items[$0.itemRef] != nil }.map(\.itemRef)
        return content(ids, filter, me, names, notices: true)
    }

    /// Every catalog item by category, then by name. One-time items are left out.
    public func catalogSections(search: String = "", me: String = Member.localID, names: NameIndex? = nil) -> [RowSection] {
        let ids = items.filter { !$0.value.oneTime }.map(\.key)
        return sections(ids, Filter(search: search), me, names, notices: false, urgentFirst: false)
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

    public func storeSummary(_ item: Item) -> String {
        guard !item.storeRefs.isEmpty else { return "Any store" }
        let known = item.storeRefs.compactMap { stores[$0] }.sorted { $0.order < $1.order }.map(\.name)
        let missing = known.count < item.storeRefs.count ? ["Unknown store"] : []
        return (known + missing).joined(separator: ", ")
    }

    private func content(_ ids: [String], _ filter: Filter, _ me: String, _ names: NameIndex?, notices: Bool) -> ListContent {
        let sections = sections(ids, filter, me, names, notices: notices, urgentFirst: true)
        let empty: ListContent.Empty? = ids.isEmpty ? .nothingHere : sections.isEmpty ? .nothingMatches : nil
        return ListContent(sections: sections, empty: empty, total: ids.count)
    }

    private func sections(
        _ ids: [String], _ filter: Filter, _ me: String, _ names: NameIndex?, notices: Bool, urgentFirst: Bool
    ) -> [RowSection] {
        let query = Names.searchKey(filter.search)
        var others: [String: [String]] = [:]
        for entry in cart.values where entry.memberRef != me && !isStale(entry) {
            others[entry.itemRef, default: []].append(members[entry.memberRef]?.name ?? "Someone")
        }
        var groups: [String: [(key: String, row: Row)]] = [:]
        for id in ids {
            guard let item = items[id], item.isEligible(at: filter.store) else { continue }
            let key = names?.key(id) ?? Names.searchKey(item.name)
            guard query.isEmpty || key.contains(query) else { continue }
            if filter.urgentOnly, item.listing?.urgent != true { continue }
            let category = item.categoryRef.flatMap { categories[$0] == nil ? nil : $0 } ?? RowSection.uncategorizedID
            if let wanted = filter.category, wanted != category { continue }
            var purchasedBy: String?
            if notices, let entry = cart[CartEntry.id(item: id, member: me)], isStale(entry) {
                purchasedBy = item.purchasedBy.flatMap { members[$0]?.name } ?? "someone"
            }
            let row = Row(
                id: id, name: item.name, quantity: item.listing?.quantity,
                listingNote: item.listing?.note ?? "", itemNote: item.note,
                person: item.listing?.personRef.flatMap { people[$0]?.name },
                urgent: item.listing?.urgent ?? false,
                storeSummary: storeSummary(item),
                padlock: filter.store.map { item.storeRefs == [$0] } ?? false,
                onList: item.listing != nil, oneTime: item.oneTime,
                cartedBy: (others[id] ?? []).sorted(), alreadyPurchasedBy: purchasedBy
            )
            groups[category, default: []].append((key, row))
        }
        let order = settingsRows(.category).map { ($0.id, $0.name) }
            + [(RowSection.uncategorizedID, RowSection.uncategorizedTitle)]
        return order.compactMap { id, title in
            guard let rows = groups[id] else { return nil }
            let sorted = rows.sorted {
                (urgentFirst && $0.row.urgent ? 0 : 1, $0.key, $0.row.id) < (urgentFirst && $1.row.urgent ? 0 : 1, $1.key, $1.row.id)
            }
            return RowSection(id: id, title: title, rows: sorted.map(\.row))
        }
    }
}
