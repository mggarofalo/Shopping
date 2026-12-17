import CoreData
import XCTest
@testable import Shopping

@MainActor
final class CatalogActionsModelTests: XCTestCase {
    private struct Fixture {
        let persistence: PersistenceController
        let service: NeedService
        let householdID: UUID
        let listID: UUID
        let presentation = PersistenceBootstrap.Presentation()

        var context: CatalogCommandContext {
            CatalogCommandContext(
                service: service, presentation: presentation,
                selection: PersistenceSelection(householdID: householdID, listID: listID),
                householdID: householdID, listID: listID)
        }

        /// The same screen after its household was replaced.
        var movedContext: CatalogCommandContext {
            CatalogCommandContext(
                service: service, presentation: presentation,
                selection: PersistenceSelection(householdID: UUID(), listID: UUID()),
                householdID: householdID, listID: listID)
        }
    }

    private func makeFixture() throws -> Fixture {
        let persistence = try PersistenceController(storeURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoppingCatalogActionsModelTests-\(UUID().uuidString).sqlite"))
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold()
        return Fixture(persistence: persistence, service: service,
                       householdID: home.householdID, listID: home.listID)
    }

    private func isArchived(_ itemID: UUID, in fixture: Fixture) throws -> Bool {
        let context = fixture.persistence.simulationContext()
        return try context.performAndWait {
            let request = Item.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", itemID as CVarArg)
            return try XCTUnwrap(context.fetch(request).first).isArchived
        }
    }

    private func itemExists(_ itemID: UUID, in fixture: Fixture) throws -> Bool {
        let context = fixture.persistence.simulationContext()
        return try context.performAndWait {
            let request = Item.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", itemID as CVarArg)
            return try context.count(for: request) == 1
        }
    }

    func testRetiredScreenWritesNothing() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let model = CatalogActionsModel()
        fixture.presentation.retire()

        let archive = await model.setArchived(itemID: itemID, archived: true, context: fixture.context)
        XCTAssertEqual(archive, .none)
        let batch = await model.prepareBatch(.archive, ids: [itemID], context: fixture.context)
        XCTAssertEqual(batch, .none)
        await model.prepareRemoval(itemID: itemID, itemName: "Rice", context: fixture.context)

        XCTAssertFalse(try isArchived(itemID, in: fixture))
        XCTAssertNil(model.removalTarget)
        XCTAssertNil(model.batchPreview)
        XCTAssertNil(model.errorMessage)
    }

    func testArchiveRefusesAnotherHousehold() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let model = CatalogActionsModel()

        let refused = await model.setArchived(itemID: itemID, archived: true, context: fixture.movedContext)
        XCTAssertEqual(refused, .none)
        XCTAssertEqual(model.errorMessage, "Return to the household where you started this change.")
        XCTAssertFalse(try isArchived(itemID, in: fixture))

