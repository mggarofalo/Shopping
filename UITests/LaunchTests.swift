import XCTest

/// openspec/specs/app-navigation and responsiveness: what is on screen at launch.
@MainActor
final class LaunchTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testListRowsAndTabsAtLaunch() {
        let app = XCUIApplication.launched(fixture: "small")

        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 10))
        XCTAssertEqual(app.row("Milk").value as? String, "Urgent, Quantity 2, the big one · whole · Sam, Any store")
        XCTAssertTrue(app.row("Apples").exists)
        XCTAssertTrue(app.row("Paper towels").exists)
        XCTAssertFalse(app.row("Butter").exists, "Butter is in the catalog and not on the list.")

        let tabs = app.tabBars.buttons
        XCTAssertTrue(tabs["Groceries"].isSelected)
        XCTAssertTrue(tabs["Catalog"].exists)
        XCTAssertTrue(tabs["Settings"].exists)
        XCTAssertTrue(app.buttons["In my cart"].exists)
    }

    func testUnreadableHomeSaysSoAndShowsNoList() {
        let app = XCUIApplication.launched(fixture: "unreadable")

        XCTAssertTrue(app.staticTexts["The Home could not be opened"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }
}
