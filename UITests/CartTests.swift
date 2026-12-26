import XCTest

/// openspec/specs/cart-and-checkout and undo-and-restore, for one shopper.
@MainActor
final class CartTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Carting and uncarting by the leading control and by both swipes, the quantity stepper,
    /// and the filters above the cart. The leading swipe comes from `cartAction(for:)` and the trailing one from the
    /// row's owner; both have to work on the same row.
    func testCartChangeQuantityAndUncart() {
        let app = XCUIApplication.launched(fixture: "small")
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 10))

        app.buttons["Add Milk to my cart"].tap()
        XCTAssertFalse(app.row("Milk").exists, "A carted item leaves my list.")
        app.row("Apples").swipeRight()
        app.buttons["Add to my cart"].tap()
        app.buttons["Add Paper towels to my cart"].tap()

        app.buttons["In my cart"].tap()
        XCTAssertEqual(app.row("Milk").value as? String, "Quantity 2, the big one · whole · Sam, Any store")
        XCTAssertTrue(app.staticTexts["Dairy"].exists, "The cart is grouped by category.")
        XCTAssertTrue(app.buttons["Check out (3)"].exists)

        app.row("Milk").tap()
        app.steppers["Quantity"].buttons["Increment"].tap()
        XCTAssertEqual(app.row("Milk").value as? String, "Quantity 3, the big one · whole · Sam, Any store")

        app.row("Apples").swipeLeft()
        app.buttons["Back to list"].tap()
        XCTAssertFalse(app.row("Apples").exists)
        app.row("Paper towels").swipeRight()
        app.buttons["Back to list"].tap()
        XCTAssertFalse(app.row("Paper towels").exists)

        // The filters show above the cart too, and say when they hide everything in it.
        app.chooseCategory("Produce")
        XCTAssertEqual(app.buttons["Filters"].label, "Produce", "The bar names the category filter in the cart too.")
        XCTAssertTrue(app.staticTexts["Nothing matches"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Check out (1)"].exists, "Filters do not limit the checkout.")
        app.buttons["Show everything"].tap()
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 2))

        app.buttons["Move Milk back to the list"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].exists)
        XCTAssertFalse(app.buttons["Check out (0)"].exists, "Check out is hidden when my cart is empty.")

        app.buttons["List"].tap()
        XCTAssertEqual(app.row("Milk").value as? String, "Quantity 3, the big one · whole · Sam, Any store")
        XCTAssertTrue(app.row("Apples").exists)
    }

    /// Undo is offered for a checkout, in In my cart, until the shopper leaves it. No other
    /// change puts an Undo control on any screen. A checkout is saved.
    func testUndoIsOfferedOnlyRightAfterACheckout() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "small", "-fixture-run", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 10))
        let undo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Undo'")).firstMatch

        app.row("Paper towels").swipeLeft()
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.row("Paper towels").waitForNonExistence(timeout: 2))
        XCTAssertFalse(undo.exists, "Removing an item offers no Undo on the list.")
        app.tabBars.buttons["Catalog"].tap()
        XCTAssertTrue(app.navigationBars["Catalog"].waitForExistence(timeout: 2))
        XCTAssertFalse(undo.exists)
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 2))
        XCTAssertFalse(undo.exists)
        app.tabBars.buttons["Groceries"].tap()

        app.buttons["Add Milk to my cart"].tap()
        app.buttons["Add Apples to my cart"].tap()
        app.buttons["In my cart"].tap()
        XCTAssertFalse(undo.exists, "Carting offers no Undo.")
        app.buttons["Check out (2)"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].exists)
        XCTAssertEqual(undo.label, "Undo Check out (2)")
        undo.tap()
        XCTAssertEqual(app.row("Milk").value as? String, "Quantity 2, the big one · whole · Sam, Any store")
        XCTAssertTrue(app.row("Apples").exists)
        XCTAssertFalse(undo.exists, "Undo is used once.")

        app.buttons["Check out (2)"].tap()
        XCTAssertTrue(undo.exists)
        app.buttons["List"].tap()
        XCTAssertFalse(app.row("Milk").exists, "Checkout takes the item off the list.")
        XCTAssertFalse(undo.exists)
        app.buttons["In my cart"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].exists)
        XCTAssertFalse(undo.exists, "Undo went when I left In my cart.")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["In my cart"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.row("Milk").exists, "The checkout was saved.")
        XCTAssertFalse(undo.exists)
    }
}
