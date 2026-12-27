import Foundation

/// Every change a shopper can make. Run one with `Home.applying(_:by:at:newID:)`.
public enum Command: Equatable, Sendable {
    /// The add field's Return: lists the catalog item with this name, creating it first when
    /// there is none. `category` and `stores` apply only to a new item. A one-time item is
    /// always new.
    case add(name: String, category: String? = nil, stores: [String] = [], oneTime: Bool = false)
    case list(item: String)
    /// Takes an item off the list and out of every cart. A one-time item is discarded.
    case unlist(item: String)
    case editListing(item: String, ListingEdit)
    /// The listed item's editor: the item's own values and its listing's, as one undo step.
    case editListed(item: String, ItemEdit, ListingEdit)
    /// Creates a catalog item without listing it.
    case createItem(ItemEdit)
    case editItem(item: String, ItemEdit)
    case deleteItem(item: String)
    /// Turns a one-time item into a catalog item.
    case promote(item: String)
    case cart(item: String)
    /// Takes an item out of my cart. Also the notice's Remove.
    case uncart(item: String)
    case buyAnyway(item: String)
    case checkout
    case addEntry(SettingsKind, name: String)
    case renameEntry(SettingsKind, id: String, name: String)
    /// `ids` is every entry of the kind, in the new order.
    case reorder(SettingsKind, ids: [String])
    case deleteEntry(SettingsKind, id: String)
    /// Applies my replaced value again.
    case restore(Overwrite)
    /// Adds a member who is invited and has not joined, under the name typed for them.
    case addMember(name: String, participantID: String)
    /// Takes a member, joined or only invited, out of the Home with their cart.
    case removeMember(member: String)
}

/// What a catalog item remembers.
public struct ItemEdit: Equatable, Sendable {
    public var name: String
    public var category: String?
    public var stores: [String]
    public var note: String

    public init(name: String, category: String? = nil, stores: [String] = [], note: String = "") {
        self.name = name
        self.category = category
        self.stores = stores
        self.note = note
    }

    public init(_ item: Item) {
        self.init(name: item.name, category: item.categoryRef, stores: item.storeRefs, note: item.note)
    }
}

/// What belongs to one listing.
public struct ListingEdit: Equatable, Sendable {
    public var quantity: Int?
    public var note: String
    public var person: String?

    public init(quantity: Int? = nil, note: String = "", person: String? = nil) {
        self.quantity = quantity
        self.note = note
        self.person = person
    }

    public init(_ listing: Listing) {
        self.init(quantity: listing.quantity, note: listing.note, person: listing.personRef)
    }
}

/// The result of a command that was carried out.
public struct Outcome: Equatable, Sendable {
    public let home: Home
    /// What undo needs. `nil` when the command changed nothing, such as adding an item
    /// that is already listed.
    public let undo: UndoEntry?
    /// The record the command acted on or created.
    public let subject: String?
}

extension Home {
    /// Carries out a command for `member` and returns the new Home with its undo entry,
    /// or throws the reason it was refused.
    public func applying(
        _ command: Command,
        by member: String = Member.localID,
        at now: Date = Date(),
        newID: () -> String = { UUID().uuidString.lowercased() }
    ) throws(Refusal) -> Outcome {
        var home = self
        let (title, subject) = try home.perform(command, member, now, newID)
        let changes = changes(to: home)
        let undo = changes.isEmpty ? nil : UndoEntry(id: UUID(), title: title, changes: changes)
        return Outcome(home: home, undo: undo, subject: subject)
    }

