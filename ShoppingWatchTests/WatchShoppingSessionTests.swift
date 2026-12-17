import XCTest
@testable import ShoppingWatch

@MainActor
final class WatchShoppingSessionTests: XCTestCase {
    func testOptimisticAddMovesImmediatelyAndCoalescesRepeatTap() async throws {
        let service = SpyService(), started = expectation(description: "Save held")
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let before = session.snapshot
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let command = WatchShoppingCommand.add(token: "bananas", quantity: 6)
        let task = Task { await session.perform(command) }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertFalse(session.snapshot.grocerySections.flatMap(\.items).contains { $0.id == "bananas" })
        let row = try XCTUnwrap(session.snapshot.item(id: "bananas"))
        XCTAssertTrue(row.isInOwnCart)
        XCTAssertTrue(row.isSavePending)
        XCTAssertEqual(row.quantity, 6)
        XCTAssertTrue(row.canRemove && row.canChangeQuantity)
        XCTAssertFalse(row.canBuyAnyway)
        XCTAssertFalse(session.snapshot.canCheckout)
        XCTAssertEqual(session.snapshot.cartCount, before.cartCount + 1)
        XCTAssertEqual(session.snapshot.cartSections.map(\.id), ["Produce", "Dairy"])
        let repeated = await session.perform(command)
        XCTAssertFalse(repeated)
        XCTAssertNil(session.notice?.message)
        XCTAssertEqual(service.commands, [command])
        service.value = savedBananas(before, quantity: 6)
        service.commandContinuation?.resume(returning: service.value)
        let success = await task.value
        XCTAssertTrue(success)
        XCTAssertEqual(session.snapshot, service.value)
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.id, "saved-membership")
        XCTAssertFalse(session.snapshot.item(id: "bananas")?.isSavePending ?? true)
    }

    func testOlderHeldRefreshCannotUndoOptimisticAddOrDuplicateExistingMembership() async throws {
        let service = SpyService()
        let model = WatchShoppingSession(service: service)
        await model.reload()
        let old = service.value
        let loadStarted = expectation(description: "Old load held")
        service.suspendNextLoad = true
        service.loadStarted = { loadStarted.fulfill() }
        let refresh = Task { await model.reload() }
        await fulfillment(of: [loadStarted], timeout: 2)
        let reserved = expectation(description: "Add reserved")
        let commandStarted = expectation(description: "Command started after read")
        service.suspendCommand = true
        service.commandStarted = { commandStarted.fulfill() }
        let task = Task { reserved.fulfill(); return await model.perform(.add(token: "bananas", quantity: 9)) }
        await fulfillment(of: [reserved], timeout: 2)
        XCTAssertEqual(model.snapshot.item(id: "bananas")?.quantity, 9)
        // A local edit never waits for a read (SHOPPING-269).
        await fulfillment(of: [commandStarted], timeout: 2)
        // Another replica has already carted the same need with a different
        // membership ID and quantity. A repeated Add preserves that claim.
        let existing = savedBananas(old, quantity: 4)
        service.loadContinuation?.resume(returning: existing)
        await refresh.value
        XCTAssertEqual(model.snapshot.cartCount, 2)
        XCTAssertEqual(model.snapshot.item(id: "bananas")?.quantity, 4)
        XCTAssertTrue(model.snapshot.item(id: "bananas")?.isSavePending ?? false)
        service.value = existing
        let coalesced = expectation(description: "Coalesced import read")
        service.onLoad = { if service.loadCount == 3 { coalesced.fulfill() } }
        for _ in 0..<20 { service.onChange?(.dataChanged) }
        service.commandContinuation?.resume(returning: existing)
        let succeeded = await task.value
        XCTAssertTrue(succeeded)
        await fulfillment(of: [coalesced], timeout: 2)
        XCTAssertEqual(model.snapshot, existing)
        XCTAssertEqual(service.loadCount, 3)
        // A later authoritative removal is not hidden by a lingering overlay.
        service.value = old
        await model.reload()
        XCTAssertFalse(model.snapshot.item(id: "bananas")?.isInOwnCart ?? true)
    }

    func testAddQueuesOfAnyLengthAreAcceptedAtOnceAndCommitInTapOrder() async throws {
        for count in [1, 2, 3, 8] {
            let names = (1...count).map { "item-\($0)" }
            let service = SpyService()
            service.value = groceries(names)
            let session = WatchShoppingSession(service: service)
            await session.reload()
            let started = expectation(description: "First of \(count) held")
            let drained = expectation(description: "Read after \(count) commits")
            var first: CheckedContinuation<WatchShoppingCommit, Error>?
            service.commitHandler = { command in
                guard case .add(let token, let quantity) = command else { throw NSError(domain: "Unexpected command", code: 1) }
                if first == nil, token == names[0] {
                    return try await withCheckedThrowingContinuation { first = $0; started.fulfill() }
                }
                return .item(occurrenceID: token, item: self.localItem(token, token: token + "-saved", quantity: quantity))
            }
            for name in names {
                let row = try XCTUnwrap(session.snapshot.item(id: name))
                XCTAssertTrue(session.add(row, quantity: 1), "\(name) of \(count) accepted")
                XCTAssertTrue(session.snapshot.item(id: name)?.isSavePending ?? false, "\(name) of \(count) shown")
            }
            await fulfillment(of: [started], timeout: 2)
            XCTAssertEqual(session.snapshot.cartCount, count + 1)
            XCTAssertTrue(session.snapshot.grocerySections.isEmpty)
            XCTAssertNil(session.notice?.message)
            XCTAssertEqual(service.commands.count, 1, "Later Adds queue behind the held write")
            service.value = saved(names, in: service.value)
            service.onLoad = { if service.commands.count == count { drained.fulfill() } }
            first?.resume(returning: .item(occurrenceID: names[0],
                item: localItem(names[0], token: names[0] + "-saved", quantity: 1)))
            await fulfillment(of: [drained], timeout: 2)
            XCTAssertEqual(service.commands, names.map { .add(token: $0, quantity: 1) }, "Each Add once, in tap order")
            XCTAssertEqual(session.snapshot.cartCount, count + 1)
            XCTAssertTrue(session.snapshot.cartSections.flatMap(\.items).allSatisfy { !$0.isSavePending })
            XCTAssertNil(session.notice?.message)
        }
    }

    func testFailedAddMidQueueKeepsLaterAddsAndOffersRetry() async throws {
        let names = ["item-1", "item-2", "item-3"]
        let service = SpyService()
        service.value = groceries(names)
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "First held")
        let reconciled = expectation(description: "Failure reconciliation read")
        var first: CheckedContinuation<WatchShoppingCommit, Error>?
        service.commitHandler = { command in
            guard case .add(let token, let quantity) = command else { throw NSError(domain: "Unexpected command", code: 1) }
            if token == "item-1", first == nil {
                return try await withCheckedThrowingContinuation { first = $0; started.fulfill() }
            }
            if token == "item-2" { throw NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Save failed"]) }
            return .item(occurrenceID: token, item: self.localItem(token, token: token + "-saved", quantity: quantity))
        }
        for name in names { XCTAssertTrue(session.add(try XCTUnwrap(session.snapshot.item(id: name)), quantity: nil)) }
        await fulfillment(of: [started], timeout: 2)
        // The durable store holds the first and third Add; the second never saved.
        service.value = saved(["item-1", "item-3"], in: service.value)
        service.onLoad = { if service.commands.count == 3 { reconciled.fulfill() } }
        first?.resume(returning: .item(occurrenceID: "item-1", item: localItem("item-1", token: "item-1-saved", quantity: nil)))
        await fulfillment(of: [reconciled], timeout: 2)
        XCTAssertEqual(service.commands, names.map { .add(token: $0, quantity: nil) }, "A failure does not cancel other items")
        XCTAssertEqual(session.notice, .failure("Save failed"))
        XCTAssertFalse(session.hasUnconfirmedEdits)
        XCTAssertTrue(session.snapshot.item(id: "item-1")?.isInOwnCart ?? false)
        XCTAssertTrue(session.snapshot.item(id: "item-3")?.isInOwnCart ?? false)
        let failed = try XCTUnwrap(session.snapshot.item(id: "item-2"))
        XCTAssertFalse(failed.isInOwnCart)
        XCTAssertTrue(failed.canAdd)
        session.acknowledgeNotice()
        XCTAssertTrue(session.add(failed, quantity: nil), "The failed item can be added again")
        XCTAssertTrue(session.snapshot.item(id: "item-2")?.isSavePending ?? false)
    }

    func testAddFromRowRenderedBeforeTokenRefreshIsShownOnceWithCurrentToken() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let rendered = try XCTUnwrap(session.snapshot.item(id: "bananas"))
        // Production reads mint a new opaque token for every unchanged row. The
        // tap below was delivered before SwiftUI re-rendered from this read.
        service.value.grocerySections[0].items[0].commandToken = "bananas-reread"
        await session.reload()
        let started = expectation(description: "Save held")
        var held: CheckedContinuation<WatchShoppingCommit, Error>?
        service.commitHandler = { _ in try await withCheckedThrowingContinuation { held = $0; started.fulfill() } }
        XCTAssertTrue(session.add(rendered, quantity: 3))
        let row = try XCTUnwrap(session.snapshot.item(id: "bananas"))
        XCTAssertTrue(row.isInOwnCart && row.isSavePending, "The tap is shown immediately")
        XCTAssertEqual(row.quantity, 3)
        XCTAssertFalse(session.snapshot.grocerySections.flatMap(\.items).contains { $0.occurrenceID == "bananas" })
        XCTAssertFalse(session.add(rendered, quantity: 3), "A repeat tap from the same stale row is idempotent")
        XCTAssertFalse(session.add(row, quantity: 3), "A repeat tap on the pending row is idempotent")
        await fulfillment(of: [started], timeout: 2)
        XCTAssertEqual(service.commands, [.add(token: "bananas-reread", quantity: 3)])
        held?.resume(returning: .item(occurrenceID: "bananas", item: localItem("bananas", token: "bananas-saved", quantity: 3)))
    }

    // SHOPPING-269: commits never wait for a read, so a read that overlaps a receipt
    // may predate it. It is discarded and read again; it never undoes the receipt.
    func testReadOverlappingLocalReceiptsIsDiscardedThenReread() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let before = service.value
        let rendered = try XCTUnwrap(session.snapshot.item(id: "bananas"))
        let read = expectation(description: "Read held")
        service.suspendNextLoad = true
        service.loadStarted = { read.fulfill() }
        let refresh = Task { await session.reload() }
        await fulfillment(of: [read], timeout: 2)
        let saved = localItem("bananas", token: "bananas-saved", quantity: 3)
        var restored = rendered
        restored.commandToken = "bananas-grocery"
        service.commitHandler = { command in
            if case .remove = command { return .item(occurrenceID: "bananas", item: restored) }
            return .item(occurrenceID: "bananas", item: saved)
        }
        XCTAssertTrue(session.add(rendered, quantity: 3))
        try await waitUntil { session.snapshot.item(id: "bananas").map { $0.isInOwnCart && !$0.isSavePending } ?? false }
        XCTAssertTrue(session.remove(try XCTUnwrap(session.snapshot.item(id: "bananas"))))
        try await waitUntil { session.snapshot.item(id: "bananas")?.commandToken == "bananas-grocery" }
        XCTAssertFalse(session.snapshot.item(id: "bananas")?.isInOwnCart ?? true, "The removal receipt restores groceries")
        XCTAssertEqual(service.commands.count, 2, "Both edits ran while the read was held")
        let reread = expectation(description: "Fresh read after the discarded one")
        service.onLoad = { if service.loadCount == 3 { reread.fulfill() } }
        // The held read predates both receipts: Bananas in groceries with its old token.
        service.loadContinuation?.resume(returning: before)
        await refresh.value
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.commandToken, "bananas-grocery", "The older read was not applied")
        await fulfillment(of: [reread], timeout: 2)
        XCTAssertNil(session.notice?.message)
    }

    private func waitUntil(_ done: @MainActor () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        let clock = ContinuousClock(), deadline = clock.now + .seconds(2)
        while !done(), clock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(done(), "Condition reached", file: file, line: line)
    }

    func testRemoveFromPendingRowRenderedBeforeAddReceiptUsesOwnReceiptToken() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "Add held")
        var held: CheckedContinuation<WatchShoppingCommit, Error>?
        service.commitHandler = { command in
            if case .remove = command { return .item(occurrenceID: "bananas", item: nil) }
            return try await withCheckedThrowingContinuation { held = $0; started.fulfill() }
        }
        XCTAssertTrue(session.add(try XCTUnwrap(session.snapshot.item(id: "bananas")), quantity: 3))
        await fulfillment(of: [started], timeout: 2)
        // The swipe began on the pending row; the receipt landed before the tap.
        let rendered = try XCTUnwrap(session.snapshot.item(id: "bananas"))
        XCTAssertEqual(rendered.commandToken, "bananas", "A pending row carries its Add token")
        held?.resume(returning: .item(occurrenceID: "bananas", item: localItem("bananas", token: "bananas-saved", quantity: 3)))
        let clock = ContinuousClock(), deadline = clock.now + .seconds(2)
        while session.snapshot.item(id: "bananas")?.isSavePending ?? false, clock.now < deadline { await Task.yield() }
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.commandToken, "bananas-saved")
        XCTAssertTrue(session.remove(rendered))
        XCTAssertNil(session.snapshot.item(id: "bananas"), "The removal is shown at once")
        XCTAssertFalse(session.remove(rendered), "A repeat tap from the same row is idempotent")
        while service.commands.count < 2, clock.now < deadline { await Task.yield() }
        XCTAssertEqual(service.commands, [.add(token: "bananas", quantity: 3), .remove(token: "bananas-saved")])
        XCTAssertNil(session.notice?.message)
    }

    func testQuantityFromPendingRowRenderedBeforeAddReceiptUsesOwnReceiptToken() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        service.commitHandler = { command in
            switch command {
            case .add: return .item(occurrenceID: "bananas", item: self.localItem("bananas", token: "bananas-saved", quantity: 3))
            case .setQuantity(_, let quantity):
                return .item(occurrenceID: "bananas", item: self.localItem("bananas", token: "bananas-edited", quantity: quantity))
            default: throw NSError(domain: "Unexpected command", code: 1)
            }
        }
        XCTAssertTrue(session.add(try XCTUnwrap(session.snapshot.item(id: "bananas")), quantity: 3))
        let rendered = try XCTUnwrap(session.snapshot.item(id: "bananas"))
        let clock = ContinuousClock(), deadline = clock.now + .seconds(2)
        while session.snapshot.item(id: "bananas")?.isSavePending ?? false, clock.now < deadline { await Task.yield() }
        XCTAssertTrue(session.setQuantity(rendered, quantity: 4))
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 4, "The edit is shown at once")
        while service.commands.count < 2, clock.now < deadline { await Task.yield() }
        XCTAssertEqual(service.commands.last, .setQuantity(token: "bananas-saved", quantity: 4))
        XCTAssertNil(session.notice?.message)
    }

    func testRemoveFromRowRenderedBeforeRefreshNeverRebasesOntoRefreshedMembership() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        service.commitHandler = { command in
            switch command {
            case .add: return .item(occurrenceID: "bananas", item: self.localItem("bananas", token: "bananas-saved", quantity: 3))
            // The phone replaced this membership after the Watch saved it.
            default: throw PersonalCartError.staleEntry
            }
        }
        let grocery = try XCTUnwrap(session.snapshot.item(id: "bananas"))
        XCTAssertTrue(session.add(grocery, quantity: 3))
        let rendered = try XCTUnwrap(session.snapshot.item(id: "bananas"))
        let clock = ContinuousClock(), deadline = clock.now + .seconds(2)
        while session.snapshot.item(id: "bananas")?.isSavePending ?? false, clock.now < deadline { await Task.yield() }
        var refreshed = service.value
        refreshed.grocerySections = refreshed.grocerySections.compactMap { section in
            var section = section
            section.items.removeAll { $0.occurrenceID == "bananas" }
            return section.items.isEmpty ? nil : section
        }
        refreshed.cartSections.append(WatchItemSection(id: "Produce", title: "Produce",
            items: [localItem("bananas", token: "bananas-replaced", quantity: 1)]))
        service.value = refreshed
        await session.reload()
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.commandToken, "bananas-replaced")
        XCTAssertTrue(session.remove(rendered))
        XCTAssertNil(session.snapshot.item(id: "bananas"), "The removal is shown at once")
        // The failed removal reconciles through a read that shows the phone's membership again.
        while session.snapshot.item(id: "bananas") == nil, clock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(service.commands.last, .remove(token: "bananas-saved"), "Only the session's own receipt advances a token")
        XCTAssertEqual(session.notice, .failure(PersonalCartError.staleEntry.localizedDescription), "A real conflict still surfaces")
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.commandToken, "bananas-replaced")
    }

    func testFailedOptimisticAddUsesLatestSnapshotAndCanRetryNilQuantity() async throws {
        let service = SpyService(), started = expectation(description: "Save held")
        let session = WatchShoppingSession(service: service)
        await session.reload()
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let task = Task { await session.perform(.add(token: "bananas", quantity: nil)) }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertNil(session.snapshot.item(id: "bananas")?.quantity)
        service.value.grocerySections[0].items[0].notes = "Latest imported note"
        service.commandContinuation?.resume(throwing: NSError(domain: "test", code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Save failed"]))
        let success = await task.value
        XCTAssertFalse(success)
        XCTAssertEqual(session.snapshot, service.value)
        XCTAssertEqual(session.notice, .failure("Save failed"))
        XCTAssertTrue(session.snapshot.item(id: "bananas")?.canAdd ?? false)
        service.suspendCommand = false
        service.value = savedBananas(service.value, quantity: nil)
        let retry = await session.perform(.add(token: "bananas", quantity: nil))
        XCTAssertTrue(retry)
        XCTAssertNil(session.snapshot.item(id: "bananas")?.quantity)
        XCTAssertNil(session.notice?.message)
    }

    func testFailedAddWithDroppedQuantityShowsTheErrorAndTheDroppedEdits() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "Add held")
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let adding = Task { await session.perform(.add(token: "bananas", quantity: 1)) }
        await fulfillment(of: [started], timeout: 2)
        let reserved = expectation(description: "Quantity accepted")
        let editing = Task { reserved.fulfill(); return await session.perform(.setQuantity(token: "bananas", quantity: 5)) }
        await fulfillment(of: [reserved], timeout: 2)
        service.commandContinuation?.resume(throwing: NSError(domain: "test", code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Save failed"]))
        let added = await adding.value
        let edited = await editing.value
        XCTAssertFalse(added)
        XCTAssertFalse(edited)
        XCTAssertFalse(session.snapshot.item(id: "bananas")?.isInOwnCart ?? true, "The read shows no cart entry")
        XCTAssertEqual(session.notice, .failure(
            "Save failed Later changes to this item were not applied. Check your cart before trying again."))
        XCTAssertEqual(session.notice?.title, "Couldn’t update Shopping")
    }

    func testCommittedAddReadFailureReconcilesWithoutReexecuting() async {
        let service = SpyService()
        let model = WatchShoppingSession(service: service)
        await model.reload()
        let saved = savedBananas(service.value, quantity: 7)
        service.shouldFail = true
        service.onCommand = { service.value = saved }
        let success = await model.perform(.add(token: "bananas", quantity: 7))
        XCTAssertTrue(success)
        XCTAssertEqual(model.snapshot, saved)
        XCTAssertEqual(service.commands.count, 1)
        XCTAssertNil(model.notice?.message)
    }

    func testCommittedAddReceiptFailureReportsCanceledFollowingQuantityAndRemoval() async throws {
        let followingCommands: [WatchShoppingCommand] = [
            .setQuantity(token: "bananas", quantity: 5),
            .remove(token: "bananas")
        ]
        for following in followingCommands {
            let service = SpyService()
            let session = WatchShoppingSession(service: service)
            await session.reload()
            let started = expectation(description: "Predecessor Add held for \(following)")
            service.suspendCommand = true
            service.commandStarted = { started.fulfill() }
            let adding = Task { await session.perform(.add(token: "bananas", quantity: 1)) }
            await fulfillment(of: [started], timeout: 2)
            let reserved = expectation(description: "Following edit accepted")
            let editing = Task { reserved.fulfill(); return await session.perform(following) }
            await fulfillment(of: [reserved], timeout: 2)
            if case .setQuantity = following {
                XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 5, "The later quantity was accepted before the receipt failed")
            } else {
                assertReturnedToList(session, "bananas", "The later removal was accepted before the receipt failed")
            }
            service.value = savedBananas(service.value, quantity: 1)
            service.commandContinuation?.resume(throwing: NSError(domain: "Receipt read failed", code: 1))
            let predecessorSaved = await adding.value
            let followingSaved = await editing.value
            XCTAssertTrue(predecessorSaved, "The authoritative reread confirms the original Add")
            XCTAssertFalse(followingSaved, "A lost receipt cannot authorize replay through a replacement token")
            XCTAssertEqual(service.commands, [.add(token: "bananas", quantity: 1)])
            XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 1)
            XCTAssertTrue(session.snapshot.item(id: "bananas")?.isInOwnCart ?? false)
            XCTAssertFalse(session.hasUnconfirmedEdits)
            XCTAssertEqual(session.notice, .uncertain("Later changes to this item were not applied. Check your cart before trying again."))
            await session.reload()
            XCTAssertEqual(session.notice, .uncertain("Later changes to this item were not applied. Check your cart before trying again."),
                "A later ordinary read must not erase unapplied-edit feedback")
        }
    }

    func testCanceledFollowingEditFeedbackSurvivesDelayedRecoveryAndClearsWithAuthority() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "Original Add held")
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let adding = Task { await session.perform(.add(token: "bananas", quantity: 1)) }
        await fulfillment(of: [started], timeout: 2)
        let reserved = expectation(description: "Quantity five accepted")
        let editing = Task { reserved.fulfill(); return await session.perform(.setQuantity(token: "bananas", quantity: 5)) }
        await fulfillment(of: [reserved], timeout: 2)
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 5)
        service.value = savedBananas(service.value, quantity: 1)
        service.failLoad = true
        service.commandContinuation?.resume(throwing: NSError(domain: "Receipt read failed", code: 1))
        let predecessorConfirmed = await adding.value
        let followingSaved = await editing.value
        XCTAssertFalse(predecessorConfirmed)
        XCTAssertFalse(followingSaved)
        XCTAssertTrue(session.hasUnconfirmedEdits)
        XCTAssertTrue(session.notice?.message.contains("Later changes to this item were not applied") ?? false)
        session.dismissNotice() // The alert binding resets when Check cart is selected.
        service.failLoad = false
        await session.reload()
        XCTAssertFalse(session.hasUnconfirmedEdits)
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 1)
        XCTAssertEqual(service.commands, [.add(token: "bananas", quantity: 1)])
        XCTAssertEqual(session.notice, .uncertain("Later changes to this item were not applied. Check your cart before trying again."))
        service.value = WatchShoppingSnapshot(authorityID: "new-account", availability: .ready)
        service.onChange?(.authorityInvalidated)
        XCTAssertNil(session.notice?.message, "Canceled edits from the old account cannot produce feedback in the new account")
        XCTAssertFalse(session.hasUnconfirmedEdits)
    }

    func testExplicitErrorAcknowledgementPreventsCanceledNoticeReturningOnRecovery() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "Original Add held")
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let adding = Task { await session.perform(.add(token: "bananas", quantity: 1)) }
        await fulfillment(of: [started], timeout: 2)
        let reserved = expectation(description: "Following removal accepted")
        let removing = Task { reserved.fulfill(); return await session.perform(.remove(token: "bananas")) }
        await fulfillment(of: [reserved], timeout: 2)
        assertReturnedToList(session, "bananas")
        service.value = savedBananas(service.value, quantity: 1)
        service.failLoad = true
        service.commandContinuation?.resume(throwing: NSError(domain: "Receipt read failed", code: 1))
        _ = await adding.value
        _ = await removing.value
        XCTAssertTrue(session.hasUnconfirmedEdits)
        XCTAssertTrue(session.notice?.message.contains("Later changes to this item were not applied") ?? false)
        session.acknowledgeNotice()
        XCTAssertNil(session.notice?.message)
        service.failLoad = false
        await session.reload()
        XCTAssertFalse(session.hasUnconfirmedEdits)
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 1)
        XCTAssertEqual(service.commands, [.add(token: "bananas", quantity: 1)])
        XCTAssertNil(session.notice?.message, "Explicit OK acknowledges the cancellation notice as well as dismissing the alert")
    }

    func testUnsafeReceiptCancellationFeedbackSurvivesUnrelatedFailureReconciliation() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "Original Add held")
        var held: CheckedContinuation<WatchShoppingCommit, Error>?
        service.commitHandler = { command in
            if case .add = command {
                return try await withCheckedThrowingContinuation { held = $0; started.fulfill() }
            }
            throw NSError(domain: "Independent removal failed", code: 1)
        }
        let adding = Task { await session.perform(.add(token: "bananas", quantity: 1)) }
        await fulfillment(of: [started], timeout: 2)
        let quantityReserved = expectation(description: "Dependent quantity accepted")
        let editing = Task { quantityReserved.fulfill(); return await session.perform(.setQuantity(token: "bananas", quantity: 5)) }
        await fulfillment(of: [quantityReserved], timeout: 2)
        let removalReserved = expectation(description: "Independent removal accepted")
        let removing = Task { removalReserved.fulfill(); return await session.perform(.remove(token: "milk")) }
        await fulfillment(of: [removalReserved], timeout: 2)
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 5)
        XCTAssertNil(session.snapshot.item(id: "milk"))
        service.value = savedBananas(service.value, quantity: 4)
        held?.resume(returning: .item(occurrenceID: "bananas",
            item: localItem("bananas", token: "remote-replacement", quantity: 4), mayRebase: false))
        let predecessorSaved = await adding.value
        let dependentSaved = await editing.value
        let independentSaved = await removing.value
        XCTAssertTrue(predecessorSaved)
        XCTAssertFalse(dependentSaved)
        XCTAssertFalse(independentSaved)
        XCTAssertEqual(service.commands, [.add(token: "bananas", quantity: 1), .remove(token: "milk")],
            "The unrelated intent still executes, without replaying the unsafe dependent quantity")
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 4)
        XCTAssertTrue(session.snapshot.item(id: "milk")?.isInOwnCart ?? false)
        XCTAssertFalse(session.hasUnconfirmedEdits)
        let removalError = NSError(domain: "Independent removal failed", code: 1).localizedDescription
        let combined = WatchNotice.failure(removalError
            + " Later changes to this item were not applied. Check your cart before trying again.")
        XCTAssertEqual(session.notice, combined, "The removal's own error is shown with the dropped-edits sentence")
        await session.reload()
        XCTAssertEqual(session.notice, combined)
        service.onLoad = { service.value.selectedStoreID = WatchPreviewService.secondStoreID }
        await session.reload()
        XCTAssertEqual(session.snapshot.selectedStoreID, WatchPreviewService.secondStoreID,
            "The returned snapshot must actually change store scope despite the previously requested selection")
        XCTAssertEqual(session.notice, combined, "A failure stays until dismissed, even across a store change")
    }

    func testUnconfirmedRemovalReturnsRowMarkedUnconfirmedNotSaving() async {
        let service = SpyService()
        service.value = savedBananas(service.value, quantity: 1)
        service.value.cartSections[0].items[0].listReturn = WatchListReturn(quantity: 2)
        let session = WatchShoppingSession(service: service)
        await session.reload()
        service.shouldFail = true
        service.failLoad = true
        let success = await session.perform(.remove(token: "saved-token"))
        XCTAssertFalse(success)
        XCTAssertTrue(session.hasUnconfirmedEdits)
        let row = session.snapshot.grocerySections.flatMap(\.items).first { $0.occurrenceID == "bananas" }
        XCTAssertEqual(row?.quantity, 2)
        XCTAssertTrue(row?.isUnconfirmed ?? false, "The card reads Update unconfirmed, not Saving cart…")
        XCTAssertTrue(row?.accessibilityValue.contains("Cart update not yet confirmed") ?? false)
        XCTAssertFalse(row?.canAdd ?? true)
    }

    func testUnconfirmedRemovalWithNoListToReturnToStaysInCartMarkedUnconfirmed() async {
        let service = SpyService()
        service.value = savedBananas(service.value, quantity: 1)
        XCTAssertNil(service.value.cartSections[0].items[0].listReturn)
        let session = WatchShoppingSession(service: service)
        await session.reload()
        service.shouldFail = true
        service.failLoad = true
        let success = await session.perform(.remove(token: "saved-token"))
        XCTAssertFalse(success)
        XCTAssertTrue(session.hasUnconfirmedEdits)
        XCTAssertFalse(session.snapshot.grocerySections.flatMap(\.items).contains { $0.occurrenceID == "bananas" })
        let row = session.snapshot.cartSections.flatMap(\.items).first { $0.occurrenceID == "bananas" }
        XCTAssertNotNil(row, "The entry may still be in the cart, so it must not vanish from both lists")
        XCTAssertTrue(row?.isInOwnCart ?? false)
        XCTAssertTrue(row?.isUnconfirmed ?? false)
        XCTAssertTrue(row?.accessibilityValue.contains("Cart update not yet confirmed") ?? false)
        XCTAssertFalse(row?.canRemove ?? true)
        XCTAssertFalse(row?.canChangeQuantity ?? true)
        XCTAssertFalse(row?.canAdd ?? true)
        service.shouldFail = false
        service.failLoad = false
        await session.reload()
        XCTAssertFalse(session.hasUnconfirmedEdits, "A successful read resolves the removal")
    }

    func testUnconfirmedAddBlocksOnlyThatOccurrenceUntilReconnectReadResolvesIt() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let saved = savedBananas(service.value, quantity: 1)
        service.shouldFail = true
        service.failLoad = true
        service.onCommand = { service.value = saved }
        let command = WatchShoppingCommand.add(token: "bananas", quantity: 1)
        let success = await session.perform(command)
        XCTAssertFalse(success)
        XCTAssertTrue(session.hasUnconfirmedEdits)
        XCTAssertTrue(session.snapshot.item(id: "bananas")?.isUnconfirmed ?? false)
        XCTAssertTrue(session.notice?.message.contains("may already be saved") ?? false)
        XCTAssertFalse(session.canRunCommand, "Checkout and restore wait for the unconfirmed add")
        XCTAssertFalse(session.commandAvailability == .savingEdits, "An unconfirmed add is not still saving")
        let repeated = await session.perform(command)
        XCTAssertFalse(repeated)
        service.shouldFail = false
        let other = await session.perform(.remove(token: "milk"))
        XCTAssertTrue(other)
        XCTAssertEqual(service.commands.count, 2)
        service.failLoad = false
        await session.reload()
        XCTAssertFalse(session.hasUnconfirmedEdits)
        XCTAssertTrue(session.canRunCommand)
        XCTAssertEqual(session.snapshot, saved)
        XCTAssertNil(session.notice?.message)
    }

    func testOfflineSavedAddSurvivesStatusChangesAndReconnect() async {
        let service = SpyService(), started = expectation(description: "Local save held")
        service.value.syncStatus = WatchSyncStatus(attentionMessages: ["Offline; waiting to sync"])
        let session = WatchShoppingSession(service: service)
        await session.reload()
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let task = Task { await session.perform(.add(token: "bananas", quantity: 99)) }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(session.snapshot.item(id: "bananas")?.isSavePending ?? false)
        let saved = savedBananas(service.value, quantity: 99)
        service.value = saved
        service.commandContinuation?.resume(returning: saved)
        let success = await task.value
        XCTAssertTrue(success)
        XCTAssertEqual(session.snapshot.syncStatus.state, .attention)
        service.onChange?(.syncChanged(WatchSyncStatus()))
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 99)
        service.value.syncStatus = WatchSyncStatus()
        await session.reload()
        XCTAssertEqual(session.snapshot.cartCount, 2)
        XCTAssertEqual(service.commands.count, 1)
    }

    func testAuthorityInvalidationDuringFailureReconciliationCannotResurrectPendingAdd() async {
        let service = SpyService(), started = expectation(description: "Reconciliation held")
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let oldSaved = savedBananas(service.value, quantity: 3)
        service.shouldFail = true
        service.suspendNextLoad = true
        service.loadStarted = { started.fulfill() }
        let task = Task { await session.perform(.add(token: "bananas", quantity: 3)) }
        await fulfillment(of: [started], timeout: 2)
        let newAccountLoaded = expectation(description: "Replacement account loaded")
        service.onLoad = { if service.loadCount == 3 { newAccountLoaded.fulfill() } }
        service.value = WatchShoppingSnapshot(authorityID: "new-account", availability: .ready)
        service.onChange?(.authorityInvalidated)
        XCTAssertTrue(session.snapshot.cartSections.isEmpty)
        service.loadContinuation?.resume(returning: oldSaved)
        let success = await task.value
        XCTAssertFalse(success)
        await fulfillment(of: [newAccountLoaded], timeout: 2)
        XCTAssertEqual(session.snapshot.authorityID, "new-account")
        XCTAssertTrue(session.snapshot.cartSections.isEmpty)
        XCTAssertFalse(session.hasUnconfirmedEdits)
        XCTAssertNil(session.notice?.message)
    }

    func testUnconfirmedFailureRecoversToUncartedStateWithoutRetryingWrite() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        service.shouldFail = true
        service.failLoad = true
        let success = await session.perform(.add(token: "bananas", quantity: nil))
        XCTAssertFalse(success)
        XCTAssertTrue(session.hasUnconfirmedEdits)
        service.failLoad = false
        await session.reload()
        XCTAssertEqual(session.snapshot, service.value)
        XCTAssertFalse(session.hasUnconfirmedEdits)
        XCTAssertTrue(session.snapshot.item(id: "bananas")?.canAdd ?? false)
        XCTAssertEqual(service.commands.count, 1)
    }

    func testHeldRefreshKeepsPendingAddVisibleThenFailureUsesRefreshedMetadata() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let read = expectation(description: "Read held")
        service.suspendNextLoad = true
        service.loadStarted = { read.fulfill() }
        let refresh = Task { await session.reload() }
        await fulfillment(of: [read], timeout: 2)
        let started = expectation(description: "Command held")
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let reserved = expectation(description: "Add reserved")
        let adding = Task { reserved.fulfill(); return await session.perform(.add(token: "bananas", quantity: 2)) }
        await fulfillment(of: [reserved], timeout: 2)
        XCTAssertTrue(session.snapshot.item(id: "bananas")?.isSavePending ?? false)
        service.value.grocerySections[0].items[0].notes = "New note from earlier read"
        service.loadContinuation?.resume(returning: service.value)
        await refresh.value
        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(session.snapshot.item(id: "bananas")?.isSavePending ?? false)
        XCTAssertEqual(session.snapshot.cartCount, 2)
        service.commandContinuation?.resume(throwing: NSError(domain: "test", code: 2))
        _ = await adding.value
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.notes, "New note from earlier read")
        XCTAssertFalse(session.snapshot.item(id: "bananas")?.isInOwnCart ?? true)
    }

    func testPendingAddPreservesSettingsCategoryRankAndOccurrenceNameOrdering() async {
        let service = SpyService()
        service.value.cartSections = [
            WatchItemSection(id: "active", title: "First",
                items: [localItem("bread", token: "bread", quantity: 1)], categoryOrder: -1),
            WatchItemSection(id: "Produce", title: "Produce", items: [
                localItem("zucchini", token: "zucchini", quantity: 1),
                localItem("apples", token: "apples", quantity: 2)
            ]),
            WatchItemSection(id: "archived", title: "Archived",
                items: [localItem("soap", token: "soap", quantity: 1)], categoryRank: 1),
            WatchItemSection(id: "uncategorized", title: "Uncategorized",
                items: [localItem("coffee", token: "coffee", quantity: 1)], categoryRank: 2)
        ]
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "Command held")
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let adding = Task { await session.perform(.add(token: "bananas", quantity: 3)) }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertEqual(session.snapshot.cartSections.map(\.id), ["active", "Produce", "archived", "uncategorized"])
        XCTAssertEqual(session.snapshot.cartSections.first { $0.id == "Produce" }?.items.map(\.name),
            ["Apples", "Bananas", "Zucchini"])
        XCTAssertTrue(session.snapshot.cartSections.allSatisfy { !$0.items.isEmpty })
        service.commandContinuation?.resume(returning: service.value)
        _ = await adding.value
    }

    func testDifferentItemBurstQuantityAndRemovalProjectWhileFirstLocalWriteIsHeld() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "First local write held")
        let remaining = expectation(description: "Remaining local intents committed")
        remaining.expectedFulfillmentCount = 3
        var first: CheckedContinuation<WatchShoppingCommit, Error>?
        service.commitHandler = { command in
            switch command {
            case .add(let token, _) where token == "bananas":
                return try await withCheckedThrowingContinuation { first = $0; started.fulfill() }
            case .add(let token, let quantity):
                XCTAssertEqual(token, "granola")
                remaining.fulfill()
                return .item(occurrenceID: "granola", item: self.localItem("granola", token: "granola-saved", quantity: quantity))
            case .setQuantity(let token, let quantity):
                XCTAssertEqual(token, "granola-saved", "Only its own local Add receipt supplies this causal token")
                remaining.fulfill()
                return .item(occurrenceID: "granola", item: self.localItem("granola", token: "granola-edited", quantity: quantity))
            case .remove(let token):
                XCTAssertEqual(token, "bananas-saved")
                remaining.fulfill()
                return .item(occurrenceID: "bananas", item: nil)
            default: throw NSError(domain: "Unexpected command", code: 1)
            }
        }
        XCTAssertTrue(session.submit(.add(token: "bananas", quantity: 3)))
        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(session.submit(.add(token: "granola", quantity: 1)))
        XCTAssertTrue(session.submit(.setQuantity(token: "granola", quantity: 5)))
        XCTAssertTrue(session.submit(.remove(token: "bananas")))
        XCTAssertFalse(session.isBusy)
        XCTAssertFalse(session.snapshot.canCheckout)
        XCTAssertEqual(session.snapshot.item(id: "granola")?.quantity, 5)
        assertReturnedToList(session, "bananas")
        XCTAssertFalse(session.snapshot.cartSections.contains { $0.id == "Produce" }, "Removing the only pending row also removes its heading")
        XCTAssertTrue(session.snapshot.cartSections.allSatisfy { !$0.items.isEmpty })
        XCTAssertEqual(session.snapshot.cartCount, 2)
        XCTAssertEqual(service.commands.count, 1)
        first?.resume(returning: .item(occurrenceID: "bananas", item: localItem("bananas", token: "bananas-saved", quantity: 3)))
        await fulfillment(of: [remaining], timeout: 2)
        await Task.yield()
        XCTAssertEqual(service.commands.count, 4)
        XCTAssertEqual(session.snapshot.item(id: "granola")?.quantity, 5)
        XCTAssertFalse(session.snapshot.item(id: "granola")?.isSavePending ?? true)
        XCTAssertNil(session.snapshot.item(id: "bananas"))
        XCTAssertTrue(session.snapshot.cartSections.allSatisfy { !$0.items.isEmpty })
    }

    func testRapidQuantityReversalRetainsLatestDesiredValueWhileEarlierSameValueIsPending() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "First quantity write held")
        let remaining = expectation(description: "Both later quantity intents committed")
        remaining.expectedFulfillmentCount = 2
        var held: CheckedContinuation<WatchShoppingCommit, Error>?
        service.commitHandler = { command in
            guard case .setQuantity(let token, let quantity) = command else {
                throw NSError(domain: "Unexpected command", code: 1)
            }
            switch service.commands.count {
            case 1:
                XCTAssertEqual(quantity, 2)
                return try await withCheckedThrowingContinuation { held = $0; started.fulfill() }
            case 2:
                XCTAssertEqual(token, "milk-first")
                XCTAssertEqual(quantity, 3)
                remaining.fulfill()
                return .item(occurrenceID: "milk", item: self.localItem("milk", token: "milk-second", quantity: 3))
            default:
                XCTAssertEqual(token, "milk-second")
                XCTAssertEqual(quantity, 2)
                remaining.fulfill()
                return .item(occurrenceID: "milk", item: self.localItem("milk", token: "milk-final", quantity: 2))
            }
        }
        XCTAssertTrue(session.submit(.setQuantity(token: "milk", quantity: 2)))
        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(session.submit(.setQuantity(token: "milk", quantity: 3)))
        XCTAssertTrue(session.submit(.setQuantity(token: "milk", quantity: 2)), "Returning to an earlier queued value is a new intent")
        XCTAssertFalse(session.submit(.setQuantity(token: "milk", quantity: 2)), "Only a repeat of the latest desired value coalesces")
        XCTAssertEqual(session.snapshot.item(id: "milk")?.quantity, 2)
        XCTAssertEqual(service.commands.count, 1)
        held?.resume(returning: .item(occurrenceID: "milk", item: localItem("milk", token: "milk-first", quantity: 2)))
        await fulfillment(of: [remaining], timeout: 2)
        await Task.yield()
        XCTAssertEqual(service.commands.count, 3)
        XCTAssertEqual(session.snapshot.item(id: "milk")?.quantity, 2)
        XCTAssertFalse(session.snapshot.item(id: "milk")?.isSavePending ?? true)
        XCTAssertEqual(session.snapshot.item(id: "milk")?.commandToken, "milk-final")
    }

    func testOlderLocalAcknowledgementCannotEraseNewerQueuedQuantity() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let adding = expectation(description: "Add held")
        let editing = expectation(description: "Quantity held")
        var add: CheckedContinuation<WatchShoppingCommit, Error>?
        var edit: CheckedContinuation<WatchShoppingCommit, Error>?
        service.commitHandler = { command in
            switch command {
            case .add:
                return try await withCheckedThrowingContinuation { add = $0; adding.fulfill() }
            case .setQuantity(let token, let quantity):
                XCTAssertEqual(token, "local-add")
                XCTAssertEqual(quantity, 8)
                return try await withCheckedThrowingContinuation { edit = $0; editing.fulfill() }
            default: throw NSError(domain: "Unexpected command", code: 1)
            }
        }
        XCTAssertTrue(session.submit(.add(token: "bananas", quantity: 3)))
        await fulfillment(of: [adding], timeout: 2)
        let reserved = expectation(description: "Newer quantity reserved")
        let update = Task { reserved.fulfill(); return await session.perform(.setQuantity(token: "bananas", quantity: 8)) }
        await fulfillment(of: [reserved], timeout: 2)
        add?.resume(returning: .item(occurrenceID: "bananas", item: localItem("bananas", token: "local-add", quantity: 3)))
        await fulfillment(of: [editing], timeout: 2)
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 8)
        XCTAssertTrue(session.snapshot.item(id: "bananas")?.isSavePending ?? false)
        edit?.resume(returning: .item(occurrenceID: "bananas", item: localItem("bananas", token: "local-edit", quantity: 8)))
        let saved = await update.value
        XCTAssertTrue(saved)
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 8)
        XCTAssertFalse(session.snapshot.item(id: "bananas")?.isSavePending ?? true)
    }

    func testRemoteReplacementReceiptNeverRetargetsQueuedQuantity() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "Add held before imported replacement is observed")
        var held: CheckedContinuation<WatchShoppingCommit, Error>?
        service.commitHandler = { _ in
            try await withCheckedThrowingContinuation { held = $0; started.fulfill() }
        }
        XCTAssertTrue(session.submit(.add(token: "bananas", quantity: 3)))
        await fulfillment(of: [started], timeout: 2)
        let reserved = expectation(description: "Quantity reserved before receipt")
        let queued = Task { reserved.fulfill(); return await session.perform(.setQuantity(token: "bananas", quantity: 9)) }
        await fulfillment(of: [reserved], timeout: 2)
        held?.resume(returning: .item(occurrenceID: "bananas",
            item: localItem("bananas", token: "remote-replacement", quantity: 4), mayRebase: false))
        let applied = await queued.value
        XCTAssertFalse(applied)
        XCTAssertEqual(service.commands.count, 1)
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 4)
        XCTAssertFalse(session.snapshot.item(id: "bananas")?.isSavePending ?? true)
        XCTAssertEqual(session.notice, .uncertain("Later changes to this item were not applied. Check your cart before trying again."))
    }

    func testIncomingChangeCoalescesBehindDirtyLocalIntentsAndCatchesUp() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "First local write held")
        let imported = expectation(description: "Incoming state read after local commits")
        var held: CheckedContinuation<WatchShoppingCommit, Error>?
        service.onLoad = { if service.loadCount == 2 { imported.fulfill() } }
        service.commitHandler = { command in
            if case .add(let token, _) = command, token == "bananas" {
                return try await withCheckedThrowingContinuation { held = $0; started.fulfill() }
            }
            let granola = self.localItem("granola", token: "local-granola", quantity: 6)
            service.value = self.savedBananas(service.value, quantity: 3)
            service.value.grocerySections[1].items.removeAll { $0.id == "granola" }
            service.value.cartSections.append(WatchItemSection(id: "Pantry", title: "Pantry", items: [granola]))
            service.value.homeName = "Incoming phone change"
            return .item(occurrenceID: "granola", item: granola)
        }
        XCTAssertTrue(session.submit(.add(token: "bananas", quantity: 3)))
        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(session.submit(.add(token: "granola", quantity: 6)))
        for _ in 0..<20 { service.onChange?(.dataChanged) }
        XCTAssertEqual(session.snapshot.item(id: "granola")?.quantity, 6)
        XCTAssertTrue(session.snapshot.item(id: "granola")?.isInOwnCart ?? false)
        XCTAssertEqual(service.loadCount, 1, "A stale read cannot overtake local dirty intents")
        held?.resume(returning: .item(occurrenceID: "bananas", item: localItem("bananas", token: "local-bananas", quantity: 3)))
        await fulfillment(of: [imported], timeout: 2)
        await Task.yield()
        XCTAssertEqual(session.snapshot.homeName, "Incoming phone change")
        XCTAssertEqual(session.snapshot.item(id: "granola")?.quantity, 6)
        XCTAssertEqual(session.snapshot.cartCount, 3)
        XCTAssertEqual(service.commands.count, 2)
        XCTAssertEqual(service.loadCount, 2)
    }

    func testBoundedIncomingReadDuringQueuedEditsPreservesDesiredQuantityAndCapturedToken() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service, incomingRefreshInterval: .zero)
        await session.reload()
        let started = expectation(description: "Add held")
        let editing = expectation(description: "Quantity dispatched after incoming read")
        var add: CheckedContinuation<WatchShoppingCommit, Error>?
        var edit: CheckedContinuation<WatchShoppingCommit, Error>?
        service.commitHandler = { command in
            switch command {
            case .add:
                return try await withCheckedThrowingContinuation { add = $0; started.fulfill() }
            case .setQuantity(let token, _):
                XCTAssertEqual(service.loadCount, 2, "Incoming local-store read must not wait for the entire backlog")
                XCTAssertEqual(token, "own-add", "An imported replacement cannot retarget the captured local intent")
                return try await withCheckedThrowingContinuation { edit = $0; editing.fulfill() }
            default: throw NSError(domain: "Unexpected command", code: 1)
            }
        }
        XCTAssertTrue(session.submit(.add(token: "bananas", quantity: 3)))
        await fulfillment(of: [started], timeout: 2)
        let reserved = expectation(description: "Quantity intent reserved")
        let change = Task { reserved.fulfill(); return await session.perform(.setQuantity(token: "bananas", quantity: 8)) }
        await fulfillment(of: [reserved], timeout: 2)
        service.value = savedBananas(service.value, quantity: 4)
        service.value.cartSections[0].items[0].commandToken = "remote-replacement"
        service.onChange?(.dataChanged)
        add?.resume(returning: .item(occurrenceID: "bananas", item: localItem("bananas", token: "own-add", quantity: 3)))
        await fulfillment(of: [editing], timeout: 2)
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 8)
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.commandToken, "own-add")
        edit?.resume(throwing: NSError(domain: "Stale captured membership", code: 1))
        let applied = await change.value
        XCTAssertFalse(applied)
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.quantity, 4)
        XCTAssertEqual(session.snapshot.item(id: "bananas")?.commandToken, "remote-replacement")
        XCTAssertEqual(service.commands.count, 2)
    }

    func testFailedAddRetainsExplicitQuantityDraftForReopenedCard() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        service.shouldFail = true
        let applied = await session.perform(.add(token: "granola", quantity: 2))
        XCTAssertFalse(applied)
        let row = try XCTUnwrap(session.snapshot.item(id: "granola"))
        XCTAssertFalse(row.isInOwnCart)
        XCTAssertNil(row.quantity)
        XCTAssertEqual(session.quantityDraft(for: row), 2)
    }

    /// Leaves a busy notice: Restore is refused while a removal is still saving.
    private func showBusyNotice(_ session: WatchShoppingSession, _ service: SpyService) async {
        let started = expectation(description: "Save held for busy notice")
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let save = Task { await session.perform(.remove(token: "milk")) }
        await fulfillment(of: [started], timeout: 2)
        await session.restore(WatchRecoveryOperation(id: UUID(), token: "receipt", storeName: "Costco",
            summary: "1 item", canRestore: true))
        service.suspendCommand = false
        service.commandStarted = nil
        service.commandContinuation?.resume(returning: service.value)
        _ = await save.value
        guard case .busy = session.notice else { return XCTFail("Expected busy notice, got \(String(describing: session.notice))") }
    }

    private func localItem(_ occurrence: String, token: String, quantity: Int?) -> WatchShoppingItem {
        WatchShoppingItem(id: "membership-" + occurrence, commandToken: token, name: occurrence.capitalized,
            quantity: quantity, rule: .canBuyHere, isInOwnCart: true, needID: occurrence,
            canRemove: true, canChangeQuantity: true)
    }

    private func groceries(_ names: [String]) -> WatchShoppingSnapshot {
        var value = WatchPreviewService.sample
        value.grocerySections = [WatchItemSection(id: "Pantry", title: "Pantry", items: names.map {
            WatchShoppingItem(id: $0, commandToken: $0, name: $0.capitalized, quantity: nil, rule: .canBuyHere,
                isInOwnCart: false, canAdd: true)
        }, categoryOrder: 2)]
        return value
    }

    private func saved(_ names: [String], in source: WatchShoppingSnapshot) -> WatchShoppingSnapshot {
        var value = source
        for index in value.grocerySections.indices { value.grocerySections[index].items.removeAll { names.contains($0.id) } }
        value.grocerySections.removeAll { $0.items.isEmpty }
        value.cartSections.append(WatchItemSection(id: "Pantry", title: "Pantry",
            items: names.map { localItem($0, token: $0 + "-saved", quantity: nil) }, categoryOrder: 2))
        return value
    }

    private func savedBananas(_ source: WatchShoppingSnapshot, quantity: Int?) -> WatchShoppingSnapshot {
        var value = source
        value.grocerySections[0].items.removeAll { $0.id == "bananas" }
        value.cartSections.insert(WatchItemSection(id: "Produce", title: "Produce", items: [
            WatchShoppingItem(id: "saved-membership", commandToken: "saved-token", name: "Bananas",
                quantity: quantity, rule: .canBuyHere, isInOwnCart: true, needID: "bananas",
                canRemove: true, canChangeQuantity: true)
        ]), at: 0)
        value.canCheckout = true
        return value
    }

    func testNormalLaunchRequiresSetupWithoutFixtures() async {
        let session = WatchShoppingSession(service: UnavailableWatchShoppingService())
        await session.reload()
        guard case .setupRequired = session.snapshot.availability else {
            return XCTFail("A production launch must not expose fixture groceries")
        }
        XCTAssertTrue(session.snapshot.stores.isEmpty)
        XCTAssertFalse(session.snapshot.canCheckout)
    }

    func testSyncActivityUpdatesIconWithoutReloadingGroceries() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let groceries = session.snapshot.grocerySections
        XCTAssertEqual(service.loadCount, 1)
        var cloud = CloudSyncStatus()
        cloud.record(.init(store: "private", operation: .upload, started: Date(),
            ended: nil, failure: nil))
        service.onChange?(.syncChanged(WatchSyncStatus(cloud: cloud)))
        XCTAssertEqual(session.snapshot.syncStatus.state, .working)
        XCTAssertEqual(session.snapshot.grocerySections, groceries)
        XCTAssertEqual(service.loadCount, 1)
    }

    func testImportedDataRequestsAWatchSnapshotWithoutChangingAuthority() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let originalAuthority = session.snapshot.authorityID
        let imported = expectation(description: "Imported data loaded")
        service.onLoad = { if service.loadCount == 2 { imported.fulfill() } }
        service.value.homeName = "Imported grocery change"

        service.onChange?(.dataChanged)

        await fulfillment(of: [imported], timeout: 2)
        await Task.yield()
        XCTAssertEqual(service.loadCount, 2)
        XCTAssertEqual(session.snapshot.homeName, "Imported grocery change")
        XCTAssertEqual(session.snapshot.authorityID, originalAuthority)
    }

    func testExplicitNativeRefreshDoesNotOccupySessionOrRunOnLocalReloads() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        XCTAssertEqual(service.accessRefreshCount, 0)
        session.refreshHomeAccess()
        XCTAssertEqual(service.accessRefreshCount, 1)
        XCTAssertFalse(session.isBusy)
        await session.reload(storeID: UUID())
        XCTAssertEqual(service.accessRefreshCount, 1, "A local reload or store switch must not launch another network request")
        let removed = await session.perform(.remove(token: "saved-private-entry"))
        XCTAssertTrue(removed, "Dispatching refresh must not occupy the session's command state")
    }

    func testActiveRefreshWaitsBeforeFirstReadAndStopsWhenCancelled() async {
        let coordinator = WatchActiveRefreshCoordinator(interval: .milliseconds(50))
        let refreshed = expectation(description: "Active fallback read")
        var readCount = 0
        let task = Task {
            await coordinator.run {
                readCount += 1
                refreshed.fulfill()
            }
        }
        XCTAssertEqual(readCount, 0)
        await fulfillment(of: [refreshed], timeout: 2)
        let countAtCancellation = readCount
        task.cancel()
        await task.value
        XCTAssertEqual(readCount, countAtCancellation)
    }

    func testAddDuringHeldRefreshIsRetainedOnceAndImportsCoalesce() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "Background read held")
        service.suspendNextLoad = true
        service.loadStarted = { started.fulfill() }
        let refresh = Task { await session.reload() }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertFalse(session.isBusy, "Ordinary reads must not disable Add")
        let command = WatchShoppingCommand.add(token: "captured-occurrence", quantity: 3)
        let reserved = expectation(description: "Add reserved")
        let dispatched = expectation(description: "Add dispatched while the read is held")
        service.onCommand = { dispatched.fulfill() }
        let adding = Task { reserved.fulfill(); return await session.perform(command) }
        await fulfillment(of: [reserved], timeout: 2)
        XCTAssertFalse(session.isBusy, "A queued local edit must not disable independent rows")
        await fulfillment(of: [dispatched], timeout: 2)
        let coalesced = expectation(description: "One coalesced follow-up read")
        service.onLoad = { if service.loadCount == 3 { coalesced.fulfill() } }
        for _ in 0..<20 { service.onChange?(.dataChanged) }
        // The periodic coordinator uses this same local reload entry point.
        await session.reload()
        await Task.yield()
        service.loadContinuation?.resume(returning: service.value)
        await refresh.value
        let applied = await adding.value
        XCTAssertTrue(applied)
        XCTAssertEqual(service.commands, [command])
        await fulfillment(of: [coalesced], timeout: 2)
        XCTAssertEqual(service.loadCount, 3, "Initial read, held read, one coalesced follow-up")
        XCTAssertFalse(session.isBusy)
        XCTAssertNil(session.notice?.message)
    }

    func testQueuedAddCannotRunUnderReplacementAuthority() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "Old-account Add held")
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let first = Task { await session.perform(.add(token: "first", quantity: nil)) }
        await fulfillment(of: [started], timeout: 2)
        let queued = Task { await session.perform(.add(token: "old-account", quantity: 2)) }
        await Task.yield()
        let replacementLoaded = expectation(description: "Replacement authority read")
        service.onLoad = { if service.loadCount == 2 { replacementLoaded.fulfill() } }
        service.value.authorityID = "replacement-account"
        service.onChange?(.authorityInvalidated)
        service.commandContinuation?.resume(returning: service.value)
        let firstApplied = await first.value
        let applied = await queued.value
        XCTAssertFalse(firstApplied)
        XCTAssertFalse(applied)
        XCTAssertEqual(service.commands, [.add(token: "first", quantity: nil)], "The queued Add never ran")
        await fulfillment(of: [replacementLoaded], timeout: 2)
        XCTAssertEqual(session.snapshot.authorityID, "replacement-account")
        XCTAssertNil(session.notice?.message)
    }

    func testReadFromReplacedAuthorityIsNeverApplied() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let old = service.value
        let started = expectation(description: "Old-account read held")
        service.suspendNextLoad = true
        service.loadStarted = { started.fulfill() }
        let refresh = Task { await session.reload() }
        await fulfillment(of: [started], timeout: 2)
        let replacementLoaded = expectation(description: "Replacement authority read")
        service.onLoad = { if service.loadCount == 3 { replacementLoaded.fulfill() } }
        service.value.authorityID = "replacement-account"
        service.onChange?(.authorityInvalidated)
        XCTAssertNil(session.snapshot.authorityID, "The old snapshot is cleared at once")
        service.loadContinuation?.resume(returning: old)
        await refresh.value
        XCTAssertNotEqual(session.snapshot.authorityID, old.authorityID, "The old-account read is discarded")
        await fulfillment(of: [replacementLoaded], timeout: 2)
        XCTAssertEqual(session.snapshot.authorityID, "replacement-account")
        XCTAssertNil(session.notice?.message)
    }

    func testQueuedAddRejectsChangedHomeAndKeepsActionableFeedback() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "Prior-home Add held")
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let first = Task { await session.perform(.add(token: "first", quantity: nil)) }
        await fulfillment(of: [started], timeout: 2)
        let queued = Task { await session.perform(.add(token: "old-home", quantity: nil)) }
        await Task.yield()
        service.value.authorityID = "another-home"
        service.commandContinuation?.resume(returning: service.value)
        _ = await first.value
        let applied = await queued.value
        XCTAssertFalse(applied)
        XCTAssertEqual(service.commands, [.add(token: "first", quantity: nil)], "The queued Add never ran")
        XCTAssertEqual(session.notice, .failure(PersonalCartError.scopeChanged.localizedDescription))
        await session.reload()
        XCTAssertNotNil(session.notice?.message)
    }

    func testPeriodicRefreshCoalescesWhileLoadHeldAndStoreChoiceNeverWaitsForIt() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let started = expectation(description: "Local refresh held")
        service.suspendNextLoad = true
        service.loadStarted = { started.fulfill() }
        let refresh = Task { await session.reload() }
        await fulfillment(of: [started], timeout: 2)
        let timerFired = expectation(description: "Periodic refresh requested")
        var didFire = false
        let periodic = Task {
            await WatchActiveRefreshCoordinator(interval: .milliseconds(1)).run {
                await session.reload()
                if !didFire { didFire = true; timerFired.fulfill() }
            }
        }
        await fulfillment(of: [timerFired], timeout: 2)
        periodic.cancel()
        await periodic.value
        XCTAssertFalse(session.isBusy)
        // SHOPPING-279: the choice reads local state at once; it never waits for the held read.
        let stale = service.value
        await session.reload(storeID: WatchPreviewService.secondStoreID)
        XCTAssertEqual(session.snapshot.selectedStoreID, WatchPreviewService.secondStoreID)
        XCTAssertEqual(service.loadCount, 3)
        XCTAssertFalse(session.isBusy)
        // The held read began before the choice, so it's discarded and reread, never applied.
        service.loadContinuation?.resume(returning: stale)
        await refresh.value
        XCTAssertEqual(session.snapshot.selectedStoreID, WatchPreviewService.secondStoreID)
        let clock = ContinuousClock(), deadline = clock.now + .seconds(5)
        while service.loadCount < 4, clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(service.loadCount, 4)
        XCTAssertEqual(service.requestedStores.last, WatchPreviewService.secondStoreID)
        XCTAssertEqual(session.snapshot.selectedStoreID, WatchPreviewService.secondStoreID)
        XCTAssertFalse(session.isBusy)
    }

    func testRefreshCannotEraseFailedCommandFeedback() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        service.shouldFail = true
        let applied = await session.perform(.add(token: "stale-token", quantity: 2))
        XCTAssertFalse(applied)
        XCTAssertEqual(session.notice, .failure("Save failed"))
        await session.reload()
        XCTAssertEqual(session.notice, .failure("Save failed"), "A periodic read must not dismiss the error alert")
    }

    // SHOPPING-313: notice clearing rules.
    func testBusyNoticeIsNotAFailure() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        await showBusyNotice(session, service)
        XCTAssertNotEqual(session.notice?.title, WatchNotice.failure("").title)

        let started = expectation(description: "Save held")
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let save = Task { await session.perform(.remove(token: "milk")) }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertNil(session.notice, "An accepted edit clears earlier feedback")
        XCTAssertEqual(session.commandAvailability, .savingEdits)
        await session.restore(WatchRecoveryOperation(id: UUID(), token: "receipt", storeName: "Costco", summary: "1 item", canRestore: true))
        guard case .busy = session.notice else { return XCTFail("A refused command is busy feedback, not a failure") }
        XCTAssertTrue(service.restoreTokens.isEmpty)
        service.commandContinuation?.resume(returning: service.value)
        _ = await save.value
    }

    func testFailureSurvivesUnavailableSnapshotButScopedNoticeDoesNot() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        service.shouldFail = true
        _ = await session.perform(.add(token: "stale-token", quantity: 2))
        XCTAssertEqual(session.notice, .failure("Save failed"))
        service.value.availability = .setupRequired("Sign in again")
        await session.reload()
        XCTAssertEqual(session.notice, .failure("Save failed"), "An unrelated snapshot must not clear a real failure")
        session.acknowledgeNotice()
        XCTAssertNil(session.notice)

        service.value = WatchPreviewService.sample
        service.shouldFail = false
        await session.reload()
        await showBusyNotice(session, service)
        service.value.availability = .setupRequired("Sign in again")
        await session.reload()
        XCTAssertNil(session.notice, "Busy feedback belongs to the scope that produced it")
    }

    func testAuthorityChangeClearsFailure() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        service.shouldFail = true
        _ = await session.perform(.add(token: "stale-token", quantity: 2))
        XCTAssertEqual(session.notice, .failure("Save failed"))
        service.value.authorityID = "different-account"
        await session.reload()
        XCTAssertNil(session.notice, "Feedback from another account never carries over")
    }

    func testFirstReadFailureOffersTryAgainInsteadOfLoading() async {
        let service = SpyService()
        service.failLoad = true
        let session = WatchShoppingSession(service: service)
        await session.reload()
        XCTAssertEqual(session.snapshot.availability, .unavailable("Save failed"),
                       "With nothing loaded, the error and Try again replace the spinner")
        XCTAssertNil(session.notice, "The screen shows the error; no alert repeats it")
        service.failLoad = false
        await session.reload() // Try again
        XCTAssertEqual(session.snapshot, service.value)
        XCTAssertNil(session.notice)
    }

    func testFailedBuyAnywayRereadsForAFreshRow() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let reads = service.loadCount
        service.shouldFail = true
        let bought = await session.perform(.buyAnyway(token: "milk"))
        XCTAssertFalse(bought)
        XCTAssertEqual(service.loadCount, reads + 1, "The failed operation would replay; a reread replaces its token")
        XCTAssertEqual(session.notice, .failure("Save failed"), "The reread keeps the failure on screen")
    }

    func testTryAgainChecksTheAccountBeforeRereading() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        XCTAssertTrue(service.accountRechecks.isEmpty, "Ordinary reads never ask iCloud")
        let reads = service.loadCount
        await session.retry()
        XCTAssertEqual(service.accountRechecks, [reads], "The check runs before the reread")
        XCTAssertEqual(service.loadCount, reads + 1)
    }

    func testReadErrorReplacesOnlyTransientNotices() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        await showBusyNotice(session, service)
        service.failLoad = true
        await session.reload()
        XCTAssertEqual(session.notice, .failure("Save failed"), "A read error outranks busy feedback")

        // An unconfirmed edit keeps its notice: a failed read cannot resolve it.
        service.shouldFail = true
        _ = await session.perform(.add(token: "bananas", quantity: 1))
        guard case .uncertain(let message) = session.notice else { return XCTFail("Expected uncertain notice") }
        XCTAssertTrue(message.contains("may already be saved"))
        await session.reload()
        XCTAssertEqual(session.notice, .uncertain(message))
    }

    func testFailedSaveThatCommittedAnywayClearsItsNotice() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let saved = savedBananas(service.value, quantity: 1)
        service.shouldFail = true
        service.onCommand = { service.value = saved }
        let success = await session.perform(.add(token: "bananas", quantity: 1))
        XCTAssertTrue(success, "The read showed the add was saved")
        XCTAssertNil(session.notice, "A resolved edit is neither a failure nor uncertain")
    }

    func testRefusedCommandSaysWhetherEditsAreSavingOrUnconfirmed() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let originalStore = session.snapshot.selectedStoreID
        let started = expectation(description: "Save held")
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let save = Task { await session.perform(.remove(token: "milk")) }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertFalse(session.canRunCommand, "Store rows and Buy anyway are disabled while an edit saves")
        await session.reload(storeID: WatchPreviewService.secondStoreID)
        XCTAssertEqual(session.notice, .busy("Your cart updates are still finishing. Try again when they complete."))
        XCTAssertEqual(session.snapshot.selectedStoreID, originalStore)
        service.commandContinuation?.resume(returning: service.value)
        _ = await save.value
        service.suspendCommand = false

        service.shouldFail = true
        service.failLoad = true
        _ = await session.perform(.add(token: "bananas", quantity: 1))
        XCTAssertEqual(session.commandAvailability, .unconfirmedEdits)
        XCTAssertFalse(session.canRunCommand, "Store rows and Buy anyway are disabled while an edit is unconfirmed")
        await session.reload(storeID: WatchPreviewService.secondStoreID)
        XCTAssertEqual(session.notice, .uncertain("A cart update could not be confirmed. Check the cart before trying this action."),
                       "Nothing is in flight, so the refusal asks for a cart check rather than a wait")
        XCTAssertEqual(session.snapshot.selectedStoreID, originalStore)
    }

    func testFailedSaveRetainsSnapshotAndOpaqueCommand() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let before = session.snapshot
        service.shouldFail = true
        let command = WatchShoppingCommand.remove(token: "account-bound:membership-generation:revision")
        let succeeded = await session.perform(command)
        XCTAssertFalse(succeeded)
        XCTAssertEqual(service.commands, [command])
        XCTAssertEqual(session.snapshot, before)
        XCTAssertNotNil(session.notice?.message)
        XCTAssertFalse(session.isBusy)
    }

    func testCommandReportsSuccessOnlyForReadySameAuthoritySnapshot() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let command = WatchShoppingCommand.add(token: "pending-occurrence", quantity: 2)
        let succeeded = await session.perform(command)
        XCTAssertTrue(succeeded)
        XCTAssertEqual(service.commands, [command])
        service.value.authorityID = "different-account"
        let changedAuthority = await session.perform(command)
        XCTAssertFalse(changedAuthority)
        service.value.availability = .setupRequired("Household unavailable")
        let unavailable = await session.perform(command)
        XCTAssertFalse(unavailable)
    }

    func testQueuedIndependentCommandAndInvalidatedResultDoNotChangeNewAuthority() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        let previous = session.snapshot
        let started = expectation(description: "Add suspended")
        service.suspendCommand = true
        service.commandStarted = { started.fulfill() }
        let first = WatchShoppingCommand.add(token: "old-authority", quantity: 2)
        let pending = Task { await session.perform(first) }
        await fulfillment(of: [started], timeout: 2)
        let accepted = session.submit(.add(token: "second", quantity: 3))
        XCTAssertTrue(accepted)
        XCTAssertFalse(session.isBusy)
        XCTAssertEqual(service.commands, [first], "Local writes remain serialized without rejecting independent taps")
        let replacementLoaded = expectation(description: "New authority after old commit discarded")
        service.onLoad = { if service.loadCount == 2 { replacementLoaded.fulfill() } }
        service.value.authorityID = "new-account"
        service.onChange?(.authorityInvalidated)
        await Task.yield()
        service.commandContinuation?.resume(returning: previous)
        let staleResult = await pending.value
        XCTAssertFalse(staleResult)
        await fulfillment(of: [replacementLoaded], timeout: 2)
        XCTAssertEqual(session.snapshot.authorityID, "new-account")
        XCTAssertNil(session.notice?.message)
        XCTAssertFalse(session.isBusy)
    }

    func testCheckoutRetryKeepsCapturedRowsAndSameToken() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        await session.prepareCheckout()
        let preview = try XCTUnwrap(session.checkoutPreview)
        service.value.cartSections = [] // A later snapshot must not redefine the captured operation.
        await session.reload()
        XCTAssertEqual(session.checkoutPreview, preview)
        service.shouldFail = true
        await session.confirmCheckout(preview)
        XCTAssertEqual(session.checkoutPreview, preview)
        XCTAssertEqual(service.checkoutTokens, [preview.token])
        service.shouldFail = false
        await session.confirmCheckout(preview)
        XCTAssertEqual(service.checkoutTokens, [preview.token, preview.token])
        XCTAssertNil(session.checkoutPreview)
        XCTAssertNotNil(session.result)
        XCTAssertNil(session.notice?.message)
    }

    func testCheckoutClearIsUnavailableWhileCartEditsSaveAndAvailableAfterwards() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        await session.prepareCheckout()
        let preview = try XCTUnwrap(session.checkoutPreview)
        XCTAssertTrue(session.canRunCommand)
        let started = expectation(description: "Cart edit held")
        var held: CheckedContinuation<WatchShoppingCommit, Error>?
        service.commitHandler = { _ in try await withCheckedThrowingContinuation { held = $0; started.fulfill() } }
        XCTAssertTrue(session.submit(.add(token: "bananas", quantity: 3)))
        await fulfillment(of: [started], timeout: 2)
        XCTAssertFalse(session.isBusy, "A queued edit is not a running command")
        XCTAssertFalse(session.canRunCommand, "Clear must be unavailable while a cart edit is saving")
        XCTAssertEqual(session.commandAvailability, .savingEdits)
        held?.resume(returning: .item(occurrenceID: "bananas", item: localItem("bananas", token: "bananas-saved", quantity: 3)))
        for _ in 0..<1_000 where !session.canRunCommand { await Task.yield() }
        XCTAssertTrue(session.canRunCommand, "Clear becomes available once edits finish")
        XCTAssertNotEqual(session.commandAvailability, .savingEdits)
        await session.confirmCheckout(preview)
        XCTAssertNil(session.notice?.message)
        XCTAssertEqual(service.checkoutTokens, [preview.token])
    }

    func testOfflineSnapshotAllowsOwnerRemovalAndRestoreUsesExactToken() async {
        let service = SpyService()
        service.value.canCheckout = false
        let session = WatchShoppingSession(service: service)
        await session.reload()
        await session.perform(.remove(token: "orphaned-own-membership"))
        XCTAssertEqual(service.commands, [.remove(token: "orphaned-own-membership")])
        let operation = WatchRecoveryOperation(id: UUID(), token: "owner-scoped-receipt", storeName: "Costco", summary: "2 items", canRestore: true)
        await session.restore(operation)
        XCTAssertEqual(service.restoreTokens, [operation.token])
    }

    func testUnavailableAndChangedAuthorityClearOldCheckout() async {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        await session.prepareCheckout()
        service.value.availability = .setupRequired("Sign in again")
        await session.reload()
        XCTAssertNil(session.checkoutPreview)
        XCTAssertNil(session.result)

        service.value = WatchPreviewService.sample
        service.value.canCheckout = true
        await session.reload()
        await session.prepareCheckout()
        XCTAssertNotNil(session.checkoutPreview)
        service.value.authorityID = "different-account"
        await session.reload()
        XCTAssertNil(session.checkoutPreview)
    }

    func testAuthorityInvalidationDiscardsSuspendedCheckoutResult() async throws {
        let service = SpyService()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        await session.prepareCheckout()
        let preview = try XCTUnwrap(session.checkoutPreview)
        let previousSnapshot = session.snapshot
        let started = expectation(description: "Checkout suspended")
        service.suspendCheckout = true
        service.checkoutStarted = { started.fulfill() }
        let pending = Task { await session.confirmCheckout(preview) }
        await fulfillment(of: [started], timeout: 2)

        service.value.authorityID = "new-account"
        service.value.cartSections = []
        service.onChange?(.authorityInvalidated)
        XCTAssertNil(session.sheet)
        XCTAssertEqual(session.snapshot.availability, .loading)
        XCTAssertTrue(session.snapshot.cartSections.isEmpty)
        await Task.yield()
        service.checkoutContinuation?.resume(returning: WatchActionResult(id: UUID(), title: "Old account result", message: "Must not reappear", skippedNames: [], snapshot: previousSnapshot))
        await pending.value
        XCTAssertEqual(session.snapshot.authorityID, "new-account")
        XCTAssertTrue(session.snapshot.cartSections.isEmpty)
        XCTAssertNil(session.result)
        XCTAssertNil(session.notice?.message)
    }

    func testInvalidSelectionCannotCaptureAndPadlocksHaveDistinctMeaning() async {
        let service = SpyService()
        service.value.selectedStoreID = UUID()
        let session = WatchShoppingSession(service: service)
        await session.reload()
        await session.prepareCheckout()
        XCTAssertEqual(service.captureCount, 0)
        XCTAssertNil(session.checkoutPreview)
        XCTAssertEqual(WatchPurchaseRule.onlyHere.symbol, "lock.fill")
        XCTAssertEqual(WatchPurchaseRule.canBuyHere.symbol, "lock.open.fill")
    }
}

