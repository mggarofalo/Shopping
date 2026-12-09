import XCTest
@testable import Shopping

@MainActor
final class LocalHomeSettingsModelTests: XCTestCase {
    private enum Failure: Error { case expected }

    @MainActor
    private final class Deletion {
        var prepared: HomeDeletionCommand
        var confirmFailure: Error?
        var reconcileFailure: Error?
        var confirmed: [UUID] = []
        var reconciled: [UUID] = []

        init(_ command: HomeDeletionCommand) { prepared = command }

        var actions: HomeDetailsDeletionActions {
            HomeDetailsDeletionActions(prepare: { self.prepared }, confirm: { command in
                self.confirmed.append(command.id)
                if let failure = self.confirmFailure { throw failure }
                return HomeDeletionStatus(command: command, stage: .completed)
            }, reconcile: { command in
                self.reconciled.append(command.id)
                if let failure = self.reconcileFailure { throw failure }
                return HomeDeletionStatus(command: command, stage: .submitted)
            })
        }
    }

    private func command(householdID: UUID = UUID(), listID: UUID = UUID()) -> HomeDeletionCommand {
        let graph = HomeGraphIdentity(storeIdentifier: UUID().uuidString,
            rootURI: "x-coredata://local/Household/" + UUID().uuidString, householdID: householdID, listID: listID)
        return HomeDeletionCommand(id: UUID(), target: .local(graph: graph,
            storeURL: URL(fileURLWithPath: "/tmp/" + UUID().uuidString + ".sqlite")),
            homeName: "Home", preparedAt: Date(), objectURIs: [graph.rootURI])
    }

    func testUncertainConfirmationOffersACheckInsteadOfAnotherDeletion() async {
        let deletion = Deletion(command())
        deletion.confirmFailure = Failure.expected
        deletion.reconcileFailure = Failure.expected
        let model = LocalHomeSettingsModel(deletionActions: deletion.actions)
        await model.prepareDeletion()
        let prepared = model.confirmation
        XCTAssertEqual(prepared, deletion.prepared)
        await model.confirmDeletion(deletion.prepared)
        XCTAssertNil(model.confirmation)
        XCTAssertEqual(model.deletionStatus, HomeDeletionStatus(command: deletion.prepared, stage: .retained))
        XCTAssertFalse(model.canDelete, "An uncertain deletion is checked, never resubmitted from Delete")
        XCTAssertEqual(model.message(.deletion), "Couldn’t confirm deletion. Check status.")
        deletion.reconcileFailure = nil
        await model.checkDeletion()
        XCTAssertEqual(deletion.reconciled.last, deletion.prepared.id)
        XCTAssertEqual(model.deletionStatus?.stage, .submitted)
        XCTAssertNil(model.message(.deletion))
    }

    func testRefusalBeforeAnythingWasRecordedLeavesDeleteAvailable() async {
        let deletion = Deletion(command())
        deletion.confirmFailure = HomeDeletionError.scopeChanged
        deletion.reconcileFailure = HomeDeletionError.notRecorded
        let model = LocalHomeSettingsModel(deletionActions: deletion.actions)
        await model.prepareDeletion()
        await model.confirmDeletion(deletion.prepared)
        XCTAssertEqual(deletion.reconciled, [deletion.prepared.id], "The check proves nothing was recorded")
        XCTAssertNil(model.deletionStatus, "No synthetic retained deletion")
        XCTAssertTrue(model.canDelete)
        XCTAssertEqual(model.message(.deletion), "This home changed. Reopen Home Settings.")
    }

    func testCheckThatProvesNothingWasRecordedLeavesDeleteAvailable() async {
        let deletion = Deletion(command())
        deletion.confirmFailure = HomeDeletionError.sharingPending
        deletion.reconcileFailure = Failure.expected
        let model = LocalHomeSettingsModel(deletionActions: deletion.actions)
        await model.prepareDeletion()
        await model.confirmDeletion(deletion.prepared)
        XCTAssertEqual(model.deletionStatus?.stage, .retained, "The first check could not tell")
        XCTAssertFalse(model.canDelete)
        deletion.reconcileFailure = HomeDeletionError.notRecorded
        await model.checkDeletion()
        XCTAssertNil(model.deletionStatus, "No Check Deletion once nothing is proven recorded")
        XCTAssertTrue(model.canDelete)
        XCTAssertEqual(model.message(.deletion), "This home wasn’t deleted.")
        XCTAssertEqual(deletion.confirmed, [deletion.prepared.id], "Checking never submits again")
    }

