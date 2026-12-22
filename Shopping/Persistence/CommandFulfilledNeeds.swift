import CoreData

/// The fulfilled needs one command sees. Each rule is read once per home and shared by
/// every check in the command, so a batch add costs the same reads as a single add.
///
/// Valid only inside one `write` or read closure, and only while that closure writes no
/// demand, purchase or checkout record. The add commands change needs and leave those
/// records to the save, so the save journal reads the rules again for itself.
final class CommandFulfilledNeeds {
    enum Rule: Hashable {
        /// Mutations and dedupe: an own checkout counts only while this device may publish it.
        case household
        /// What this shopper sees: their own checkouts leave at once, verified or not.
        case shopper
    }

    private struct Key: Hashable {
        let rule: Rule
        let householdID: UUID
    }

    private let persistence: PersistenceController
    private let context: NSManagedObjectContext
    private let rereads: Bool
    private var known: [Key: Set<UUID>] = [:]

    /// `rereads` reads the rule on every ask, as each check did before the commands shared one read.
    init(persistence: PersistenceController, context: NSManagedObjectContext, rereads: Bool = false) {
        self.persistence = persistence
        self.context = context
        self.rereads = rereads
    }

    func needIDs(_ rule: Rule, householdID: UUID) throws -> Set<UUID> {
        let key = Key(rule: rule, householdID: householdID)
        if !rereads, let needIDs = known[key] { return needIDs }
        let needIDs = switch rule {
        case .household:
            try PersonalDemandProjection.fulfilledNeedIDs(householdID: householdID, persistence: persistence, in: context)
        case .shopper:
            try PersonalDemandProjection.shopperFulfilledNeedIDs(householdID: householdID, persistence: persistence,
                                                                 in: context)
        }
        known[key] = needIDs
        return needIDs
    }
}
