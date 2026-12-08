import XCTest
@testable import ShoppingWatch

final class WatchSyncStatusTests: XCTestCase {
    func testWaitingWorkingAndCompletedAreObservedStatesWithoutDeliveryClaim() {
        var cloud = CloudSyncStatus()
        XCTAssertEqual(WatchSyncStatus(cloud: cloud).state, .waiting)
        cloud.record(.init(store: "private", operation: .upload, started: Date(timeIntervalSince1970: 1), ended: nil, failure: nil))
        XCTAssertEqual(WatchSyncStatus(cloud: cloud).state, .working)
        cloud.record(.init(store: "private", operation: .upload, started: Date(timeIntervalSince1970: 1), ended: Date(), failure: nil))
        let finished = WatchSyncStatus(cloud: cloud)
        XCTAssertEqual(finished.state, .recentActivity)
        XCTAssertEqual(finished.details, "Recent iCloud activity completed.")
    }

    func testSetupCompletionAloneDoesNotBecomeCompletedSync() {
        var cloud = CloudSyncStatus()
        cloud.record(.init(store: "private", operation: .setup, started: Date(timeIntervalSince1970: 1), ended: Date(), failure: nil))
        XCTAssertEqual(WatchSyncStatus(cloud: cloud).state, .waiting)
    }

    func testCloudFailureWinsOverWorkingAndCompletionFromOtherStore() {
        var cloud = CloudSyncStatus()
        cloud.record(.init(store: "private", operation: .upload, started: Date(timeIntervalSince1970: 1), ended: Date(), failure: .quota))
        cloud.record(.init(store: "shared", operation: .download, started: Date(), ended: nil, failure: nil))
        XCTAssertEqual(WatchSyncStatus(cloud: cloud).state, .attention)
        cloud.record(.init(store: "shared", operation: .download, started: Date(), ended: Date(), failure: nil))
        let status = WatchSyncStatus(cloud: cloud)
        XCTAssertEqual(status.state, .attention)
        XCTAssertTrue(status.details.contains("storage is full"))
    }

    func testAccountSharingHistoryAndOperationAttentionSurviveRoutineCompletion() {
        var cloud = CloudSyncStatus()
        cloud.record(.init(store: "private", operation: .upload, started: Date(timeIntervalSince1970: 1), ended: Date(), failure: nil))
        let messages = ["Account requires attention", "Household sharing pending", "History refresh failed", "Checkout recovery pending"]
        let status = WatchSyncStatus(cloud: cloud, attentionMessages: messages + [messages[0]])
        XCTAssertEqual(status.state, .attention)
        for message in messages { XCTAssertTrue(status.details.contains(message)) }
        XCTAssertEqual(status.details.components(separatedBy: messages[0]).count, 2)
        XCTAssertEqual(status.title, "Sync needs attention")
    }

    @MainActor
    func testSetupScreenShowsInvitationOutcomeAndCloudFailure() {
        var cloud = CloudSyncStatus()
        let waiting = "Waiting for your household to sync from iCloud. Accept a household invitation or finish setup on your iPhone."
        XCTAssertEqual(WatchPersistenceBootstrap.householdWaitingMessage(syncMessage: nil, cloud: cloud), waiting)
        let accepted = "Invitation accepted. Waiting for your household to arrive."
        XCTAssertEqual(WatchPersistenceBootstrap.householdWaitingMessage(syncMessage: accepted, cloud: cloud), accepted,
                       "With no home, Set up Shopping is the only place the outcome can show")
        cloud.record(.init(store: "shared", operation: .download, started: Date(timeIntervalSince1970: 1), ended: Date(), failure: .quota))
        XCTAssertEqual(WatchPersistenceBootstrap.householdWaitingMessage(syncMessage: nil, cloud: cloud), cloud.message)
        let refused = "Finish leaving this home before joining it again. Your personal cart and history are retained."
        XCTAssertEqual(WatchPersistenceBootstrap.householdWaitingMessage(syncMessage: refused, cloud: cloud),
                       refused + "\n\n" + cloud.message)
    }
}
