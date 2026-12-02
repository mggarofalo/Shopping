import XCTest
@testable import Shopping

final class GrocerySheetQueueTests: XCTestCase {
    private let scope = GroceryAddScope(householdID: UUID(), listID: UUID(),
                                        selectedStoreID: nil, selectedStoreName: nil)

    private func catalogAdd() -> GrocerySheet {
        .catalogAdd(GroceryCatalogAddRequest(scope: scope, initialCreationName: nil))
    }

    private func editor(_ name: String = "") -> GroceryEditorTarget {
        GroceryEditorTarget(scope: scope, need: nil, prefilledName: name, initiallyRemembered: false)
    }

    func testOneTimeChoiceOpensItsEditorWhenTheAddSheetCloses() throws {
        var queue = GrocerySheetQueue()
        queue.present(catalogAdd())
        queue.catalogAddChoseOneTime(editor("Candles"))
        queue.close()

        guard case .catalogAdd(let completion) = queue.sheetDismissed() else { return XCTFail("Add sheet closed") }
        XCTAssertNil(completion)
        XCTAssertEqual(try XCTUnwrap(queue.editorTarget).prefilledName, "Candles")
    }

    func testCatalogCompletionIsHandedOffOnce() throws {
        let needID = UUID()
        var queue = GrocerySheetQueue()
        queue.present(catalogAdd())
        queue.catalogAddCompleted(.added(needID), scope: scope)
        queue.close()

        guard case .catalogAdd(let completion) = queue.sheetDismissed(),
              case .added(let id) = try XCTUnwrap(completion).0 else { return XCTFail("Catalog add completed") }
        XCTAssertEqual(id, needID)
        XCTAssertNil(queue.current)

        queue.present(catalogAdd())
        queue.close()
        guard case .catalogAdd(let later) = queue.sheetDismissed() else { return XCTFail("Add sheet closed") }
        XCTAssertNil(later, "A completion is reported once")
    }

    /// SHOPPING-314: a one-time choice left an earlier catalog completion set, which the next
    /// Add sheet's dismissal then reported as its own.
    func testOneTimeChoiceLeavesNoCatalogCompletionBehind() {
        var queue = GrocerySheetQueue()
        queue.present(catalogAdd())
        queue.catalogAddCompleted(.added(UUID()), scope: scope)
        queue.catalogAddChoseOneTime(editor())
        queue.close()
        guard case .catalogAdd(let completion) = queue.sheetDismissed() else { return XCTFail("Add sheet closed") }
        XCTAssertNil(completion)
        XCTAssertNotNil(queue.editorTarget)

        queue.closeEditor()
        guard case .editor = queue.sheetDismissed() else { return XCTFail("Editor closed") }
        queue.present(catalogAdd())
        queue.close()
        guard case .catalogAdd(let later) = queue.sheetDismissed() else { return XCTFail("Add sheet closed") }
        XCTAssertNil(later, "The next Add sheet reports nothing it didn't do")
    }

    func testANewAddSheetForgetsTheChoiceOfOneItReplaced() {
        var queue = GrocerySheetQueue()
        queue.present(catalogAdd())
        queue.catalogAddCompleted(.added(UUID()), scope: scope)
        queue.present(catalogAdd())
        queue.close()

        guard case .catalogAdd(let completion) = queue.sheetDismissed() else { return XCTFail("Add sheet closed") }
        XCTAssertNil(completion)
    }

    func testADifferentSheetWaitsForTheCurrentOneToClose() {
        var queue = GrocerySheetQueue()
        queue.present(.editor(editor()))
        queue.present(.filters)

        XCTAssertNotNil(queue.editorTarget, "An open editor isn't closed by another request")
        XCTAssertEqual(queue.next?.id, "filters")

        queue.closeEditor()
        guard case .editor = queue.sheetDismissed() else { return XCTFail("Editor closed") }
        XCTAssertEqual(queue.current?.id, "filters")
        XCTAssertNil(queue.next)
    }

    /// A sheet set and cleared before SwiftUI presented it never reports a dismissal, so later
    /// requests must not wait for one.
    func testARequestAfterACloseShowsWithoutWaitingForTheDismissal() {
        var queue = GrocerySheetQueue()
        queue.present(.filters)
        queue.close()
        queue.present(.categoryFill)

        XCTAssertEqual(queue.current?.id, "categoryFill")
        guard case .none = queue.sheetDismissed() else { return XCTFail("Category fill is still showing") }
        XCTAssertEqual(queue.current?.id, "categoryFill")
    }

    func testTheSameKindReplacesInPlaceAndIgnoresTheReplacedSheetsDismissal() {
        var queue = GrocerySheetQueue()
        let first = editor("First"), second = editor("Second")
        queue.present(.editor(first))
        queue.present(.editor(second))

        XCTAssertEqual(queue.editorTarget?.id, second.id)
        guard case .none = queue.sheetDismissed() else { return XCTFail("The new editor is still showing") }
        XCTAssertEqual(queue.editorTarget?.id, second.id)
    }

    func testCloseEditorLeavesOtherSheetsOpen() {
        var queue = GrocerySheetQueue()
        queue.present(.filters)
        queue.closeEditor()
        XCTAssertEqual(queue.current?.id, "filters")
    }

    func testDismissalWithNothingShownReportsNothing() {
        var queue = GrocerySheetQueue()
        guard case .none = queue.sheetDismissed() else { return XCTFail("Nothing was shown") }
    }

    func testFailuresAreTitledByAction() {
        let error = NSError(domain: "test", code: 1)
        XCTAssertEqual(GroceryActionFailure(action: .load, error: error).title, "Couldn’t load groceries")
        let actions: [GroceryActionFailure.Action] = [.addToCart, .removeFromCart, .changeQuantity,
                                                      .needAgain, .undoRemove]
        let titles = actions.map { GroceryActionFailure(action: $0, error: error).title }
        XCTAssertFalse(titles.contains("Couldn’t load groceries"), "Action failures aren't load failures")
        XCTAssertEqual(Set(titles).count, actions.count)
    }
}
