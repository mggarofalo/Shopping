import Foundation

/// Where this device's Home lives in iCloud and what the device has not sent there yet.
/// It is saved in the same file as the Home, so the two always belong to the same moment.
public struct SyncState: Codable, Equatable, Sendable {
    public enum Role: String, Codable, Sendable {
        case owner, member
    }

    /// The owner name CloudKit gives a zone in the current account's own database, and the
    /// user name it reports for the current account's own changes.
    public static let currentUser = "__defaultOwner__"

    public let role: Role
    /// The owner name of the Home's zone: `currentUser` for the owner, the owner's user
    /// record name for a member.
    public let zoneOwner: String
    /// The iCloud account this Home was joined under.
    public let userID: String
    /// The share participant this account joined as, until a member is claimed with it.
    public let participantID: String?
    /// My member's record name. `nil` until this account's member is known.
    public internal(set) var me: String?
    /// Records that differ from the server's copy, by record name.
    public internal(set) var unsent: [String: Unsent] = [:]
    /// The server's bookkeeping for each record it holds, by record name.
    public internal(set) var tags: [String: Data] = [:]
    /// The sync engine's saved state.
    public var engine: Data?
    /// `true` from coming to a Home that was already in iCloud until the first fetch has
    /// brought all of it. Nothing is sent meanwhile, so what the server holds then is the
    /// Home's own and what is unsent is what this device brings.
    public internal(set) var joining: Bool?

    public init(role: Role, zoneOwner: String, userID: String, participantID: String? = nil) {
        self.role = role
        self.zoneOwner = zoneOwner
        self.userID = userID
        self.participantID = participantID
    }

    /// Records that these changes leave different from the server's copy. A record changed
    /// back to what the server holds is no longer unsent. The stand-in member of a Home
    /// that was on this device only, and its cart, never leave the device.
    public mutating func note(_ changes: [RecordChange]) {
        for change in changes {
            let memberRef = (change.after ?? change.before)?.value(at: ["memberRef"])
            if change.id == Member.localID || (change.kind == .cart && memberRef == .string(Member.localID)) { continue }
            let entry = unsent[change.id] ?? Unsent(kind: change.kind, base: change.before)
            unsent[change.id] = entry.base == change.after ? nil : entry
        }
    }
}

extension SyncState {
    /// The unsent records that may be sent now.
    public var sendable: [String: Unsent] { joining == true ? [:] : unsent }
}

/// A record this device changed and has not sent.
public struct Unsent: Codable, Equatable, Sendable {
    public let kind: RecordKind
    /// The server's copy when this device's copy first differed from it. `nil` when the
    /// server had none: the record is new.
    public let base: JSONValue?
}

/// A record as the server has it: fetched, acknowledged after a save, or returned with a
/// save the server refused because its copy was newer. Making one reads the record, which
/// is the slow part, so it is made off the main actor.
public struct ServerRecord: Sendable {
    public let kind: RecordKind
    public let id: String
    /// The record as this build writes it, so a server copy and a local copy with the same
    /// content compare equal. `nil` when the server no longer has the record.
    public let fields: JSONValue?
    public let tag: Data?
    /// The user record name of whoever changed it last, when known.
    public let modifiedBy: String?
    /// The record is what this device itself just sent, as the server took it. It says
    /// what the server holds and is never put in place of a newer change of mine.
    public let acknowledged: Bool
    let value: Value?
    /// The server has a record that this build cannot read as one of its kind.
    let unreadable: Bool

    public init(
        kind: RecordKind, id: String, fields: JSONValue?, tag: Data? = nil, modifiedBy: String? = nil,
        acknowledged: Bool = false
    ) {
        self.kind = kind
        self.id = id
        self.tag = tag
        self.modifiedBy = modifiedBy
        self.acknowledged = acknowledged
        value = fields.flatMap { Value(kind, $0) }
        self.fields = value?.fields
        unreadable = fields != nil && value == nil
    }

    enum Value: Sendable {
        case home(String), member(Member), entry(SettingsEntry), item(Item), cart(CartEntry)

        init?(_ kind: RecordKind, _ fields: JSONValue) {
            switch kind {
            case .home:
                guard case .string(let name)? = fields.value(at: ["name"]) else { return nil }
                self = .home(name)
            case .member:
                guard let member = fields.decoded(as: Member.self) else { return nil }
                self = .member(member)
            case .store, .category, .person:
                guard let entry = fields.decoded(as: SettingsEntry.self) else { return nil }
                self = .entry(entry)
            case .item:
                guard let item = fields.decoded(as: Item.self) else { return nil }
                self = .item(item)
            case .cart:
                guard let entry = fields.decoded(as: CartEntry.self) else { return nil }
                self = .cart(entry)
            }
        }

