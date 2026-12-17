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

    /// A sheet set and cleared before SwiftUI presented it never reports a dismissal, so a later
    /// request settles it and shows without waiting for one.
    func testARequestAfterACloseSettlesItAndShowsWithoutWaitingForTheDismissal() {
        var queue = GrocerySheetQueue()
        queue.present(.filters)
        queue.close()

        guard case .other = queue.present(.categoryFill) else { return XCTFail("Filters were settled") }
        XCTAssertEqual(queue.current?.id, "categoryFill")
        guard case .none = queue.sheetDismissed() else { return XCTFail("Category fill is still showing") }
        XCTAssertEqual(queue.current?.id, "categoryFill")
    }

    /// Review round 1: a request arriving while the Add sheet closed after a one-time choice
    /// dropped the one-time editor, and skipped the Add sheet's follow-up.
    func testARequestWhileTheAddSheetClosesKeepsTheOneTimeEditorFirst() throws {
        var queue = GrocerySheetQueue()
        queue.present(catalogAdd())
        queue.catalogAddChoseOneTime(editor("Candles"))
        queue.close()

        guard case .catalogAdd(let completion) = queue.present(.filters) else {
            return XCTFail("The closing Add sheet's follow-up runs")
        }
        XCTAssertNil(completion)
        XCTAssertEqual(try XCTUnwrap(queue.editorTarget).prefilledName, "Candles", "The chosen editor opens first")
        XCTAssertEqual(queue.next?.id, "filters", "The request follows it")

        guard case .none = queue.sheetDismissed() else {
            return XCTFail("SwiftUI's late dismissal of the Add sheet is already settled")
        }
        XCTAssertNotNil(queue.editorTarget)

        queue.closeEditor()
        guard case .editor = queue.sheetDismissed() else { return XCTFail("Editor closed") }
        XCTAssertEqual(queue.current?.id, "filters")
    }

    func testARequestWhileTheAddSheetClosesStillReportsItsCompletion() throws {
        let needID = UUID()
        var queue = GrocerySheetQueue()
        queue.present(catalogAdd())
        queue.catalogAddCompleted(.added(needID), scope: scope)
        queue.close()

        guard case .catalogAdd(let completion) = queue.present(.editor(editor())),
              case .added(let id) = try XCTUnwrap(completion).0 else { return XCTFail("Completion reported") }
        XCTAssertEqual(id, needID)
        XCTAssertNotNil(queue.editorTarget, "With nothing handed off, the request shows at once")
        guard case .none = queue.sheetDismissed() else { return XCTFail("Already settled") }
    }

    func testReplacingAQueuedAddSheetReportsItClosed() {
        var queue = GrocerySheetQueue()
        queue.present(.filters)
        queue.present(catalogAdd())

        guard case .catalogAdd(let completion) = queue.present(.categoryFill) else {
            return XCTFail("The dropped Add sheet releases its creation")
        }
        XCTAssertNil(completion)
        XCTAssertEqual(queue.next?.id, "categoryFill")
    }

    func testReplacingAQueuedAddSheetWithAnotherKeepsTheCreationOpen() {
        var queue = GrocerySheetQueue()
        queue.present(.filters)
        queue.present(catalogAdd())

        guard case .none = queue.present(catalogAdd()) else {
            return XCTFail("The new Add sheet's own close releases the creation")
        }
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

    private func quantity(_ name: String = "Eggs") -> GroceryQuantityRequest {
        GroceryQuantityRequest(needID: UUID(), itemName: name, quantity: 2, revision: 1)
    }

    /// SHOPPING-434: the quantity sheet and store picker wait their turn like other sheets.
    func testAnEditorWaitsForTheQuantitySheetAndOpensWhenItCloses() {
        var queue = GrocerySheetQueue()
        queue.present(.quantity(quantity()))
        let target = editor("Milk")
        queue.present(.editor(target))
        XCTAssertEqual(queue.current?.id.hasPrefix("quantity-"), true, "the quantity sheet stays open")
        XCTAssertEqual(queue.next?.id, "editor-\(target.id.uuidString)")

        queue.close()
        guard case .other = queue.sheetDismissed() else { return XCTFail("The quantity sheet closed") }
        XCTAssertEqual(queue.editorTarget?.id, target.id)
    }

    func testTheQuantitySheetWaitsForTheEditor() {
        var queue = GrocerySheetQueue()
        queue.present(.editor(editor()))
        let request = quantity()
        queue.present(.quantity(request))
        XCTAssertNotNil(queue.editorTarget)
        queue.closeEditor()
        guard case .editor = queue.sheetDismissed() else { return XCTFail("The editor closed") }
        XCTAssertEqual(queue.current?.id, "quantity-\(request.id.uuidString)")
    }

    func testAnotherQuantitySheetReplacesTheOpenOneInPlace() {
        var queue = GrocerySheetQueue()
        queue.present(.quantity(quantity("Eggs")))
        let milk = quantity("Milk")
        queue.present(.quantity(milk))
        XCTAssertEqual(queue.current?.id, "quantity-\(milk.id.uuidString)")
        XCTAssertNil(queue.next)
    }

    func testAShareWaitsForTheStorePicker() {
        var queue = GrocerySheetQueue()
        queue.present(.storePicker)
        let share = GroceryStoreShare(text: "Milk")
        queue.present(.storeShare(share))
        XCTAssertEqual(queue.current?.id, "storePicker")
        queue.close()
        guard case .other = queue.sheetDismissed() else { return XCTFail("The picker closed") }
        XCTAssertEqual(queue.current?.id, "storeShare-\(share.id.uuidString)")
    }

    func testPickingAnotherStoreDropsTheWaitingShare() {
        var queue = GrocerySheetQueue()
        queue.present(.storePicker)
        queue.present(.storeShare(GroceryStoreShare(text: "Milk")))
        queue.dropWaitingStoreShare()
        queue.close()
        guard case .other = queue.sheetDismissed() else { return XCTFail("The picker closed") }
        XCTAssertNil(queue.current)
    }

    func testDroppingAWaitingShareKeepsOtherWaitingSheets() {
        var queue = GrocerySheetQueue()
        queue.present(.storePicker)
        queue.present(.filters)
        queue.dropWaitingStoreShare()
        XCTAssertEqual(queue.next?.id, "filters")
    }

    // MARK: Quantity request

    func testQuantitySheetSavesOnlyWhileTheGroceryIsUnchangedOnTheList() {
        let request = quantity()
        XCTAssertTrue(request.canSave(currentRevision: 1, writePending: false))
        XCTAssertFalse(request.itemChanged(currentRevision: 1))
        XCTAssertFalse(request.canSave(currentRevision: 1, writePending: true), "a write is still saving")
        XCTAssertFalse(request.canSave(currentRevision: 2, writePending: false))
        XCTAssertTrue(request.itemChanged(currentRevision: 2))
        XCTAssertFalse(request.canSave(currentRevision: nil, writePending: false), "the grocery left the list")
        XCTAssertTrue(request.itemChanged(currentRevision: nil))
    }

    func testFailuresAreTitledByAction() {
        let error = NSError(domain: "test", code: 1)
        XCTAssertEqual(GroceryActionFailure(action: .load, error: error).title, "Couldn’t load groceries")
        let actions: [GroceryActionFailure.Action] = [.addToCart, .removeFromCart, .changeQuantity,
                                                      .undoRemove]
        let titles = actions.map { GroceryActionFailure(action: $0, error: error).title }
        XCTAssertFalse(titles.contains("Couldn’t load groceries"), "Action failures aren't load failures")
        XCTAssertEqual(Set(titles).count, actions.count)
    }
}
