import Foundation

/// Everything the household shares: the one value the app reads, changes and saves.
/// Records are keyed by record name. Only commands change a Home.
public struct Home: Codable, Equatable, Sendable {
    public internal(set) var name: String
    public internal(set) var members: [String: Member]
    public internal(set) var stores: [String: SettingsEntry]
    public internal(set) var categories: [String: SettingsEntry]
    public internal(set) var people: [String: SettingsEntry]
    public internal(set) var items: [String: Item]
    public internal(set) var cart: [String: CartEntry]

    /// An empty Home with this device's shopper as its only member.
    public init(name: String, localMemberName: String = "Me") {
        self.name = name
        members = [Member.localID: Member(name: localMemberName)]
        stores = [:]
        categories = [:]
        people = [:]
        items = [:]
        cart = [:]
    }

    /// The Home under the name given when it is created in iCloud, with the name its
    /// creator goes by. Only the stand-in member of a device-only Home is renamed.
    public func named(_ name: String, creator: String) throws(Refusal) -> Home {
        guard !Names.display(name).isEmpty, !Names.display(creator).isEmpty else { throw .emptyName }
        var home = self
        home.name = Names.display(name)
        home.members[Member.localID]?.name = Names.display(creator)
        return home
    }

    /// Adds or renames a member. Used only by fixtures and tests.
    public func addingMember(id: String, name: String) -> Home {
        var home = self
        home.members[id] = Member(name: name)
        return home
    }
}

/// A shopper in the Home. A cart belongs to a member.
public struct Member: Codable, Equatable, Sendable {
    /// The record name of this device's shopper while the Home is on this device only.
    public static let localID = "member-local"
    /// The name typed for this member by whoever invited them.
    public internal(set) var name: String
    /// The share participant made for the invitation: how the joiner is matched to this
    /// member, and how the participant is found again to cancel or remove.
    public internal(set) var participantID: String?
    /// The member's iCloud user record name, written when they join. Absent while invited.
    public internal(set) var userID: String?

    init(name: String, participantID: String? = nil, userID: String? = nil) {
        self.name = name
        self.participantID = participantID
        self.userID = userID
    }
}

/// A store, a category or a person: a name and its place in Settings order.
public struct SettingsEntry: Codable, Equatable, Sendable {
    public internal(set) var name: String
    public internal(set) var order: Int
}

public enum SettingsKind: String, Codable, Sendable, CaseIterable {
    case store, category, person

    var table: WritableKeyPath<Home, [String: SettingsEntry]> {
        switch self {
        case .store: \.stores
        case .category: \.categories
        case .person: \.people
        }
    }
}

/// A catalog item or a one-time item. It is on the list exactly when it has a listing.
public struct Item: Codable, Equatable, Sendable {
    public internal(set) var name: String
    /// `nil` is Uncategorized.
    public internal(set) var categoryRef: String?
    /// The stores the household buys this at. Empty is Any store.
    public internal(set) var storeRefs: [String]
    public internal(set) var note: String
    public internal(set) var oneTime: Bool
    public internal(set) var listing: Listing?
    public internal(set) var purchasedAt: Date?
    public internal(set) var purchasedBy: String?

    public func isEligible(at store: String?) -> Bool {
        guard let store, !storeRefs.isEmpty else { return true }
        return storeRefs.contains(store)
    }
}

/// The details of one stay on the list. A new listing starts blank every time.
public struct Listing: Codable, Equatable, Sendable {
    public internal(set) var id: String
    public internal(set) var quantity: Int?
    public internal(set) var note: String
    public internal(set) var personRef: String?
    public internal(set) var addedAt: Date

    public static let quantityRange = 1...99

    /// Reads a quantity field: blank is no quantity, otherwise a whole number from 1 to 99.
    public static func quantity(fromText text: String) throws(Refusal) -> Int? {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        guard let value = Int(text), quantityRange.contains(value) else { throw .invalidQuantity }
        return value
    }
}

/// One member holding one item in their cart.
public struct CartEntry: Codable, Equatable, Sendable {
    public internal(set) var itemRef: String
    public internal(set) var memberRef: String
    /// The listing that was carted, or the listing that was current when the shopper chose
    /// Buy anyway. `nil` after Buy anyway on an item that was off the list: the entry then
    /// takes whatever listing exists at checkout and never shows the Already purchased notice.
    public internal(set) var listingID: String?
    public internal(set) var cartedAt: Date

    /// CloudKit allows a record name 255 characters. A very long item name passes that, so
    /// its entry is named by a hash of the item instead.
    static func id(item: String, member: String) -> String {
        let name = "cart-\(item)-\(member)"
        return name.count <= 255 ? name : "cart-\(member)-\(Names.hash(item))"
    }
}

