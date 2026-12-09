import Foundation

// Presentation values only. The service owns eligibility, ordering, identity and authorization.
struct WatchStore: Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
    var mustBuyCount = 0
    var canBuyCount = 0
}

struct WatchItemSection: Identifiable, Equatable {
    let id: String
    let title: String
    var items: [WatchShoppingItem]
    var categoryRank = 0
    var categoryOrder: Int64 = 0
}

struct WatchShoppingItem: Identifiable, Equatable {
    // Stable presentation identity, including orphaned cart memberships.
    var id: String
    var commandToken: String
    let name: String
    var quantity: Int?
    let rule: WatchPurchaseRule?
    var isInOwnCart: Bool
    var isUrgent = false
    var notes = ""
    var isOneTime = false
    var otherCarts: [WatchCartPresence] = []
    var purchasedNotice: String?
    var unavailableReason: String?
    var needID: String?
    var occurrenceID: String { needID ?? id }
    /// This device's own local save of the row's last edit hasn't returned yet.
    var isSavePending = false
    var isAddUnconfirmed = false
    /// Where a removed cart row goes; nil when removal takes it off both lists.
    var listReturn: WatchListReturn?
    var canAdd = false
    var canRemove = false
    var canChangeQuantity = false
    var canBuyAnyway = false
    /// A cart row checkout captures: nothing to acknowledge or resolve first.
    var isCheckoutReady: Bool { isInOwnCart && purchasedNotice == nil && unavailableReason == nil }

    /// The grocery row a pending remove shows at once. It isn't addable until the
    /// remove's own receipt mints an Add token, which replaces it. An unconfirmed
    /// remove says so rather than showing as still saving.
    func returnedToList(unconfirmed: Bool) -> WatchShoppingItem? {
        guard isInOwnCart, let listReturn else { return nil }
        var row = self
        row.id = occurrenceID
        row.isInOwnCart = false
        row.quantity = listReturn.quantity
        row.purchasedNotice = nil
        row.unavailableReason = nil
        row.listReturn = nil
        row.isSavePending = true
        row.isAddUnconfirmed = unconfirmed
        row.canAdd = false
        row.canRemove = false
        row.canChangeQuantity = false
        row.canBuyAnyway = false
        return row
    }

