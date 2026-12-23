import CoreData

enum HouseholdDemandProjection {
    /// Needs a later need replaced, plus needs with a live receipt whose captured
    /// demand evidence and purchase rules still hold.
    static func fulfilledNeedIDs(householdID: UUID, in context: NSManagedObjectContext) throws -> Set<UUID> {
        try fulfilledNeedIDs(HouseholdDemandLedger(householdID: householdID, in: context), in: context)
    }

    static func fulfilledNeedIDs(_ ledger: HouseholdDemandLedger, in context: NSManagedObjectContext) throws -> Set<UUID> {
        ledger.demand.superseded.union(try fulfilled(ledger.purchases.map(\.capture), demand: ledger.demand, in: context))
    }

    /// The needs of the captures whose demand evidence is still the need's whole
    /// evidence and whose purchase rules still match.
    static func fulfilled(_ captures: [PersonalCheckoutCapture], demand: HouseholdDemandEvidence,
                          in context: NSManagedObjectContext) throws -> Set<UUID> {
        let current = captures.filter { demand[$0.entry.needID] == $0.demandEvidence }
        let rules = try CapturedPurchaseRules(for: current, in: context)
        return Set(current.filter(rules.match).map(\.entry.needID))
    }
}
