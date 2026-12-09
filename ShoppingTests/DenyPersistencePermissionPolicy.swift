import CoreData
@testable import Shopping

/// Refuses every save that changes anything, as a home the shopper can't write to.
struct DenyPersistencePermissionPolicy: PersistencePermissionPolicy {
    func validateChanges(in context: NSManagedObjectContext, controller: PersistenceController) throws {
        guard !context.insertedObjects.isEmpty || !context.updatedObjects.isEmpty || !context.deletedObjects.isEmpty else { return }
        throw PersistencePermissionError.updateDenied
    }
}
