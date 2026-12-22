import CoreData

/// How many household and private cart records a store holds, by kind. Purchase history
/// is never trimmed, so these sizes say how much every history read has to decode.
struct CartRecordCounts: Equatable {
    let household: [String: Int]
    let personal: [String: Int]

    init(in context: NSManagedObjectContext) throws {
        household = try Self.countsByKind(entity: "HouseholdCartRecord", in: context)
        personal = try Self.countsByKind(entity: "PersonalCartRecord", in: context)
    }

    var summary: String {
        func list(_ counts: [String: Int]) -> String {
            counts.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
        }
        return "household[\(list(household))] personal[\(list(personal))]"
    }

    /// Counted here, not by the store: the in-memory store used in previews and tests has no GROUP BY.
    private static func countsByKind(entity: String, in context: NSManagedObjectContext) throws -> [String: Int] {
        let request = NSFetchRequest<NSManagedObject>(entityName: entity)
        request.propertiesToFetch = ["kind"]
        return try context.fetch(request).reduce(into: [:]) { counts, record in
            guard let kind = record.value(forKey: "kind") as? String else { return }
            counts[kind, default: 0] += 1
        }
    }
}

extension PersistenceController {
    /// One `Launch` line with the store's record counts, read off the main actor and off the writer.
    func reportLaunchRecordCounts() {
        container.performBackgroundTask { context in
            guard let counts = try? CartRecordCounts(in: context) else { return }
            ShoppingPerformanceTrace.launchEvent("Record counts", counts.summary)
        }
    }
}
