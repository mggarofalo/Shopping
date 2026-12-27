import XCTest

/// openspec/specs/watch, on the Watch's own Home file. Each launch starts from a fresh fixture.
@MainActor
final class WatchTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// One tap carts, one tap uncarts, and a checkout can be undone until I leave the cart.
    func testCartCheckOutAndUndo() {
        let app = launched(fixture: "small")
        XCTAssertTrue(app.buttons["Milk"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.buttons["Milk"].value as? String, "Quantity 2, the big one · whole · Sam, Any store")
        let undo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Undo'")).firstMatch

        app.buttons["Milk"].tap()
        XCTAssertTrue(app.buttons["Milk"].waitForNonExistence(timeout: 2), "A carted item leaves the list.")
        app.buttons["Apples"].tap()
        shoot(app, "list-after-carting")

        app.buttons["In my cart"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Check out (2)"].waitForExistence(timeout: 2))
        shoot(app, "cart")
        app.buttons["Apples"].tap()
        XCTAssertTrue(app.buttons["Check out (1)"].waitForExistence(timeout: 2), "A tap in the cart uncarts.")
        XCTAssertFalse(undo.exists, "Uncarting offers no Undo.")

        app.buttons["Check out (1)"].tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 2))
        shoot(app, "after-checkout")
        XCTAssertEqual(undo.label, "Undo Check out (1)")
        undo.tap()
        XCTAssertTrue(app.buttons["Milk"].waitForExistence(timeout: 2), "Undo puts the item back in my cart.")

        app.buttons["Check out (1)"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Apples"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["Milk"].exists, "Checkout takes the item off the list.")
        app.buttons["In my cart"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Your cart is empty"].waitForExistence(timeout: 2))
        XCTAssertFalse(undo.exists, "Undo went when I left the cart.")
    }

    /// The store chosen on the Watch decides which items show.
    func testChooseAStore() {
        let app = launched(fixture: "small")
        XCTAssertTrue(app.buttons["Milk"].waitForExistence(timeout: 20))
        app.swipeUp()
        XCTAssertTrue(app.buttons["Paper towels"].waitForExistence(timeout: 2))

        app.buttons["Store"].firstMatch.tap()
        shoot(app, "stores")
        app.buttons["Whole Foods"].tap()
        XCTAssertTrue(app.staticTexts["Whole Foods"].waitForExistence(timeout: 2), "The bar names the chosen store.")
        XCTAssertTrue(app.buttons["Milk"].waitForExistence(timeout: 2))
        shoot(app, "store-chosen")
        app.swipeUp()
        XCTAssertFalse(app.buttons["Paper towels"].exists, "An item restricted to another store is not shown.")
    }

    /// With no Home the Watch says where to set one up and offers nothing else.
    func testNoHome() {
        let app = launched(fixture: "empty")
        XCTAssertTrue(app.staticTexts["Set up on iPhone"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.buttons.count, 0)
        shoot(app, "no-home")
    }

    private func launched(fixture: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture]
        app.launch()
        return app
    }

    /// Keeps a screenshot in the result bundle.
    private func shoot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
