import Foundation

/// Account-local intent survives callback duplication and interruption. The
/// deletion command is persisted before its first execution and never widened.
final class HomeReplacementJournal: @unchecked Sendable {
    private static let lock = NSLock()
    /// The current owner of each journal file's operation claim, and the
    /// operations waiting for it in arrival order.
    private static var owners: [String: UUID] = [:]
    private static var waiters: [String: [(id: UUID, resume: CheckedContinuation<Void, Error>)]] = [:]
    let url: URL
    let session: ShopperSession

    init(url: URL, session: ShopperSession) { self.url = url; self.session = session }

    func records() throws -> [HomeReplacementRecord] {
        try Self.lock.withLock { try load() }
    }

    /// One replacement operation per journal file in this process, whichever
    /// coordinator instance runs it. A later operation waits for the current
    /// one to release the claim instead of failing, so a user Keep or Retry
    /// during launch recovery runs after it; operations never overlap.
    /// Cancelling a waiting task removes it from the queue.
    func claimOperation() async throws -> OperationClaim {
        let key = claimKey
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let admitted: Result<Bool, Error> = Self.lock.withLock {
                    if Self.owners[key] == nil { Self.owners[key] = id; return .success(true) }
                    if Task.isCancelled { return .failure(CancellationError()) }
                    Self.waiters[key, default: []].append((id, continuation))
                    return .success(false)
                }
                switch admitted {
                case .success(true): continuation.resume()
                case .success(false): break
                case .failure(let error): continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            let cancelled = Self.lock.withLock { () -> CheckedContinuation<Void, Error>? in
                guard let index = Self.waiters[key]?.firstIndex(where: { $0.id == id }) else { return nil }
                return Self.waiters[key]?.remove(at: index).resume
            }
            cancelled?.resume(throwing: CancellationError())
        }
        return OperationClaim { Self.release(key, owner: id) }
    }

    /// Operations waiting for this journal's claim.
    var queuedOperations: Int { Self.lock.withLock { Self.waiters[claimKey]?.count ?? 0 } }

    private var claimKey: String { url.standardizedFileURL.path }

    /// Hands the claim to the next waiter. Only the current owner may release,
    /// so a repeated release never frees a later operation's claim.
    private static func release(_ key: String, owner: UUID) {
        let next = lock.withLock { () -> CheckedContinuation<Void, Error>? in
            guard owners[key] == owner else { return nil }
            guard var queue = waiters[key], !queue.isEmpty else {
                owners[key] = nil
                waiters[key] = nil
                return nil
            }
            let waiter = queue.removeFirst()
            waiters[key] = queue.isEmpty ? nil : queue
            owners[key] = waiter.id
            return waiter.resume
        }
        next?.resume()
    }

    struct OperationClaim {
        let release: () -> Void
    }

    func confirm(_ proposal: HomeReplacementProposal) throws -> HomeReplacementRecord {
        try Self.lock.withLock {
            try proposal.validate()
            guard proposal.session == session else { throw HomeReplacementError.invalidProposal }
            var records = try load()
            if let existing = records.first(where: { $0.id == proposal.id }) {
                guard existing.proposal == proposal else { throw HomeReplacementError.invalidProposal }
                return existing
            }
            guard !records.contains(where: { !$0.isTerminal }) else { throw HomeReplacementError.operationInProgress }
            let record = HomeReplacementRecord(proposal: proposal, stage: .confirmed)
            records.append(record)
            try save(records)
            return record
        }
    }

    func update(_ next: HomeReplacementRecord, replacing previous: HomeReplacementRecord) throws {
        try Self.lock.withLock {
            try next.validate()
            guard next.proposal == previous.proposal, next.proposal.session == session,
                  previous.deletion == nil || next.deletion == previous.deletion,
                  previous.target == nil || next.target == previous.target,
                  Self.permits(previous.stage, next.stage),
                  !previous.isTerminal || next == previous else { throw HomeReplacementError.invalidProposal }
            var records = try load()
            guard let index = records.firstIndex(where: { $0 == previous }) else { throw HomeReplacementError.intentChanged }
            records[index] = next
            try save(records)
        }
    }

    private static func permits(_ old: HomeReplacementRecord.Stage, _ next: HomeReplacementRecord.Stage) -> Bool {
        if old == next { return true }
        switch (old, next) {
        case (.confirmed, .joining), (.confirmed, .sourceKept),
             (.joining, .activating), (.joining, .sourceKept),
             (.activating, .targetActivated), (.activating, .sourceKept),
             (.targetActivated, .cleanupPending), (.targetActivated, .sourceKept),
             (.cleanupPending, .completed), (.cleanupPending, .sourceKept): return true
        default: return false
        }
    }

    private func load() throws -> [HomeReplacementRecord] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let values = try JSONDecoder().decode([HomeReplacementRecord].self, from: Data(contentsOf: url))
        for value in values {
            try value.validate()
            guard value.proposal.session == session else { throw HomeReplacementError.invalidProposal }
        }
        guard Set(values.map(\.id)).count == values.count, values.filter({ !$0.isTerminal }).count <= 1 else { throw HomeReplacementError.invalidProposal }
        return values
    }

    private func save(_ records: [HomeReplacementRecord]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(records).write(to: url, options: .atomic)
    }
}
