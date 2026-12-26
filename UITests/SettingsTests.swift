import XCTest

/// openspec/specs/household-settings and import: stores, categories and people in Settings,
/// and the import below the system file picker.
@MainActor
final class SettingsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func settings(fixture: String = "small", importPick: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture] + (importPick.map { ["-importPick", $0] } ?? [])
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        return app
    }

    func testAddRenameAndUndoAStore() {
        let app = settings()
        app.buttons["Stores"].tap()

        let add = app.textFields["Add store"]
        add.tap()
        add.typeText("Aldi\n")
        XCTAssertTrue(app.buttons["Aldi"].waitForExistence(timeout: 5))
        XCTAssertTrue(add.hasKeyboardFocus, "The add field keeps the keyboard for the next store.")

        add.typeText("costco\n")
        XCTAssertTrue(app.alerts["“Costco” already exists."].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()

        app.buttons["Aldi"].tap()
        let name = app.alerts.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText(" Nord")
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Aldi Nord"].waitForExistence(timeout: 5))

        app.buttons["Undo Rename Aldi Nord"].tap()
        XCTAssertTrue(app.buttons["Aldi"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Aldi Nord"].exists)
    }

    func testAStoreInUseCannotBeDeletedAndAPersonCan() {
        let app = settings()
        app.buttons["Stores"].tap()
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

        app.tabBars.buttons["Groceries"].tap()
        XCTAssertEqual(app.row("Milk").value as? String, "Urgent, Quantity 2, the big one · whole, Any store")
    }

    func testImportAsksOnceThenReplacesTheHomeAndShowsCounts() {
        let app = settings(fixture: "typical", importPick: "small")
        app.buttons["Import from the old app"].tap()

        let confirm = app.alerts["Replace this Home’s contents?"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.buttons["Replace"].tap()

        let done = app.alerts["Imported"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(done.staticTexts["2 stores, 2 categories, 1 person, 6 catalog items and 3 listed items."].exists)
        done.buttons["OK"].tap()
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Undo '")).firstMatch.exists)

        app.tabBars.buttons["Groceries"].tap()
        XCTAssertTrue(app.row("Paper towels").waitForExistence(timeout: 5))
    }

    func testAFileThatIsNotAnExportChangesNothing() {
        let app = settings(importPick: "a photo")
        app.buttons["Import from the old app"].tap()

        let failed = app.alerts["Nothing was imported"]
        XCTAssertTrue(failed.waitForExistence(timeout: 5))
        XCTAssertTrue(failed.staticTexts["This file is not a Shopping export."].exists)
        failed.buttons["OK"].tap()

        app.tabBars.buttons["Groceries"].tap()
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 5))
    }
}

private extension XCUIElement {
    var hasKeyboardFocus: Bool {
        (value(forKey: "hasKeyboardFocus") as? Bool) ?? false
    }
}
