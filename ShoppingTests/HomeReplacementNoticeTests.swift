import XCTest
@testable import Shopping

final class HomeReplacementNoticeTests: XCTestCase {
    func testUnfinishedReplacementFoundAtLaunchShowsNotice() {
        for stage: HomeReplacementRecord.Stage in [.confirmed, .joining, .activating, .targetActivated, .cleanupPending] {
            XCTAssertEqual(HomeReplacementNotice(stage: stage, sourceName: "My Home",
                failedThisRun: false, running: false)?.text, "Replacement needs attention.", "\(stage)")
        }
    }

    func testFailureInThisRunShowsKeptStarter() {
        XCTAssertEqual(HomeReplacementNotice(stage: .sourceKept, sourceName: "My Home",
            failedThisRun: true, running: false)?.text, "My Home was kept.")
    }

    func testFinishedReplacementWithoutFailureStaysInHomes() {
        XCTAssertNil(HomeReplacementNotice(stage: .completed, sourceName: "My Home", failedThisRun: false, running: false))
        XCTAssertNil(HomeReplacementNotice(stage: .sourceKept, sourceName: "My Home", failedThisRun: false, running: false))
        XCTAssertNil(HomeReplacementNotice(stage: nil, sourceName: "My Home", failedThisRun: true, running: false))
    }

    func testRunningReplacementNeverShowsNotice() {
        XCTAssertNil(HomeReplacementNotice(stage: .joining, sourceName: "My Home", failedThisRun: false, running: true))
        XCTAssertNil(HomeReplacementNotice(stage: .cleanupPending, sourceName: "My Home", failedThisRun: true, running: true))
    }
}