// MARK: - Reading saved records
//
// The rule for every record: a field added after the first build is optional or is read
// with a default, so a file saved by an older build still opens. Only what makes a record
// that record (a name, an id, a reference) is required.

extension KeyedDecodingContainer {
    fileprivate func value<T: Decodable>(_ key: Key, default fallback: T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? fallback
    }
}

extension Home {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.value(.name, default: "Home")
        members = try container.value(.members, default: [:])
        stores = try container.value(.stores, default: [:])
        categories = try container.value(.categories, default: [:])
        people = try container.value(.people, default: [:])
        items = try container.value(.items, default: [:])
        cart = try container.value(.cart, default: [:])
    }
}

extension Item {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        categoryRef = try container.decodeIfPresent(String.self, forKey: .categoryRef)
        storeRefs = try container.value(.storeRefs, default: [])
        note = try container.value(.note, default: "")
        oneTime = try container.value(.oneTime, default: false)
        listing = try container.decodeIfPresent(Listing.self, forKey: .listing)
        purchasedAt = try container.decodeIfPresent(Date.self, forKey: .purchasedAt)
        purchasedBy = try container.decodeIfPresent(String.self, forKey: .purchasedBy)
    }
}

extension Listing {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        quantity = try container.decodeIfPresent(Int.self, forKey: .quantity)
        note = try container.value(.note, default: "")
        personRef = try container.decodeIfPresent(String.self, forKey: .personRef)
        addedAt = try container.decode(Date.self, forKey: .addedAt)
    }
}

public enum RecordKind: String, Codable, Sendable {
    case member, store, category, person, item, cart
    /// The one record that holds the Home's name.
    case home
}

extension Home {
    /// The record name of the one `home` record.
    public static let recordID = "home"

    /// One record in its JSON form, or `nil` when the Home has no such record.
    public func record(_ kind: RecordKind, _ id: String) -> JSONValue? {
        switch kind {
        case .home: id == Self.recordID ? .object(["name": .string(name)]) : nil
        case .member: members[id].flatMap { JSONValue(record: $0) }
        case .store: stores[id].flatMap { JSONValue(record: $0) }
        case .category: categories[id].flatMap { JSONValue(record: $0) }
        case .person: people[id].flatMap { JSONValue(record: $0) }
        case .item: items[id].flatMap { JSONValue(record: $0) }
        case .cart: cart[id].flatMap { JSONValue(record: $0) }
        }
    }

    /// Rewrites one record through its JSON form. Returning `nil` deletes it; a result that
    /// is not a valid record is ignored.
    mutating func update(_ kind: RecordKind, _ id: String, _ transform: (JSONValue?) -> JSONValue?) {
        switch kind {
        case .home:
            if id == Self.recordID, case .string(let name)? = transform(record(.home, id))?.value(at: ["name"]) {
                self.name = name
            }
        case .member: Self.update(&members, id, transform)
        case .store: Self.update(&stores, id, transform)
        case .category: Self.update(&categories, id, transform)
        case .person: Self.update(&people, id, transform)
        case .item: Self.update(&items, id, transform)
        case .cart: Self.update(&cart, id, transform)
        }
    }

    private static func update<T: Codable>(
        _ table: inout [String: T], _ id: String, _ transform: (JSONValue?) -> JSONValue?
    ) {
        guard let next = transform(table[id].flatMap { JSONValue(record: $0) }) else {
            table[id] = nil
            return
        }
        if let record = next.decoded(as: T.self) { table[id] = record }
    }

    /// Every record that differs between this Home and `new`, with both versions.
    public func changes(to new: Home) -> [RecordChange] {
        let home = name == new.name ? [] : [
            RecordChange(kind: .home, id: Self.recordID, before: record(.home, Self.recordID), after: new.record(.home, Self.recordID))
        ]
        return home + Self.diff(.member, members, new.members) + Self.diff(.store, stores, new.stores)
            + Self.diff(.category, categories, new.categories) + Self.diff(.person, people, new.people)
            + Self.diff(.item, items, new.items) + Self.diff(.cart, cart, new.cart)
    }

    private static func diff<T: Codable & Equatable>(
        _ kind: RecordKind, _ old: [String: T], _ new: [String: T]
    ) -> [RecordChange] {
        guard old != new else { return [] }
        return Set(old.keys).union(new.keys).filter { old[$0] != new[$0] }.sorted().map { id in
            RecordChange(
                kind: kind, id: id,
                before: old[id].flatMap { JSONValue(record: $0) },
                after: new[id].flatMap { JSONValue(record: $0) }
            )
        }
    }
}
