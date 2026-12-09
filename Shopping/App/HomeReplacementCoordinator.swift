import Foundation
import OSLog

protocol HomeReplacementEffects: Sendable {
    func validateIntent(_ proposal: HomeReplacementProposal, target: ActiveHomeScope?) async throws
    func join(_ proposal: HomeReplacementProposal) async throws
    /// Returns only an imported, access-verified graph for the recorded share.
    func target(_ proposal: HomeReplacementProposal) async throws -> ActiveHomeScope?
    func activate(_ target: ActiveHomeScope, proposal: HomeReplacementProposal) async throws
    func prepareCleanup(_ proposal: HomeReplacementProposal) async throws -> HomeDeletionCommand
    func removeSource(_ command: HomeDeletionCommand, proposal: HomeReplacementProposal,
                      target: ActiveHomeScope) async throws -> HomeDeletionStatus
    /// Proves the source root still exists, calls `recordKept` under that proof,
    /// then removes the uncommitted local deletion entry for `command`.
    func cancelCleanup(_ command: HomeDeletionCommand,
                       recordKept: @escaping @Sendable () throws -> Void) async throws
    func cleanupStatus(_ command: HomeDeletionCommand) async throws -> HomeDeletionStatus?
    /// Removes an uncommitted entry left after `recordKept` succeeded. The
    /// sourceKept record is the root proof; no deletion runs after it.
    func finishCancelledCleanup(_ command: HomeDeletionCommand) async throws
}

