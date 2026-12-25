import CloudKit
import Foundation

/// Owns the file and the sync engine. Every read and write of CloudKit goes through here.
actor HomeStore: CKSyncEngineDelegate {
    static let container = CKContainer(identifier: "iCloud.com.mggarofalo.milkandbananas")
    static let homeZoneName = "Home"

    private(set) var file: HomeFile
    private(set) var engine: CKSyncEngine?
    private let onChange: @Sendable (HomeFile) -> Void

    init(file: HomeFile, onChange: @escaping @Sendable (HomeFile) -> Void) {
        self.file = file
        self.onChange = onChange
    }

    var database: CKDatabase {
        file.role == .member ? Self.container.sharedCloudDatabase : Self.container.privateCloudDatabase
    }

    /// Starts the engine for the database that holds the Home. Does nothing until a Home is known.
    func start() {
        guard engine == nil, file.role != nil else { return }
        let configuration = CKSyncEngine.Configuration(
            database: database, stateSerialization: file.engineState, delegate: self)
        engine = CKSyncEngine(configuration)
        Log.add("engine", "started on \(file.role == .member ? "shared" : "private") database, saved state: \(file.engineState != nil)")
    }

    /// Points the device at a Home (or at none) and restarts the engine from scratch.
    func adopt(role: Role?, zoneID: CKRecordZone.ID?, me: String?) {
        file = HomeFile(role: role, zoneName: zoneID?.zoneName, zoneOwner: zoneID?.ownerName, me: me ?? file.me)
        engine = nil
        changed()
        start()
    }

    // MARK: Local writes

    /// Memory first, then the file, then the engine's queue.
    func write(_ edits: [Edit]) {
        guard let zoneID = file.zoneID else { return Log.add("write", "ignored: no Home") }
        var pending: [CKSyncEngine.PendingRecordZoneChange] = []
        for edit in edits {
            let id = CKRecord.ID(recordName: edit.name, zoneID: zoneID)
            guard let fields = edit.fields else {
                file.records[edit.name] = nil
                pending.append(.deleteRecord(id))
                continue
            }
            var rec = file.records[edit.name] ?? Rec(type: edit.type)
            for (key, value) in fields {
                rec.fields[key] = value
                rec.dirty.insert(key)
            }
            file.records[edit.name] = rec
            pending.append(.saveRecord(id))
        }
        changed()
        engine?.state.add(pendingRecordZoneChanges: pending)
    }

    func fetch(_ why: String) async {
        start()
        guard let engine else { return }
        let start = ContinuousClock.now
        do {
            try await engine.fetchChanges()
            Log.add("fetch", "\(why) fetch took \(Log.ms(since: start)) ms")
        } catch {
            Log.add("fetch", "\(why) fetch FAILED after \(Log.ms(since: start)) ms: \(error)")
        }
    }

    func send() async {
        do {
            try await engine?.sendChanges()
        } catch {
            Log.add("send", "FAILED: \(error)")
        }
    }

    private func changed() {
        file.save()
        onChange(file)
    }

    // MARK: CKSyncEngineDelegate

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let update):
            file.engineState = update.stateSerialization
            file.save()
        case .accountChange(let change):
            Log.add("engine", "accountChange \(change.changeType)")
        case .fetchedDatabaseChanges(let changes):
            fetchedDatabaseChanges(changes)
        case .fetchedRecordZoneChanges(let changes):
            fetchedRecordZoneChanges(changes)
        case .sentDatabaseChanges(let sent):
            Log.add("engine", "sentDatabaseChanges saved=\(sent.savedZones.map(\.zoneID.zoneName)) deleted=\(sent.deletedZoneIDs.map(\.zoneName)) failed=\(sent.failedZoneSaves.map { "\($0.error.code)" })")
        case .sentRecordZoneChanges(let sent):
            sentRecordZoneChanges(sent, syncEngine: syncEngine)
        case .willFetchChanges: Log.add("engine", "willFetchChanges")
        case .didFetchChanges: Log.add("engine", "didFetchChanges")
        case .willFetchRecordZoneChanges(let zone): Log.add("engine", "willFetchRecordZoneChanges \(zone.zoneID.zoneName)")
        case .didFetchRecordZoneChanges(let zone): Log.add("engine", "didFetchRecordZoneChanges \(zone.zoneID.zoneName) error=\(String(describing: zone.error?.code))")
        case .willSendChanges: Log.add("engine", "willSendChanges")
        case .didSendChanges: Log.add("engine", "didSendChanges")
        @unknown default: Log.add("engine", "unknown event \(event)")
        }
    }

    func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let scope = context.options.scope
        let changes = syncEngine.state.pendingRecordZoneChanges.filter { scope.contains($0) }
        let records = file.records
        Log.add("engine", "nextBatch reason=\(context.reason) pending=\(changes.count)")
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: changes) { id in
            guard let rec = records[id.recordName] else {
                syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(id)])
                return nil
            }
            return rec.outgoing(id: id)
        }
    }

    private func fetchedDatabaseChanges(_ changes: CKSyncEngine.Event.FetchedDatabaseChanges) {
        for zone in changes.modifications {
            Log.add("engine", "fetched zone \(zone.zoneID.zoneName) owner=\(zone.zoneID.ownerName)")
        }
        for deletion in changes.deletions {
            Log.add("engine", "fetched zone DELETION \(deletion.zoneID.zoneName) reason=\(deletion.reason)")
            guard deletion.zoneID == file.zoneID else { continue }
            Log.add("home", "the Home is gone from this device; dropping \(file.records.count) local records")
            file = HomeFile(me: file.me)
            changed()
            Task { self.stopIfHomeless() }
        }
    }

    private func stopIfHomeless() {
        if file.role == nil { engine = nil }
    }

    private func fetchedRecordZoneChanges(_ changes: CKSyncEngine.Event.FetchedRecordZoneChanges) {
        let verbose = changes.modifications.count + changes.deletions.count <= 30
        Log.add("engine", "fetchedRecordZoneChanges modifications=\(changes.modifications.count) deletions=\(changes.deletions.count)")
        for modification in changes.modifications {
            let record = modification.record
            let name = record.recordID.recordName
            guard !(record is CKShare) else {
                Log.add("recv", "share record: \(Self.describe(record as! CKShare))")
                continue
            }
            var rec = file.records[name] ?? Rec(type: record.recordType)
            let unsent = rec.dirty
            rec.merge(server: record)
            file.records[name] = rec
            if verbose {
                let lag = (record["sentAt"] as? Date).map { " lag=\(Int(Date.now.timeIntervalSince($0) * 1000))ms" } ?? ""
                Log.add("recv", "\(name)\(lag) by=\(record.lastModifiedUserRecordID?.recordName.prefix(9) ?? "?") kept-mine=\(unsent.sorted()) now: \(rec.summary)")
            }
        }
        for deletion in changes.deletions {
            let name = deletion.recordID.recordName
            if var rec = file.records[name], !rec.dirty.isEmpty {
                // My unsent edit beats their deletion: upload the whole record again.
                rec.forgetServerCopy()
                file.records[name] = rec
                Log.add("recv", "DELETION of \(name) but I have unsent \(rec.dirty.sorted()); keeping mine and re-creating it")
            } else {
                file.records[name] = nil
                if verbose { Log.add("recv", "DELETION of \(name)") }
            }
        }
        changed()
    }

    private func sentRecordZoneChanges(_ sent: CKSyncEngine.Event.SentRecordZoneChanges, syncEngine: CKSyncEngine) {
        let verbose = sent.savedRecords.count + sent.deletedRecordIDs.count <= 30
        Log.add("engine", "sentRecordZoneChanges saved=\(sent.savedRecords.count) deleted=\(sent.deletedRecordIDs.count) failedSaves=\(sent.failedRecordSaves.count) failedDeletes=\(sent.failedRecordDeletes.count)")
        var retry: [CKSyncEngine.PendingRecordZoneChange] = []
        for record in sent.savedRecords {
            let name = record.recordID.recordName
            guard var rec = file.records[name] else { continue }
            // A field stays dirty if I changed it again while this upload was in the air.
            rec.dirty = rec.dirty.filter { Value(record[$0]) != rec.fields[$0] }
            rec.merge(server: record)
            file.records[name] = rec
            if verbose {
                let ack = (record["sentAt"] as? Date).map { " ack=\(Int(Date.now.timeIntervalSince($0) * 1000))ms" } ?? ""
                Log.add("sent", "\(name)\(ack) server now: \(rec.summary)")
            }
        }
        for id in sent.deletedRecordIDs {
            file.records[id.recordName] = nil
            if verbose { Log.add("sent", "deleted \(id.recordName)") }
        }
        for (id, error) in sent.failedRecordDeletes {
            Log.add("sent", "DELETE REJECTED \(id.recordName): \(error.code) \(error.localizedDescription)")
        }
        for failure in sent.failedRecordSaves {
            let id = failure.record.recordID
            let name = id.recordName
            guard var rec = file.records[name] else { continue }
            switch failure.error.code {
            case .serverRecordChanged:
                guard let server = failure.error.serverRecord else { continue }
                let mine = rec.dirty.sorted().map { "\($0)=\(rec.fields[$0].map(String.init(describing:)) ?? "nil")" }
                rec.merge(server: server)
                Log.add("merge", "SAVE REJECTED \(name): server copy is newer. mine: \(mine) → re-applying \(rec.dirty.sorted()) → \(rec.summary)")
                if !rec.dirty.isEmpty { retry.append(.saveRecord(id)) }
            case .unknownItem:
                rec.forgetServerCopy()
                Log.add("merge", "SAVE REJECTED \(name): deleted on the server; re-creating it with my copy")
                retry.append(.saveRecord(id))
            default:
                Log.add("sent", "SAVE FAILED \(name): \(failure.error.code) \(failure.error.localizedDescription)")
            }
            file.records[name] = rec
        }
        syncEngine.state.add(pendingRecordZoneChanges: retry)
        changed()
    }
}
