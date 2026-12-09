import XCTest
@testable import ShoppingWatch

@MainActor
final class WatchAssociationStatusTests: XCTestCase {
    func testPendingAndFailureClearOnSuccessAndNotifyOnlyWhenChanged() async {
        let status = WatchAssociationStatus()
        var changes = 0
        status.onChange = { changes += 1 }
        await status.refresh { 2 }
        XCTAssertEqual(status.state, .pending)
        await status.refresh { 1 }
        XCTAssertEqual(changes, 1)
        await status.refresh { 0 }
        XCTAssertNil(status.message)
        await status.refresh { throw Injected.failure }
        XCTAssertEqual(status.state, .failed)
        await status.refresh { 0 }
        XCTAssertNil(status.message)
        XCTAssertEqual(changes, 4)
    }

    func testResetRejectsSuspendedOldRuntimeCompletion() async {
        let status = WatchAssociationStatus()
        let gate = Gate()
        let task = Task { await status.refresh { await gate.wait(); return 1 } }
        await gate.waitUntilStarted()
        status.reset()
        await gate.release()
        await task.value
        XCTAssertNil(status.message)
    }

    func testOlderRefreshCannotOverwriteNewerSuccessfulResult() async {
        let status = WatchAssociationStatus()
        let gate = Gate()
        let old = Task { await status.refresh { await gate.wait(); throw Injected.failure } }
        await gate.waitUntilStarted()
        await status.refresh { 0 }
        await gate.release()
        await old.value
        XCTAssertNil(status.message)
    }

    private enum Injected: Error { case failure }
    private actor Gate {
        private var started = false
        private var startWaiter: CheckedContinuation<Void, Never>?
        private var waiter: CheckedContinuation<Void, Never>?
        func waitUntilStarted() async {
            if started { return }
            await withCheckedContinuation { startWaiter = $0 }
        }
        func wait() async {
            started = true
            await withCheckedContinuation { continuation in
                waiter = continuation
                startWaiter?.resume(); startWaiter = nil
            }
        }
        func release() { waiter?.resume(); waiter = nil }
    }
}
