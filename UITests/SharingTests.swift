import XCTest

/// openspec/specs/home-sharing, sync and undo-and-restore, as far as a simulator can go: it
/// has no iCloud account, so `App/Sharing/FixtureCloud.swift` stands in for iCloud. These
/// drive the screens and the app's own rules; nothing here has met a server.
@MainActor
final class SharingTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Keeps a picture of the screen with the test's results, for the PR.
    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launched(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "small"] + arguments
        app.launch()
        return app
    }

    /// Creates the Home from Settings, giving my name as Sam.
    private func createHome(_ app: XCUIApplication) {
        app.tabBars.buttons["Settings"].tap()
        app.buttons["Create Home"].tap()
        let myName = app.textFields["Your name"]
        myName.tap()
        myName.typeText("Sam")
        snap("create-home")
        app.buttons["Create"].tap()
    }

    /// Invites someone and closes the share sheet the invitation opens.
    private func invite(_ name: String, in app: XCUIApplication) {
        let field = app.textFields["Invite by name"]
        field.tap()
        field.typeText(name + "\n")
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "The share sheet opens with the link.")
        snap("invite-share-sheet")
        // The first share sheet on a new simulator is still settling when it first exists:
        // its Close button may not be there yet, and a tap that lands then is lost.
        let close = app.buttons["Close"].firstMatch
        for _ in 0..<4 where sheet.exists {
            guard close.waitForExistence(timeout: 10), close.isHittable else { continue }
            close.tap()
            if sheet.waitForNonExistence(timeout: 5) { break }
        }
        XCTAssertFalse(sheet.exists, "The share sheet closes.")
    }

    /// A device finds the Home my account is in, and Finding keeps what the device held:
    /// he asked "why aren't my list and catalog syncing to my ipad?". Nothing is tapped
    /// before the Home's list is there.
    func testASecondDeviceFindsMyHome() {
        let app = launched("-cloud", "hasHome")
        XCTAssertTrue(app.row("Oat milk").waitForExistence(timeout: 10), "The Home's list arrives with nothing done.")
        XCTAssertTrue(app.row("Milk").exists, "What the device held is still listed.")
        snap("found-home-list")
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.row("Sam").waitForExistence(timeout: 5), "I am the member my account already is.")
        XCTAssertEqual(app.row("Sam").value as? String, "Me · Owner")
        XCTAssertFalse(app.buttons["Create Home"].exists)
        snap("found-home-members")
    }

    /// One Home: a phone in no Home keeps its list and is offered Create and Join. Create,
    /// Invite by name and link, Member list, Cancel an invitation.
    func testCreateInviteAndCancel() {
        let app = launched()
        XCTAssertTrue(app.row("Milk").waitForExistence(timeout: 10), "The list on the phone is there before any Home.")
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts["Join with a link"].exists)
        XCTAssertFalse(app.staticTexts["Members"].exists)
        snap("settings-no-home")
        app.tabBars.buttons["Groceries"].tap()

        createHome(app)
        XCTAssertTrue(app.row("Sam").waitForExistence(timeout: 5))
        XCTAssertEqual(app.row("Sam").value as? String, "Me · Owner")
        XCTAssertFalse(app.buttons["Create Home"].exists)

        invite("Alex", in: app)
        XCTAssertEqual(app.row("Alex").value as? String, "Invited", "Alex has not joined yet.")
        snap("members-owner")

        app.row("Alex").swipeLeft()
        snap("cancel-invitation")
        app.buttons["Cancel the invitation for Alex"].tap()
        XCTAssertTrue(app.row("Alex").waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.sheets.count + app.alerts.count, 0, "Cancelling an invitation asks nothing.")

        app.tabBars.buttons["Groceries"].tap()
        XCTAssertTrue(app.row("Milk").exists, "The list on the phone became the Home's list.")
    }

    /// Join from a link, with two people still invited: the list asks which one I am, in
    /// place. Then Leave, after confirming, brings back the phone with no Home.
    func testJoinWhichOneAreYouAndLeave() {
        let app = launched("-invitation", "https://www.icloud.com/share/fixture")
        XCTAssertTrue(app.staticTexts["Which one are you?"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.row("Milk").exists, "What the phone held is still listed.")
        XCTAssertTrue(app.row("Oat milk").exists, "The Home's list came too.")
        XCTAssertEqual(app.alerts.count, 0, "The question is asked in the list, not presented.")
        snap("which-one-are-you")
        app.buttons["Robin"].tap()
        XCTAssertTrue(app.staticTexts["Which one are you?"].waitForNonExistence(timeout: 5))

        app.tabBars.buttons["Settings"].tap()
        XCTAssertEqual(app.row("Robin").value as? String, "Me")
        XCTAssertEqual(app.row("Sam").value as? String, "Owner")
        XCTAssertEqual(app.row("Alex").value as? String, "Invited")
        XCTAssertFalse(app.textFields["Invite by name"].exists, "Only the owner invites.")
        snap("members-member")

        let row = app.buttons["Leave Home"].frame
        app.buttons["Leave Home"].tap()
        let matches = app.buttons.matching(NSPredicate(format: "label == %@", "Leave Home"))
        XCTAssertTrue(matches.element(boundBy: 1).waitForExistence(timeout: 5), "Leaving asks first.")
        snap("leave")
        let confirm = matches.allElementsBoundByIndex.first { $0.frame != row }
        confirm?.tap()
        XCTAssertTrue(app.buttons["Create Home"].waitForExistence(timeout: 5))
    }

    /// Pull to refresh brings the other member's change; a value of mine it replaced is a
    /// notice at the top of the list, and Restore puts mine back.
    func testRefreshNoticeAndRestore() {
        let app = launched()
        createHome(app)
        XCTAssertTrue(app.row("Sam").waitForExistence(timeout: 5))
        invite("Alex", in: app)
        app.tabBars.buttons["Groceries"].tap()

        app.row("Paper towels").tap()
        let quantity = app.textFields["None"]
        XCTAssertTrue(quantity.waitForExistence(timeout: 5))
        quantity.tap()
        quantity.typeText("3")
        app.buttons["Done"].tap()
        XCTAssertEqual(app.row("Paper towels").value as? String, "Quantity 3, Costco")

        let top = app.row("Apples").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        top.press(forDuration: 0.1, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 450)))
        let notice = app.staticTexts["Alex changed Paper towels; your quantity wasn’t kept"]
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        XCTAssertEqual(app.row("Paper towels").value as? String, "Quantity 1, Costco", "Alex's quantity is the one shown.")
        snap("restore-notice")

        app.buttons["Restore"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.row("Paper towels").value as? String, "Quantity 3, Costco")
    }

    /// Failures can be retried, and sync trouble is one row in Settings, never an alert.
    func testOfflineFailureAndSignedOutRow() {
        var app = launched("-cloud", "offline")
        createHome(app)
        XCTAssertTrue(app.alerts["The Home could not be created"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.alerts.staticTexts["There is no connection to iCloud."].exists)
        snap("create-failed")
        app.alerts.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["Create"].isEnabled, "The same action can be tried again.")
        app.terminate()

        app = launched("-cloud", "signedOut")
        createHome(app)
        XCTAssertTrue(app.staticTexts["iCloud is signed out"].waitForExistence(timeout: 5))
        snap("signed-out")
        XCTAssertEqual(app.alerts.count, 0)
    }
}