    func testInFlightConfirmationIsNeitherDeletableNorReportedAsRetained() async {
        let command = command()
        let started = expectation(description: "Confirm started")
        var release: CheckedContinuation<Void, Never>?
        let actions = HomeDetailsDeletionActions(prepare: { command }, confirm: { command in
            await withCheckedContinuation { continuation in
                release = continuation
                started.fulfill()
            }
            return HomeDeletionStatus(command: command, stage: .submitted)
        }, reconcile: { HomeDeletionStatus(command: $0, stage: .submitted) })
        let model = LocalHomeSettingsModel(deletionActions: actions)
        await model.prepareDeletion()
        let confirming = Task { await model.confirmDeletion(command) }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertEqual(model.deletion, .submitting(command))
        XCTAssertNil(model.deletionStatus, "No status is shown until the submission reports one")
        XCTAssertNil(model.confirmation)
        XCTAssertFalse(model.canDelete)
        release?.resume()
        await confirming.value
        XCTAssertEqual(model.deletionStatus?.stage, .submitted)
    }

    func testRecordedDeletionCheckSurvivesNavigation() async {
        let householdID = UUID(), listID = UUID()
        let recorded = HomeDeletionStatus(command: command(householdID: householdID, listID: listID), stage: .submitted)
        let store = recorded.command.graph.storeIdentifier
        let other = HomeDeletionStatus(command: command(), stage: .submitted)
        let deletion = Deletion(recorded.command)
        // A new screen instance after navigating away and back.
        let reopened = LocalHomeSettingsModel()
        reopened.attach(deletion.actions, unfinished: HomeDeletionFlow.unfinished(in: [other, recorded],
            storeIdentifier: store, householdID: householdID, listID: listID))
        XCTAssertEqual(reopened.deletionStatus, recorded)
        XCTAssertFalse(reopened.canDelete)
        await reopened.checkDeletion()
        XCTAssertEqual(deletion.reconciled, [recorded.command.id])
        XCTAssertTrue(deletion.confirmed.isEmpty)
        let completed = HomeDeletionStatus(command: recorded.command, stage: .completed)
        XCTAssertNil(HomeDeletionFlow.unfinished(in: [completed], storeIdentifier: store,
            householdID: householdID, listID: listID))
        XCTAssertNil(HomeDeletionFlow.unfinished(in: [recorded], storeIdentifier: UUID().uuidString,
            householdID: householdID, listID: listID), "A deletion recorded in another store is not this home's")
    }

    func testRecordedDeletionIsNotOfferedWithoutDeletionActions() {
        let recorded = HomeDeletionStatus(command: command(), stage: .submitted)
        let model = LocalHomeSettingsModel()
        model.attach(nil, unfinished: recorded)
        XCTAssertNil(model.deletionStatus, "A Check Deletion button that cannot run is not shown")
        XCTAssertFalse(model.hasDeletionAction)
    }

    func testOneCommandAtATimeAcrossConnectRenameAndDelete() async throws {
        let deletion = Deletion(command())
        let model = LocalHomeSettingsModel(deletionActions: deletion.actions)
        let started = expectation(description: "Connect started")
        var release: CheckedContinuation<Void, Never>?
        let connecting = Task {
            await model.connect {
                await withCheckedContinuation { continuation in
                    release = continuation
                    started.fulfill()
                }
            }
        }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertEqual(model.operation, .connecting)
        XCTAssertFalse(model.canDelete)
        await model.prepareDeletion()
        XCTAssertNil(model.confirmation, "Deletion cannot start while connecting")
        var renamed = false
        let saved = await model.rename { renamed = true }
        XCTAssertFalse(saved)
        XCTAssertFalse(renamed, "Rename cannot start while connecting")
        release?.resume()
        await connecting.value
        XCTAssertNil(model.operation)
        XCTAssertTrue(model.canDelete)
    }

    func testFailuresAreScopedToTheirCommand() async {
        let model = LocalHomeSettingsModel()
        await model.connect { throw Failure.expected }
        XCTAssertNotNil(model.message(.connection))
        XCTAssertNil(model.message(.homeName), "A connection failure is not shown in the rename sheet")
        let saved = await model.rename { throw Failure.expected }
        XCTAssertFalse(saved)
        XCTAssertEqual(model.message(.homeName), "Couldn’t rename home. Try again.")
        XCTAssertNil(model.message(.connection))
    }
}