        model.errorMessage = nil
        let feedback = await model.setArchived(itemID: itemID, archived: true, context: fixture.context)
        XCTAssertEqual(feedback, CatalogActionFeedback(refreshes: true))
        XCTAssertTrue(try isArchived(itemID, in: fixture))
        XCTAssertNil(model.errorMessage)
    }

    func testDeleteThatBecameAnArchiveExplainsItself() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let model = CatalogActionsModel()

        await model.prepareRemoval(itemID: itemID, itemName: "Rice", context: fixture.context)
        let target = try XCTUnwrap(model.removalTarget)
        XCTAssertEqual(target.preview.action, .delete)
        XCTAssertEqual(target.name, "Rice")
        _ = try fixture.service.addRememberedNeed(itemID: itemID, listID: fixture.listID)

        let feedback = await model.applyRemoval(target, context: fixture.context)

        XCTAssertEqual(feedback, CatalogActionFeedback(refreshes: true, haptic: .warning))
        XCTAssertNil(model.removalTarget)
        XCTAssertEqual(model.removalNotice,
            "A grocery began using this item, so it was archived instead of permanently deleted.")
        XCTAssertTrue(try isArchived(itemID, in: fixture))
    }

    func testDeleteRemovesAnUnusedItemWithoutNotice() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let model = CatalogActionsModel()

        await model.prepareRemoval(itemID: itemID, itemName: "Rice", context: fixture.context)
        let target = try XCTUnwrap(model.removalTarget)
        let feedback = await model.applyRemoval(target, context: fixture.context)

        XCTAssertEqual(feedback, CatalogActionFeedback(refreshes: true, haptic: .warning))
        XCTAssertNil(model.removalNotice)
        XCTAssertFalse(try itemExists(itemID, in: fixture))
    }

    func testBatchArchiveAppliesAtOnceAndReportsTheResult() async throws {
        let fixture = try makeFixture()
        let rice = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let beans = try fixture.service.createItem(name: "Beans", householdID: fixture.householdID)
        let model = CatalogActionsModel()

        let feedback = await model.prepareBatch(.archive, ids: [rice, beans], context: fixture.context)

        let expected = ManagementBatchCopy.result(ManagementBatchResult(
            archivedCount: 2, archivedInsteadOfDeletionCount: 0, restoredCount: 0, deletedCount: 0,
            retainedCount: 0, changedCount: 0, missingCount: 0))
        XCTAssertEqual(feedback, CatalogActionFeedback(
            clearsSelection: true, refreshes: true,
            toast: .init(message: expected, severity: .success), haptic: .success))
        XCTAssertNil(model.batchPreview)
        XCTAssertTrue(try isArchived(rice, in: fixture))
        XCTAssertTrue(try isArchived(beans, in: fixture))
    }

    func testBatchDeleteAsksFirstAndDropsAStaleHousehold() async throws {
        let fixture = try makeFixture()
        let rice = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let model = CatalogActionsModel()

        let delete = await model.prepareBatch(.delete, ids: [rice], context: fixture.context)
        XCTAssertEqual(delete, .none)
        let preview = try XCTUnwrap(model.batchPreview)
        XCTAssertEqual(preview.deleteCount, 1)

        let feedback = await model.applyBatch(preview.token, context: fixture.movedContext)

        XCTAssertEqual(feedback, CatalogActionFeedback(clearsSelection: true))
        XCTAssertNil(model.batchPreview)
        XCTAssertTrue(try itemExists(rice, in: fixture))
    }

    func testRemoveFromListOffersUndoAndRestores() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let needID = try fixture.service.addRememberedNeed(itemID: itemID, listID: fixture.listID)
        let membership = try fixture.service.catalogListMembership(
            itemIDs: [itemID], householdID: fixture.householdID, listID: fixture.listID)
        guard case .present(let id, let revision) = membership[itemID] else {
            return XCTFail("Expected the grocery on the list")
        }
        XCTAssertEqual(id, needID)
        let target = CatalogNeedRemovalTarget(needID: needID, revision: revision,
            householdID: fixture.householdID, listID: fixture.listID)
        let model = CatalogActionsModel()

        let feedback = await model.removeFromList(target, context: fixture.context)

        guard case .undoRemoval(let undo) = feedback.toast?.action else {
            return XCTFail("Expected an Undo action")
        }
        XCTAssertEqual(undo.target, target)
        XCTAssertEqual(feedback, CatalogActionFeedback(
            refreshes: true,
            toast: .init(message: "Removed from grocery list", severity: .success, duration: .undo,
                         action: .undoRemoval(undo)),
            haptic: .warning))

        XCTAssertFalse(model.canUndo(undo, context: fixture.movedContext))
        XCTAssertEqual(model.errorMessage, "Return to the household where you removed the item to undo it.")
        model.errorMessage = nil

        XCTAssertTrue(model.canUndo(undo, context: fixture.context))
        let restore = await model.restore(undo, context: fixture.context)
        XCTAssertEqual(restore, CatalogActionFeedback(refreshes: true))
        XCTAssertNil(model.errorMessage)
        let restored = try fixture.service.catalogListMembership(
            itemIDs: [itemID], householdID: fixture.householdID, listID: fixture.listID)
        guard case .present(let restoredID, _) = restored[itemID] else {
            return XCTFail("Expected the grocery restored")
        }
        XCTAssertEqual(restoredID, needID)
    }

    func testUndoThatRestoredNothingSaysSo() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let needID = try fixture.service.addRememberedNeed(itemID: itemID, listID: fixture.listID)
        let membership = try fixture.service.catalogListMembership(
            itemIDs: [itemID], householdID: fixture.householdID, listID: fixture.listID)
        guard case .present(_, let revision) = membership[itemID] else {
            return XCTFail("Expected the grocery on the list")
        }
        let target = CatalogNeedRemovalTarget(needID: needID, revision: revision,
            householdID: fixture.householdID, listID: fixture.listID)
        let model = CatalogActionsModel()
        let feedback = await model.removeFromList(target, context: fixture.context)
        guard case .undoRemoval(let undo) = feedback.toast?.action else {
            return XCTFail("Expected an Undo action")
        }
        // A replacement grocery for the item makes the removed one unrestorable.
        _ = try fixture.service.addRememberedNeed(itemID: itemID, listID: fixture.listID)

        let restore = await model.restore(undo, context: fixture.context)
        XCTAssertEqual(restore, CatalogActionFeedback(refreshes: true))

        XCTAssertEqual(model.errorMessage,
            "The grocery changed after removal and could not be restored. Review the current list.")
    }

    func testStaleRemovalIsRejectedAndRefreshes() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let needID = try fixture.service.addRememberedNeed(itemID: itemID, listID: fixture.listID)
        let stale = CatalogNeedRemovalTarget(needID: needID, revision: -1,
            householdID: fixture.householdID, listID: fixture.listID)
        let model = CatalogActionsModel()

        let feedback = await model.removeFromList(stale, context: fixture.context)

        XCTAssertEqual(feedback, CatalogActionFeedback(refreshes: true))
        XCTAssertNotNil(model.errorMessage)
    }
}