/// Joining, selection and deletion retain their existing services. This actor
/// owns only the durable replacement sequence and prevents overlapping callbacks.
actor HomeReplacementCoordinator {
    private static let log = Logger(subsystem: "com.mggarofalo.shopping", category: "HomeReplacement")
    private let journal: HomeReplacementJournal
    private let effects: any HomeReplacementEffects
    private let progress: @Sendable (HomeReplacementRecord) async -> Void

    init(journal: HomeReplacementJournal, effects: any HomeReplacementEffects,
         progress: @escaping @Sendable (HomeReplacementRecord) async -> Void = { _ in }) {
        self.journal = journal
        self.effects = effects
        self.progress = progress
    }

    func confirm(_ proposal: HomeReplacementProposal) throws -> HomeReplacementRecord {
        try journal.confirm(proposal)
    }

    func resume(_ id: UUID) async throws -> HomeReplacementRecord {
        let claim = try await journal.claimOperation()
        defer { claim.release() }
        var record = try stored(id)
        guard !record.isTerminal else { return record }
        do {
            try Task.checkCancellation()
            try await effects.validateIntent(record.proposal, target: record.target)
            if record.stage == .confirmed { try await advance(&record, to: .joining) }
            if record.stage == .joining {
                try await effects.join(record.proposal)
                try Task.checkCancellation()
                guard let target = try await effects.target(record.proposal) else { return record }
                guard ActiveHomeScope(session: record.proposal.session, graph: target.graph) == target,
                      target.graph != record.proposal.source.graph else { throw HomeReplacementError.invalidProposal }
                let previous = record
                record.target = target
                record.stage = .activating
                try journal.update(record, replacing: previous)
                await progress(record)
            }
            if record.stage == .activating {
                guard let target = record.target else { throw HomeReplacementError.invalidProposal }
                try await effects.activate(target, proposal: record.proposal)
                try await effects.validateIntent(record.proposal, target: target)
                try await advance(&record, to: .targetActivated)
            }
            guard let target = record.target else { throw HomeReplacementError.invalidProposal }
            try Task.checkCancellation()
            try await effects.validateIntent(record.proposal, target: target)
            if record.stage == .targetActivated {
                let command = try await effects.prepareCleanup(record.proposal)
                let previous = record
                record.deletion = command
                record.stage = .cleanupPending
                try record.validate()
                try journal.update(record, replacing: previous)
                await progress(record)
            }
            guard let command = record.deletion else { throw HomeReplacementError.invalidProposal }
            try Task.checkCancellation()
            try await effects.validateIntent(record.proposal, target: target)
            let outcome = try await effects.removeSource(command, proposal: record.proposal, target: target)
            guard outcome.command == command else { throw HomeReplacementError.invalidProposal }
            if outcome.completed { try await advance(&record, to: .completed) }
            return record
        } catch HomeReplacementError.intentChanged {
            // No new source effect may start after navigation/account invalidation.
            // A previously pending exact deletion remains reconcilable separately.
            if record.deletion == nil { try await keep(&record, because: .choiceChanged) }
            throw HomeReplacementError.intentChanged
        } catch HomeDeletionError.scopeChanged {
            if record.deletion == nil { try await keep(&record, because: .starterChanged) }
            throw HomeDeletionError.scopeChanged
        }
    }

    /// The explicit Keep choice for an interrupted replacement.
    func keepSource(_ id: UUID) async throws -> HomeReplacementRecord {
        let claim = try await journal.claimOperation()
        defer { claim.release() }
        var record = try stored(id)
        guard !record.isTerminal else { return record }
        try await keep(&record, because: .chosen)
        return record
    }

    /// Launch recovery for every record, never only the latest: completes a
    /// cleanup whose local deletion finished, and finishes a Keep interrupted
    /// after its stage was written. Starts no source deletion. Work on an older
    /// record is best-effort; only a failure on the record shown is surfaced.
    func recover() async throws -> HomeReplacementRecord? {
        let claim = try await journal.claimOperation()
        defer { claim.release() }
        var records = try journal.records()
        let current = records.lastIndex(where: { !$0.isTerminal }) ?? records.indices.last
        for index in records.indices {
            do {
                try await recover(&records[index])
            } catch where index != current {
                let value = error as NSError
                Self.log.error("Stale replacement recovery failed: \(value.domain, privacy: .public) code \(value.code, privacy: .public)")
            }
        }
        return current.map { records[$0] }
    }

    private func recover(_ record: inout HomeReplacementRecord) async throws {
        guard let command = record.deletion else { return }
        switch record.stage {
        case .cleanupPending:
            if try await effects.cleanupStatus(command)?.completed == true {
                try await advance(&record, to: .completed)
            }
        case .sourceKept:
            // Only an uncommitted entry is left by an interrupted Keep.
            if try await effects.cleanupStatus(command)?.completed == false {
                try await effects.finishCancelledCleanup(command)
            }
        case .confirmed, .joining, .activating, .targetActivated, .completed: break
        }
    }

    /// The one sourceKept rule: the deletion command, if any, is retained. A
    /// record without a prepared deletion is kept directly; one with a prepared
    /// deletion only under proof that the source root still exists, and the
    /// stage is durable before the local deletion entry is removed.
    private func keep(_ record: inout HomeReplacementRecord,
                      because reason: HomeReplacementRecord.KeptReason) async throws {
        guard let command = record.deletion else {
            return try await advance(&record, to: .sourceKept, keptReason: reason)
        }
        let previous = record
        var kept = record
        kept.stage = .sourceKept
        kept.keptReason = reason
        let saved = kept
        let journal = journal
        try await effects.cancelCleanup(command) { try journal.update(saved, replacing: previous) }
        record = kept
        await progress(record)
    }

    private func stored(_ id: UUID) throws -> HomeReplacementRecord {
        guard let record = try journal.records().first(where: { $0.id == id }) else {
            throw HomeReplacementError.invalidProposal
        }
        return record
    }

    private func advance(_ record: inout HomeReplacementRecord, to stage: HomeReplacementRecord.Stage,
                         keptReason: HomeReplacementRecord.KeptReason? = nil) async throws {
        let previous = record
        record.stage = stage
        if let keptReason { record.keptReason = keptReason }
        try journal.update(record, replacing: previous)
        await progress(record)
    }
}
