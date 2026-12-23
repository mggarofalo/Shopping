import CoreData
import os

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
    private var known: [Key: Set<UUID>] = [:]

    init(persistence: PersistenceController, context: NSManagedObjectContext) {
        self.persistence = persistence
        self.context = context
    }

    func needIDs(_ rule: Rule, householdID: UUID) throws -> Set<UUID> {
        let key = Key(rule: rule, householdID: householdID)
        if let needIDs = known[key] {
            #if DEBUG
            Self.audit.withLock { audit in
                guard audit != nil else { return }
                audit?.shared += 1
                if (try? read(rule, householdID: householdID)) != needIDs { audit?.stale += 1 }
            }
            #endif
            return needIDs
        }
        let needIDs = try read(rule, householdID: householdID)
        known[key] = needIDs
        return needIDs
    }

    private func read(_ rule: Rule, householdID: UUID) throws -> Set<UUID> {
        switch rule {
        case .household:
            try PersonalDemandProjection.fulfilledNeedIDs(householdID: householdID, persistence: persistence, in: context)
        case .shopper:
            try PersonalDemandProjection.shopperFulfilledNeedIDs(householdID: householdID, persistence: persistence,
                                                                 in: context)
        }
    }

    #if DEBUG
    /// How many answers came from the shared read, and how many of those a fresh read
    /// of the rule, made at that moment on the same context, would have answered otherwise.
    struct Audit: Equatable {
        var shared = 0
        var stale = 0
    }

    /// Nil unless a test is auditing. While set, every shared answer is checked against
    /// a fresh read, which is the proof that sharing the read changes no command.
    static let audit = OSAllocatedUnfairLock<Audit?>(initialState: nil)
    #endif
}
