import XCTest

/// openspec/specs/grocery-list, store-views and responsiveness: adding, editing and
/// narrowing the list. The `small` fixture lists Apples, Milk and Paper towels.
@MainActor
final class GroceryListTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// New items, a catalog match and a category, all from the add field with one tap on it.
    func testAddNewItemsAndAMatchWithoutLeavingTheList() {
        let app = XCUIApplication.launched(fixture: "small")
        let field = app.textFields["Add an item"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))

        field.tap()
        field.typeText("Oat milk\n")
        XCTAssertEqual(app.row("Oat milk").value as? String, "Any store")
        // No second tap: typing only works if the field kept focus. That the keyboard never
        // dropped and rose again is checked in ResponsivenessTests, which counts its rises.
        field.typeText("Flour\n")
        XCTAssertTrue(app.row("Flour").exists)
        XCTAssertEqual(field.value as? String, "Add an item", "The field is empty again.")
        XCTAssertEqual(app.keyboards.count, 1, "The keyboard is still up.")
        XCTAssertEqual(app.sheets.count + app.alerts.count, 0)
        XCTAssertTrue(app.buttons["In my cart"].exists, "Still on the list.")

        field.typeText("but")
        app.buttons["Butter"].tap()
        XCTAssertTrue(app.row("Butter").exists)
        XCTAssertEqual(field.value as? String, "Add an item")

        // The options sit in one menu at the field's end. Butter keeps its own category and
        // stores, so none is offered for it.
        let options = app.buttons["New item options"]
        XCTAssertFalse(options.exists, "Nothing is typed, so there is nothing to set.")
        field.typeText("butter")
        options.tap()
        XCTAssertTrue(app.buttons["One-time"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["New item category"].exists)
        XCTAssertFalse(app.buttons["Item stores"].exists)
        app.buttons["One-time"].tap() // A one-time item is always new, so it takes a category and stores.
        options.tap()
        XCTAssertTrue(app.buttons["New item category"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Item stores"].exists)
        app.buttons["One-time"].tap()
        field.typeText(" beans\n")
        XCTAssertTrue(app.row("butter beans").exists, "A new item, named as typed.")

        field.typeText("Kale")
        options.tap()
        app.buttons["New item category"].tap()
        app.buttons["Produce"].tap()
        field.typeText("\n")
        XCTAssertTrue(app.row("Kale").exists)
        XCTAssertEqual(app.keyboards.count, 1, "The menu did not take the keyboard.")

        // Kale went under Produce: the Dairy filter hides it and the Produce filter shows it.
        app.chooseCategory("Dairy")
        XCTAssertTrue(app.row("Butter").exists)
        XCTAssertFalse(app.row("Kale").exists)
        app.chooseCategory("Produce")
        XCTAssertTrue(app.row("Kale").exists)
        XCTAssertFalse(app.row("Butter").exists)
    }

    /// Keys that arrive faster than the screen redraws, as from a hardware keyboard: each
    /// Return empties the field before the next key lands, so no name runs into the next.
    func testNamesTypedStraightThroughReturnAreAllAdded() {
        let app = XCUIApplication.launched(fixture: "empty")
        let field = app.textFields["Add an item"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        let names = ["Oat milk", "Flour", "Eggs", "Kale", "Rice", "Soap", "Tea", "Yeast"]

        field.tap()
        // One burst; the last Return is on an empty field, which lets the keyboard go.
        field.typeText(names.map { $0 + "\n" }.joined() + "\n")
        for name in names {
            XCTAssertTrue(app.row(name).waitForExistence(timeout: 2), "\(name) is on the list.")
        }
        XCTAssertEqual(field.value as? String, "Add an item", "The field is empty again.")
    }

    func testEditOnOneSheetAndRemove() {
        let app = XCUIApplication.launched(fixture: "small")
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 10))

        app.row("Paper towels").tap()
        let quantity = app.textFields["None"]
        XCTAssertTrue(quantity.waitForExistence(timeout: 2))
        quantity.tap()
        quantity.typeText("0")
        XCTAssertFalse(app.buttons["Done"].isEnabled, "0 is refused.")
        XCTAssertTrue(app.staticTexts["Quantity is blank or a whole number from 1 to 99."].exists)
        quantity.typeText(XCUIKeyboardKey.delete.rawValue + "3")
        app.buttons["Item category"].tap()
        app.buttons["Dairy"].tap()
        app.buttons["Done"].tap()

        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 2))
        XCTAssertEqual(app.row("Paper towels").value as? String, "Quantity 3, Costco")
        XCTAssertFalse(app.buttons["Done"].exists, "The sheet closed and nothing else opened.")
        app.chooseCategory("Dairy")
        XCTAssertTrue(app.row("Paper towels").exists, "Paper towels are under Dairy.")

        app.chooseCategory("All categories")
        XCTAssertEqual(app.row("Paper towels").value as? String, "Quantity 3, Costco")

        app.row("Paper towels").swipeLeft()
        app.buttons["Remove"].tap()
        XCTAssertFalse(app.row("Paper towels").exists)
        XCTAssertTrue(app.row("Milk").exists)
    }

    /// Search narrows by name, and closing it gives the bar back: the list and cart switch
    /// and the filter menu sit where the open search field does.
    func testSearchNarrowsAndCloses() {
        let app = XCUIApplication.launched(fixture: "small")
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 10))

        let search = app.searchFields["Search the list"]
        search.tap()
        search.typeText("mil")
        XCTAssertTrue(app.row("Milk").exists)
        XCTAssertFalse(app.row("Paper towels").exists)

        app.navigationBars.buttons["Close"].tap()
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 2), "Closing the search clears it.")
        XCTAssertTrue(app.buttons["In my cart"].isHittable)
        XCTAssertTrue(app.buttons["Filters"].isHittable)
    }

    func testStoreNarrowsSaysWhyAnAddIsHiddenAndResets() {
        let app = XCUIApplication.launched(fixture: "small")
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 10))

        app.chooseStore("Whole Foods")
        XCTAssertEqual(app.buttons["Filters"].label, "Whole Foods", "The bar names the selected store.")
        XCTAssertFalse(app.row("Paper towels").exists, "Paper towels are bought only at Costco.")
        XCTAssertTrue(app.row("Milk").exists)

        // An add that shows no new row says why, on a line above the field, with no alert.
        let field = app.textFields["Add an item"]
        let notice = app.staticTexts["Add notice"]
        field.tap()
        field.typeText("paper towels\n")
        XCTAssertTrue(notice.waitForExistence(timeout: 2))
        XCTAssertEqual(notice.label, "Paper towels: already on the list, hidden at Whole Foods.")
        XCTAssertEqual(app.sheets.count + app.alerts.count, 0)
        app.buttons["Show all stores"].tap()
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 2))
        XCTAssertFalse(notice.exists)

        app.buttons["Add Milk to my cart"].tap()
        field.typeText("milk\n")
        XCTAssertEqual(notice.label, "Milk: already in my cart.")
        XCTAssertFalse(app.row("Milk").exists, "Milk stays in my cart.")
        XCTAssertEqual(app.keyboards.count, 1, "The keyboard is still up.")
        field.typeText("a")
        XCTAssertFalse(notice.exists, "The line goes when the next add starts.")
        field.typeText(XCUIKeyboardKey.delete.rawValue + "\n") // An empty Return lets the keyboard go.

        app.chooseStore("Costco")
        XCTAssertEqual(app.row("Paper towels").value as? String, "Costco")

        app.chooseCategory("Dairy") // Milk, the only Dairy item listed, is in my cart.
        XCTAssertTrue(app.staticTexts["Nothing matches"].waitForExistence(timeout: 2))
        app.buttons["Show everything"].tap()
        XCTAssertTrue(app.row("Apples").exists)
        XCTAssertEqual(app.row("Paper towels").value as? String, "Costco")
    }

    func testStoresSayWhatIsStillToBuyThere() {
        let app = XCUIApplication.launched(fixture: "typical")
        XCTAssertTrue(app.row("Salmon").waitForExistence(timeout: 10))

        app.buttons["Filters"].tap()
        XCTAssertEqual(app.store("Costco").label, "Costco, 1 only here, 1 here or elsewhere")
        XCTAssertEqual(app.store("Trader Joe's").label, "Trader Joe's, 1 here or elsewhere")
        XCTAssertEqual(app.store("Whole Foods").label, "Whole Foods, 1 only here")
        XCTAssertEqual(app.store("Target").label, "Target", "Nothing still to buy names Target.")
        XCTAssertLessThan(app.store("Costco").frame.minY, app.store("Trader Joe's").frame.minY)
        app.store("Whole Foods").tap()

        // The figures describe the stores, not the view: a selected store changes none of them.
        app.buttons["Add Salmon to my cart"].tap()
        app.buttons["Filters"].tap()
        XCTAssertEqual(app.store("Whole Foods").label, "Whole Foods", "Salmon is in my cart.")
        XCTAssertEqual(app.store("Costco").label, "Costco, 1 only here, 1 here or elsewhere")
        XCTAssertLessThan(app.store("Costco").frame.minY, app.store("Trader Joe's").frame.minY)
    }
}
