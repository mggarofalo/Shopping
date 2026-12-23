import CoreData

/// A home's demand log, decoded once: each need's causal evidence and the needs a
/// later need replaced.
struct HouseholdDemandEvidence {
    /// The demand events recorded for each need. A need with none has no entry.
    let byNeed: [UUID: Set<UUID>]
    /// Needs that a later need names as replaced.
    let superseded: Set<UUID>
    let eventCount: Int

    static let none = HouseholdDemandEvidence(byNeed: [:], superseded: [], eventCount: 0)

    private init(byNeed: [UUID: Set<UUID>], superseded: Set<UUID>, eventCount: Int) {
        self.byNeed = byNeed
        self.superseded = superseded
        self.eventCount = eventCount
    }

    init(householdID: UUID, reading: HouseholdImportReading = .complete, in context: NSManagedObjectContext) throws {
        let events = try PersonalCartRepository.sharedValues(HouseholdDemandEvent.self, kind: "demand",
            householdID: householdID, reading: reading, in: context)
        var byNeed: [UUID: Set<UUID>] = [:]
        var superseded: Set<UUID> = []
        for event in events.values {
            byNeed[event.needID, default: []].insert(event.id)
            superseded.formUnion(event.replaces)
        }
        self.init(byNeed: byNeed, superseded: superseded, eventCount: events.count)
    }

    /// The need's demand evidence; empty when no demand record names it.
    subscript(needID: UUID) -> Set<UUID> { byNeed[needID] ?? [] }
}

/// Reads the demand log on first use, so a command that never needs it can never
/// fail on it, and reads it once however many needs the command asks about.
struct LazyHouseholdDemandEvidence {
    let householdID: UUID
    let reading: HouseholdImportReading
    private var loaded: HouseholdDemandEvidence?

    init(householdID: UUID, reading: HouseholdImportReading) {
        self.householdID = householdID
        self.reading = reading
    }

    mutating func evidence(needID: UUID, in context: NSManagedObjectContext) throws -> Set<UUID> {
        if let loaded { return loaded[needID] }
        let evidence = try HouseholdDemandEvidence(householdID: householdID, reading: reading, in: context)
        loaded = evidence
        return evidence[needID]
    }
}

/// What a home's household records say about demand and purchases, from one fetch
/// and decode of each kind. A read builds one and asks it about every need, rather
/// than decoding the logs again for each receipt.
struct HouseholdDemandLedger {
    /// Receipts that no retraction names.
    let purchases: [HouseholdPurchaseEvent]
    let demand: HouseholdDemandEvidence

    /// Reads receipts, then retractions, then demand, whether or not any receipt
    /// exists: in `.complete` mode a record still importing fails the read.
    init(householdID: UUID, reading: HouseholdImportReading = .complete, in context: NSManagedObjectContext) throws {
        let signposter = PersonalCartService.signposter
        let state = signposter.beginInterval("Demand ledger read")
        var counts = (receipts: -1, demand: -1)
        defer { signposter.endInterval("Demand ledger read", state, "receipts=\(counts.receipts) demand=\(counts.demand)") }
        let receipts = try PersonalCartRepository.sharedValues(HouseholdPurchaseEvent.self, kind: "purchase",
            householdID: householdID, reading: reading, in: context)
        let retractions = try PersonalCartRepository.sharedValues(HouseholdRetractionEvent.self, kind: "retraction",
            householdID: householdID, reading: reading, in: context)
        let retracted = retractions.values.reduce(into: Set<UUID>()) { $0.formUnion($1.receiptIDs) }
        purchases = receipts.values.filter { !retracted.contains($0.id) }
        demand = try HouseholdDemandEvidence(householdID: householdID, reading: reading, in: context)
        counts = (purchases.count, demand.eventCount)
    }
}

/// Whether the purchase rules a checkout captured still hold, for many captures
/// from one fetch of their needs.
struct CapturedPurchaseRules {
    private let needs: [UUID: [Need]]

    init(for captures: [PersonalCheckoutCapture], in context: NSManagedObjectContext) throws {
        guard !captures.isEmpty else { needs = [:]; return }
        let request = Need.fetchRequest()
        request.predicate = NSPredicate(format: "id IN %@", Set(captures.map(\.entry.needID)))
        request.relationshipKeyPathsForPrefetching = ["list", "list.household", "item", "item.stores", "oneTimeStores"]
        needs = Dictionary(grouping: try context.cartFetch(request), by: \.id)
    }

    /// True when exactly one need has the captured identity, list and home, and its
    /// rules have the captured content.
    func match(_ capture: PersonalCheckoutCapture) -> Bool {
        let scoped = (needs[capture.entry.needID] ?? []).filter {
            $0.list?.id == capture.entry.listID && $0.list?.household?.id == capture.entry.householdID
        }
        guard scoped.count == 1 else { return false }
        return PersonalCartSnapshotBuilder.rulesMatch(captured: capture.purchaseRuleEvidence, need: scoped[0])
    }
}
