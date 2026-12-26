import XCTest

/// openspec/specs/household-settings and import: stores, categories and people in Settings,
/// and the import below the system file picker. `-importPick` stands in for the picker.
@MainActor
final class SettingsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launched(fixture: String, importPick: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-importPick", importPick]
        app.launch()
        return app
    }

    /// Stores: add, a duplicate refused, rename and its undo, reorder, and a store in use that
    /// cannot be deleted. A person can be deleted, which clears the assignment. Last, a file
    /// that is not an export changes nothing.
    func testEntriesAddRenameReorderDeleteAndTheirRefusals() {
        let app = launched(fixture: "small", importPick: "a photo")
        app.tabBars.buttons["Settings"].tap()
        app.buttons["Stores"].tap()

        let add = app.textFields["Add store"]
        add.tap()
        add.typeText("Aldi\n")
        XCTAssertTrue(app.buttons["Aldi"].waitForExistence(timeout: 5))
        XCTAssertTrue(add.hasKeyboardFocus, "The add field keeps the keyboard for the next store.")
        XCTAssertEqual(add.value as? String, "Add store", "The field is empty again.")

        add.typeText("costco\n")
        XCTAssertTrue(app.alerts["“Costco” already exists."].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()
        // The refused name is still there to correct. Clearing it and Return puts the keyboard
        // away, so it is not over the list for the reorder below.
        XCTAssertEqual(add.value as? String, "costco")
        add.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))

        app.buttons["Aldi"].tap()
        let name = app.alerts.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText(" Nord")
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Aldi Nord"].waitForExistence(timeout: 5))
        app.buttons["Undo Rename Aldi Nord"].tap()
        XCTAssertTrue(app.buttons["Aldi"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Aldi Nord"].exists)

        // Aldi was added last; dragging its handle to the top makes it the first store.
        XCTAssertLessThan(app.buttons["Costco"].frame.minY, app.buttons["Aldi"].frame.minY)
        app.buttons["Edit"].tap()
        // Slowly, with a pause at each end: a quick drag is not picked up on a slow simulator.
        let handle = app.buttons["Reorder Aldi"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
let top = app.buttons["Reorder Costco"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
        handle.press(forDuration: 1.5, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 1)
        app.navigationBars.buttons["Done"].tap()
        XCTAssertLessThan(app.buttons["Aldi"].frame.minY, app.buttons["Costco"].frame.minY)
        XCTAssertTrue(app.buttons["Undo Reorder"].exists)

        app.buttons["Costco"].swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.alerts["2 items use Costco. Move them first."].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["Costco"].exists)

        app.navigationBars.buttons["Settings"].tap()
        app.buttons["People"].tap()
        app.buttons["Sam"].swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.buttons["Undo Delete Sam"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Sam"].exists)

        app.navigationBars.buttons["Settings"].tap()
        app.buttons["Import from the old app"].tap()
        let failed = app.alerts["Nothing was imported"]
        XCTAssertTrue(failed.waitForExistence(timeout: 5))
        XCTAssertTrue(failed.staticTexts["This file is not a Shopping export."].exists)
        failed.buttons["OK"].tap()

        app.tabBars.buttons["Groceries"].tap()
        XCTAssertEqual(app.row("Milk").value as? String, "Urgent, Quantity 2, the big one · whole, Any store")
    }

    /// An empty Home offers the import on the list. Importing again from Settings asks once,
    /// replaces what is there, shows the counts and leaves nothing to undo.
    func testImportFromTheEmptyListThenReplaceFromSettings() {
        let app = launched(fixture: "empty", importPick: "small")
        XCTAssertTrue(app.staticTexts["The list is empty"].waitForExistence(timeout: 10))
        app.buttons["Import from the old app"].tap()
        let confirm = app.alerts["Replace this Home’s contents?"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.buttons["Replace"].tap()
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Import from the old app"].exists, "The list is no longer empty.")

        let field = app.textFields["Add an item"]
        field.tap()
        field.typeText("Test item\n\n")
        XCTAssertTrue(app.row("Test item").exists)

        app.tabBars.buttons["Settings"].tap()
        app.buttons["Import from the old app"].tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.buttons["Replace"].tap()
        let done = app.alerts["Imported"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(done.staticTexts["2 stores, 2 categories, 1 person, 6 catalog items and 3 listed items."].exists)
        done.buttons["OK"].tap()
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Undo '")).firstMatch.exists)

        app.tabBars.buttons["Groceries"].tap()
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 5))
        XCTAssertFalse(app.row("Test item").exists, "The import replaced what was there.")
    }
}

private extension XCUIElement {
    var hasKeyboardFocus: Bool {
        (value(forKey: "hasKeyboardFocus") as? Bool) ?? false
    }
}
