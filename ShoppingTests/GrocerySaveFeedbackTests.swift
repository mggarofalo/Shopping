import XCTest
@testable import Shopping

final class GrocerySaveFeedbackTests: XCTestCase {
    private let household = UUID()
    private let list = UUID()
    private let dairy = UUID()
    private let bakery = UUID()

    private var selection: PersistenceSelection { PersistenceSelection(householdID: household, listID: list) }

    private func pending(editing: Bool = false, from original: UUID? = nil, to saved: UUID? = nil,
                         expectsUncarted: Bool = true) -> PendingSavedNeed {
        PendingSavedNeed(id: UUID(), scope: GroceryAddScope(householdID: household, listID: list,
            selectedStoreID: nil, selectedStoreName: nil), expectsUncarted: expectsUncarted,
            originalCategoryID: original, savedCategoryID: saved, wasEditing: editing, addsCatalogItem: false)
    }

    private func readiness(_ pending: PendingSavedNeed, editorOpen: Bool = false,
                           selection: PersistenceSelection? = nil, listResolved: Bool = true,
                           need: GrocerySaveFeedback.VisibleNeed?) -> GrocerySaveFeedback.Readiness {
        GrocerySaveFeedback.readiness(pending, editorOpen: editorOpen, selection: selection ?? self.selection,
                                      listResolved: listResolved, need: { need })
    }

    // MARK: Readiness

    func testReadyOnceTheSavedGroceryIsVisibleOutOfTheCart() {
        let need = GrocerySaveFeedback.VisibleNeed(isInMyCart: false, categoryID: dairy)
        XCTAssertEqual(readiness(pending(), need: need), .ready)
        XCTAssertEqual(readiness(pending(editing: true, from: bakery, to: dairy), need: need), .ready)
    }

    func testWaitsWhileTheEditorIsOpenWithoutLookingTheGroceryUp() {
        var lookedUp = false
        let result = GrocerySaveFeedback.readiness(pending(), editorOpen: true, selection: selection,
            listResolved: false, need: { lookedUp = true; return nil })
        XCTAssertEqual(result, .wait, "an open editor waits even if the list no longer resolves")
        XCTAssertFalse(lookedUp)
    }

    func testWaitsUntilTheSaveIsMerged() {
        XCTAssertEqual(readiness(pending(), need: nil), .wait, "the grocery is not in this context yet")
        XCTAssertEqual(readiness(pending(editing: true, from: bakery, to: dairy),
            need: .init(isInMyCart: false, categoryID: bakery)), .wait, "the category change has not merged yet")
    }

    func testWaitsWhileTheGroceryIsStillCarted() {
        let carted = GrocerySaveFeedback.VisibleNeed(isInMyCart: true, categoryID: nil)
        XCTAssertEqual(readiness(pending(), need: carted), .wait)
        XCTAssertEqual(readiness(pending(expectsUncarted: false), need: carted), .ready,
                       "an edit of a carted grocery does not wait for it to leave the cart")
    }

    func testDropsWhenTheHomeOrListChangedOrTheListNoLongerResolves() {
        var lookedUp = false
        let otherHome = PersistenceSelection(householdID: UUID(), listID: list)
        XCTAssertEqual(GrocerySaveFeedback.readiness(pending(), editorOpen: false, selection: otherHome,
            listResolved: true, need: { lookedUp = true; return nil }), .drop)
        XCTAssertFalse(lookedUp)
        let visible = GrocerySaveFeedback.VisibleNeed(isInMyCart: false, categoryID: nil)
        XCTAssertEqual(readiness(pending(), selection: PersistenceSelection(householdID: household, listID: UUID()),
                                 need: visible), .drop)
        XCTAssertEqual(readiness(pending(), listResolved: false, need: visible), .drop)
    }

    // MARK: Message

    private func message(_ pending: PendingSavedNeed, inCart: Bool = false, narrowed: Bool = false,
                         visible: Bool = true) -> GrocerySaveFeedback.Message? {
        GrocerySaveFeedback.message(pending, name: "Milk", categoryName: "Dairy", isInMyCart: inCart,
                                    isNarrowed: narrowed, isVisible: visible)
    }

    func testMovedCategoryAnnouncesTheNewCategory() {
        XCTAssertEqual(message(pending(editing: true, from: bakery, to: dairy)),
            .init(text: "Milk moved to Dairy.", severity: .success, offersShowAll: false))
    }

    func testFilteredSaveOffersShowAll() {
        XCTAssertEqual(message(pending(), narrowed: true, visible: false),
            .init(text: "Saved to groceries. Current filters hide this item.", severity: .notice, offersShowAll: true))
    }

    func testMovedAndFilteredSaysBothAndOffersShowAll() {
        XCTAssertEqual(message(pending(editing: true, from: bakery, to: dairy), narrowed: true, visible: false),
            .init(text: "Milk moved to Dairy. Current filters hide this item.", severity: .notice, offersShowAll: true))
    }

    func testNoToastWhenNothingMovedOrHidesIt() {
        XCTAssertNil(message(pending()))
        XCTAssertNil(message(pending(editing: true, from: dairy, to: dairy), narrowed: true, visible: true))
        XCTAssertNil(message(pending(), narrowed: false, visible: false),
                     "an unnarrowed view hides nothing the read left out")
        XCTAssertNil(message(pending(), inCart: true, narrowed: true, visible: false),
                     "a grocery in my cart is not hidden by filters")
    }

    func testCategoryNameIsReadOnlyForAMove() {
        var read = false
        _ = GrocerySaveFeedback.message(pending(), name: "Milk", categoryName: { read = true; return "Dairy" }(),
                                        isInMyCart: false, isNarrowed: true, isVisible: false)
        XCTAssertFalse(read)
    }
}