    private mutating func perform(
        _ command: Command, _ member: String, _ now: Date, _ newID: () -> String
    ) throws(Refusal) -> (title: String, subject: String?) {
        switch command {
        case let .add(name, category, stores, oneTime):
            let id = if !oneTime, let existing = catalogID(named: name) {
                existing
            } else {
                try create(ItemEdit(name: name, category: category, stores: stores), oneTime: oneTime, newID)
            }
            try list(id, now, newID)
            return ("Add \(items[id]?.name ?? "")", id)

        case let .list(id):
            try list(id, now, newID)
            return ("Add \(items[id]?.name ?? "")", id)

        case let .unlist(id):
            let item = try item(id)
            guard item.listing != nil else { return ("", id) }
            if item.oneTime {
                remove(id)
            } else {
                items[id]?.listing = nil
                emptyCarts(of: id)
            }
            return ("Remove \(item.name)", id)

        case let .editListing(id, edit):
            try editListing(id, edit)
            return ("Edit \(items[id]?.name ?? "")", id)

        case let .editListed(id, item, listing):
            try editItem(id, item)
            try editListing(id, listing)
            return ("Edit \(items[id]?.name ?? "")", id)

        case let .createItem(edit):
            let id = try create(edit, oneTime: false, newID)
            return ("Create \(items[id]?.name ?? "")", id)

        case let .editItem(id, edit):
            try editItem(id, edit)
            return ("Edit \(items[id]?.name ?? "")", id)

        case let .deleteItem(id):
            let item = try item(id)
            remove(id)
            return ("Delete \(item.name)", id)

        case let .promote(id):
            var item = try item(id)
            guard item.oneTime else { return ("", id) }
            if let other = catalogID(named: item.name) { throw .nameTaken(existing: items[other]?.name ?? item.name) }
            item.oneTime = false
            items[id] = item
            return ("Keep \(item.name) in the catalog", id)

        case let .cart(id):
            let item = try item(id)
            guard let listing = item.listing else { throw .notListed }
            cart[CartEntry.id(item: id, member: member)] = CartEntry(
                itemRef: id, memberRef: member, listingID: listing.id, cartedAt: now
            )
            return ("Cart \(item.name)", id)

        case let .uncart(id):
            cart[CartEntry.id(item: id, member: member)] = nil
            return ("Take \(items[id]?.name ?? "") out of the cart", id)

        case let .buyAnyway(id):
            cart[CartEntry.id(item: id, member: member)]?.listingID = items[id]?.listing?.id
            return ("Buy \(items[id]?.name ?? "") anyway", id)

        case .checkout:
            let count = checkoutCount(me: member)
            for (key, entry) in cart where entry.memberRef == member {
                if checkoutTakes(entry) {
                    items[entry.itemRef]?.listing = nil
                    items[entry.itemRef]?.purchasedAt = now
                    items[entry.itemRef]?.purchasedBy = member
                }
                cart[key] = nil
            }
            return ("Check out (\(count))", nil)

        case let .addEntry(kind, name):
            let name = try uniqueName(name, kind, except: nil)
            var id = Names.recordName(kind.rawValue, name)
            if self[keyPath: kind.table][id] != nil { id += "-\(newID())" }
            let order = (self[keyPath: kind.table].values.map(\.order).max() ?? -1) + 1
            self[keyPath: kind.table][id] = SettingsEntry(name: name, order: order)
            return ("Add \(name)", id)

        case let .renameEntry(kind, id, name):
            guard self[keyPath: kind.table][id] != nil else { throw .notFound }
            let name = try uniqueName(name, kind, except: id)
            self[keyPath: kind.table][id]?.name = name
            return ("Rename \(name)", id)

        case let .reorder(kind, ids):
            let table = self[keyPath: kind.table]
            guard ids.count == table.count, Set(ids) == Set(table.keys) else { throw .notFound }
            for (order, id) in ids.enumerated() { self[keyPath: kind.table][id]?.order = order }
            return ("Reorder", nil)

        case let .deleteEntry(kind, id):
            guard let entry = self[keyPath: kind.table][id] else { throw .notFound }
            if kind == .person {
                for (key, item) in items where item.listing?.personRef == id { items[key]?.listing?.personRef = nil }
            } else {
                let count = items.values.count { Self.references($0, kind).contains(id) }
                guard count == 0 else { throw .inUse(name: entry.name, itemCount: count) }
            }
            self[keyPath: kind.table][id] = nil
            return ("Delete \(entry.name)", id)

        case let .restore(overwrite):
            update(overwrite.kind, overwrite.recordID) { current in
                // My value belonged to one listing. It is never written onto a later one.
                guard overwrite.listingID == nil || current?.listingID == overwrite.listingID.map(JSONValue.string) else {
                    return current
                }
                return current?.setting(overwrite.mine, at: overwrite.path[...])
            }
            return ("Restore", overwrite.recordID)

        case let .addMember(name, participantID):
            let name = Names.display(name)
            guard !name.isEmpty else { throw .emptyName }
            if let other = members.values.first(where: { Names.key($0.name) == Names.key(name) }) {
                throw .nameTaken(existing: other.name)
            }
            let id = "member-\(newID().prefix(8))"
            members[id] = Member(name: name, participantID: participantID)
            return ("Invite \(name)", id)

        case let .removeMember(id):
            guard let member = members[id] else { throw .notFound }
            members[id] = nil
            cart = cart.filter { $0.value.memberRef != id }
            return ("Remove \(member.name)", id)
        }
    }

    // MARK: - Pieces

    private func item(_ id: String) throws(Refusal) -> Item {
        guard let item = items[id] else { throw .notFound }
        return item
    }

    /// The catalog item with this name, ignoring case and surrounding spaces.
    public func catalogID(named name: String) -> String? {
        let key = Names.key(name)
        return items.first { !$0.value.oneTime && Names.key($0.value.name) == key }?.key
    }

    /// The one place an item gets onto the list: every listing detail starts blank.
    private mutating func list(_ id: String, _ now: Date, _ newID: () -> String) throws(Refusal) {
        guard let item = items[id] else { throw .notFound }
        guard item.listing == nil else { return }
        items[id]?.listing = Listing(id: newID(), quantity: nil, note: "", personRef: nil, addedAt: now)
    }

