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

        let refused = await model.undoRemoval(undo, context: fixture.movedContext)
        XCTAssertEqual(refused, CatalogUndoOutcome(closesToast: false, feedback: .none))
        XCTAssertEqual(model.errorMessage, "Return to the household where you removed the item to undo it.")
        model.errorMessage = nil

        let restore = await model.undoRemoval(undo, context: fixture.context)
        // The toast closes only now, after the restore returned (SHOPPING-436).
        XCTAssertEqual(restore, CatalogUndoOutcome(closesToast: true, feedback: CatalogActionFeedback(refreshes: true)))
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

        let restore = await model.undoRemoval(undo, context: fixture.context)
        XCTAssertEqual(restore, CatalogUndoOutcome(closesToast: true, feedback: CatalogActionFeedback(refreshes: true)))

        XCTAssertEqual(model.errorMessage,
            "The grocery changed after removal and could not be restored. Review the current list.")
    }

    func testUndoWhoseRestoreThrowsKeepsTheToastForAnotherTry() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let needID = try fixture.service.addRememberedNeed(itemID: itemID, listID: fixture.listID)
        let membership = try fixture.service.catalogListMembership(
            itemIDs: [itemID], householdID: fixture.householdID, listID: fixture.listID)
        guard case .present(_, let revision) = membership[itemID] else {
            return XCTFail("Expected the grocery on the list")
        }
        let operationID = try fixture.service.removeNeed(needID: needID, householdID: fixture.householdID,
            listID: fixture.listID, expectedRevision: revision)
        // An Undo whose recorded list is another home's makes the restore throw.
        let other = try fixture.service.createHousehold()
        let undo = CatalogRemovalUndo(operationID: operationID, target: CatalogNeedRemovalTarget(
            needID: needID, revision: 0, householdID: other.householdID, listID: other.listID))
        let context = CatalogCommandContext(
            service: fixture.service, presentation: fixture.presentation,
            selection: PersistenceSelection(householdID: other.householdID, listID: other.listID),
            householdID: other.householdID, listID: other.listID)
        let model = CatalogActionsModel()

        let outcome = await model.undoRemoval(undo, context: context)

        XCTAssertEqual(outcome, CatalogUndoOutcome(closesToast: false, feedback: .none))
        XCTAssertNotNil(model.errorMessage)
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

    // MARK: Add to list

    func testRowAddAddsTheItemAndOffersView() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let model = CatalogActionsModel()

        let outcome = await model.addItem(itemID: itemID, itemName: "Rice", opensExisting: false,
                                          context: fixture.context)

        guard case .handled(let feedback) = outcome, case .viewNeed(let needID)? = feedback.toast?.action else {
            return XCTFail("Expected an added grocery, got \(outcome)")
        }
        XCTAssertEqual(feedback, CatalogActionFeedback(
            clearsSelection: true,
            toast: .init(message: "Added 1.", severity: .success, action: .viewNeed(needID)),
            haptic: .success,
            donation: CatalogAddDonation(itemIDs: [itemID], householdID: fixture.householdID,
                                         listID: fixture.listID)))
        let membership = try fixture.service.catalogListMembership(
            itemIDs: [itemID], householdID: fixture.householdID, listID: fixture.listID)
        guard case .present(let addedID, _) = membership[itemID] else { return XCTFail("Expected Rice on the list") }
        XCTAssertEqual(addedID, needID)
        XCTAssertNil(model.errorMessage)
    }

    func testRowAddRefusesAnItemAlreadyOnTheList() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        _ = try fixture.service.addRememberedNeed(itemID: itemID, listID: fixture.listID)
        let model = CatalogActionsModel()

        let outcome = await model.addItem(itemID: itemID, itemName: "Rice", opensExisting: false,
                                          context: fixture.context)

        XCTAssertEqual(outcome, .refused("Already on the grocery list", CatalogActionFeedback(refreshes: true)))
    }

    func testRowAddRefusesAnArchivedItem() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        _ = try fixture.service.setCatalogItemArchived(itemID: itemID, householdID: fixture.householdID,
                                                       listID: fixture.listID, archived: true)
        let model = CatalogActionsModel()

        let outcome = await model.addItem(itemID: itemID, itemName: "Rice", opensExisting: false,
                                          context: fixture.context)

        XCTAssertEqual(outcome, .refused("Restore this catalog item before adding it.",
                                         CatalogActionFeedback(refreshes: true)))
    }

    func testEditorAddOpensTheExistingGrocery() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let needID = try fixture.service.addRememberedNeed(itemID: itemID, listID: fixture.listID)
        let model = CatalogActionsModel()

        let outcome = await model.addItem(itemID: itemID, itemName: "Rice", opensExisting: true,
                                          context: fixture.context)

        guard case .handled(let feedback) = outcome else { return XCTFail("Expected handled, got \(outcome)") }
        XCTAssertEqual(feedback.viewsNeedID, needID)
        XCTAssertEqual(feedback.toast?.message, "Already on list 1.")
        XCTAssertEqual(feedback.haptic, .lightImpact)
    }

    func testEditorAddOfACartedItemAsksAndTheConfirmationRenewsIt() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let needID = try fixture.service.addRememberedNeed(itemID: itemID, listID: fixture.listID)
        try fixture.service.setCarted(true, needID: needID)
        let model = CatalogActionsModel()

        let outcome = await model.addItem(itemID: itemID, itemName: "Rice", opensExisting: true,
                                          context: fixture.context)

        guard case .needsConfirmation(let confirmation) = outcome else {
            return XCTFail("Expected a confirmation, got \(outcome)")
        }
        XCTAssertEqual(confirmation.itemName, "Rice")
        XCTAssertEqual(confirmation.preview.needAgainCount, 1)
        XCTAssertNil(model.addConfirmation, "The editor presents the confirmation itself")

        let application = await model.applyAdd(confirmation.preview.token, renewCarted: true, context: fixture.context)

        guard case .applied(let result, let feedback) = application else {
            return XCTFail("Expected the add applied, got \(application)")
        }
        XCTAssertEqual(result.renewedNeedIDs, [needID])
        XCTAssertEqual(feedback.toast?.message, "Needed again 1.")
        XCTAssertEqual(feedback.toast?.action, .viewNeed(needID))
        XCTAssertEqual(feedback.haptic, .success)
    }

    func testAddInterruptedByAHouseholdChangeWritesNothing() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let model = CatalogActionsModel()

        let outcome = await model.addItem(itemID: itemID, itemName: "Rice", opensExisting: false,
                                          context: fixture.movedContext)

        XCTAssertEqual(outcome, .interrupted("The catalog item could not be added.", CatalogActionFeedback(
            clearsSelection: true,
            toast: .init(message: "The household changed. Select the items again.", severity: .notice))))
        let membership = try fixture.service.catalogListMembership(
            itemIDs: [itemID], householdID: fixture.householdID, listID: fixture.listID)
        XCTAssertEqual(membership[itemID], .absent)
        XCTAssertNil(model.errorMessage)
    }

    func testAddFailureIsReturnedNotAlerted() async throws {
        let fixture = try makeFixture()
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let missingList = UUID()
        let context = CatalogCommandContext(
            service: fixture.service, presentation: fixture.presentation,
            selection: PersistenceSelection(householdID: fixture.householdID, listID: missingList),
            householdID: fixture.householdID, listID: missingList)
        let model = CatalogActionsModel()

        let outcome = await model.addItem(itemID: itemID, itemName: "Rice", opensExisting: true, context: context)

        guard case .failed(let message) = outcome else { return XCTFail("Expected a failure, got \(outcome)") }
        XCTAssertFalse(message.isEmpty)
        XCTAssertNil(model.errorMessage, "The caller decides where a failure shows")
    }

    func testBatchAddPresentsTheReviewAndApplyingEndsIt() async throws {
        let fixture = try makeFixture()
        let rice = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let beans = try fixture.service.createItem(name: "Beans", householdID: fixture.householdID)
        let model = CatalogActionsModel()

        await model.prepareBatchAdd(ids: [rice, beans], context: fixture.context)

        let confirmation = try XCTUnwrap(model.addConfirmation)
        XCTAssertNil(confirmation.itemName)
        XCTAssertEqual(confirmation.preview.addCount, 2)

        let application = await model.applyAdd(confirmation.preview.token, renewCarted: true, context: fixture.context)

        guard case .applied(_, let feedback) = application else {
            return XCTFail("Expected the add applied, got \(application)")
        }
        XCTAssertNil(model.addConfirmation)
        XCTAssertEqual(feedback.toast?.message, "Added 2.")
        XCTAssertEqual(feedback.donation?.itemIDs, [rice, beans])
        XCTAssertTrue(feedback.clearsSelection)
    }

    func testAddCommandAppliesTheConstraintItCapturedWith() async throws {
        let fixture = try makeFixture()
        let urgentOnly = CatalogAddScopeConstraint(
            purchaseFilter: PurchaseFilter(),
            categoryID: nil, urgentOnly: true, newNeedUrgency: .urgent)
        let itemID = try fixture.service.createItem(name: "Rice", householdID: fixture.householdID)
        let command = CatalogAddCommand(service: fixture.service, householdID: fixture.householdID,
                                        listID: fixture.listID, scopeConstraint: urgentOnly)

        let preview = try await command.capture(itemIDs: [itemID])
        let result = try await command.apply(preview.token, renewCarted: false)

        let needID = try XCTUnwrap(result.addedNeedIDs.first)
        let context = fixture.persistence.simulationContext()
        let urgency = try context.performAndWait {
            let request = Need.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", needID as CVarArg)
            return try XCTUnwrap(context.fetch(request).first).urgency
        }
        XCTAssertEqual(NeedUrgency(rawValue: urgency), .urgent)
    }
}
