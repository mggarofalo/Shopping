import CloudKit
import Foundation

/// A share participant, flattened so it can cross to the UI.
struct Person: Sendable, Identifiable {
    var id: String
    var summary: String
    var isOwner: Bool
}

struct ProbeError: Error, CustomStringConvertible {
    var description: String
}

/// Create, find, invite to, join, leave and remove from the Home. These talk to CloudKit directly;
/// the engine only carries zones and records.
extension HomeStore {
    private var shareID: CKRecord.ID? {
        file.zoneID.map { CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: $0) }
    }

    /// Looks for a Home this iCloud account already has: its own, or one it joined.
    /// This is all the Watch does, and all a reinstalled phone needs.
    func discover() async throws {
        let me = try await Self.container.userRecordID().recordName
        let own = try await Self.container.privateCloudDatabase.allRecordZones()
        let joined = try await Self.container.sharedCloudDatabase.allRecordZones()
        Log.add("home", "discover: me=\(me.prefix(9)) private zones=\(own.map(\.zoneID.zoneName)) shared zones=\(joined.map(\.zoneID.zoneName))")
        if let zone = own.first(where: { $0.zoneID.zoneName == Self.homeZoneName }) {
            adopt(role: .owner, zoneID: zone.zoneID, me: me)
        } else if let zone = joined.first {
            adopt(role: .member, zoneID: zone.zoneID, me: me)
        } else {
            return Log.add("home", "discover: no Home for this iCloud account")
        }
        await fetch("discover")
    }

    /// Owner only: the zone, then a share of the whole zone that nobody can open without an invitation.
    func createHome() async throws {
        let me = try await Self.container.userRecordID().recordName
        let zoneID = CKRecordZone.ID(zoneName: Self.homeZoneName)
        adopt(role: .owner, zoneID: zoneID, me: me)
        engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
        try await engine?.sendChanges()
        let share = CKShare(recordZoneID: zoneID)
        share.publicPermission = .none
        share[CKShare.SystemFieldKey.title] = "Home"
        let saved = try await database.save(share)
        Log.add("home", "created Home and zone-wide share: \(Self.describe(saved as! CKShare))")
    }

    /// Owner only: adds a one-time-link participant to the share and returns that participant's link.
    func invite() async throws -> URL {
        let share = try await fetchShare()
        let participant = CKShare.Participant.oneTimeURLParticipant()
        participant.permission = .readWrite
        let participantID = participant.participantID
        share.addParticipant(participant)
        Log.add("invite", "adding one-time participant \(participantID)")
        guard let saved = try await database.save(share) as? CKShare else {
            throw ProbeError(description: "saved share came back as another type")
        }
        Log.add("invite", "share saved: \(Self.describe(saved))")
        guard let url = saved.oneTimeURL(for: participantID) else {
            throw ProbeError(description: "CRITERION: no one-time URL for \(participantID) on a zone-wide share")
        }
        Log.add("invite", "one-time link for \(participantID): \(url.absoluteString)")
        return url
    }

    func accept(url: URL) async throws {
        Log.add("join", "fetching share metadata for pasted link")
        try await accept(Self.container.shareMetadata(for: url))
    }

    /// Member: accept the share the system handed over, then sync the shared database.
    func accept(_ metadata: CKShare.Metadata) async throws {
        let zoneID = metadata.share.recordID.zoneID
        Log.add("join", "accepting: zoneWide=\(metadata.share.recordID.recordName == CKRecordNameZoneWideShare) status=\(metadata.participantStatus.rawValue) permission=\(metadata.participantPermission.rawValue) owner=\(zoneID.ownerName.prefix(9))")
        let share = try await Self.container.accept(metadata)
        Log.add("join", "accepted: \(Self.describe(share))")
        let me = try await Self.container.userRecordID().recordName
        adopt(role: .member, zoneID: zoneID, me: me)
        await fetch("join")
    }

    func people() async throws -> [Person] {
        let share = try await fetchShare()
        Log.add("people", Self.describe(share))
        return share.participants.map {
            Person(id: $0.participantID, summary: Self.describe($0), isOwner: $0.role == .owner)
        }
    }

    /// Owner: take one participant off the share.
    func remove(participantID: String) async throws {
        let share = try await fetchShare()
        guard let participant = share.participants.first(where: { $0.participantID == participantID }) else {
            throw ProbeError(description: "no participant \(participantID)")
        }
        share.removeParticipant(participant)
        let saved = try await database.save(share)
        Log.add("remove", "removed \(participantID): \(Self.describe(saved as! CKShare))")
    }

    /// Member: deleting the share from the shared database removes only me. Local rows are left alone
    /// on purpose, so the log shows what the engine then reports and what the device keeps.
    func leave() async throws {
        guard file.role == .member, let shareID else { throw ProbeError(description: "only a member can leave") }
        try await database.deleteRecord(withID: shareID)
        Log.add("leave", "deleted the share from my shared database; \(file.records.count) records still held locally")
        await fetch("after-leave")
        Log.add("leave", "after fetch: role=\(String(describing: file.role)) local records=\(file.records.count)")
    }

    /// Owner, test reset only: delete the zone and everything in it.
    func deleteHome() async throws {
        guard file.role == .owner, let zoneID = file.zoneID else { throw ProbeError(description: "only the owner can delete") }
        try await database.deleteRecordZone(withID: zoneID)
        Log.add("home", "deleted the Home zone")
        adopt(role: nil, zoneID: nil, me: nil)
    }

    /// Test reset: forget everything on this device without touching the server.
    func forgetLocal() {
        Log.add("home", "forgetting local data (\(file.records.count) records)")
        adopt(role: nil, zoneID: nil, me: nil)
    }

    private func fetchShare() async throws -> CKShare {
        guard let shareID else { throw ProbeError(description: "no Home") }
        guard let share = try await database.record(for: shareID) as? CKShare else {
            throw ProbeError(description: "zone share is not a CKShare")
        }
        return share
    }

    static func describe(_ share: CKShare) -> String {
        "share url=\(share.url?.absoluteString ?? "nil") public=\(share.publicPermission.rawValue) me=\(share.currentUserParticipant?.participantID ?? "nil") participants=[\(share.participants.map(describe).joined(separator: "; "))]"
    }

    static func describe(_ participant: CKShare.Participant) -> String {
        let name = participant.userIdentity.nameComponents.map { PersonNameComponentsFormatter().string(from: $0) } ?? ""
        return "id=\(participant.participantID) role=\(participant.role.rawValue) status=\(participant.acceptanceStatus.rawValue) permission=\(participant.permission.rawValue) user=\(participant.userIdentity.userRecordID?.recordName.prefix(9) ?? "nil") name=\"\(name)\""
    }
}
