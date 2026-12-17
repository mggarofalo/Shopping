import XCTest
@testable import Shopping

final class GroceryProjectionLedgerTests: XCTestCase {
    private func pending() -> PendingSavedNeed {
        .uncarted(UUID(), scope: GroceryAddScope(householdID: UUID(), listID: UUID(),
                                                 selectedStoreID: nil, selectedStoreName: nil))
    }

    func testRequestsCountUpAndTheLatestPublishedIsTracked() {
        let ledger = GroceryProjectionLedger()
        XCTAssertTrue(ledger.isLatestPublished)
        XCTAssertEqual(ledger.request(), 1)
        XCTAssertEqual(ledger.request(), 2)
        XCTAssertFalse(ledger.isLatestPublished)
        _ = ledger.publish(1)
        XCTAssertFalse(ledger.isLatestPublished)
        _ = ledger.publish(2)
        XCTAssertTrue(ledger.isLatestPublished)
        XCTAssertEqual(ledger.published, 2)
    }

    func testShareOpensAtOnceWhenTheLatestReadHasPublished() {
        let ledger = GroceryProjectionLedger()
        _ = ledger.publish(ledger.request())
        XCTAssertTrue(ledger.requestShare())
        XCTAssertFalse(ledger.publish(ledger.request()).presentsShare, "a share that opened is not owed again")
    }

    func testAnOldReadNeverSharesAndTheLatestSharesOnce() {
        let ledger = GroceryProjectionLedger()
        let old = ledger.request()
        let latest = ledger.request()
        XCTAssertFalse(ledger.requestShare())
        XCTAssertFalse(ledger.publish(old).presentsShare)
        XCTAssertTrue(ledger.publish(latest).presentsShare)
        XCTAssertFalse(ledger.publish(latest).presentsShare)
    }

    func testCancelledShareDoesNotOpen() {
        let ledger = GroceryProjectionLedger()
        let revision = ledger.request()
        XCTAssertFalse(ledger.requestShare())
        ledger.cancelShare()
        XCTAssertFalse(ledger.publish(revision).presentsShare)
    }

    func testSaveFeedbackWaitsForTheReadThatIncludesTheSave() {
        let ledger = GroceryProjectionLedger()
        let before = ledger.request()
        let save = pending()
        let including = ledger.request()
        ledger.holdSaveFeedback(save)
        XCTAssertNil(ledger.publish(before).saveFeedback, "an earlier read does not decide the feedback")
        XCTAssertEqual(ledger.publish(including).saveFeedback?.id, save.id)
        XCTAssertNil(ledger.publish(ledger.request()).saveFeedback, "feedback is released once")
    }

    func testAFailureDropsTheWaitingShareAndFeedback() {
        let ledger = GroceryProjectionLedger()
        let revision = ledger.request()
        XCTAssertFalse(ledger.requestShare())
        ledger.holdSaveFeedback(pending())
        ledger.fail()
        let publication = ledger.publish(revision)
        XCTAssertFalse(publication.presentsShare)
        XCTAssertNil(publication.saveFeedback)
    }

    // MARK: Content state

    func testContentStateWithoutPersonalCarts() {
        XCTAssertEqual(GroceryContentState.resolve(rowsFailed: true, cartLoad: nil, visibleRowsEmpty: false), .failed)
        XCTAssertEqual(GroceryContentState.resolve(rowsFailed: false, cartLoad: nil, visibleRowsEmpty: nil), .loading)
        XCTAssertEqual(GroceryContentState.resolve(rowsFailed: false, cartLoad: nil, visibleRowsEmpty: true), .empty)
        XCTAssertEqual(GroceryContentState.resolve(rowsFailed: false, cartLoad: nil, visibleRowsEmpty: false), .rows)
    }

    func testContentStateFollowsThePersonalCartLoad() {
        var evaluated = false
        let rows: () -> Bool? = { evaluated = true; return false }
        XCTAssertEqual(GroceryContentState.resolve(rowsFailed: false, cartLoad: .loading, visibleRowsEmpty: rows()), .loading)
        XCTAssertEqual(GroceryContentState.resolve(rowsFailed: false, cartLoad: .partial("x"), visibleRowsEmpty: rows()), .failed,
                       "without a complete household read, rows would read as empty")
        XCTAssertEqual(GroceryContentState.resolve(rowsFailed: false, cartLoad: .failed("x"), visibleRowsEmpty: rows()), .failed)
        XCTAssertFalse(evaluated, "rows are not read while the cart decides the state")
        XCTAssertEqual(GroceryContentState.resolve(rowsFailed: false, cartLoad: .stale("x"), visibleRowsEmpty: true), .empty)
        XCTAssertEqual(GroceryContentState.resolve(rowsFailed: false, cartLoad: .loaded, visibleRowsEmpty: rows()), .rows)
        XCTAssertEqual(GroceryContentState.resolve(rowsFailed: true, cartLoad: .loading, visibleRowsEmpty: nil), .failed,
                       "a failed list read wins")
    }
}