    private mutating func editItem(_ id: String, _ edit: ItemEdit) throws(Refusal) {
        var item = try item(id)
        let edit = try validated(edit, for: id, oneTime: item.oneTime)
        item.name = edit.name
        item.categoryRef = edit.category
        item.storeRefs = edit.stores
        item.note = edit.note
        items[id] = item
    }

    private mutating func editListing(_ id: String, _ edit: ListingEdit) throws(Refusal) {
        guard var listing = try item(id).listing else { throw .notListed }
        if let quantity = edit.quantity, !Listing.quantityRange.contains(quantity) { throw .invalidQuantity }
        if let person = edit.person, people[person] == nil { throw .notFound }
        listing.quantity = edit.quantity
        listing.note = Names.display(edit.note)
        listing.personRef = edit.person
        items[id]?.listing = listing
    }

    private mutating func create(_ edit: ItemEdit, oneTime: Bool, _ newID: () -> String) throws(Refusal) -> String {
        let edit = try validated(edit, for: nil, oneTime: oneTime)
        var id = oneTime ? "once-\(newID())" : Names.recordName("item", edit.name)
        if items[id] != nil { id += "-\(newID())" }
        items[id] = Item(
            name: edit.name, categoryRef: edit.category, storeRefs: edit.stores, note: edit.note,
            oneTime: oneTime, listing: nil, purchasedAt: nil, purchasedBy: nil
        )
        return id
    }

    private func validated(_ edit: ItemEdit, for id: String?, oneTime: Bool) throws(Refusal) -> ItemEdit {
        var edit = edit
        edit.name = Names.display(edit.name)
        edit.note = Names.display(edit.note)
        guard !edit.name.isEmpty else { throw .emptyName }
        if !oneTime, let other = catalogID(named: edit.name), other != id {
            throw .nameTaken(existing: items[other]?.name ?? edit.name)
        }
        if let category = edit.category, categories[category] == nil { throw .notFound }
        // A store that is already missing stays on the item: a restriction is never dropped.
        let kept = Set(id.flatMap { items[$0]?.storeRefs } ?? [])
        guard edit.stores.allSatisfy({ stores[$0] != nil || kept.contains($0) }) else { throw .notFound }
        var seen = Set<String>()
        edit.stores = edit.stores.filter { seen.insert($0).inserted }
        return edit
    }

    private mutating func remove(_ id: String) {
        items[id] = nil
        emptyCarts(of: id)
    }

    /// Takes an item out of every member's cart, whatever listing each entry holds.
    private mutating func emptyCarts(of id: String) {
        cart = cart.filter { $0.value.itemRef != id }
    }

    private func uniqueName(_ name: String, _ kind: SettingsKind, except id: String?) throws(Refusal) -> String {
        let name = Names.display(name)
        let key = Names.key(name)
        guard !key.isEmpty else { throw .emptyName }
        if kind == .category, key == Names.key(RowSection.uncategorizedTitle) {
            throw .nameTaken(existing: RowSection.uncategorizedTitle)
        }
        if let other = self[keyPath: kind.table].first(where: { $0.key != id && Names.key($0.value.name) == key }) {
            throw .nameTaken(existing: other.value.name)
        }
        return name
    }

    static func references(_ item: Item, _ kind: SettingsKind) -> [String] {
        switch kind {
        case .store: item.storeRefs
        case .category: item.categoryRef.map { [$0] } ?? []
        case .person: (item.listing?.personRef).map { [$0] } ?? []
        }
    }

    /// My cart entry is stale when the listing I carted is gone: someone checked the item
    /// out, whether or not it has been listed again since.
    public func isStale(_ entry: CartEntry) -> Bool {
        guard let listingID = entry.listingID else { return false }
        return items[entry.itemRef]?.listing?.id != listingID
    }

    /// Whether the item is in `member`'s cart as an ordinary entry, not one showing the
    /// Already purchased notice.
    public func isInCart(_ item: String, of member: String = Member.localID) -> Bool {
        cart[CartEntry.id(item: item, member: member)].map { !isStale($0) } ?? false
    }

    /// The number for `Check out (n)`: the items `me`'s checkout will take off the list.
    /// Entries showing the Already purchased notice and entries whose item is off the list
    /// leave the cart at checkout and are not counted.
    public func checkoutCount(me: String = Member.localID) -> Int {
        cart.values.count { $0.memberRef == me && checkoutTakes($0) }
    }

    private func checkoutTakes(_ entry: CartEntry) -> Bool {
        !isStale(entry) && items[entry.itemRef]?.listing != nil
    }

    /// Drops one-time items bought 7 or more days ago. Run at launch and on return to the
    /// foreground; not undoable.
    public func discardingExpiredOneTimeItems(at now: Date = Date()) -> Home {
        var home = self
        let cutoff = now.addingTimeInterval(-7 * 86_400)
        for (id, item) in items where item.oneTime && item.listing == nil {
            if let purchasedAt = item.purchasedAt, purchasedAt <= cutoff { home.remove(id) }
        }
        return home
    }
}
