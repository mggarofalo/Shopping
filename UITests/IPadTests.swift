import UIKit
import XCTest

/// The app in an iPad's full window, where the system puts the tabs at the top of the screen
/// and the app keeps its rows in one column. They run only on an iPad simulator and are
/// skipped on an iPhone, which the other classes cover.
@MainActor
final class IPadTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "These need an iPad simulator.")
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    /// openspec/specs/app-navigation · Tabs, In my cart: every screen is reached in a wide
    /// window, and a row's editor opens as one sheet.
    func testEveryScreenIsReachedInAWideWindow() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication.launched(fixture: "small")
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 10))
        XCTAssertEqual(app.tabBars.count, 0, "A wide window has its tabs in the bar at the top.")

        // The rows keep to a column; they do not run the width of the window.
        XCTAssertLessThan(app.row("Milk").frame.width, app.windows.firstMatch.frame.width * 0.75)

        app.row("Milk").tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.sheets.count + app.alerts.count, 0, "The editor is the one presentation.")
        app.buttons["Cancel"].tap()

        app.buttons["Add Milk to my cart"].tap()
        app.buttons["In my cart"].tap()
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Check out (1)"].exists)

        app.buttons["Catalog"].firstMatch.tap()
        XCTAssertTrue(app.row("Butter").waitForExistence(timeout: 5))
        app.buttons["New Item"].tap()
        XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()

        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Stores"].waitForExistence(timeout: 5))
    }

    /// openspec/specs/grocery-list · adding with Return, as a hardware keyboard does, and
    /// openspec/specs/home-sharing · Invite by name and link: the share sheet opens on an iPad.
    func testReturnKeepsTheAddFieldAndAnInvitationOpensTheShareSheet() {
        let app = XCUIApplication.launched(fixture: "small")
        let field = app.textFields["Add an item"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Leeks\n")
        XCTAssertTrue(app.row("Leeks").waitForExistence(timeout: 5))
        // Typed with no tap: the keys reach the field only if it still has the cursor.
        app.typeText("Chard\n")
        XCTAssertTrue(app.row("Chard").waitForExistence(timeout: 5))

        app.buttons["Settings"].firstMatch.tap()
        app.buttons["Create Home"].tap()
        let myName = app.textFields["Your name"]
        myName.tap()
        myName.typeText("Sam")
        app.buttons["Create"].tap()
        let invite = app.textFields["Invite by name"]
        XCTAssertTrue(invite.waitForExistence(timeout: 10))
        invite.tap()
        invite.typeText("Alex\n")
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 15), "The share sheet opens with the link.")
    }
}
