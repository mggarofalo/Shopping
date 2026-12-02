import Foundation

/// Immutable owner authorization. Stored in the owner's unshared record graph so
/// another owner device can suppress the same cancelled capability after import.
struct HomeMembershipRemoval: Codable, Equatable, Identifiable, Sendable {
    enum Purpose: String, Codable, Sendable { case removeMember, stopSharing, cancelInvitation }
    let id: UUID
    let origin: ActiveHomeScope
    let share: HomeShareIdentity
    let ownerParticipantID: String
    let participantIDs: Set<String>
    let cancelledInvitationID: UUID?
    let purpose: Purpose
    let confirmedAt: Date

    func matches(scope: ActiveHomeScope, share: HomeShareIdentity) -> Bool {
        self.share == share && origin.accountBinding == scope.accountBinding
            && origin.containerIdentifier == scope.containerIdentifier && origin.environment == scope.environment
            && origin.graph.householdID == scope.graph.householdID && origin.graph.listID == scope.graph.listID
    }

    func validate() throws {
        guard id != PersistenceModel.unsetID, !ownerParticipantID.isEmpty,
              !participantIDs.isEmpty, !participantIDs.contains(""), !participantIDs.contains(ownerParticipantID),
              !share.recordName.isEmpty, !share.zoneName.isEmpty, !share.zoneOwnerName.isEmpty,
              (purpose == .cancelInvitation) == (cancelledInvitationID != nil),
              cancelledInvitationID != PersistenceModel.unsetID,
              purpose != .cancelInvitation || participantIDs.count == 1 else {
            throw HomeMembershipError.invalidParticipant
        }
    }
}

/// Local progress of one retained removal. The journal stores it under the original
/// `absentObservedAt` / `requiresRetry` keys, so existing files read unchanged.
struct HomeMembershipRemovalStatus: Codable, Equatable, Identifiable, Sendable {
    enum Progress: Equatable, Sendable {
        /// Not yet attempted from this device, or a removed participant reappeared.
        case pending
        /// A native removal was attempted without observed absence; only an explicit retry resends it.
        case needsRetry
        /// Every captured participant was observed absent at this time.
        case completed(absentObservedAt: Date)
    }

    var id: UUID { removal.id }
    let removal: HomeMembershipRemoval
    private(set) var progress: Progress

    init(removal: HomeMembershipRemoval, progress: Progress = .pending) {
        self.removal = removal
        self.progress = progress
    }

    var isComplete: Bool {
        if case .completed = progress { return true }
        return false
    }

    var needsRetry: Bool { progress == .needsRetry }

    /// Absence completes the removal; a participant seen again reopens a completed one.
    mutating func observe(absentAt date: Date?) {
        if let date { progress = .completed(absentObservedAt: date) }
        else if isComplete { progress = .pending }
    }

    mutating func markAttempted() {
        if !isComplete { progress = .needsRetry }
    }

    private enum CodingKeys: String, CodingKey { case removal, absentObservedAt, requiresRetry }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        removal = try container.decode(HomeMembershipRemoval.self, forKey: .removal)
        if let date = try container.decodeIfPresent(Date.self, forKey: .absentObservedAt) {
            progress = .completed(absentObservedAt: date)
        } else if try container.decodeIfPresent(Bool.self, forKey: .requiresRetry) == true {
            progress = .needsRetry
        } else {
            progress = .pending
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(removal, forKey: .removal)
        if case .completed(let date) = progress { try container.encode(date, forKey: .absentObservedAt) }
        try container.encode(progress == .needsRetry, forKey: .requiresRetry)
    }
}

struct HomeMembershipRemovalConfirmation: Identifiable, Sendable {
    let removal: HomeMembershipRemoval
    let homeName: String
    let memberNames: [String]
    var id: UUID { removal.id }
}
