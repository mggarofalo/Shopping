import XCTest

/// Not a test of the app. This is the one run against CloudKit's Development environment
/// that docs/sync-schema.md asks for before the schema is deployed: the real `CloudHome`
/// creates the Home and makes one invitation, which saves the zone-wide share.
///
/// It is skipped unless `CLOUDKIT_DEVELOPMENT=1` reaches the test runner, and it needs a
/// simulator signed in to iCloud and an app built with its entitlements:
///
///     TEST_RUNNER_CLOUDKIT_DEVELOPMENT=1 xcodebuild test -project Shopping.xcodeproj -scheme Shopping \
///         -destination 'platform=iOS Simulator,id=<id>' -only-testing:UITests/DevelopmentCloudRun
@MainActor
final class DevelopmentCloudRun: XCTestCase {
    func testCreateHomeAndInvite() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["CLOUDKIT_DEVELOPMENT"] == "1",
            "Runs only when asked: it writes to iCloud. See docs/sync-schema.md."
        )
        continueAfterFailure = false
        // No fixture: the app's own Home, and iCloud itself.
        let app = XCUIApplication()
        app.launch()

        // One record of each kind the screens can make here: an item, on the list and in my cart.
        if !app.row("Development milk").waitForExistence(timeout: 5) {
            let add = app.textFields["Add an item"]
            add.tap()
            add.typeText("Development milk\n")
        }

        app.tabBars.buttons["Settings"].tap()
        if app.buttons["Create Home"].exists {
            app.buttons["Create Home"].tap()
            let myName = app.textFields["Your name"]
            myName.tap()
            myName.typeText("Owner")
            app.buttons["Create"].tap()
        }
        let invite = app.textFields["Invite by name"]
        XCTAssertTrue(invite.waitForExistence(timeout: 60), "The Home was not created. \(alertText(in: app))")

        invite.tap()
        invite.typeText("Guest \(Int(Date().timeIntervalSince1970) % 100_000)\n")
        XCTAssertTrue(
            app.otherElements["ActivityListView"].waitForExistence(timeout: 60),
            "No invitation link was made. \(alertText(in: app))"
        )
    }

    private func alertText(in app: XCUIApplication) -> String {
        let alert = app.alerts.firstMatch
        guard alert.exists else { return "No alert is showing." }
        return "The app says: " + alert.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ")
    }
}