    var accessibilityValue: String {
        [quantity.map { "Quantity \($0)" }, rule?.title,
         isUrgent ? "Urgent" : nil,
         isAddUnconfirmed ? "Cart update not yet confirmed" : isSavePending ? "Saving your cart" : isInOwnCart ? "In your cart" : nil,
         otherCarts.isEmpty ? nil : "Also in another shopper’s cart",
         purchasedNotice, unavailableReason]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

/// A cart row that returns to groceries when removed, with the need's quantity.
struct WatchListReturn: Equatable {
    let quantity: Int?
}

enum WatchPurchaseRule: Equatable {
    case onlyHere, canBuyHere

    var symbol: String { self == .onlyHere ? "lock.fill" : "lock.open.fill" }
    var title: String { self == .onlyHere ? "Only buy here" : "Can buy here" }
}

struct WatchCartPresence: Identifiable, Equatable {
    let id: String
    let quantity: Int?
}

struct WatchShoppingSnapshot: Equatable {
    enum Availability: Equatable {
        case ready
        case loading
        case setupRequired(String)
        case unavailable(String)
    }

    // Opaque account/household authorization epoch. Stable across ordinary imports.
    var authorityID: String?
    var availability: Availability = .loading
    var homeName: String?
    var stores: [WatchStore] = []
    var selectedStoreID: UUID?
    var grocerySections: [WatchItemSection] = []
    var cartSections: [WatchItemSection] = []
    var recentCheckouts: [WatchRecoveryOperation] = []
    var canCheckout = false
    // Observed status, not inferred from phone reachability. Offline does not disable commands.
    var statusMessage: String?
    var syncStatus = WatchSyncStatus()
    /// Why the groceries list is empty when no store's groceries can be shown.
    var groceriesUnavailableReason: String?

    var selectedStore: WatchStore? { stores.first { $0.id == selectedStoreID } }
    var cartCount: Int { cartSections.reduce(0) { $0 + $1.items.count } }
    /// The service's rows decide checkout, so a local receipt keeps it current.
    var hasCheckoutRows: Bool {
        selectedStoreID != nil && cartSections.contains { $0.items.contains(where: \.isCheckoutReady) }
    }
    var cartCountText: String { "\(cartCount) \(cartCount == 1 ? "item" : "items")" }
    func item(id: String) -> WatchShoppingItem? {
        (cartSections + grocerySections).lazy.flatMap(\.items).first { $0.id == id || $0.needID == id }
    }

    /// Moves one occurrence into the list its row belongs to, or removes it. Local
    /// receipts and pending intents use this, so neither needs a full read to show.
    mutating func replaceItem(occurrenceID: String, with item: WatchShoppingItem?, section: WatchItemSection?) {
        grocerySections = Self.removing(occurrenceID, from: grocerySections)
        cartSections = Self.removing(occurrenceID, from: cartSections)
        if let item, let section {
            if item.isInOwnCart {
                cartSections = Self.inserting(item, in: section, into: cartSections)
            } else {
                grocerySections = Self.inserting(item, in: section, into: grocerySections)
            }
        }
        canCheckout = hasCheckoutRows
    }

    private static func removing(_ occurrenceID: String, from sections: [WatchItemSection]) -> [WatchItemSection] {
        sections.compactMap { section in
            var section = section
            section.items.removeAll { $0.occurrenceID == occurrenceID }
            return section.items.isEmpty ? nil : section
        }
    }

    // The service's category rank, Settings order and name order.
    private static func inserting(_ item: WatchShoppingItem, in section: WatchItemSection,
                                  into sections: [WatchItemSection]) -> [WatchItemSection] {
        var sections = sections
        if let index = sections.firstIndex(where: { $0.id == section.id }) {
            sections[index].items.append(item)
            sections[index].items.sort {
                let comparison = $0.name.localizedStandardCompare($1.name)
                return comparison == .orderedSame ? $0.occurrenceID < $1.occurrenceID : comparison == .orderedAscending
            }
        } else {
            var group = section
            group.items = [item]
            sections.append(group)
        }
        return sections.sorted {
            if $0.categoryRank != $1.categoryRank { return $0.categoryRank < $1.categoryRank }
            if $0.categoryOrder != $1.categoryOrder { return $0.categoryOrder < $1.categoryOrder }
            return $0.id < $1.id
        }
    }
}

enum WatchShoppingCommand: Equatable {
    // Tokens are minted/revalidated by the service. No caller-selected shopper identity.
    case add(token: String, quantity: Int?)
    case remove(token: String)
    case setQuantity(token: String, quantity: Int?)
    case buyAnyway(token: String)
}

struct WatchCheckoutPreview: Identifiable, Equatable {
    let id: UUID
    let token: String
    let storeName: String
    let rows: [WatchCheckoutRow]
    var itemCountText: String { "\(rows.count) \(rows.count == 1 ? "item" : "items")" }
}

struct WatchCheckoutRow: Identifiable, Equatable {
    let id: String
    let name: String
    let quantity: Int?
}

struct WatchRecoveryOperation: Identifiable, Equatable {
    let id: UUID
    let token: String
    let storeName: String
    let summary: String
    let canRestore: Bool
}

extension WatchRecoveryOperation {
    /// `Recently cleared` copy: what was bought, then whether the home has it yet.
    static func summary(purchasedCount: Int, restored: Bool, publication: PersonalPublicationState) -> String {
        let base = restored ? "Purchase restored" : "\(purchasedCount) purchased"
        switch publication {
        case .published: return base
        case .pending, .held: return restored ? base : base + " · Sync pending"
        case .notSent(let reason, let undoOnly):
            let cause = switch reason {
            case .homeDeleted: "Home deleted"
            case .savedWithoutAccess: "saved without access"
            case .leftHome: "you left this Home"
            case .lostAccess: "access lost"
            }
            return base + " · \(undoOnly ? "Undo not sent" : "Not sent"): \(cause)"
        }
    }
}

struct WatchActionResult: Identifiable, Equatable {
    let id: UUID
    let title: String
    let message: String
    let skippedNames: [String]
    let snapshot: WatchShoppingSnapshot
}

// One presentation owner prevents results competing with checkout/store sheets.
enum WatchShoppingSheet: Identifiable {
    case stores
    case checkout(WatchCheckoutPreview)
    case result(WatchActionResult)

    var id: String {
        switch self {
        case .stores: "stores"
        case .checkout(let preview): "checkout.\(preview.id)"
        case .result(let result): "result.\(result.id)"
        }
    }
}

/// Feedback from the Watch session. `WatchShoppingSession` owns when each kind clears:
/// - every kind clears on explicit dismissal, when a new edit or command is accepted,
///   and when the cart authority changes;
/// - `info`, `busy` and `uncertain` belong to the scope that produced them, so a
///   store change or an unavailable snapshot clears them;
/// - `uncertain` is replaced once a read resolves the uncertainty;
/// - `failure` survives unrelated snapshots and background reads until dismissed.
enum WatchNotice: Equatable {
    /// An outcome worth reporting that is not a failure.
    case info(String)
    /// A command was refused because another one is still finishing.
    case busy(String)
    /// An edit may or may not have been saved, or later edits were canceled. The cart needs checking.
    case uncertain(String)
    /// An operation failed.
    case failure(String)

    var message: String {
        switch self {
        case .info(let message), .busy(let message), .uncertain(let message), .failure(let message): message
        }
    }
    var title: String {
        switch self {
        case .info: "Cart changed"
        case .busy: "Still finishing"
        case .uncertain: "Check your cart"
        case .failure: "Couldn’t update Shopping"
        }
    }

    /// Informational or busy feedback that a real failure may replace.
    var isTransient: Bool {
        switch self {
        case .info, .busy: true
        case .uncertain, .failure: false
        }
    }

    /// Whether this notice belongs to the store and availability that produced it.
    var isScoped: Bool {
        guard case .failure = self else { return true }
        return false
    }
}

/// Whether checkout and restore can run, derived from the session's in-flight work.
enum WatchCommandAvailability: Equatable {
    case available
    /// Cart edits are still saving.
    case savingEdits
    /// A cart edit could not be confirmed. A read must resolve it first.
    case unconfirmedEdits
    /// A scope change, checkout or recovery reserves the session.
    case busy
}