        var fields: JSONValue? {
            switch self {
            case .home(let name): .object(["name": .string(name)])
            case .member(let member): JSONValue(record: member)
            case .entry(let entry): JSONValue(record: entry)
            case .item(let item): JSONValue(record: item)
            case .cart(let entry): JSONValue(record: entry)
            }
        }
    }
}

/// Something the top of the list says until I dismiss it: a value of mine that another
/// member's change replaced, which I can also restore, or the categories my joining added
/// to the Home.
public struct Notice: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    /// My replaced value. `nil` for a notice of added categories.
    public let overwrite: Overwrite?
    /// The member whose change it was. `nil` when that could not be told.
    public let by: String?
    /// The names of the categories this phone brought to the Home, in their order.
    public let addedCategories: [String]?

    public init(id: UUID = UUID(), overwrite: Overwrite, by: String?) {
        self.id = id
        self.overwrite = overwrite
        self.by = by
        addedCategories = nil
    }

    public init(id: UUID = UUID(), addedCategories: [String]) {
        self.id = id
        overwrite = nil
        by = nil
        self.addedCategories = addedCategories
    }
}

/// The Home after server records were merged into it.
public struct SyncMerge: Sendable {
    public let home: Home
    public let sync: SyncState
    /// Values of mine that these records replaced.
    public let notices: [Notice]
}

extension Home {
    /// Merges the server's copies into the Home. The rule for one record is `JSONValue.merged`;
    /// a record with nothing unsent simply becomes the server's copy. `undo` is this device's
    /// recent changes, read to notice a value of mine that someone else replaced.
    public func merging(_ records: [ServerRecord], sync: SyncState, undo: [UndoEntry]) -> SyncMerge {
        var home = self
        var state = sync
        var others: [String: String?] = [:]
        for incoming in records where !incoming.unreadable {
            // A record this build cannot read is left alone, not treated as deleted.
            let (kind, id, server) = (incoming.kind, incoming.id, incoming.fields)
            if incoming.acknowledged {
                // What I sent is what the server has. Anything I changed while it was on
                // its way, even back to what it was before, is still to send.
                let mine = home.record(kind, id)
                if mine?.adopting(server ?? .null) == server {
                    home.set(kind, id, incoming.value)
                    state.unsent[id] = nil
                } else {
                    state.unsent[id] = Unsent(kind: kind, base: server)
                }
            } else if let unsent = state.unsent[id] {
                let mine = home.record(kind, id)
                if mine != server {
                    let merged = JSONValue.merged(kind, base: unsent.base, mine: mine, server: server)
                    if let relisted = merged.relisted { home.repointCart(of: id, relisted, &state) }
                    home.update(kind, id) { _ in merged.record }
                }
                state.unsent[id] = home.record(kind, id) == server ? nil : Unsent(kind: kind, base: server)
            } else {
                home.set(kind, id, incoming.value)
            }
            state.tags[id] = server == nil ? nil : incoming.tag ?? state.tags[id]
            if !incoming.acknowledged, incoming.modifiedBy != state.userID, incoming.modifiedBy != SyncState.currentUser {
                others[id] = incoming.modifiedBy
            }
        }
        let notices = overwrites(of: undo, by: home).compactMap { overwrite -> Notice? in
            guard let by = others[overwrite.recordID] else { return nil }
            let member = by.flatMap { user in home.members.first { $0.value.userID == user }?.key }
            return Notice(id: UUID(), overwrite: overwrite, by: member)
        }
        return SyncMerge(home: home, sync: state, notices: notices)
    }

    /// Both phones listed the item and the server's listing stayed: my cart entry, made
    /// for my listing, now holds the server's, so it does not read as already purchased.
    private mutating func repointCart(of item: String, _ relisted: (from: String, to: String), _ state: inout SyncState) {
        let key = CartEntry.id(item: item, member: state.me ?? Member.localID)
        guard cart[key]?.listingID == relisted.from else { return }
        let before = record(.cart, key)
        cart[key]?.listingID = relisted.to
        state.note([RecordChange(kind: .cart, id: key, before: before, after: record(.cart, key))])
    }

    /// Puts the server's record in place of mine, or removes mine.
    private mutating func set(_ kind: RecordKind, _ id: String, _ value: ServerRecord.Value?) {
        switch (kind, value) {
        case (.home, .home(let name)?): self.name = name
        case (.home, _): break
        case (.member, .member(let member)?): members[id] = member
        case (.member, _): members[id] = nil
        case (.store, .entry(let entry)?), (.category, .entry(let entry)?), (.person, .entry(let entry)?):
            if let table = SettingsKind(rawValue: kind.rawValue)?.table { self[keyPath: table][id] = entry }
        case (.store, _), (.category, _), (.person, _):
            if let table = SettingsKind(rawValue: kind.rawValue)?.table { self[keyPath: table][id] = nil }
        case (.item, .item(let item)?): items[id] = item
        case (.item, _): items[id] = nil
        case (.cart, .cart(let entry)?): cart[id] = entry
        case (.cart, _): cart[id] = nil
        }
    }
}

