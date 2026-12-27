import CloudKit
import OSLog
import ShoppingCore
import ShoppingStore

/// The Home in iCloud: one `CKSyncEngine` on the database that holds it (the owner's
/// private database, a member's shared one). It holds no records and decides nothing.
/// Records come from `HomeState`, which reads them from what is on disk; every server
/// copy goes back to `HomeState`, where `ShoppingCore`'s merge rule runs. Each event and
/// each sharing step is logged, so Send diagnostics carries what happened.
public actor CloudHome: HomeCloud, CKSyncEngineDelegate {
    static let logger = Logger(subsystem: "com.mggarofalo.milkandbananas", category: "sync")

    let state: HomeState
    private(set) lazy var container = CKContainer(identifier: Schema.containerID)
    private(set) var engine: CKSyncEngine?
    private(set) var sync: SyncState?
    /// Set while the device is signed in to an account that is not the Home's. The engine
    /// is kept, to hear the account change back, and nothing it fetches or asks for is used.
    private var otherAccount = false

    public init(state: HomeState) {
        self.state = state
    }

    var zoneID: CKRecordZone.ID? {
        sync.map { CKRecordZone.ID(zoneName: Schema.zoneName, ownerName: $0.zoneOwner) }
    }

    var database: CKDatabase {
        sync?.role == .member ? container.sharedCloudDatabase : container.privateCloudDatabase
    }

    func log(_ message: String) {
        Self.logger.notice("\(message, privacy: .public)")
    }

    // MARK: - HomeCloud

    public func start(_ sync: SyncState) async {
        self.sync = sync
        let saved = sync.engine.flatMap { try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0) }
        let engine = CKSyncEngine(CKSyncEngine.Configuration(database: database, stateSerialization: saved, delegate: self))
        self.engine = engine
        otherAccount = false
        log("start: \(sync.role.rawValue) zoneOwner=\(sync.zoneOwner) user=\(sync.userID) me=\(sync.me ?? "nil") savedState=\(saved != nil)")
        await enqueue(state.pending())
        Task {
            do { try await engine.fetchChanges() } catch { self.log("first fetch FAILED: \(error)") }
        }
    }

    public func stop() {
        log("stop")
        engine = nil
        sync = nil
    }

    public func enqueue(_ records: [String: Bool]) {
        guard let engine, let zoneID, !records.isEmpty else { return }
        // The engine keeps one pending change per record, so adding one again is harmless,
        // and it is what schedules a send after a refused save.
        log("enqueue \(records.count) unsent")
        engine.state.add(pendingRecordZoneChanges: records.map { name, deleted in
            let id = CKRecord.ID(recordName: name, zoneID: zoneID)
            return deleted ? .deleteRecord(id) : .saveRecord(id)
        })
    }

    public func refresh() async throws(CloudFailure) {
        guard let engine else { return }
        try await attempt("refresh") { try await engine.fetchChanges() }
    }

    // MARK: - CKSyncEngineDelegate

    public func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard syncEngine === engine, !otherAccount else { return nil }
        let scope = context.options.scope
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { scope.contains($0) }
        let outgoing = Dictionary(uniqueKeysWithValues: await state.outgoing(pending.map(\.recordID.recordName)).map { ($0.name, $0) })
        // A pending change with nothing unsent behind it is dropped. One of the wrong sort
        // (a save of a record since deleted, or the reverse) is swapped for the right one.
        let stale = pending.filter { change in
            outgoing[change.recordID.recordName].map { change.isDeletion != ($0.fields == nil) } ?? true
        }
        syncEngine.state.remove(pendingRecordZoneChanges: stale)
        syncEngine.state.add(pendingRecordZoneChanges: stale.compactMap { change in
            outgoing[change.recordID.recordName].map { $0.fields == nil ? .deleteRecord(change.recordID) : .saveRecord(change.recordID) }
        })
        let changes = pending.filter { !stale.contains($0) }
        log("nextBatch reason=\(context.reason) pending=\(pending.count) dropped=\(stale.count)")
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: changes) { id in
            outgoing[id.recordName].flatMap { Schema.record(for: $0, id) }
        }
    }

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        guard syncEngine === engine, let sync else { return }
        if otherAccount, case .accountChange = event {} else if otherAccount { return }
        switch event {
        case .stateUpdate(let update):
            await state.engineState(try? JSONEncoder().encode(update.stateSerialization))

        case .accountChange(let change):
            log("accountChange \(change.changeType)")
            if case .signOut = change.changeType { return await state.report(.signedOut) }
            // The engine's word for the user is checked against the container's, which is
            // where the Home's `userID` came from.
            let user = try? await container.userRecordID().recordName
            log("accountChange: the container's user is \(user ?? "unknown"), the Home's is \(sync.userID)")
            let engineUser: String? = switch change.changeType {
            case .signIn(let current), .switchAccounts(_, let current): current.recordName
            default: nil
            }
            // Another account's database is not this Home's. Nothing is fetched, sent or
            // deleted until the Home's account is back. Offline, the engine's word is taken.
            otherAccount = (user ?? engineUser) != sync.userID
            await state.report(otherAccount ? .otherAccount : .ok)
            // The engine forgot its queue when the account went away. The file did not.
            if !otherAccount { await enqueue(state.pending()) }

        case .fetchedDatabaseChanges(let changes):
            for deletion in changes.deletions {
                log("zone DELETED \(deletion.zoneID.zoneName) owner=\(deletion.zoneID.ownerName) reason=\(deletion.reason)")
            }
            if changes.deletions.contains(where: { $0.zoneID == zoneID }) { await homeGone() }

        case .fetchedRecordZoneChanges(let changes):
            let records = changes.modifications.map(\.record).filter { $0.recordID.zoneID == zoneID }
            if records.count != changes.modifications.count {
                log("ignored \(changes.modifications.count - records.count) records outside the Home's zone")
            }
            for case let share as CKShare in records { log("fetched \(Self.describe(share))") }
            let modified = records.compactMap { Schema.serverRecord($0) }
            let deleted = changes.deletions.filter { $0.recordID.zoneID == zoneID }.compactMap { Schema.deletion($0.recordID) }
            // Whose changes these are, as CloudKit names them: a member's `userID` should be among them.
            let modifiers = Set(records.compactMap(\.lastModifiedUserRecordID?.recordName)).sorted()
            log("fetched modifications=\(modified.count) deletions=\(deleted.count) by=\(modifiers): \(Self.names(modified + deleted))")
            logUnreadable(records, "fetched")
            await save(modified + deleted)

        case .sentRecordZoneChanges(let sent):
            await handle(sent)

        case .didFetchRecordZoneChanges(let fetch):
            if let error = fetch.error {
                log("fetch of zone \(fetch.zoneID.zoneName)/\(fetch.zoneID.ownerName) FAILED: \(error.code.rawValue) \(error.localizedDescription)")
                if fetch.zoneID == zoneID, error.code == .zoneNotFound || error.code == .userDeletedZone { await homeGone() }
            }

        case .didFetchChanges:
            log("didFetchChanges")
            await state.fetchFinished()

        case .sentDatabaseChanges, .willFetchChanges, .willFetchRecordZoneChanges, .willSendChanges, .didSendChanges:
            log("\(event)")

        @unknown default:
            log("unknown event \(event)")
        }
    }

    /// Every outcome of a send goes back as a server copy: a saved record as the server
    /// now has it, a refused one as the newer copy the server holds, a deleted or missing
    /// one as no record. The merge rule decides what is still unsent, and `enqueue` sends that.
    private func handle(_ sent: CKSyncEngine.Event.SentRecordZoneChanges) async {
        var records = sent.savedRecords.compactMap { Schema.serverRecord($0, acknowledged: true) }
        logUnreadable(sent.savedRecords, "acknowledged")
        records += sent.deletedRecordIDs.compactMap { Schema.deletion($0, acknowledged: true) }
        var status: SyncStatus? = sent.savedRecords.isEmpty ? nil : .ok
        for failure in sent.failedRecordSaves {
            let name = failure.record.recordID.recordName
            switch failure.error.code {
            case .serverRecordChanged:
                log("save REFUSED \(name): the server's copy is newer")
                if let server = failure.error.serverRecord, let record = Schema.serverRecord(server) { records.append(record) }
            case .unknownItem:
                log("save REFUSED \(name): deleted on the server")
                if let record = Schema.deletion(failure.record.recordID) { records.append(record) }
            case .quotaExceeded:
                log("save FAILED \(name): iCloud storage is full")
                status = .storageFull
            case .zoneNotFound, .userDeletedZone:
                log("save FAILED \(name): the zone is gone")
                return await homeGone()
            default:
                log("save FAILED \(name): \(failure.error.code.rawValue) \(failure.error.localizedDescription)")
            }
        }
        for (id, error) in sent.failedRecordDeletes {
            log("delete FAILED \(id.recordName): \(error.code.rawValue) \(error.localizedDescription)")
            if error.code == .unknownItem, let record = Schema.deletion(id, acknowledged: true) { records.append(record) }
        }
        log("sent saved=\(sent.savedRecords.count) deleted=\(sent.deletedRecordIDs.count) failedSaves=\(sent.failedRecordSaves.count) failedDeletes=\(sent.failedRecordDeletes.count): \(Self.names(records))")
        await save(records)
        if let status { await state.report(status) }
        // The engine does not try a refused save again by itself.
        if !sent.failedRecordSaves.isEmpty || !sent.failedRecordDeletes.isEmpty { await enqueue(state.pending()) }
    }

    /// Hands server copies to the Home. If they cannot be saved the engine stops, so its
    /// state is not saved past them; the next launch fetches them again.
    private func save(_ records: [ServerRecord]) async {
        guard await !state.receive(records) else { return }
        log("the fetched records could not be saved: syncing stops until the next launch")
        halt()
    }

    private func homeGone() async {
        log("the Home's zone is gone from this account")
        halt()
        await state.homeGone()
    }

    /// Stops listening to the engine at once. It is let go after its event has returned.
    private func halt() {
        guard let engine else { return }
        self.engine = nil
        Task { [engine] in await engine.cancelOperations() }
    }

    /// A record of the app's that came back without the fields its kind needs. It is left
    /// alone, and stays unsent if it was mine; its keys say what the server returned.
    private func logUnreadable(_ records: [CKRecord], _ how: String) {
        for record in records where Schema.serverRecord(record).map({ $0.fields == nil }) ?? false {
            log("UNREADABLE \(how) \(record.recordID.recordName): keys=\(record.allKeys().sorted())")
        }
    }

    private static func names(_ records: [ServerRecord]) -> String {
        records.count > 30 ? "…" : records.map { $0.fields == nil ? "-\($0.id)" : $0.id }.joined(separator: " ")
    }
}

extension CKSyncEngine.PendingRecordZoneChange {
    var recordID: CKRecord.ID {
        switch self {
        case .saveRecord(let id), .deleteRecord(let id): id
        @unknown default: fatalError("unknown pending change")
        }
    }

    var isDeletion: Bool {
        if case .deleteRecord = self { true } else { false }
    }
}
