import XCTest
@testable import Shopping

final class StagedHomeOperationTests: XCTestCase {
    func testAdvanceAcceptsOnlyTheNextStageAndTreatsReplayAsNoOp() throws {
        XCTAssertTrue(try StagedHomeOperation.retained.advance(to: .submitted))
        XCTAssertTrue(try StagedHomeOperation.submitted.advance(to: .completed))
        for stage in StagedHomeOperation.allCases {
            XCTAssertFalse(try stage.advance(to: stage), "\(stage) replay writes nothing")
        }
        let rejected: [(StagedHomeOperation, StagedHomeOperation)] = [
            (.retained, .completed), (.submitted, .retained), (.completed, .submitted), (.completed, .retained),
        ]
        for (from, to) in rejected {
            XCTAssertThrowsError(try from.advance(to: to)) {
                XCTAssertEqual($0 as? StagedHomeOperation.OutOfOrder, .init(from: from, to: to))
            }
        }
    }

    func testReadingReorderedCheckpointsTakesTheFurthestStage() {
        XCTAssertEqual(StagedHomeOperation(checkpoints: []), .retained)
        XCTAssertEqual(StagedHomeOperation(checkpoints: [.submitted]), .submitted)
        XCTAssertEqual(StagedHomeOperation(checkpoints: [.completed]), .completed)
        XCTAssertEqual(StagedHomeOperation(checkpoints: [.completed, .submitted]), .completed)
    }

    func testPersistedCheckpointStageStringsAreUnchanged() throws {
        // Checkpoint IDs and payloads already on disk use these exact strings.
        XCTAssertEqual(StagedHomeOperation.submitted.rawValue, "submitted")
        XCTAssertEqual(StagedHomeOperation.completed.rawValue, "completed")
        XCTAssertFalse(StagedHomeOperation.retained.isCheckpoint)
        let decoded = try JSONDecoder().decode([StagedHomeOperation].self, from: Data(#"["submitted","completed"]"#.utf8))
        XCTAssertEqual(decoded, [.submitted, .completed])
    }

    func testStatusTextComesFromOneExhaustivePresenter() {
        XCTAssertEqual(StagedHomeOperationText.deletion(.retained), "Deletion needs attention.")
        XCTAssertEqual(StagedHomeOperationText.deletion(.submitted), "Deleting home…")
        XCTAssertNil(StagedHomeOperationText.deletion(.completed))
        XCTAssertEqual(StagedHomeOperationText.leave(.retained), "Leaving this home is not finished.")
        XCTAssertEqual(StagedHomeOperationText.leave(.submitted), "Leaving this home is still being confirmed.")
        XCTAssertNil(StagedHomeOperationText.leave(.completed))
        XCTAssertNotNil(StagedHomeOperationText.leaveResumeHint(.retained, onThisDevice: true))
        XCTAssertNil(StagedHomeOperationText.leaveResumeHint(.submitted, onThisDevice: true))
    }
}
