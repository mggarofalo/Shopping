import Foundation

final class HomeShareProvisioningJournal: @unchecked Sendable {
    struct Intent: Codable, Equatable {
        /// `begun → attempted → associated`, or `begun → associated` when an existing share is
        /// found. Retirement removes the intent once its Home has been deleted.
        enum State: Equatable, Sendable {
            case begun
            /// Native creation was requested and no share is recorded: its outcome is unknown.
            case attempted
            /// Once recorded, the identity never authorizes a replacement share.
            case associated(HomeShareIdentity)
        }

        let id: UUID
        let scope: ActiveHomeScope
        private(set) var state: State

        fileprivate init(id: UUID, scope: ActiveHomeScope) {
            self.id = id
            self.scope = scope
            state = .begun
        }

        var identity: HomeShareIdentity? {
            guard case .associated(let identity) = state else { return nil }
            return identity
        }

        /// The single "pending share" predicate: an attempt that may have committed a share
        /// this device cannot see. It needs an explicit retry and blocks unshared deletion.
        var hasUnresolvedAttempt: Bool { state == .attempted }

        fileprivate mutating func markAttempted() {
            if state == .begun { state = .attempted }
        }

        fileprivate mutating func associate(_ identity: HomeShareIdentity) throws {
            if case .associated(let recorded) = state, recorded != identity { throw HomeSharingError.conflictingShare }
            state = .associated(identity)
        }

        // The file keeps its original `attempted` + optional `identity` shape so existing
        // journals, and earlier builds reading new ones, keep the same meaning.
        private enum CodingKeys: String, CodingKey { case id, scope, attempted, identity }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            id = try values.decode(UUID.self, forKey: .id)
            scope = try values.decode(ActiveHomeScope.self, forKey: .scope)
            if let identity = try values.decodeIfPresent(HomeShareIdentity.self, forKey: .identity) {
                state = .associated(identity)
            } else {
                state = try values.decodeIfPresent(Bool.self, forKey: .attempted) == true ? .attempted : .begun
            }
        }

        func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(id, forKey: .id)
            try values.encode(scope, forKey: .scope)
            try values.encode(state != .begun, forKey: .attempted)
            try values.encodeIfPresent(identity, forKey: .identity)
        }
    }

    private static let lock = NSLock()
    private let url: URL
    init(url: URL) { self.url = url }

    static func location(storeURL: URL, scope: ActiveHomeScope) -> URL {
        storeURL.deletingLastPathComponent().appendingPathComponent("share-provisioning-" + scope.preferenceNamespace + ".json")
    }

    func existingIntent(scope: ActiveHomeScope) throws -> Intent? {
        try Self.lock.withLock { try load(scope: scope) }
    }

    func begin(scope: ActiveHomeScope) throws -> Intent {
        Self.lock.lock(); defer { Self.lock.unlock() }
        if let intent = try load(scope: scope) { return intent }
        let intent = Intent(id: UUID(), scope: scope)
        try save(intent)
        return intent
    }

    func markAttempted(scope: ActiveHomeScope) throws {
        try transition(scope: scope) { $0.markAttempted() }
    }

    func associate(_ identity: HomeShareIdentity, scope: ActiveHomeScope) throws {
        try transition(scope: scope) { try $0.associate(identity) }
    }

    /// Terminal: only for a Home whose deletion has completed, so no graph remains to share.
    func retire(scope: ActiveHomeScope) throws {
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard try load(scope: scope) != nil else { return }
        try FileManager.default.removeItem(at: url)
    }

    private func transition(scope: ActiveHomeScope, _ change: (inout Intent) throws -> Void) throws {
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard var intent = try load(scope: scope) else { throw HomeSharingError.scopeChanged }
        try change(&intent)
        try save(intent)
    }

    private func load(scope: ActiveHomeScope) throws -> Intent? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let intent = try JSONDecoder().decode(Intent.self, from: Data(contentsOf: url))
        guard intent.scope == scope else { throw HomeSharingError.scopeChanged }
        return intent
    }

    private func save(_ intent: Intent) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(intent).write(to: url, options: .atomic)
    }
}
