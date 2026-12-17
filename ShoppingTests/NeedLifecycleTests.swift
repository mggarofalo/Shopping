import CoreData
import Testing

@testable import Shopping

@Suite("Need lifecycle transitions", .tags(.unit))
struct NeedLifecycleTests {
    private let operation = UUID()

    @Test("Stored attributes read as one of three states")
    func storedAttributesReadAsState() {
        #expect(NeedLifecycle(archived: false, clearOperationID: nil, revision: 3).state == .active)
        #expect(NeedLifecycle(archived: true, clearOperationID: operation, revision: 3).state ==
            .cleared(operationID: operation))
        #expect(NeedLifecycle(archived: true, clearOperationID: nil, revision: 3).state == .archived)
    }

    @Test("An active record that still names a clear operation reads as active and loses it")
    func strayClearOperationReadsActive() throws {
        let stray = NeedLifecycle(archived: false, clearOperationID: operation, revision: 3)
        #expect(stray.isActive)
        #expect(stray.clearOperationID == nil)
        let edited = try stray.edited()
        #expect(edited.clearOperationID == nil)
        #expect(edited.archived == false)
    }

    @Test("New needs start active at revision zero")
    func newNeedsStartActive() {
        #expect(NeedLifecycle.new.isActive)
        #expect(NeedLifecycle.new.revision == 0)
        #expect(NeedLifecycle.new.clearOperationID == nil)
    }

    @Test("Edit advances an active need and refuses any other state")
    func editTransition() throws {
        let edited = try NeedLifecycle(archived: false, clearOperationID: nil, revision: 4).edited()
        #expect(edited == NeedLifecycle(archived: false, clearOperationID: nil, revision: 5))
        #expect(throws: NeedLifecycle.Rejection.notActive) {
            try NeedLifecycle(archived: true, clearOperationID: operation, revision: 4).edited()
        }
        #expect(throws: NeedLifecycle.Rejection.notActive) {
            try NeedLifecycle(archived: true, clearOperationID: nil, revision: 4).edited()
        }
        #expect(throws: NeedLifecycle.Rejection.revisionExhausted) {
            try NeedLifecycle(archived: false, clearOperationID: nil, revision: .max).edited()
        }
    }

    @Test("Clear needs an active need at the captured revision with room to undo")
    func clearTransition() throws {
        let active = NeedLifecycle(archived: false, clearOperationID: nil, revision: 4)
        let cleared = try active.cleared(by: operation, expectedRevision: 4)
        #expect(cleared == NeedLifecycle(archived: true, clearOperationID: operation, revision: 5))
        #expect(cleared.archived)
        #expect(cleared.clearOperationID == operation)
        #expect(throws: NeedLifecycle.Rejection.revisionChanged) {
            try active.cleared(by: operation, expectedRevision: 3)
        }
        #expect(throws: NeedLifecycle.Rejection.notActive) {
            try cleared.cleared(by: UUID(), expectedRevision: 5)
        }
        let noUndoRoom = NeedLifecycle(archived: false, clearOperationID: nil, revision: .max - 1)
        #expect(throws: NeedLifecycle.Rejection.revisionExhausted) {
            try noUndoRoom.cleared(by: operation, expectedRevision: .max - 1)
        }
        let lastClearable = NeedLifecycle(archived: false, clearOperationID: nil, revision: .max - 2)
        #expect(try lastClearable.cleared(by: operation, expectedRevision: .max - 2).revision == .max - 1)
    }

    @Test("Undo restores only the operation's own untouched clear")
    func restoreTransition() throws {
        let cleared = try NeedLifecycle(archived: false, clearOperationID: nil, revision: 4)
            .cleared(by: operation, expectedRevision: 4)
        let restored = try cleared.restored(from: operation, capturedRevision: 4)
        #expect(restored == NeedLifecycle(archived: false, clearOperationID: nil, revision: 6))
        #expect(throws: NeedLifecycle.Rejection.notRestorable) {
            try cleared.restored(from: UUID(), capturedRevision: 4)
        }
        #expect(throws: NeedLifecycle.Rejection.revisionChanged) {
            try cleared.restored(from: operation, capturedRevision: 3)
        }
        #expect(throws: NeedLifecycle.Rejection.notRestorable) {
            try restored.restored(from: operation, capturedRevision: 4)
        }
        #expect(throws: NeedLifecycle.Rejection.notRestorable) {
            try NeedLifecycle(archived: true, clearOperationID: nil, revision: 5)
                .restored(from: operation, capturedRevision: 4)
        }
        #expect(throws: NeedLifecycle.Rejection.revisionExhausted) {
            try NeedLifecycle(archived: true, clearOperationID: operation, revision: .max)
                .restored(from: operation, capturedRevision: .max - 1)
        }
    }

    @Test("Active-need predicate keeps the caller's terms and excludes archived needs")
    func activePredicateComposes() {
        let predicate = NeedLifecycle.activeNeeds(matching: NSPredicate(format: "title == %@", "Milk"))
        #expect(predicate.evaluate(with: ["title": "Milk", "archived": false]))
        #expect(!predicate.evaluate(with: ["title": "Milk", "archived": true]))
        #expect(!predicate.evaluate(with: ["title": "Eggs", "archived": false]))
    }
}

