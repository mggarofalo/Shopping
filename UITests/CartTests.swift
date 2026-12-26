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
        XCTAssertEqual(app.row("Milk").value as? String, "Urgent, Quantity 2, the big one · whole · Sam, Any store")
        XCTAssertTrue(app.staticTexts["Dairy"].exists, "The cart is grouped by category.")
        XCTAssertTrue(app.buttons["Check out (3)"].exists)

        app.row("Milk").tap()
        app.steppers["Quantity"].buttons["Increment"].tap()
        XCTAssertEqual(app.row("Milk").value as? String, "Urgent, Quantity 3, the big one · whole · Sam, Any store")

        app.row("Apples").swipeLeft()
        app.buttons["Back to list"].tap()
        XCTAssertFalse(app.row("Apples").exists)
        app.row("Paper towels").swipeRight()
        app.buttons["Back to list"].tap()
        XCTAssertFalse(app.row("Paper towels").exists)

        // The filters show above the cart too, and say when they hide everything in it.
        app.buttons["Category filter"].tap()
        app.buttons["Produce"].tap()
        XCTAssertEqual(app.buttons["Category filter"].label, "Produce")
        XCTAssertTrue(app.staticTexts["Nothing matches"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Check out (1)"].exists, "Filters do not limit the checkout.")
        app.buttons["Show everything"].tap()
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 2))

        app.buttons["Move Milk back to the list"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].exists)
        XCTAssertFalse(app.buttons["Check out (0)"].exists, "Check out is hidden when my cart is empty.")

        app.buttons["List"].tap()
        XCTAssertEqual(app.row("Milk").value as? String, "Urgent, Quantity 3, the big one · whole · Sam, Any store")
        XCTAssertTrue(app.row("Apples").exists)
    }

    func testCheckoutIsUndoneAfterRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "small", "-fixture-run", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 10))

        app.buttons["Add Milk to my cart"].tap()
        app.buttons["Add Apples to my cart"].tap()
        app.buttons["In my cart"].tap()
        app.buttons["Check out (2)"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].exists)
        app.buttons["List"].tap()
        XCTAssertTrue(app.row("Paper towels").exists)
        XCTAssertFalse(app.row("Milk").exists, "Checkout takes the item off the list.")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 10))
        XCTAssertFalse(app.row("Milk").exists, "The checkout was saved.")

        app.buttons["Undo Check out (2)"].tap()
        app.buttons["In my cart"].tap()
        XCTAssertEqual(app.row("Milk").value as? String, "Urgent, Quantity 2, the big one · whole · Sam, Any store")
        XCTAssertTrue(app.row("Apples").exists)

        // Stepping back twice more undoes the two cartings made before the relaunch.
        app.buttons["Undo Cart Apples"].tap()
        app.buttons["Undo Cart Milk"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].exists)
        app.buttons["List"].tap()
        XCTAssertTrue(app.row("Milk").exists)
        XCTAssertTrue(app.row("Apples").exists)
    }
}
