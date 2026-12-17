import CoreData
import XCTest
@testable import Shopping

@MainActor
final class GroceryRowCommandsTests: XCTestCase {
    private struct Fixture {
        let persistence: PersistenceController
        let service: NeedService
        let householdID: UUID
        let listID: UUID
        let needID: UUID

        var selection: PersistenceSelection { PersistenceSelection(householdID: householdID, listID: listID) }
        var scope: GroceryAddScope {
            GroceryAddScope(householdID: householdID, listID: listID, selectedStoreID: nil, selectedStoreName: nil)
        }

        func need() throws -> (carted: Bool, quantity: Int64?, revision: Int64) {
            let context = persistence.simulationContext()
            var result: (carted: Bool, quantity: Int64?, revision: Int64)?
            var failure: Error?
            context.performAndWait {
                do {
                    let need = try XCTUnwrap(context.fetch(Need.fetchRequest()).first { $0.id == needID })
                    result = (need.carted, need.quantity, need.revision)
                } catch { failure = error }
            }
            if let failure { throw failure }
            return try XCTUnwrap(result)
        }
    }

    private func fixture() throws -> Fixture {
        let persistence = try PersistenceController(inMemory: true)
        let service = NeedService(persistence: persistence)
        let home = try service.createHousehold()
        let needID = try service.addOneTimeNeed(title: "Milk", listID: home.listID)
        return Fixture(persistence: persistence, service: service, householdID: home.householdID,
                       listID: home.listID, needID: needID)
    }

    func testSecondTapIsIgnoredWhileTheCartWriteRuns() async throws {
        let f = try fixture()
        let commands = GroceryRowCommands()
        let first = commands.setCarted(f.needID, carted: true, householdID: f.householdID, listID: f.listID,
                                       service: f.service, personalCart: nil, isCurrent: { true })
        XCTAssertEqual(commands.pendingCartNeedIDs, [f.needID], "the row is pending before the write starts")
        XCTAssertNil(commands.setCarted(f.needID, carted: false, householdID: f.householdID, listID: f.listID,
                                        service: f.service, personalCart: nil, isCurrent: { true }))
        let outcome = try await XCTUnwrap(first).value
        guard case .completed = outcome else { return XCTFail("expected completed, got \(outcome)") }
        XCTAssertTrue(commands.pendingCartNeedIDs.isEmpty)
        XCTAssertTrue(try f.need().carted)
    }

    func testSecondQuantityTapIsIgnoredWhileTheWriteRuns() async throws {
        let f = try fixture()
        let commands = GroceryRowCommands()
        let first = commands.setQuantity(f.needID, quantity: 3, householdID: f.householdID, listID: f.listID,
                                         service: f.service)
        XCTAssertEqual(commands.pendingQuantityNeedIDs, [f.needID])
        XCTAssertNil(commands.setQuantity(f.needID, quantity: 4, householdID: f.householdID, listID: f.listID,
                                          service: f.service))
        let outcome = try await XCTUnwrap(first).value
        guard case .completed = outcome else { return XCTFail("expected completed, got \(outcome)") }
        XCTAssertTrue(commands.pendingQuantityNeedIDs.isEmpty)
        XCTAssertEqual(try f.need().quantity, 3)
    }

    func testAWriteThatOutlivesItsScopeStillCommitsButReportsLeftScope() async throws {
        let f = try fixture()
        let commands = GroceryRowCommands()
        let outcome = try await XCTUnwrap(commands.setCarted(f.needID, carted: true, householdID: f.householdID,
            listID: f.listID, service: f.service, personalCart: nil, isCurrent: { false })).value
        guard case .leftScope = outcome else { return XCTFail("expected leftScope, got \(outcome)") }
        XCTAssertTrue(try f.need().carted)
    }

    func testFailuresCarryTheTitleOfTheirAction() async throws {
        let f = try fixture()
        let commands = GroceryRowCommands()
        let otherList = UUID()
        let titles: [String?] = [
            await failureTitle(commands.setCarted(f.needID, carted: true, householdID: f.householdID,
                listID: otherList, service: f.service, personalCart: nil, isCurrent: { true })),
            await failureTitle(commands.setCarted(f.needID, carted: false, householdID: f.householdID,
                listID: otherList, service: f.service, personalCart: nil, isCurrent: { true })),
            await failureTitle(commands.setQuantity(f.needID, quantity: 2, householdID: f.householdID,
                listID: otherList, service: f.service)),
        ]
        XCTAssertEqual(titles, ["Couldn’t move to In cart", "Couldn’t move out of In cart", "Couldn’t change quantity"])
        XCTAssertTrue(commands.pendingCartNeedIDs.isEmpty)
        XCTAssertTrue(commands.pendingQuantityNeedIDs.isEmpty)
    }

