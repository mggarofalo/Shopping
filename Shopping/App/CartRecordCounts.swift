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

    /// The store names the kinds and counts each one, so no record is loaded: this runs at
    /// every launch. There is no GROUP BY because the in-memory store used in previews and
    /// tests has none; a store that ignores the distinct request only repeats a kind, which
    /// the set absorbs.
    private static func countsByKind(entity: String, in context: NSManagedObjectContext) throws -> [String: Int] {
        let kinds = NSFetchRequest<NSDictionary>(entityName: entity)
        kinds.resultType = .dictionaryResultType
        kinds.propertiesToFetch = ["kind"]
        kinds.returnsDistinctResults = true
        var counts: [String: Int] = [:]
        for kind in Set(try context.fetch(kinds).compactMap { $0["kind"] as? String }) {
            let records = NSFetchRequest<NSManagedObject>(entityName: entity)
            records.predicate = NSPredicate(format: "kind == %@", kind)
            counts[kind] = try context.count(for: records)
        }
        return counts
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
