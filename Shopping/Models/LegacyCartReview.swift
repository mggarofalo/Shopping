import CoreData

@objc(LegacyCartReview)
final class LegacyCartReview: IdentifiedManagedObject {
    @NSManaged var payload: Data?
    /// Mirrored scalar evidence; read it through `recordedDecision`, never as free text.
    @NSManaged var decision: String
    @NSManaged var claimedAccount: String

    /// The decision this mirrored record carries, or nil for a value this build does not know.
    var recordedDecision: LegacyReviewDecision? { LegacyReviewDecision(rawValue: decision) }
}

/// The explicit outcome of reviewing a pre-activation cart flag. Raw values are the stored
/// `LegacyCartReview.decision` strings and the `LegacyCartReviewSnapshot.decision` JSON values.
enum LegacyReviewDecision: String, Codable, Sendable {
    case keep
    case claimed
    case discarded

    /// One resolver for every piece of decision evidence, whichever replica wrote it.
    ///
    /// Precedence is `claimed` > `discarded` > `keep`. A claim may already have produced a
    /// private cart edit, which a discard cannot retract, so when one device claims and another
    /// discards before they sync, the claim wins on both. A discard otherwise is final: the
    /// review leaves the pending list and `canBecome(_:)` refuses a later local claim.
    static func resolve(claimed: Bool, discarded: Bool) -> Self {
        if claimed { return .claimed }
        if discarded { return .discarded }
        return .keep
    }

    /// Only a pending review may be decided; repeating the same decision is an idempotent retry.
    func canBecome(_ next: Self) -> Bool {
        next != .keep && (self == .keep || self == next)
    }
}