    func testPersonalCartCommandsUseTheShoppersCartAndRespectItsPendingRow() async throws {
        let f = try fixture()
        let session = try ShopperSession.authenticated(containerIdentifier: "iCloud.shopping.row-command-tests",
            environment: "Development", accountRecordName: "alice")
        let cartService = PersonalCartService(persistence: f.persistence,
            sessionProvider: ReplicaContractFixture.FixedSession(session: session))
        let cart = PersonalCartPresentation(service: cartService, householdID: f.householdID, listID: f.listID)
        try await waitUntil { cart.load == .loaded }
        let commands = GroceryRowCommands()
        func setCarted(_ carted: Bool) -> Task<GroceryRowCommands.Outcome, Never>? {
            commands.setCarted(f.needID, carted: carted, householdID: f.householdID, listID: f.listID,
                               service: f.service, personalCart: cart, isCurrent: { true })
        }

        var outcome = try await XCTUnwrap(setCarted(true)).value
        guard case .completed = outcome else { return XCTFail("expected completed, got \(outcome)") }
        XCTAssertEqual(cart.entries.map(\.needID), [f.needID], "the grocery is in the shopper's cart")
        XCTAssertFalse(try f.need().carted, "the shared list's cart flag is untouched")

        let entry = try XCTUnwrap(cart.entries.first)
        let removal = cart.uncart(entry)
        XCTAssertNil(setCarted(true), "a row the personal cart is still moving ignores the tap")
        XCTAssertTrue(commands.pendingCartNeedIDs.isEmpty)
        try await removal.value

        outcome = try await XCTUnwrap(setCarted(false)).value
        guard case .completed = outcome else {
            return XCTFail("removing a grocery that isn't in the cart completes, got \(outcome)")
        }

        _ = await setCarted(true)?.value
        outcome = try await XCTUnwrap(setCarted(false)).value
        guard case .completed = outcome else { return XCTFail("expected completed, got \(outcome)") }
        XCTAssertTrue(cart.entries.isEmpty, "the removal used the cart's own entry")
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while !condition() {
            guard ContinuousClock.now < deadline else { return XCTFail("timed out") }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    private func failureTitle(_ write: Task<GroceryRowCommands.Outcome, Never>?) async -> String? {
        guard let write, case .failed(let failure) = await write.value else { return nil }
        return failure.title
    }

    // MARK: Undo remove

    func testUndoNeedsTheHouseholdAndListOfTheRemove() async throws {
        let f = try fixture()
        let commands = GroceryRowCommands()
        let elsewhere = PersistenceSelection(householdID: f.householdID, listID: UUID())
        for (selection, service) in [(elsewhere, f.service), (f.selection, nil as NeedService?)] {
            let outcome = await commands.undoRemove(UUID(), scope: f.scope, selection: selection, listResolved: true,
                                                    service: service, isCurrent: { true })
            guard case .wrongScope = outcome else { return XCTFail("expected wrongScope, got \(outcome)") }
        }
        XCTAssertEqual(GroceryRowCommands.UndoOutcome.wrongScopeMessage,
                       "Return to the household where you removed the item to undo it.")
    }

    func testUndoWaitsForTheList() async throws {
        let f = try fixture()
        let outcome = await GroceryRowCommands().undoRemove(UUID(), scope: f.scope, selection: f.selection,
            listResolved: false, service: f.service, isCurrent: { true })
        guard case .listNotReady = outcome else { return XCTFail("expected listNotReady, got \(outcome)") }
        XCTAssertEqual(GroceryRowCommands.UndoOutcome.listNotReadyMessage,
                       "The list isn’t ready yet. Try Undo again in a moment.")
    }

    func testUndoRestoresAndReportsWhetherTheScreenStillShowsTheList() async throws {
        for stillCurrent in [true, false] {
            let f = try fixture()
            let operationID = try f.service.removeNeed(needID: f.needID, householdID: f.householdID,
                                                       listID: f.listID, expectedRevision: try f.need().revision)
            let outcome = await GroceryRowCommands().undoRemove(operationID, scope: f.scope, selection: f.selection,
                listResolved: true, service: f.service, isCurrent: { stillCurrent })
            guard case .restored(let restored, let isCurrent) = outcome else {
                return XCTFail("expected restored, got \(outcome)")
            }
            XCTAssertEqual(restored, 1)
            XCTAssertEqual(isCurrent, stillCurrent)
        }
    }

    func testAFailedUndoCarriesItsTitle() async throws {
        let f = try fixture()
        let operationID = try f.service.removeNeed(needID: f.needID, householdID: f.householdID,
                                                   listID: f.listID, expectedRevision: try f.need().revision)
        // A scope that matches the screen but not the remove's list: the service refuses it.
        let otherList = UUID()
        let outcome = await GroceryRowCommands().undoRemove(operationID,
            scope: GroceryAddScope(householdID: f.householdID, listID: otherList, selectedStoreID: nil, selectedStoreName: nil),
            selection: PersistenceSelection(householdID: f.householdID, listID: otherList),
            listResolved: true, service: f.service, isCurrent: { true })
        guard case .failed(let failure) = outcome else { return XCTFail("expected failed, got \(outcome)") }
        XCTAssertEqual(failure.title, "Couldn’t undo remove")
    }
}
