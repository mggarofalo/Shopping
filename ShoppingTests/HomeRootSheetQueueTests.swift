import XCTest
@testable import Shopping

final class HomeRootSheetQueueTests: XCTestCase {
    private let invitation = UUID()

    func testPresentingADifferentSheetClosesTheCurrentOneAndHandsOffOnDismiss() {
        var queue = HomeRootSheetQueue()
        queue.present(.homes)
        queue.present(.invitation(invitation))

        XCTAssertNil(queue.current, "The open sheet closes before the next one shows")
        XCTAssertEqual(queue.next, .invitation(invitation))

        XCTAssertNil(queue.sheetDismissed(activeJoinInvitationID: invitation),
                     "Closing Homes for a queued sheet pauses nothing")
        XCTAssertEqual(queue.current, .invitation(invitation))
        XCTAssertNil(queue.next)
    }

    func testPresentingTheSameSheetKeepsIt() {
        var queue = HomeRootSheetQueue()
        queue.present(.homes)
        queue.present(.homes)

        XCTAssertEqual(queue.current, .homes)
        XCTAssertNil(queue.next)
    }

    func testClosingAnActiveJoinInvitationPausesItAndKeepsItClosed() {
        var queue = HomeRootSheetQueue()
        queue.requestedInvitationChanged(invitation)
        XCTAssertEqual(queue.current, .invitation(invitation))

        queue.current = nil
        XCTAssertEqual(queue.sheetDismissed(activeJoinInvitationID: invitation), invitation)
        XCTAssertEqual(queue.closedInvitationID, invitation)

        queue.requestedInvitationChanged(invitation)
        XCTAssertNil(queue.current, "A closed invitation doesn't reopen while its join stays requested")
    }

    func testClosingAnInvitationWithoutAnActiveJoinPausesNothing() {
        var queue = HomeRootSheetQueue()
        queue.present(.invitation(invitation))
        queue.current = nil

        XCTAssertNil(queue.sheetDismissed(activeJoinInvitationID: nil))
        XCTAssertNil(queue.closedInvitationID)
    }

    func testClosingAReplacementInvitationRecordsItWithoutPausingTheJoin() {
        var queue = HomeRootSheetQueue()
        queue.present(.invitation(invitation))
        queue.closeInvitation(invitation, replacementInProgress: true)

        XCTAssertNil(queue.current)
        XCTAssertNil(queue.sheetDismissed(activeJoinInvitationID: invitation))
        XCTAssertEqual(queue.closedInvitationID, invitation)
    }

    func testAWithdrawnRequestForgetsTheClosedInvitation() {
        var queue = HomeRootSheetQueue()
        queue.present(.invitation(invitation))
        queue.current = nil
        _ = queue.sheetDismissed(activeJoinInvitationID: invitation)

        queue.requestedInvitationChanged(nil)
        XCTAssertNil(queue.closedInvitationID)

        queue.requestedInvitationChanged(invitation)
        XCTAssertEqual(queue.current, .invitation(invitation), "A forgotten invitation can be requested again")
    }

    func testAWithdrawnRequestDropsShownAndQueuedInvitationSheets() {
        var showing = HomeRootSheetQueue()
        showing.present(.invitation(invitation))
        showing.requestedInvitationChanged(nil)
        XCTAssertNil(showing.current)

        var queued = HomeRootSheetQueue()
        queued.present(.homes)
        queued.present(.invitation(invitation))
        queued.requestedInvitationChanged(nil)
        XCTAssertNil(queued.next)
        XCTAssertNil(queued.sheetDismissed(activeJoinInvitationID: nil))
        XCTAssertNil(queued.current, "Homes closed and nothing follows it")
    }

    func testFailedPauseReopensTheClosedInvitation() {
        var queue = HomeRootSheetQueue()
        queue.present(.invitation(invitation))
        queue.current = nil
        _ = queue.sheetDismissed(activeJoinInvitationID: invitation)

        queue.joinPauseFailed()
        XCTAssertTrue(queue.showingJoinPauseError)

        queue.reopenClosedInvitation()
        XCTAssertEqual(queue.current, .invitation(invitation))
    }

    func testHomesClosesWhenNoHomesRemainOrTheOpenHomeChanges() throws {
        let session = try ShopperSession.authenticated(containerIdentifier: "iCloud.test.sheet-queue",
            environment: "Development", accountRecordName: "alice")
        let scope = ActiveHomeScope(session: session, graph: HomeGraphIdentity(
            storeIdentifier: "store", rootURI: "root", householdID: UUID(), listID: UUID()))
        var queue = HomeRootSheetQueue()
        queue.present(.homes)
        queue.homeRootChanged(from: .chooseHome, to: .waitingForHomes)
        XCTAssertEqual(queue.current, .homes, "Homes stays open while the user is still choosing")

        queue.homeRootChanged(from: .waitingForHomes, to: .noHomes)
        XCTAssertNil(queue.current)

        queue.present(.homes)
        queue.homeRootChanged(from: .activeHome(scope), to: .chooseHome)
        XCTAssertNil(queue.current)

        queue.present(.homes)
        queue.homeRootChanged(from: .localHome, to: .opening)
        XCTAssertNil(queue.current)
    }

    func testRootChangesLeaveInvitationSheetsOpen() {
        var queue = HomeRootSheetQueue()
        queue.present(.invitation(invitation))
        queue.homeRootChanged(from: .localHome, to: .noHomes)
        XCTAssertEqual(queue.current, .invitation(invitation))
    }
}
