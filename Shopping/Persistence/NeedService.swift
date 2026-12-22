import CoreData
import os

// Core Data work and the JSON coders are accessed only from the serial writer context.
final class NeedService: @unchecked Sendable {
    // Internal, not private, so the `NeedService+*.swift` extension files share them.
    // Only those files may use them; other code goes through NeedService commands.
    static let unsetImportedID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    let persistence: PersistenceController
    let commandAuthority: UICommandAuthority?
    /// Reads the fulfilled-needs rules on every check inside a command instead of once.
    /// The reference that tests compare the shared read with; the app never sets it.
    let rereadsFulfilledNeeds: Bool
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()

    init(persistence: PersistenceController, commandAuthority: UICommandAuthority? = nil,
         rereadsFulfilledNeeds: Bool = false) {
        self.persistence = persistence
        self.commandAuthority = commandAuthority
        self.rereadsFulfilledNeeds = rereadsFulfilledNeeds
    }

    /// One command's shared read of the fulfilled-needs rules, on that command's context.
    func commandFulfilledNeeds(in context: NSManagedObjectContext) -> CommandFulfilledNeeds {
        CommandFulfilledNeeds(persistence: persistence, context: context, rereads: rereadsFulfilledNeeds)
    }

    func scoped(to authority: UICommandAuthority) -> NeedService {
        NeedService(persistence: persistence, commandAuthority: authority,
                    rereadsFulfilledNeeds: rereadsFulfilledNeeds)
    }

    func readOnWriter<T>(_ body: @escaping (NSManagedObjectContext) throws -> T) throws -> T {
        var result: Result<T, Error>!
        persistence.writer.performAndWait {
            self.persistence.writer.reset()
            result = Result { try body(self.persistence.writer) }
        }
        return try result.get()
    }

    /// Screen projections read committed rows on their own context. They must not queue
    /// behind launch sync, history merges or commands that hold the writer.
    func readCommitted<T>(_ body: @escaping (NSManagedObjectContext) throws -> T) throws -> T {
        let context = persistence.container.newBackgroundContext()
        var result: Result<T, Error>!
        context.performAndWait { result = Result { try body(context) } }
        return try result.get()
    }

    func write<T>(_ body: @escaping (NSManagedObjectContext) throws -> T) throws -> T {
        let commandSignpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
        os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Persistence command", signpostID: commandSignpostID)
        defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Persistence command", signpostID: commandSignpostID) }
        var result: Result<T, Error>!
        persistence.writer.performAndWait {
            result = Result { try self.performWrite(body) }
        }
        return try result.get()
    }

    func write<T>(_ body: @escaping (NSManagedObjectContext) throws -> T) async throws -> T {
        let commandSignpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
        os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Persistence command", signpostID: commandSignpostID)
        defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Persistence command", signpostID: commandSignpostID) }
        return try await persistence.writer.perform { try self.performWrite(body) }
    }

    private func performWrite<T>(_ body: (NSManagedObjectContext) throws -> T) throws -> T {
        try commandAuthority?.validate()
        let accountSession = try persistence.personalCartSessionProvider?.currentSession()
        guard accountSession?.accountBinding == persistence.personalCartInitialBinding else {
            throw PersonalCartError.accountChanged
        }
        persistence.writer.reset()
        do {
            let value = try body(persistence.writer)
            if persistence.writer.hasChanges {
                let saveSignpostID = OSSignpostID(log: ShoppingPerformanceTrace.log)
                os_signpost(.begin, log: ShoppingPerformanceTrace.log, name: "Core Data save", signpostID: saveSignpostID)
                defer { os_signpost(.end, log: ShoppingPerformanceTrace.log, name: "Core Data save", signpostID: saveSignpostID) }
                guard try persistence.personalCartSessionProvider?.currentSession() == accountSession else {
                    throw PersonalCartError.accountChanged
                }
                try persistence.prepareForSave(persistence.writer)
                try commandAuthority?.validate()
                try persistence.writer.save()
                if persistence.shareAssociationJournal != nil {
                    NotificationCenter.default.post(
                        name: PersistenceController.pendingShareAssociation,
                        object: persistence
                    )
                }
            }
            return value
        } catch {
            persistence.writer.rollback()
            throw error
        }
    }
}
