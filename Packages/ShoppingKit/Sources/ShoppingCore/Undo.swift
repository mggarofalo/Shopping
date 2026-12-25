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
}

extension Home {
    /// Puts back the values this change replaced, and leaves alone every other field,
    /// including ones changed since.
    public func undoing(_ entry: UndoEntry) -> Home {
        var home = self
        for change in entry.changes {
            home.update(change.kind, change.id) { current in
                guard let before = change.before else { return nil }
                guard let after = change.after else { return current ?? before }
                guard var record = current else { return nil }
                for field in JSONValue.fieldChanges(from: before, to: after) {
                    record = record.setting(field.before, at: field.path[...])
                }
                return record
            }
        }
        return home
    }

    /// The values changed in `entries` that stood in this Home and are different in `incoming`,
    /// newest change first. Used when fetched changes arrive, to offer Restore. Not an
    /// overwrite: a different field, the same value, anything on a record or listing I
    /// created in that change, and a field that went because its item was bought or removed.
    public func overwrites(of entries: [UndoEntry], by incoming: Home) -> [Overwrite] {
        var found: [Overwrite] = []
        for entry in entries.reversed() {
            for change in entry.changes {
                guard let before = change.before, let after = change.after,
                      let old = record(change.kind, change.id),
                      let new = incoming.record(change.kind, change.id) else { continue }
                for field in JSONValue.fieldChanges(from: before, to: after) {
                    if field.before == nil, case .object = field.after { continue }
                    let theirs = new.value(at: field.path[...])
                    let seen = found.contains {
                        $0.kind == change.kind && $0.recordID == change.id && $0.path == field.path
                    }
                    guard !seen, old.value(at: field.path[...]) == field.after, theirs != field.after,
                          new.value(at: field.path.dropLast()) != nil else { continue }
                    found.append(Overwrite(
                        kind: change.kind, recordID: change.id, path: field.path, mine: field.after, theirs: theirs
                    ))
                }
            }
        }
        return found
    }
}