extension JSONValue {
    /// The merge rule for one record that has unsent changes: start from the server's copy
    /// and put on top the fields I changed since `base`, the server copy my changes were
    /// made against. So different fields both survive, and on the same field mine, which
    /// arrives later, wins. A listing moves as one:
    ///
    /// - a detail of a listing goes only onto that same listing, so an edit never puts a
    ///   purchased item back on the list and never lands on a newer listing;
    /// - my removal or checkout, with its purchase stamp, applies only while the server
    ///   still has the listing I removed;
    /// - my new listing applies unless the server has another new one. Then the server's
    ///   stays, and `relisted` says which listing replaced mine.
    ///
    /// A deletion, mine or the server's, stands, unless the record is a catalog item that
    /// the other side renamed, recategorised or listed since: that item is kept, or made again.
    /// When both phones made the record, an item keeps the server's category, and its other
    /// values wherever mine are the defaults, and can be bought at the stores of both; a
    /// cart entry is mine, and anything else is the server's. A phone that joins a Home
    /// made all its records, so this is the owner's rule for a joiner's items: "when
    /// merging items use the target category and ignore the source category".
    static func merged(
        _ kind: RecordKind, base: JSONValue?, mine: JSONValue?, server: JSONValue?
    ) -> (record: JSONValue?, relisted: (from: String, to: String)?) {
        /// Whether `copy` is a catalog item that was listed, or changed outside its listing, since `base`.
        func survivesDeletion(_ copy: JSONValue, since base: JSONValue) -> (listed: Bool, kept: Bool) {
            guard kind == .item, copy.value(at: ["oneTime"]) != .bool(true) else { return (false, false) }
            let listed = copy.listingID != nil && copy.listingID != base.listingID
            let edited = fieldChanges(from: base, to: copy).contains {
                !["listing", "purchasedAt", "purchasedBy"].contains($0.path.first ?? "")
            }
            return (listed, listed || edited)
        }
        guard let mine else {
            guard let base, let server, survivesDeletion(server, since: base).kept else { return (nil, nil) }
            return (server, nil)
        }
        guard let server else {
            guard let base else { return (mine, nil) }
            let survives = survivesDeletion(mine, since: base)
            guard survives.kept else { return (nil, nil) }
            return (survives.listed ? mine : mine.setting(nil, at: ["listing"]), nil)
        }
        let madeByBoth = base == nil
        var base = base
        if base == nil {
            switch kind {
            case .item:
                base = .object([
                    "name": mine.value(at: ["name"]) ?? .null, "oneTime": mine.value(at: ["oneTime"]) ?? .bool(false),
                    "storeRefs": .array([]), "note": .string(""),
                ])
            case .cart: return (mine.adopting(server), nil)
            default: return (server, nil)
            }
        }
        guard let base else { return (server, nil) }

        var record = server
        var relisted: (from: String, to: String)?
        let (mineID, serverID) = (mine.listingID, server.listingID)
        let moved = base.listingID != mineID
        var applies = true
        if moved {
            applies = serverID == nil || serverID == base.listingID || serverID == mineID
            if applies {
                record = record.setting(mine.value(at: ["listing"]), at: ["listing"])
            } else if case .string(let from)? = mineID, case .string(let to)? = serverID {
                relisted = (from, to)
            }
        }
        for change in fieldChanges(from: base, to: mine) {
            switch change.path.first {
            case "listing": if moved || serverID != mineID { continue }
            case "purchasedAt", "purchasedBy": if !applies { continue }
            case "categoryRef": if madeByBoth { continue }
            default: break
            }
            record = record.setting(change.after, at: change.path[...])
        }
        if madeByBoth, case .array(let theirs)? = server.value(at: ["storeRefs"]), case .array(let ours)? = mine.value(at: ["storeRefs"]) {
            record = record.setting(.array(theirs + ours.filter { !theirs.contains($0) }), at: ["storeRefs"])
        }
        return (record.adopting(server), relisted)
    }

    /// This value, taking the server's wherever the two differ only by what CloudKit rounds
    /// away from a date. Without this a date would never compare as sent.
    func adopting(_ server: JSONValue) -> JSONValue {
        switch (self, server) {
        case (.number(let mine), .number(let theirs)) where abs(mine - theirs) < 0.002:
            server
        case (.object(let mine), .object(let theirs)):
            .object(Dictionary(uniqueKeysWithValues: mine.map { key, value in
                (key, theirs[key].map(value.adopting) ?? value)
            }))
        default:
            self
        }
    }
}
