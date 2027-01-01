import CloudKit
import ShoppingCore
import ShoppingStore

/// Finding, creating, inviting to, joining and leaving the Home. These talk to CloudKit
/// directly; the engine only carries records. Each fails as a whole and can be tried again.
extension CloudHome {
    private var shareID: CKRecord.ID? {
        zoneID.map { CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: $0) }
    }

    public func locate() async throws(CloudFailure) -> SyncState? {
        try await attempt("locate") {
            let user = try await self.container.userRecordID().recordName
            let own = try await self.container.privateCloudDatabase.allRecordZones().map(\.zoneID)
            let joined = try await self.container.sharedCloudDatabase.allRecordZones().map(\.zoneID)
            self.log("locate: user=\(user) private=\(own.map(\.zoneName)) shared=\(joined.map { "\($0.zoneName)/\($0.ownerName)" })")
            if own.contains(where: { $0.zoneName == Schema.zoneName }) {
                return SyncState(role: .owner, zoneOwner: CKCurrentUserDefaultName, userID: user)
            }
            return joined.first { $0.zoneName == Schema.zoneName }.map {
                SyncState(role: .member, zoneOwner: $0.ownerName, userID: user)
            }
        }
    }

    public func create() async throws(CloudFailure) -> SyncState {
        try await attempt("create") {
            let user = try await self.container.userRecordID().recordName
            let zone = try await self.container.privateCloudDatabase.save(CKRecordZone(zoneName: Schema.zoneName))
            self.log("created zone \(zone.zoneID.zoneName)")
            return SyncState(role: .owner, zoneOwner: CKCurrentUserDefaultName, userID: user)
        }
    }

    public func invite() async throws(CloudFailure) -> Invitation {
        try await attempt("invite") {
            let share = try await self.share()
            let participant = CKShare.Participant.oneTimeURLParticipant()
            participant.permission = .readWrite
            share.addParticipant(participant)
            guard let saved = try await self.database.save(share) as? CKShare,
                  let url = saved.oneTimeURL(for: participant.participantID) else {
                throw CloudFailure.failed("iCloud gave no link for the invitation.")
            }
            self.log("invited \(participant.participantID): \(Self.describe(saved))")
            return Invitation(participantID: participant.participantID, url: url)
        }
    }

    public func removeParticipant(participantID: String?, userID: String?) async throws(CloudFailure) {
        try await attempt("remove participant") {
            let share = try await self.share()
            let match = share.participants.first {
                $0.role != .owner && ($0.participantID == participantID
                    || (userID != nil && $0.userIdentity.userRecordID?.recordName == userID))
            }
            guard let match else { return self.log("remove: no participant \(participantID ?? "nil") / \(userID ?? "nil"); nothing to do") }
            share.removeParticipant(match)
            let saved = try await self.database.save(share)
            self.log("removed \(match.participantID): \((saved as? CKShare).map(Self.describe) ?? "")")
        }
    }

    public func leave() async throws(CloudFailure) {
        guard sync?.role == .member, let shareID, let engine else { throw .notAllowed }
        try await attempt("leave") {
            try await engine.sendChanges()
            // A participant who deletes the share is removed from it; the share stays for the rest.
            _ = try await self.database.deleteRecord(withID: shareID)
            self.log("left: deleted the share from my shared database")
        }
    }

    /// The system handed the app an invitation the person opened. Joins that Home.
    public func accept(_ metadata: CKShare.Metadata) async throws(CloudFailure) {
        guard await !state.isInCloud else { throw .notAllowed }
        let location = try await attempt("accept") {
            let zone = metadata.share.recordID.zoneID
            self.log("accepting: zone=\(zone.zoneName)/\(zone.ownerName) status=\(metadata.participantStatus.rawValue) permission=\(metadata.participantPermission.rawValue)")
            // Asked first: once the invitation is accepted the one-time link is spent.
            let user = try await self.container.userRecordID().recordName
            let share = try await self.container.accept(metadata)
            self.log("accepted as \(share.currentUserParticipant?.participantID ?? "nil"): \(Self.describe(share))")
            return SyncState(
                role: .member, zoneOwner: zone.ownerName, userID: user,
                participantID: share.currentUserParticipant?.participantID
            )
        }
        try await state.joined(location)
    }

    /// Joins from an invitation link itself, for when the system does not open the app with it.
    public func accept(url: URL) async throws(CloudFailure) {
        try await accept(attempt("share metadata") { try await self.container.shareMetadata(for: url) })
    }

    /// The zone's share. The owner makes it the first time it is needed: nobody can open
    /// it without an invitation.
    private func share() async throws -> CKShare {
        guard let shareID else { throw CloudFailure.notAllowed }
        do {
            guard let share = try await database.record(for: shareID) as? CKShare else {
                throw CloudFailure.failed("The Home's share could not be read.")
            }
            return share
        } catch let error as CKError where error.code == .unknownItem && sync?.role == .owner {
            let share = CKShare(recordZoneID: shareID.zoneID)
            share.publicPermission = .none
            share[CKShare.SystemFieldKey.title] = "Milk & Bananas"
            guard let saved = try await database.save(share) as? CKShare else {
                throw CloudFailure.failed("The Home's share could not be made.")
            }
            log("created the zone's share")
            return saved
        }
    }

    /// Runs one CloudKit step, logs how it ended, and says a failure in the app's own terms.
    func attempt<T: Sendable>(_ step: String, _ body: () async throws -> T) async throws(CloudFailure) -> T {
        do {
            return try await body()
        } catch {
            log("\(step) FAILED: \(error)")
            throw Self.failure(error)
        }
    }

    static func failure(_ error: any Error) -> CloudFailure {
        if let failure = error as? CloudFailure { return failure }
        guard let error = error as? CKError else { return .failed(error.localizedDescription) }
        return switch error.code {
        case .notAuthenticated, .accountTemporarilyUnavailable: .signedOut
        case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited, .zoneBusy: .unreachable
        case .unknownItem, .participantMayNeedVerification, .alreadyShared: .invitationInvalid
        default: .failed(error.localizedDescription)
        }
    }

    static func describe(_ share: CKShare) -> String {
        let people = share.participants.map {
            "id=\($0.participantID) role=\($0.role.rawValue) status=\($0.acceptanceStatus.rawValue) permission=\($0.permission.rawValue) user=\($0.userIdentity.userRecordID?.recordName ?? "nil")"
        }
        return "share public=\(share.publicPermission.rawValue) me=\(share.currentUserParticipant?.participantID ?? "nil") participants=[\(people.joined(separator: "; "))]"
    }
}
