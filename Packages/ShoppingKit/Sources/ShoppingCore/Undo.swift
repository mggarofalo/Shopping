import Foundation

/// One record as it was before and after a change. `nil` means the record did not exist.
public struct RecordChange: Codable, Equatable, Sendable {
    public let kind: RecordKind
    public let id: String
    public let before: JSONValue?
    public let after: JSONValue?
}

/// One change the shopper made, with what it replaced.
public struct UndoEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    /// What the change was, for the Undo control: `Remove Milk`.
    public let title: String
    public let changes: [RecordChange]

    /// This change and the one made right after it as one step, when each changed the same
    /// single record and nothing changed it in between.
    func followed(by later: UndoEntry) -> UndoEntry? {
        guard changes.count == 1, later.changes.count == 1, let first = changes.first, let second = later.changes.first,
              first.kind == second.kind, first.id == second.id, first.after == second.before else { return nil }
        let change = RecordChange(kind: first.kind, id: first.id, before: first.before, after: second.after)
        return UndoEntry(id: later.id, title: later.title, changes: [change])
    }
}

/// This device's most recent changes, oldest first.
public struct UndoList: Codable, Equatable, Sendable {
    public static let limit = 20
    public private(set) var entries: [UndoEntry] = []

    public init() {}

    public mutating func push(_ entry: UndoEntry) {
        entries.append(entry)
        entries.removeFirst(max(0, entries.count - Self.limit))
    }

    /// Folds `entry` into the newest entry, so one Undo reverses both. Falls back to `push`
    /// when the two did not change the same record one after the other. Two changes that
    /// cancel out leave no entry.
    public mutating func extend(with entry: UndoEntry) {
        guard let merged = entries.last?.followed(by: entry) else { return push(entry) }
        entries.removeLast()
        if merged.changes.contains(where: { $0.before != $0.after }) { entries.append(merged) }
    }

    public mutating func pop() -> UndoEntry? {
        entries.popLast()
    }
}

/// A value I set that a later change by someone else replaced.
public struct Overwrite: Codable, Equatable, Sendable {
    public let kind: RecordKind
    public let recordID: String
    /// The field, as a path inside the record: `["listing", "quantity"]`.
    public let path: [String]
    public let mine: JSONValue?
    public let theirs: JSONValue?
    /// The listing my value belonged to, when the field is a listing detail. Restore does
    /// nothing once the item has a different listing.
    public let listingID: String?

    init(kind: RecordKind, recordID: String, path: [String], mine: JSONValue?, theirs: JSONValue?, listingID: String? = nil) {
        self.kind = kind
        self.recordID = recordID
        self.path = path
        self.mine = mine
        self.theirs = theirs
        self.listingID = listingID
    }
}

extension JSONValue {
    /// An item record's listing id, or `nil` when the item is off the list.
    var listingID: JSONValue? { value(at: ["listing", "id"]) }
}

extension Home {
    /// Puts back the values this change replaced, and leaves alone every other field,
    /// including ones changed since. A listing made since the change is not the listing the
    /// change touched: undo neither edits nor removes nor replaces it. No cart is left
    /// holding an item the undo deleted or took off the list.
    public func undoing(_ entry: UndoEntry) -> Home {
        var home = self
        for change in entry.changes {
            home.update(change.kind, change.id) { current in
                guard let after = change.after else { return current ?? change.before }
                guard var record = current else { return nil }
                guard let before = change.before else {
                    // The change created this record. It goes, unless it is an item that
                    // someone has listed again since.
                    return record.listingID == nil || record.listingID == after.listingID ? nil : record
                }
                let fields = JSONValue.fieldChanges(from: before, to: after)
                // A checkout or removal whose item has been listed again stays as it was:
                // the newer listing is kept, and so is the record of my purchase.
                let relisted = record.listingID != nil && fields.contains { $0.path == ["listing"] && $0.before != nil }
                for field in fields {
                    if field.path.first == "listing" {
                        // Taking a listing off, or editing one: only the listing I changed.
                        // Putting one back: only where there is none now.
                        let expected = field.path.count == 1 && field.before != nil ? nil : after.listingID
                        guard record.listingID == expected else { continue }
                    } else if relisted, field.path == ["purchasedAt"] || field.path == ["purchasedBy"] {
                        continue
                    }
                    record = record.setting(field.before, at: field.path[...])
                }
                return record
            }
        }
        // A listing the undo took off the list leaves every cart with it, as a removal does.
        for change in entry.changes where change.kind == .item {
            guard let removed = items[change.id]?.listing?.id, home.items[change.id]?.listing == nil else { continue }
            home.cart = home.cart.filter { $0.value.itemRef != change.id || $0.value.listingID != removed }
        }
        home.cart = home.cart.filter { home.items[$0.value.itemRef] != nil }
        return home
    }

    /// The values changed in `entries` that stood in this Home and are different in `incoming`,
    /// newest change first. Used when fetched changes arrive, to offer Restore. Not an
    /// overwrite: a different field, the same value, anything on a record or listing I
    /// created in that change, a field that went because its item was bought or removed,
    /// whether an item is on the list, a detail of a listing that has been replaced by a
    /// new one, and the purchase stamps, which nobody sets by hand.
    public func overwrites(of entries: [UndoEntry], by incoming: Home) -> [Overwrite] {
        var found: [Overwrite] = []
        for entry in entries.reversed() {
            for change in entry.changes {
                guard let before = change.before, let after = change.after,
                      let old = record(change.kind, change.id),
                      let new = incoming.record(change.kind, change.id) else { continue }
                for field in JSONValue.fieldChanges(from: before, to: after) {
                    var listingID: String?
                    if change.kind == .item {
                        if field.path == ["listing"] || field.path == ["purchasedAt"] || field.path == ["purchasedBy"] { continue }
                        if field.path.first == "listing" {
                            guard case .string(let id)? = after.listingID,
                                  old.listingID == .string(id), new.listingID == .string(id) else { continue }
                            listingID = id
                        }
                    }
                    let theirs = new.value(at: field.path[...])
                    let seen = found.contains {
                        $0.kind == change.kind && $0.recordID == change.id && $0.path == field.path
                    }
                    guard !seen, old.value(at: field.path[...]) == field.after, theirs != field.after,
                          new.value(at: field.path.dropLast()) != nil else { continue }
                    found.append(Overwrite(
                        kind: change.kind, recordID: change.id, path: field.path,
                        mine: field.after, theirs: theirs, listingID: listingID
                    ))
                }
            }
        }
        return found
    }
}
