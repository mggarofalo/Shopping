import XCTest

/// openspec/specs/cart-and-checkout and undo-and-restore, for one shopper.
@MainActor
final class CartTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testCartChangeQuantityAndUncart() {
        let app = XCUIApplication.launched(fixture: "small")
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 10))

        app.buttons["Add Milk to my cart"].tap()
        XCTAssertTrue(app.row("Milk").waitForNonExistence(timeout: 5), "A carted item leaves my list.")

        app.buttons["In my cart"].tap()
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 5))
        XCTAssertEqual(app.row("Milk").value as? String, "Urgent, Quantity 2, the big one · whole · Sam, Any store")
        XCTAssertTrue(app.staticTexts["Dairy"].exists, "The cart is grouped by category.")
        XCTAssertTrue(app.buttons["Check out (1)"].exists)

        app.row("Milk").tap()
        app.steppers["Quantity"].buttons["Increment"].tap()
        XCTAssertEqual(app.row("Milk").value as? String, "Urgent, Quantity 3, the big one · whole · Sam, Any store")

        app.buttons["Move Milk back to the list"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Check out (0)"].exists, "Check out is hidden when my cart is empty.")

        app.buttons["List"].tap()
        XCTAssertEqual(app.row("Milk").value as? String, "Urgent, Quantity 3, the big one · whole · Sam, Any store")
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
        XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 5))
        app.buttons["List"].tap()
        XCTAssertTrue(app.row("Paper towels").exists)
        XCTAssertFalse(app.row("Milk").exists, "Checkout takes the item off the list.")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 10))
        XCTAssertFalse(app.row("Milk").exists, "The checkout was saved.")

        app.buttons["Undo Check out (2)"].tap()
        app.buttons["In my cart"].tap()
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 5))
        XCTAssertEqual(app.row("Milk").value as? String, "Urgent, Quantity 2, the big one · whole · Sam, Any store")
        XCTAssertTrue(app.row("Apples").exists)

        // Stepping back twice more undoes the two cartings made before the relaunch.
        app.buttons["Undo Cart Apples"].tap()
        app.buttons["Undo Cart Milk"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 5))
        app.buttons["List"].tap()
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 2))
        XCTAssertTrue(app.row("Apples").exists)
    }

    /// The leading swipe comes from `cartAction(for:)` and the trailing one from the row's
    /// owner, as on the grocery list. Both have to work on the same row.
    func testLeadingAndTrailingSwipesShareARow() {
        let app = XCUIApplication.launched(fixture: "small")
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 10))

        app.row("Milk").swipeRight()
        app.buttons["Add to my cart"].tap()
        XCTAssertTrue(app.row("Milk").waitForNonExistence(timeout: 5))
        app.buttons["Add Apples to my cart"].tap()

        app.buttons["In my cart"].tap()
        app.row("Milk").swipeLeft()
        app.buttons["Back to list"].tap()
        XCTAssertTrue(app.row("Milk").waitForNonExistence(timeout: 5))

        app.row("Apples").swipeRight()
        app.buttons["Back to list"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 5))
    }
}
