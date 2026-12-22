import CoreData

/// Owner-private accepted intents participate before shared publication, on the caller's context.
/// Never enters another writer transaction or resets a context during NeedService mutations.
enum PersonalDemandProjection {
    /// The household rule, which feeds replacement lineage: an own checkout counts
    /// only while this device may publish it.
    static func fulfilledNeedIDs(householdID: UUID, persistence: PersistenceController,
                                 in context: NSManagedObjectContext, session explicitSession: ShopperSession? = nil) throws -> Set<UUID> {
        try fulfilledNeedIDs(householdID: householdID, persistence: persistence, in: context,
                             session: explicitSession, counting: .mayPublish)
    }

    /// The shopper's own groceries and cart: an own checkout counts at once, even
    /// before native verification, while the durable ledger still authorizes it.
    static func shopperFulfilledNeedIDs(householdID: UUID, persistence: PersistenceController,
                                        in context: NSManagedObjectContext, session explicitSession: ShopperSession? = nil) throws -> Set<UUID> {
        try fulfilledNeedIDs(householdID: householdID, persistence: persistence, in: context,
                             session: explicitSession, counting: .authorized)
    }

    /// The shopper rule over a complete household read the caller already made in
    /// this transaction.
    static func shopperFulfilledNeedIDs(ledger: HouseholdDemandLedger, householdID: UUID, persistence: PersistenceController,
                                        in context: NSManagedObjectContext, session: ShopperSession) throws -> Set<UUID> {
        try fulfilledNeedIDs(householdID: householdID, persistence: persistence, in: context,
                             session: session, counting: .authorized, ledger: ledger)
    }

    private static func fulfilledNeedIDs(householdID: UUID, persistence: PersistenceController,
                                         in context: NSManagedObjectContext, session explicitSession: ShopperSession?,
                                         counting rule: OwnCheckoutAuthorization.Rule,
                                         ledger: HouseholdDemandLedger? = nil) throws -> Set<UUID> {
        let ledger = try ledger ?? HouseholdDemandLedger(householdID: householdID, in: context)
        var fulfilled = try HouseholdDemandProjection.fulfilledNeedIDs(ledger, in: context)
        guard let provider = persistence.personalCartSessionProvider else { return fulfilled }
        let session = try explicitSession ?? provider.currentSession()
        if explicitSession == nil && session.accountBinding != persistence.personalCartInitialBinding {
            throw PersonalCartError.accountChanged
        }
        let repository = PersonalCartRepository(persistence: persistence, context: context, session: session)
        let intents = try repository.values(PersonalCheckoutIntent.self, kind: "checkout")
        let restores = try repository.values(PersonalRestoreIntent.self, kind: "restore")
        let restored = restores.values.reduce(into: [UUID: Set<UUID>]()) {
            $0[$1.checkoutID, default: []].formUnion($1.restoredNeedIDs)
        }
        var authorization = OwnCheckoutAuthorization(repository: repository, householdID: householdID, rule: rule)
        var captures: [PersonalCheckoutCapture] = []
        for (id, intent) in intents where intent.token.householdID == householdID {
            guard try authorization.counts(intent) else { continue }
            let restoredNeedIDs = restored[id] ?? []
            captures += intent.token.captures.filter {
                intent.accepted.contains($0.entry.needID) && !restoredNeedIDs.contains($0.entry.needID)
            }
        }
        fulfilled.formUnion(try HouseholdDemandProjection.fulfilled(captures, demand: ledger.demand, in: context))
        return fulfilled
    }
}
