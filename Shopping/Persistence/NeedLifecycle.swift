import CoreData

/// The list lifecycle of one stored `Need` (SHOPPING-301).
///
/// Storage keeps three attributes, `archived`, `clearOperationID` and `revision`,
/// that together encode one of three states. `NeedService` writes them only through
/// the transitions here, so a write can never leave a combination such as an active
/// need that still names a clear operation. Checkout fulfillment is not a state of
/// this type: it is derived from the household journal by `PersonalDemandProjection`.
struct NeedLifecycle: Equatable {
    enum State: Equatable {
        /// On the list. Stored as `archived == NO` with no clear operation.
        case active
        /// Taken off the list by an undoable `ClearOperation` (Remove or Clear carted).
        case cleared(operationID: UUID)
        /// Off the list with no operation to undo, as some older records are.
        case archived
    }

    /// Why a transition was refused. Callers translate it into their own error.
    enum Rejection: Error, Equatable {
        /// The need is not active.
        case notActive
        /// The need was not cleared by the operation being undone.
        case notRestorable
        /// The revision no longer matches the one the caller captured.
        case revisionChanged
        /// The revision cannot advance far enough for the transition and its undo.
        case revisionExhausted
    }

    /// The state of a need that has just been inserted.
    static let new = NeedLifecycle(state: .active, revision: 0)

    /// The stored fetch predicate for active needs. Compose it with
    /// `activeNeeds(matching:)` rather than repeating `archived == NO`.
    static let activePredicate = NSPredicate(format: "archived == NO")

    let state: State
    let revision: Int64

    private init(state: State, revision: Int64) {
        self.state = state
        self.revision = revision
    }

    /// Reads stored attributes. An unarchived record that still names a clear
    /// operation (written before SHOPPING-301) reads as active; its next
    /// transition writes the operation away.
    init(archived: Bool, clearOperationID: UUID?, revision: Int64) {
        if !archived {
            state = .active
        } else if let clearOperationID {
            state = .cleared(operationID: clearOperationID)
        } else {
            state = .archived
        }
        self.revision = revision
    }

    var isActive: Bool { state == .active }

    /// The stored `archived` attribute for this state.
    var archived: Bool { !isActive }

    /// The stored `clearOperationID` attribute for this state.
    var clearOperationID: UUID? {
        guard case .cleared(let operationID) = state else { return nil }
        return operationID
    }

    /// Any change to an active need's demand, cart flag or identity.
    func edited() throws -> NeedLifecycle {
        guard isActive else { throw Rejection.notActive }
        return NeedLifecycle(state: .active, revision: try Self.advanced(revision))
    }

    /// Takes an active need off the list under `operationID`. The revision must
    /// still match the one captured for the operation and must leave room for the
    /// undo's own advance, so every clear stays restorable.
    func cleared(by operationID: UUID, expectedRevision: Int64) throws -> NeedLifecycle {
        guard isActive else { throw Rejection.notActive }
        guard revision == expectedRevision else { throw Rejection.revisionChanged }
        let clearedRevision = try Self.advanced(revision)
        _ = try Self.advanced(clearedRevision)
        return NeedLifecycle(state: .cleared(operationID: operationID), revision: clearedRevision)
    }

    /// Undoes `cleared(by:expectedRevision:)` when nothing has written the need since.
    func restored(from operationID: UUID, capturedRevision: Int64) throws -> NeedLifecycle {
        guard state == .cleared(operationID: operationID) else { throw Rejection.notRestorable }
        let clearedRevision = try Self.advanced(capturedRevision)
        let restoredRevision = try Self.advanced(clearedRevision)
        guard revision == clearedRevision else { throw Rejection.revisionChanged }
        return NeedLifecycle(state: .active, revision: restoredRevision)
    }

    /// `predicate` narrowed to active needs.
    static func activeNeeds(matching predicate: NSPredicate) -> NSPredicate {
        NSCompoundPredicate(andPredicateWithSubpredicates: [predicate, activePredicate])
    }

    private static func advanced(_ revision: Int64) throws -> Int64 {
        let (next, overflow) = revision.addingReportingOverflow(1)
        guard !overflow else { throw Rejection.revisionExhausted }
        return next
    }
}

extension Need {
    /// The need's lifecycle. Setting it writes only the attributes that differ.
    var lifecycle: NeedLifecycle {
        get { NeedLifecycle(archived: archived, clearOperationID: clearOperationID, revision: revision) }
        set {
            if archived != newValue.archived { archived = newValue.archived }
            if clearOperationID != newValue.clearOperationID { clearOperationID = newValue.clearOperationID }
            if revision != newValue.revision { revision = newValue.revision }
        }
    }
}