extension WatchShoppingSession {
    /// The result sheet's value, for assertions.
    var result: WatchActionResult? {
        guard case .result(let result) = sheet else { return nil }
        return result
    }
}

/// A pending remove shows the row on groceries at once, saving and not yet addable.
@MainActor
private func assertReturnedToList(_ session: WatchShoppingSession, _ id: String, _ message: String = "",
                                  file: StaticString = #filePath, line: UInt = #line) {
    let row = session.snapshot.grocerySections.flatMap(\.items).first { $0.occurrenceID == id }
    XCTAssertNotNil(row, message, file: file, line: line)
    XCTAssertFalse(session.snapshot.cartSections.flatMap(\.items).contains { $0.occurrenceID == id }, message, file: file, line: line)
    XCTAssertTrue(row.map { $0.isSavePending && !$0.canAdd && !$0.isInOwnCart } ?? false, message, file: file, line: line)
}

@MainActor
private final class SpyService: WatchShoppingService {
    var onChange: (@MainActor (WatchServiceChange) -> Void)?
    var value = WatchPreviewService.sample
    var loadCount = 0
    var requestedStores: [UUID?] = []
    var accessRefreshCount = 0
    var onLoad: (() -> Void)?
    var suspendNextLoad = false
    var loadStarted: (() -> Void)?
    var loadContinuation: CheckedContinuation<WatchShoppingSnapshot, Never>?
    var shouldFail = false
    var failLoad = false
    var onCommand: (() -> Void)?
    var commitHandler: ((WatchShoppingCommand) async throws -> WatchShoppingCommit)?
    var commands: [WatchShoppingCommand] = []
    var checkoutTokens: [String] = []
    var restoreTokens: [String] = []
    var suspendCommand = false
    var commandStarted: (() -> Void)?
    var commandContinuation: CheckedContinuation<WatchShoppingSnapshot, Error>?
    var suspendCheckout = false
    var checkoutStarted: (() -> Void)?
    var checkoutContinuation: CheckedContinuation<WatchActionResult, Never>?
    var captureCount = 0
    var captureRows = WatchPreviewService.previewCheckout.rows

