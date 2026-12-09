import XCTest
@testable import Shopping

final class HomeReplacementCoordinatorTests: XCTestCase {
    @MainActor
    func testRetainedSourceDrainWaitsForOwnerAndAllowsNextOperation() async throws {
        let access = RetainedLocalStoreAccess()
        let entered = expectation(description: "Source reserved")
        let release = AsyncStream<Void>.makeStream()
        let owner = Task {
            try await access.perform {
                entered.fulfill()
                for await _ in release.stream { break }
                return 1
            }
        }
        await fulfillment(of: [entered], timeout: 2)
        do {
            _ = try await access.perform { 2 }
            XCTFail("An overlapping source operation must be rejected")
        } catch HomeReplacementError.operationInProgress {}
        let next = Task {
            await access.drain()
            return try await access.perform { 3 }
        }
        release.continuation.yield(())
        release.continuation.finish()
        let firstValue = try await owner.value
        let nextValue = try await next.value
        XCTAssertEqual(firstValue, 1)
        XCTAssertEqual(nextValue, 3)
    }

    /// SHOPPING-329: Keep's source proof waits for a launch status read that
    /// still owns the retained source, and never shares it.
    @MainActor
    func testWaitingSourceOperationRunsAfterOwnerAndNeverOverlaps() async throws {
        let access = RetainedLocalStoreAccess()
        let entered = expectation(description: "Status read owns the source")
        let release = AsyncStream<Void>.makeStream()
        let order = OrderRecorder()
        let owner = Task {
            try await access.perform {
                entered.fulfill()
                for await _ in release.stream { break }
                await order.append("status")
                return 1
            }
        }
        await fulfillment(of: [entered], timeout: 2)
        let keep = Task { try await access.performAfterCurrent(admit: {}) { await order.append("keep"); return 2 } }
        let second = Task { try await access.performAfterCurrent(admit: {}) { await order.append("second"); return 3 } }
        while access.waitingOperations < 2 { await Task.yield() }
        release.continuation.yield(())
        release.continuation.finish()
        let values = try await [owner.value, keep.value, second.value]
        XCTAssertEqual(values, [1, 2, 3])
        let recorded = await order.values
        XCTAssertEqual(recorded.first, "status", "Waiting operations start only after the owner finishes")
        XCTAssertEqual(Set(recorded), ["status", "keep", "second"])
    }

    /// A wait may outlive the state that admitted it; a failed recheck never
    /// reserves or opens the source.
    @MainActor
    func testWaitingSourceOperationRechecksAdmissionAfterOwnerFinishes() async throws {
        let access = RetainedLocalStoreAccess()
        let entered = expectation(description: "Status read owns the source")
        let release = AsyncStream<Void>.makeStream()
        let owner = Task {
            try await access.perform {
                entered.fulfill()
                for await _ in release.stream { break }
                return 1
            }
        }
        await fulfillment(of: [entered], timeout: 2)
        let mounted = MountedSource()
        let opened = OrderRecorder()
        let keep = Task {
            try await access.performAfterCurrent(admit: {
                guard !mounted.value else { throw HomeReplacementError.intentChanged }
            }) { await opened.append("opened"); return 2 }
        }
        while access.waitingOperations < 1 { await Task.yield() }
        mounted.value = true // A store switch mounted the source during the wait.
        release.continuation.yield(())
        release.continuation.finish()
        _ = try await owner.value
        do { _ = try await keep.value; XCTFail("A changed source must not be opened") }
        catch HomeReplacementError.intentChanged {}
        let events = await opened.values
        XCTAssertEqual(events, [])
        let next = try await access.perform { 3 }
        XCTAssertEqual(next, 3, "A rejected waiter leaves no reservation")
    }

