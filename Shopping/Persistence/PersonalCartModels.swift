import Foundation

struct PersonalCartEntryToken: Codable, Equatable, Hashable, Sendable {
    let accountBinding: String
    let householdID: UUID
    let listID: UUID
    let needID: UUID
    let generation: UUID
    let evidence: Set<UUID>
    var homeEffectAuthority: HomeEffectAuthority? = nil
}

struct PersonalPurchaseNotice: Codable, Equatable, Sendable {
    let receiptID: UUID
}

struct PersonalCartEntrySnapshot: Identifiable, Codable, Equatable, Sendable {
    var id: UUID { token.generation }
    var needID: UUID { token.needID }
    var householdID: UUID { token.householdID }
    var listID: UUID { token.listID }
    let title: String
    let quantity: Int64?
    let notes: String
    let categoryID: UUID?
    let categoryName: String?
    let categoryOrder: Int64
    let urgency: String
    let anyStore: Bool
    let storeIDs: Set<UUID>
    let purchaseRulesResolved: Bool
    let token: PersonalCartEntryToken
    let purchaseNotices: [PersonalPurchaseNotice]
    let demandAvailable: Bool
    /// Read without the household projection, so whether the request still exists is
    /// unknown (`demandAvailable` is then false). Display only: never stored (SHOPPING-421).
    var demandUnknown = false

    private enum CodingKeys: String, CodingKey {
        case title, quantity, notes, categoryID, categoryName, categoryOrder, urgency, anyStore, storeIDs
        case purchaseRulesResolved, token, purchaseNotices, demandAvailable
    }
}

struct PersonalCheckoutCapture: Codable, Equatable, Sendable {
    let entry: PersonalCartEntrySnapshot
    let demandEvidence: Set<UUID>
    let purchaseRuleEvidence: String
    let needRevision: Int64
}

struct PersonalCheckoutToken: Codable, Equatable, Sendable {
    let id: UUID
    let accountBinding: String
    let householdID: UUID
    let listID: UUID
    let storeID: UUID?
    let captures: [PersonalCheckoutCapture]
    var storeName: String? = nil
    var homeEffectAuthority: HomeEffectAuthority? = nil
    /// Chosen entries that couldn't be bought at preparation; they were not captured and stay in the cart.
    var skipped: [PersonalCheckoutSkip]? = nil
    var entries: [PersonalCartEntryToken] { captures.map(\.entry.token) }
}

/// A chosen entry preparation left in the cart, and why (SHOPPING-362, SHOPPING-484).
struct PersonalCheckoutSkip: Codable, Equatable, Sendable {
    enum Reason: String, Codable, Sendable {
        /// Neither a live request nor a purchase notice.
        case unavailable
        /// The entry's catalog identity or purchase-rule stores can't be resolved in this home.
        case purchaseRulesNeedReview
        /// A store was chosen (the Watch) and the entry's rules don't allow it there.
        case notSoldAtStore

        var error: PersonalCartError {
            switch self {
            case .unavailable: .unavailable
            case .purchaseRulesNeedReview: .purchaseRulesNeedReview
            case .notSoldAtStore: .notSoldAtStore
            }
        }
    }

    let title: String
    let reason: Reason
}

struct PersonalCheckoutOutcome: Codable, Equatable, Sendable {
    let operationID: UUID
    let purchasedNeedIDs: Set<UUID>
    let skippedNeedIDs: Set<UUID>
    /// The household can't be updated now, so it learns of this later. Deferred
    /// publication that isn't held is not pending: the outbox runs it shortly.
    let pendingPublication: Bool
    var purchasedCount: Int { purchasedNeedIDs.count }
    var skippedCount: Int { skippedNeedIDs.count }
}

/// A saved checkout's household receipts, including those of its restores.
enum PersonalPublicationState: Equatable, Sendable {
    case published
    /// Waiting for the checkout outbox.
    case pending
    /// Waiting for a local fact to change, such as lost access or a native verification.
    case held
    /// Will never be published; kept privately on this account. `undoOnly` when the
    /// checkout itself was published and only a later undo of it will not be.
    case notSent(HomeEffectNotSentReason, undoOnly: Bool = false)
}

/// Why an effect will never be published. A loss of access recorded after the work
/// was saved never clears; a rejoin never authorizes it.
enum HomeEffectNotSentReason: Equatable, Sendable {
    case homeDeleted
    /// Saved with no membership grant after a loss was recorded; a rejoin never covers it.
    case savedWithoutAccess
    /// The shopper left the home.
    case leftHome
    /// The owner removed the shopper, or the kind of loss isn't known.
    case lostAccess
}

struct PersonalCheckoutHistoryEntry: Identifiable, Equatable, Sendable {
    let id: UUID
    let createdAt: Date
    let entries: [PersonalCartEntrySnapshot]
    let storeName: String?
    let restored: Bool
    let restoredNeedIDs: Set<UUID>
    let publication: PersonalPublicationState
    var pendingPublication: Bool { publication != .published }
}

struct PersonalCartPresenceSnapshot: Equatable, Sendable {
    let needID: UUID
    let shopperID: UUID
    let quantity: Int64?
}

enum PersonalCartError: Error, Equatable, LocalizedError {
    case accountChanged, unavailable, scopeChanged, staleEntry, invalidQuantity
    case reusedOperationID, corruptRecord, incompleteImport, purchasedNoticeRequired, permissionDenied, quarantined
    case purchaseRulesNeedReview, notSoldAtStore, alreadyRestored
    /// Old cart entry review conflicts (SHOPPING-422).
    case legacyClaimedByAnotherShopper, legacyAlreadyClaimed, legacyAlreadyDiscarded

    var errorDescription: String? {
        switch self {
        case .accountChanged: return "Your account changed. Reopen your cart after account setup."
        case .quarantined: return "This change is retained privately and will not be sent to the home from an earlier membership."
        case .unavailable: return "This item is no longer available. Your saved cart is retained."
        case .scopeChanged: return "The shopping scope changed. Review the cart again."
        case .staleEntry: return "This cart entry changed. Review it and try again."
        case .invalidQuantity: return "Quantity must be between 1 and 99, or unspecified."
        case .reusedOperationID: return "This action identifier was already used for a different action."
        case .corruptRecord: return "Some cart records conflict. Your saved data has been retained."
        case .incompleteImport: return "Cart changes are still arriving. Try again after synchronization."
        case .purchasedNoticeRequired: return "This item was already purchased. Choose Buy anyway to continue."
        case .permissionDenied: return "Household changes are unavailable. Your personal cart is retained."
        case .purchaseRulesNeedReview: return "This item’s purchase rules need review. Your cart entry is kept."
        case .notSoldAtStore: return "This item can’t be bought at the selected store. Your cart entry is kept."
        case .alreadyRestored: return "This purchase was already restored."
        case .legacyClaimedByAnotherShopper: return "Another shopper already claimed this entry."
        case .legacyAlreadyClaimed: return "This entry was already claimed."
        case .legacyAlreadyDiscarded: return "This entry's old cart status was already discarded."
        }
    }
}

struct PersonalCartScopeSnapshot: Equatable, Hashable, Sendable {
    let householdID: UUID
    let listID: UUID
}