@Suite("Need lifecycle through NeedService", .tags(.integration, .persistence))
struct NeedLifecycleServiceTests {
    @Test("Editing a one-time need drops a stray clear operation from an older write")
    func oneTimeEditDropsStrayClearOperation() async throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let id = try service.addOneTimeNeed(
            title: "Milk", householdID: selection.householdID, listID: selection.listID)
        try mutate(id, persistence) { $0.clearOperationID = UUID() }
        let before = try storedLifecycle(id, persistence).revision

        try await service.saveOneTimeGrocery(
            needID: id, householdID: selection.householdID, listID: selection.listID, title: "Oat milk",
            categoryID: nil, storeIDs: [], anyStore: true, need: RememberedNeedValues())

        let stored = try storedLifecycle(id, persistence)
        #expect(stored.archived == false)
        #expect(stored.clearOperationID == nil)
        #expect(stored.revision == before + 1)
    }

    @Test("Remove, undo and the refused transitions keep the stored triple consistent")
    func removeAndUndoRoundTrip() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let id = try service.addOneTimeNeed(
            title: "Milk", householdID: selection.householdID, listID: selection.listID)

        let captured = try storedLifecycle(id, persistence).revision
        let operationID = try service.removeNeed(
            needID: id, householdID: selection.householdID, listID: selection.listID, expectedRevision: captured)
        var stored = try storedLifecycle(id, persistence)
        #expect(stored.archived && stored.clearOperationID == operationID && stored.revision == captured + 1)

        #expect(throws: NeedServiceError.scopeChanged) {
            try service.setUrgency(.urgent, needID: id)
        }
        #expect(throws: NeedServiceError.scopeChanged) {
            try service.removeNeed(
                needID: id, householdID: selection.householdID, listID: selection.listID, expectedRevision: captured + 1)
        }

        #expect(try service.undoClear(operationID: operationID) == 1)
        stored = try storedLifecycle(id, persistence)
        #expect(!stored.archived && stored.clearOperationID == nil && stored.revision == captured + 2)
        #expect(try service.undoClear(operationID: operationID) == 0)
    }

    @Test("Remove refuses a stale revision and one with no room to undo")
    func removeRefusesStaleOrExhaustedRevision() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let id = try service.addOneTimeNeed(
            title: "Milk", householdID: selection.householdID, listID: selection.listID)
        let stale = try storedLifecycle(id, persistence).revision
        try service.setUrgency(.urgent, needID: id)

        #expect(throws: NeedServiceError.scopeChanged) {
            try service.removeNeed(
                needID: id, householdID: selection.householdID, listID: selection.listID, expectedRevision: stale)
        }
        try mutate(id, persistence) { $0.revision = .max - 1 }
        #expect(throws: NeedServiceError.scopeChanged) {
            try service.removeNeed(
                needID: id, householdID: selection.householdID, listID: selection.listID,
                expectedRevision: .max - 1)
        }
        #expect(try storedLifecycle(id, persistence).isActive)
    }

    @Test("A legacy edit at an exhausted revision is refused instead of overflowing")
    func legacyEditRefusesExhaustedRevision() throws {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let selection = try service.createHousehold()
        let id = try service.addOneTimeNeed(
            title: "Milk", householdID: selection.householdID, listID: selection.listID)
        try mutate(id, persistence) { $0.revision = .max }

        #expect(throws: NeedServiceError.scopeChanged) {
            try service.setUrgency(.urgent, needID: id)
        }
        #expect(try storedLifecycle(id, persistence).revision == .max)
    }

    private func mutate(_ id: UUID, _ persistence: PersistenceController, _ change: (Need) -> Void) throws {
        let context = persistence.simulationContext()
        try context.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
            change(try #require(try context.fetch(request).first))
            try context.save()
        }
    }

    private func storedLifecycle(_ id: UUID, _ persistence: PersistenceController) throws -> NeedLifecycle {
        let context = persistence.simulationContext()
        return try context.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
            return try #require(try context.fetch(request).first).lifecycle
        }
    }
}