    private func fixture() throws -> (HomeReplacementProposal, HomeReplacementJournal, ReplacementEffectsFixture) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) } }
        let session = try ShopperSession.authenticated(containerIdentifier: "test", environment: "Development", accountRecordName: "A")
        let graph = HomeGraphIdentity(storeIdentifier: "local", rootURI: "x-coredata://local/Household/p1", householdID: UUID(), listID: UUID())
        let evidence = LocalStarterEvidence(version: 1, creationID: UUID(), graph: graph, name: "My Home", transactionNumber: 1)
        let proposal = HomeReplacementProposal(id: UUID(), source: evidence, sourceURL: directory.appendingPathComponent("Local.sqlite"), invitationID: UUID(), invitation: .init(containerIdentifier: session.containerIdentifier, environment: session.environment, share: .init(recordName: "share", zoneName: "zone", zoneOwnerName: "owner")), session: session, navigationIntent: UUID())
        let journal = HomeReplacementJournal(url: directory.appendingPathComponent("replacement.json"), session: session)
        return (proposal, journal, ReplacementEffectsFixture(proposal: proposal))
    }

    func testDuplicateCallbackDoesNotRepeatCompletedSourceRemoval() async throws {
        let (proposal, journal, effects) = try fixture()
        let coordinator = HomeReplacementCoordinator(journal: journal, effects: effects)
        _ = try await coordinator.confirm(proposal)
        let result = try await coordinator.resume(proposal.id)
        XCTAssertEqual(result.stage, .completed)
        let again = try await coordinator.resume(proposal.id)
        XCTAssertEqual(again, result)
        let events = await effects.events
        XCTAssertEqual(events, ["join", "activate", "prepare", "remove"])
    }

    func testInterruptedRemovalReopensWithSameDurableCommand() async throws {
        let (proposal, journal, effects) = try fixture()
        await effects.setFailRemoval(true)
        let first = HomeReplacementCoordinator(journal: journal, effects: effects)
        _ = try await first.confirm(proposal)
        do { _ = try await first.resume(proposal.id); XCTFail("Injected interruption") } catch ReplacementEffectsFixture.Failure.interrupted {}
        let pending = try XCTUnwrap(journal.records().first)
        XCTAssertEqual(pending.stage, .cleanupPending)
        let command = try XCTUnwrap(pending.deletion)
        await effects.setFailRemoval(false)
        let reopened = HomeReplacementCoordinator(journal: HomeReplacementJournal(url: journal.url, session: proposal.session), effects: effects)
        let result = try await reopened.resume(proposal.id)
        XCTAssertEqual(result.stage, .completed)
        XCTAssertEqual(result.deletion, command)
        let commands = await effects.removals
        XCTAssertEqual(commands, [command, command])
    }

    func testUnavailableTargetKeepsSourceAndLaterImportCanResume() async throws {
        let (proposal, journal, effects) = try fixture()
        await effects.setTargetAvailable(false)
        let coordinator = HomeReplacementCoordinator(journal: journal, effects: effects)
        _ = try await coordinator.confirm(proposal)
        let waiting = try await coordinator.resume(proposal.id)
        XCTAssertEqual(waiting.stage, .joining)
        XCTAssertNil(waiting.deletion)
        await effects.setTargetAvailable(true)
        let complete = try await coordinator.resume(proposal.id)
        XCTAssertEqual(complete.stage, .completed)
    }

    func testNewChoiceAfterActivationNeverPreparesSourceDeletion() async throws {
        let (proposal, journal, effects) = try fixture()
        await effects.invalidateAfterActivation()
        let coordinator = HomeReplacementCoordinator(journal: journal, effects: effects)
        _ = try await coordinator.confirm(proposal)
        do { _ = try await coordinator.resume(proposal.id); XCTFail("New choice must win") } catch HomeReplacementError.intentChanged {}
        XCTAssertEqual(try journal.records().first?.stage, .sourceKept)
        XCTAssertEqual(try journal.records().first?.keptReason, .choiceChanged)
        let events = await effects.events
        XCTAssertEqual(events, ["join", "activate"])
    }

    /// SHOPPING-419: a starter that changed during the join is kept, and says so.
    func testChangedStarterIsKeptWithItsReason() async throws {
        let (proposal, journal, effects) = try fixture()
        await effects.setStarterChanged(true)
        let coordinator = HomeReplacementCoordinator(journal: journal, effects: effects)
        _ = try await coordinator.confirm(proposal)
        do { _ = try await coordinator.resume(proposal.id); XCTFail("A changed starter must not be removed") }
        catch HomeDeletionError.scopeChanged {}
        let record = try XCTUnwrap(journal.records().first)
        XCTAssertEqual(record.stage, .sourceKept)
        XCTAssertEqual(record.keptReason, .starterChanged)
        XCTAssertNil(record.deletion)
    }

    func testRecordFromAnOlderBuildHasNoKeptReason() throws {
        let (proposal, _, _) = try fixture()
        let record = HomeReplacementRecord(proposal: proposal, stage: .sourceKept, keptReason: .chosen)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
        json.removeValue(forKey: "keptReason")
        let decoded = try JSONDecoder().decode(HomeReplacementRecord.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(decoded.stage, .sourceKept)
        XCTAssertNil(decoded.keptReason)
    }

    func testActivationInterruptionRetainsTargetBeforeNativeEffect() async throws {
        let (proposal, journal, effects) = try fixture()
        await effects.setFailActivation(true)
        let first = HomeReplacementCoordinator(journal: journal, effects: effects)
        _ = try await first.confirm(proposal)
        do { _ = try await first.resume(proposal.id); XCTFail("Injected interruption") }
        catch ReplacementEffectsFixture.Failure.interrupted {}
        let interrupted = try XCTUnwrap(journal.records().first)
        XCTAssertEqual(interrupted.stage, .activating)
        XCTAssertNotNil(interrupted.target)
        XCTAssertNil(interrupted.deletion)
        await effects.setFailActivation(false)
        let resumed = HomeReplacementCoordinator(journal: journal, effects: effects)
        let result = try await resumed.resume(proposal.id)
        XCTAssertEqual(result.stage, .completed)
        let events = await effects.events
        XCTAssertEqual(events.filter { $0 == "join" }.count, 1)
    }

    func testKeepAfterPreparedCleanupIsDurableBeforeDeletionEntryIsRemoved() async throws {
        let (proposal, journal, effects) = try fixture()
        await effects.setFailRemoval(true)
        let first = HomeReplacementCoordinator(journal: journal, effects: effects)
        _ = try await first.confirm(proposal)
        do { _ = try await first.resume(proposal.id); XCTFail("Injected interruption") }
        catch ReplacementEffectsFixture.Failure.interrupted {}
        let command = try XCTUnwrap(journal.records().first?.deletion)
        await effects.setCrashAfterRecordingKeep(true)
        do { _ = try await first.keepSource(proposal.id); XCTFail("Injected crash") }
        catch ReplacementEffectsFixture.Failure.interrupted {}
        let crashed = try XCTUnwrap(journal.records().first)
        XCTAssertEqual(crashed.stage, .sourceKept, "Keep is durable before the deletion entry is removed")
        XCTAssertEqual(crashed.deletion, command)
        let lingering = await effects.entries[command.id]
        XCTAssertEqual(lingering, false)

        let relaunched = HomeReplacementCoordinator(journal: HomeReplacementJournal(url: journal.url, session: proposal.session), effects: effects)
        let recovered = try await relaunched.recover()
        XCTAssertEqual(recovered?.stage, .sourceKept)
        XCTAssertEqual(recovered?.deletion, command)
        let remaining = await effects.entries
        XCTAssertTrue(remaining.isEmpty)
        let removals = await effects.removals
        XCTAssertEqual(removals, [command], "Recovery never starts a source deletion")
    }

    func testKeepWithoutPreparedCleanupNeverTouchesSource() async throws {
        let (proposal, journal, effects) = try fixture()
        await effects.setTargetAvailable(false)
        let coordinator = HomeReplacementCoordinator(journal: journal, effects: effects)
        _ = try await coordinator.confirm(proposal)
        _ = try await coordinator.resume(proposal.id)
        let kept = try await coordinator.keepSource(proposal.id)
        XCTAssertEqual(kept.stage, .sourceKept)
        XCTAssertEqual(kept.keptReason, .chosen)
        XCTAssertNil(kept.deletion)
        let events = await effects.events
        XCTAssertEqual(events, ["join"])
    }

    func testRecoveryCompletesCleanupWhoseLocalDeletionFinished() async throws {
        let (proposal, journal, effects) = try fixture()
        await effects.setCompleteThenFailRemoval(true)
        let first = HomeReplacementCoordinator(journal: journal, effects: effects)
        _ = try await first.confirm(proposal)
        do { _ = try await first.resume(proposal.id); XCTFail("Injected interruption") }
        catch ReplacementEffectsFixture.Failure.interrupted {}
        XCTAssertEqual(try journal.records().first?.stage, .cleanupPending)
        let recovered = try await HomeReplacementCoordinator(journal: journal, effects: effects).recover()
        XCTAssertEqual(recovered?.stage, .completed)
        XCTAssertEqual(try journal.records().first?.stage, .completed)
        let removals = await effects.removals
        XCTAssertEqual(removals.count, 1)
    }

    func testUnreadableStaleKeepDoesNotBlockCurrentRecovery() async throws {
        let (proposal, journal, effects) = try fixture()
        await effects.setFailRemoval(true)
        let coordinator = HomeReplacementCoordinator(journal: journal, effects: effects)
        _ = try await coordinator.confirm(proposal)
        do { _ = try await coordinator.resume(proposal.id); XCTFail("Injected interruption") }
        catch ReplacementEffectsFixture.Failure.interrupted {}
        await effects.setCrashAfterRecordingKeep(true)
        do { _ = try await coordinator.keepSource(proposal.id); XCTFail("Injected crash") }
        catch ReplacementEffectsFixture.Failure.interrupted {}
        let stale = try XCTUnwrap(journal.records().first?.deletion)

        let current = HomeReplacementProposal(id: UUID(), source: proposal.source, sourceURL: proposal.sourceURL,
            invitationID: proposal.invitationID, invitation: proposal.invitation, session: proposal.session, navigationIntent: UUID())
        await effects.setProposal(current)
        await effects.setFailRemoval(false)
        await effects.setCompleteThenFailRemoval(true)
        _ = try await coordinator.confirm(current)
        do { _ = try await coordinator.resume(current.id); XCTFail("Injected interruption") }
        catch ReplacementEffectsFixture.Failure.interrupted {}
        XCTAssertEqual(try journal.records().last?.stage, .cleanupPending)

        await effects.setUnreadable(try XCTUnwrap(journal.records().last?.deletion))
        do { _ = try await HomeReplacementCoordinator(journal: journal, effects: effects).recover(); XCTFail("The shown record's failure surfaces") }
        catch ReplacementEffectsFixture.Failure.unreadable {}

        await effects.setUnreadable(stale)
        let recovered = try await HomeReplacementCoordinator(journal: journal, effects: effects).recover()
        XCTAssertEqual(recovered?.id, current.id)
        XCTAssertEqual(recovered?.stage, .completed)
        XCTAssertEqual(try journal.records().map(\.stage), [.sourceKept, .completed])
    }

    func testOperationClaimSpansCoordinatorInstances() async throws {
        let (proposal, journal, effects) = try fixture()
        _ = try journal.confirm(proposal)
        let claim = try await HomeReplacementJournal(url: journal.url, session: proposal.session).claimOperation()
        let retry = HomeReplacementCoordinator(journal: journal, effects: effects)
        let keep = HomeReplacementCoordinator(journal: journal, effects: effects)
        let resumed = Task { try await retry.resume(proposal.id) }
        try await waitUntilQueued(journal, count: 1)
        let kept = Task { try await keep.keepSource(proposal.id) }
        try await waitUntilQueued(journal, count: 2)
        let eventsWhileHeld = await effects.events
        XCTAssertEqual(eventsWhileHeld, [], "A second coordinator must not overlap")
        claim.release()
        let result = try await resumed.value
        XCTAssertEqual(result.stage, .completed)
        let afterResume = try await kept.value
        XCTAssertEqual(afterResume, result, "Keep queued behind Retry runs after it, in order")
    }

    /// SHOPPING-329: a user Keep while launch recovery holds the journal waits
    /// for recovery instead of failing, and the two never overlap.
    func testKeepDuringLaunchRecoveryWaitsForRecoveryInsteadOfFailing() async throws {
        let (proposal, journal, effects) = try fixture()
        await effects.setFailRemoval(true)
        let coordinator = HomeReplacementCoordinator(journal: journal, effects: effects)
        _ = try await coordinator.confirm(proposal)
        do { _ = try await coordinator.resume(proposal.id); XCTFail("Injected interruption") }
        catch ReplacementEffectsFixture.Failure.interrupted {}
        let command = try XCTUnwrap(journal.records().first?.deletion)
        let entered = expectation(description: "Recovery holds the journal")
        let release = AsyncStream<Void>.makeStream()
        await effects.holdCleanupStatus(entered: { entered.fulfill() }, until: release.stream)
        let launch = HomeReplacementCoordinator(journal: HomeReplacementJournal(url: journal.url, session: proposal.session), effects: effects)
        let recovery = Task { try await launch.recover() }
        await fulfillment(of: [entered], timeout: 2)

        let keep = Task { try await coordinator.keepSource(proposal.id) }
        try await waitUntilQueued(journal, count: 1)
        release.continuation.yield(())
        release.continuation.finish()

        let recovered = try await recovery.value
        XCTAssertEqual(recovered?.stage, .cleanupPending)
        let kept = try await keep.value
        XCTAssertEqual(kept.stage, .sourceKept)
        XCTAssertEqual(kept.deletion, command)
        let events = await effects.events
        XCTAssertEqual(Array(events.suffix(2)), ["status", "cancel"], "Keep starts only after recovery finishes")
        let entries = await effects.entries
        XCTAssertTrue(entries.isEmpty)
    }

    func testCancelledWaiterLeavesClaimWithHolderAndNextWaiterProceeds() async throws {
        let (proposal, journal, effects) = try fixture()
        _ = try journal.confirm(proposal)
        let claim = try await HomeReplacementJournal(url: journal.url, session: proposal.session).claimOperation()
        let coordinator = HomeReplacementCoordinator(journal: journal, effects: effects)
        let abandoned = Task { try await coordinator.resume(proposal.id) }
        try await waitUntilQueued(journal, count: 1)
        abandoned.cancel()
        do { _ = try await abandoned.value; XCTFail("A cancelled waiter must not run") } catch is CancellationError {}
        XCTAssertEqual(journal.queuedOperations, 0)
        let next = Task { try await coordinator.resume(proposal.id) }
        try await waitUntilQueued(journal, count: 1)
        let eventsWhileHeld = await effects.events
        XCTAssertEqual(eventsWhileHeld, [], "No effect runs while another operation holds the journal")
        claim.release()
        claim.release() // A repeated release never frees a later owner's claim.
        let result = try await next.value
        XCTAssertEqual(result.stage, .completed)
    }

    private func waitUntilQueued(_ journal: HomeReplacementJournal, count: Int) async throws {
        let deadline = Date().addingTimeInterval(2)
        while journal.queuedOperations < count {
            guard Date() < deadline else {
                XCTFail("The operation never queued behind the journal claim")
                throw CancellationError()
            }
            await Task.yield()
        }
    }

    func testOtherAccountCannotReadOrConfirmThisOperation() throws {
        let (proposal, journal, _) = try fixture()
        _ = try journal.confirm(proposal)
        let other = try ShopperSession.authenticated(containerIdentifier: "test", environment: "Development", accountRecordName: "B")
        let wrong = HomeReplacementJournal(url: journal.url, session: other)
        XCTAssertThrowsError(try wrong.records())
        XCTAssertThrowsError(try wrong.confirm(proposal))
    }
}