    init() { value.canCheckout = true }
    func refreshHomeAccess() { accessRefreshCount += 1 }
    var accountRechecks: [Int] = [] // loadCount at each check
    func recheckAccount() async { accountRechecks.append(loadCount) }
    func load(storeID: UUID?) async throws -> WatchShoppingSnapshot {
        loadCount += 1
        if failLoad { throw failure }
        requestedStores.append(storeID)
        if let storeID { value.selectedStoreID = storeID }
        onLoad?()
        if suspendNextLoad {
            suspendNextLoad = false
            return await withCheckedContinuation { continuation in
                loadContinuation = continuation
                loadStarted?()
            }
        }
        return value
    }
    func commit(_ command: WatchShoppingCommand) async throws -> WatchShoppingCommit {
        if let commitHandler {
            commands.append(command)
            return try await commitHandler(command)
        }
        return .snapshot(try await execute(command))
    }
    func execute(_ command: WatchShoppingCommand) async throws -> WatchShoppingSnapshot {
        commands.append(command)
        onCommand?()
        if suspendCommand {
            return try await withCheckedThrowingContinuation { continuation in
                commandContinuation = continuation
                commandStarted?()
            }
        }
        if shouldFail { throw failure }
        return value
    }
    func captureCheckout(storeID: UUID) async throws -> WatchCheckoutPreview {
        captureCount += 1
        return WatchCheckoutPreview(id: UUID(), token: "captured-scope", storeName: "Costco", rows: captureRows)
    }
    func checkout(token: String) async throws -> WatchActionResult {
        checkoutTokens.append(token)
        if suspendCheckout {
            return await withCheckedContinuation { continuation in
                checkoutContinuation = continuation
                checkoutStarted?()
            }
        }
        if shouldFail { throw failure }
        return WatchActionResult(id: UUID(), title: "1 cleared", message: "1 changed item skipped", skippedNames: ["Oat milk"], snapshot: value)
    }
    func restore(token: String) async throws -> WatchActionResult {
        restoreTokens.append(token)
        return WatchActionResult(id: UUID(), title: "Restored", message: "Saved on watch", skippedNames: [], snapshot: value)
    }
    private var failure: NSError { NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Save failed"]) }
}