@MainActor private final class MountedSource {
    var value = false
}

private actor OrderRecorder {
    var values: [String] = []
    func append(_ value: String) { values.append(value) }
}

private actor ReplacementEffectsFixture: HomeReplacementEffects {
    enum Failure: Error { case interrupted, unreadable }
    var proposal: HomeReplacementProposal
    let scope: ActiveHomeScope
    var events: [String] = []
    var removals: [HomeDeletionCommand] = []
    /// Local deletion entries by command id; the value is `completed`.
    var entries: [UUID: Bool] = [:]
    var failRemoval = false
    var completeThenFailRemoval = false
    var crashAfterRecordingKeep = false
    var unreadable: Set<UUID> = []
    var failActivation = false
    var targetAvailable = true
    var invalidateOnActivation = false
    var starterChanged = false
    var valid = true
    var statusHold: (entered: @Sendable () -> Void, release: AsyncStream<Void>)?
    init(proposal: HomeReplacementProposal) {
        self.proposal = proposal
        scope = ActiveHomeScope(session: proposal.session, graph: .init(storeIdentifier: "shared", rootURI: "x-coredata://shared/Household/p1", householdID: UUID(), listID: UUID()))
    }
    func setFailActivation(_ value: Bool) { failActivation = value }
    func setFailRemoval(_ value: Bool) { failRemoval = value }
    func setCompleteThenFailRemoval(_ value: Bool) { completeThenFailRemoval = value }
    func setCrashAfterRecordingKeep(_ value: Bool) { crashAfterRecordingKeep = value }
    func setProposal(_ value: HomeReplacementProposal) { proposal = value }
    func setUnreadable(_ command: HomeDeletionCommand) { unreadable = [command.id] }
    func setTargetAvailable(_ value: Bool) { targetAvailable = value }
    func invalidateAfterActivation() { invalidateOnActivation = true }
    func setStarterChanged(_ value: Bool) { starterChanged = value }
    func validateIntent(_ proposal: HomeReplacementProposal, target: ActiveHomeScope?) throws {
        guard valid, proposal == self.proposal, target == nil || target == scope else { throw HomeReplacementError.intentChanged }
    }
    func join(_ proposal: HomeReplacementProposal) { events.append("join") }
    func target(_ proposal: HomeReplacementProposal) -> ActiveHomeScope? { targetAvailable ? scope : nil }
    func activate(_ target: ActiveHomeScope, proposal: HomeReplacementProposal) throws {
        events.append("activate")
        if failActivation { throw Failure.interrupted }
        if invalidateOnActivation { valid = false }
    }
    func prepareCleanup(_ proposal: HomeReplacementProposal) throws -> HomeDeletionCommand {
        events.append("prepare")
        if starterChanged { throw HomeDeletionError.scopeChanged }
        return HomeDeletionCommand(id: UUID(), target: .local(graph: proposal.source.graph, storeURL: proposal.sourceURL), homeName: proposal.source.name, preparedAt: Date(), objectURIs: [proposal.source.graph.rootURI], starterRequirement: proposal.source)
    }
    func removeSource(_ command: HomeDeletionCommand, proposal: HomeReplacementProposal, target: ActiveHomeScope) throws -> HomeDeletionStatus {
        events.append("remove")
        removals.append(command)
        entries[command.id] = false
        if failRemoval { throw Failure.interrupted }
        entries[command.id] = true
        if completeThenFailRemoval { throw Failure.interrupted }
        return HomeDeletionStatus(command: command, stage: .completed)
    }
    func cancelCleanup(_ command: HomeDeletionCommand, recordKept: @escaping @Sendable () throws -> Void) throws {
        events.append("cancel")
        guard entries[command.id] != true else { throw HomeDeletionError.scopeChanged }
        try recordKept()
        if crashAfterRecordingKeep { throw Failure.interrupted }
        entries[command.id] = nil
    }
    func holdCleanupStatus(entered: @escaping @Sendable () -> Void, until release: AsyncStream<Void>) {
        statusHold = (entered, release)
    }
    func cleanupStatus(_ command: HomeDeletionCommand) async throws -> HomeDeletionStatus? {
        if let hold = statusHold {
            statusHold = nil
            hold.entered()
            for await _ in hold.release { break }
            events.append("status")
        }
        if unreadable.contains(command.id) { throw Failure.unreadable }
        return entries[command.id].map { HomeDeletionStatus(command: command, stage: $0 ? .completed : .submitted) }
    }
    func finishCancelledCleanup(_ command: HomeDeletionCommand) throws {
        guard entries[command.id] != true else { throw HomeDeletionError.scopeChanged }
        entries[command.id] = nil
    }
}
