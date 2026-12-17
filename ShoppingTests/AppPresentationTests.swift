import SwiftUI
import UIKit
import XCTest
@testable import Shopping

final class AppPresentationTests: XCTestCase {
    func testCustomColoursStrengthenWithIncreaseContrast() throws {
        func luminance(_ color: UIColor) -> CGFloat {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            XCTAssertTrue(color.getRed(&r, green: &g, blue: &b, alpha: &a))
            func linear(_ c: CGFloat) -> CGFloat { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }
        func contrast(_ a: UIColor, _ b: UIColor) -> CGFloat {
            let (x, y) = (luminance(a), luminance(b))
            return (max(x, y) + 0.05) / (min(x, y) + 0.05)
        }
        let accent = try XCTUnwrap(UIColor(named: "AccentColor", in: Bundle(for: NeedService.self), compatibleWith: nil))
        for style in [UIUserInterfaceStyle.light, .dark] {
            let normal = UITraitCollection { $0.userInterfaceStyle = style; $0.accessibilityContrast = .normal }
            let high = UITraitCollection { $0.userInterfaceStyle = style; $0.accessibilityContrast = .high }
            let background = UIColor.systemBackground.resolvedColor(with: normal)
            for (name, color) in [("secondary", UIColor.grocerySecondary), ("urgent", .groceryUrgent), ("accent", accent)] {
                XCTAssertGreaterThan(
                    contrast(color.resolvedColor(with: high), background),
                    contrast(color.resolvedColor(with: normal), background),
                    "\(name) in \(style == .dark ? "dark" : "light") appearance")
            }
            // Where the accent fills behind white symbols or text, Increase Contrast must not lower
            // white-on-fill contrast (SHOPPING-516), and the fill matches the accent elsewhere.
            let fill = try XCTUnwrap(UIColor(named: "AccentFillColor", in: Bundle(for: NeedService.self), compatibleWith: nil))
            let white = UIColor.white
            XCTAssertGreaterThan(contrast(white, fill.resolvedColor(with: high)), contrast(white, fill.resolvedColor(with: normal)),
                "white on the accent fill in \(style == .dark ? "dark" : "light") appearance")
            XCTAssertGreaterThanOrEqual(contrast(white, fill.resolvedColor(with: high)), 4.5)
            XCTAssertEqual(fill.resolvedColor(with: normal), accent.resolvedColor(with: normal))
            if style == .light {
                XCTAssertEqual(fill.resolvedColor(with: high), accent.resolvedColor(with: high))
            }
        }
    }

    func testCheckoutAndUndoCopyUsesTheSingularForOne() {
        XCTAssertEqual(CountCopy.items(1), "1 item")
        XCTAssertEqual(CountCopy.items(0), "0 items")
        XCTAssertEqual(CountCopy.items(3), "3 items")
        XCTAssertEqual(CountCopy.personalCheckout(purchased: 1, skipped: 1, pendingPublication: false),
            "Checked out 1 item. Kept 1 changed item.")
        XCTAssertEqual(CountCopy.personalCheckout(purchased: 2, skipped: 3, pendingPublication: true),
            "Checked out 2 items. Kept 3 changed items. Household sync pending.")
        XCTAssertEqual(CountCopy.personalRestore(restored: 1, unchanged: 1, pendingPublication: false),
            "Restored 1 item; left 1 unchanged. Other shoppers’ purchases and newer requests are retained.")
        XCTAssertEqual(CountCopy.personalRestore(restored: 0, unchanged: 1, pendingPublication: true),
            "Restored 0 items; left 1 unchanged. Other shoppers’ purchases and newer requests are retained."
                + " Saved undo awaiting home processing.")
        XCTAssertEqual(CountCopy.legacyCheckout(cleared: 1, skipped: 0), "Checked out 1 item")
        XCTAssertEqual(CountCopy.legacyCheckout(cleared: 2, skipped: 1), "Checked out 2; skipped 1 changed item")
        XCTAssertEqual(CountCopy.legacyCheckout(cleared: 0, skipped: 3), "Checked out 0; skipped 3 changed items")
    }

    func testCatalogActionErrorsDoNotMentionADraft() {
        // Catalog list actions and Add to Groceries have no draft (SHOPPING-406).
        let errors: [NeedServiceError] = [.scopeChanged, .householdNotFound, .listNotFound, .itemNotFound,
            .invalidCatalogIdentity, .invalidStoreIdentity]
        for error in errors {
            XCTAssertFalse(CatalogErrorCopy.actionMessage(error).localizedCaseInsensitiveContains("draft"), "\(error)")
            XCTAssertTrue(CatalogErrorCopy.message(error).localizedCaseInsensitiveContains("draft"), "\(error)")
        }
        XCTAssertEqual(CatalogErrorCopy.actionMessage(NeedServiceError.itemNotFound),
            "This catalog item is no longer available.")
        XCTAssertEqual(CatalogErrorCopy.actionMessage(NeedServiceError.scopeChanged),
            "The household or selected details changed. Try again.")
        XCTAssertEqual(CatalogErrorCopy.actionMessage(NeedServiceError.invalidName),
            CatalogErrorCopy.message(NeedServiceError.invalidName))
    }

    func testBatchReviewRetainedPhraseAgreesWithItsCount() {
        func preview(retained: Int) -> ManagementBatchPreview {
            ManagementBatchPreview(token: ManagementBatchToken(id: UUID(), householdID: UUID(), listID: UUID(),
                entity: .store, action: .delete, entries: []),
                archiveCount: 0, restoreCount: 0, deleteCount: 0, retainedCount: retained)
        }
        XCTAssertEqual(ManagementBatchCopy.message(preview(retained: 1)),
            "1 will be retained because it is already in that state or must remain recoverable."
                + " Changes made after this review will be skipped.")
        XCTAssertEqual(ManagementBatchCopy.message(preview(retained: 2)),
            "2 will be retained because they are already in that state or must remain recoverable."
                + " Changes made after this review will be skipped.")
    }

    @MainActor
    func testQuantityEntryDistinguishesBlankFromInvalidText() {
        for text in ["", "1", "9", "10", "99", "01"] {
            XCTAssertTrue(ShoppingQuantityField.isValid(text), text)
        }
        for text in ["0", "100", "-1", "+2", "1.5", "abc", " ", " 2", "2 ", "１２", String(repeating: "9", count: 30)] {
            XCTAssertFalse(ShoppingQuantityField.isValid(text), text)
        }
    }

    @MainActor
    func testGroceryAccentSharesTheGlobalAdaptivePalette() throws {
        let palettes: [(UIUserInterfaceStyle, CGFloat, CGFloat, CGFloat)] = [
            (.light, 0.10, 0.32, 0.23),
            (.dark, 0.35, 0.72, 0.55)
        ]
        for (style, expectedRed, expectedGreen, expectedBlue) in palettes {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let globalAccent = try XCTUnwrap(UIColor(named: "AccentColor", in: .main, compatibleWith: traits))
            let explicitAccent = UIColor(Color.groceryAccent)
            for color in [globalAccent, explicitAccent] {
                var red: CGFloat = 0
                var green: CGFloat = 0
                var blue: CGFloat = 0
                var alpha: CGFloat = 0
                XCTAssertTrue(color.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha))
                XCTAssertEqual(red, expectedRed, accuracy: 0.001)
                XCTAssertEqual(green, expectedGreen, accuracy: 0.001)
                XCTAssertEqual(blue, expectedBlue, accuracy: 0.001)
                XCTAssertEqual(alpha, 1, accuracy: 0.001)
            }
        }
    }

    func testAppVersionUsesSourceCommitInsteadOfBuildNumber() {
        let commit = "0123456789abcdef0123456789abcdef01234567"
        let version = AppVersion(infoDictionary: [
            "CFBundleShortVersionString": "2.4.1",
            "CFBundleVersion": "37"
        ], sourceCommit: commit + "\n")

        XCTAssertEqual(version.sourceCommit, commit)
        XCTAssertEqual(version.displayValue, "2.4.1 (01234567)")
        XCTAssertEqual(
            AppVersion(infoDictionary: nil, sourceCommit: commit + "-dirty").displayValue,
            "01234567-dirty"
        )
    }

    func testAppVersionGracefullyHandlesMissingBundleValues() {
        XCTAssertEqual(AppVersion(infoDictionary: nil).displayValue, "Unknown")
        XCTAssertEqual(AppVersion(infoDictionary: ["CFBundleVersion": "37"]).displayValue, "Unknown")
        for commit in [nil, "", "37", "not-a-commit", String(repeating: "g", count: 40)] {
            XCTAssertEqual(
                AppVersion(infoDictionary: ["CFBundleShortVersionString": "2.4.1"], sourceCommit: commit).displayValue,
                "2.4.1 (Unknown commit)"
            )
        }
    }

    func testBuiltAppContainsSourceCommit() {
        XCTAssertNotNil(AppVersion.current.sourceCommit)
    }

    @MainActor
    func testToastCenterUsesNormalizedDelayAndDismisses() async {
        XCTAssertEqual(ShoppingToastDuration.short.rawValue, 3)
        XCTAssertEqual(ShoppingToastDuration.long.rawValue, 5)
        XCTAssertEqual(ShoppingToastDuration.undo.rawValue, 10)

        let scheduled = expectation(description: "Toast dismissal scheduled")
        var scheduledDelay: TimeInterval?
        let center = ShoppingToastCenter { delay in
            scheduledDelay = delay
            scheduled.fulfill()
        }
        let toastID = center.show("Review this", severity: .notice)
        XCTAssertEqual(center.toasts.map(\.id), [toastID])

        await fulfillment(of: [scheduled], timeout: 1)
        await Task.yield()

        XCTAssertEqual(scheduledDelay, 5)
        XCTAssertTrue(center.toasts.isEmpty)

        let relaunchedCenter = ShoppingToastCenter()
        XCTAssertTrue(relaunchedCenter.toasts.isEmpty)
    }

    @MainActor
    func testSuccessActionHasTimeToReadAndNavigateBeforeAutomaticDismissal() async throws {
        let scheduled = expectation(description: "Action dismissal scheduled")
        let release = AsyncGate()
        var scheduledDelay: TimeInterval?
        var navigated = false
        let center = ShoppingToastCenter { delay in
            scheduledDelay = delay
            scheduled.fulfill()
            await release.wait()
        }
        center.show("Added 1.", severity: .success, action: ShoppingToastAction(
            title: "View", accessibilityIdentifier: "view"
        ) {
            navigated = true
            return true
        })
        await fulfillment(of: [scheduled], timeout: 1)
        XCTAssertEqual(scheduledDelay, 10)
        let toast = try XCTUnwrap(center.toasts.first)
        XCTAssertEqual(toast.message, "Added 1.")
        await center.performAction(for: toast)
        XCTAssertTrue(navigated)
        XCTAssertTrue(center.toasts.isEmpty)
        await release.open()
    }

    /// SHOPPING-371: an action may await writer work; taps while it runs are ignored.
    @MainActor
    func testRunningToastActionIgnoresRepeatedTapsAndClosesWhenItSucceeds() async throws {
        let release = AsyncGate()
        var runs = 0
        let center = ShoppingToastCenter { _ in try await Task.sleep(for: .seconds(60)) }
        center.show("Item removed", severity: .success, duration: .undo, action: ShoppingToastAction(
            title: "Undo", accessibilityIdentifier: "undo"
        ) {
            runs += 1
            await release.wait()
            return true
        })
        let toast = try XCTUnwrap(center.toasts.first)
        let first = Task { await center.performAction(for: toast) }
        while runs == 0 { await Task.yield() }
        await center.performAction(for: toast)
        XCTAssertEqual(runs, 1)
        XCTAssertEqual(center.toasts.count, 1, "The toast stays until the action returns")
        await release.open()
        await first.value
        XCTAssertTrue(center.toasts.isEmpty)
    }

    @MainActor
    func testToastActionDismissesOnlyAfterSuccess() async throws {
        var succeeds = false
        let center = ShoppingToastCenter { _ in
            try await Task.sleep(for: .seconds(60))
        }
        center.show(
            "Item removed",
            severity: .success,
            duration: .undo,
            action: ShoppingToastAction(
                title: "Undo",
                accessibilityIdentifier: "undo"
            ) {
                succeeds
            }
        )
        let toast = try XCTUnwrap(center.toasts.first)

        await center.performAction(for: toast)
        XCTAssertEqual(center.toasts.count, 1)

        succeeds = true
        await center.performAction(for: toast)
        XCTAssertTrue(center.toasts.isEmpty)
    }

    /// SHOPPING-521: the timer stops while an action runs, so a late Undo is not cut off.
    @MainActor
    func testToastStaysWhileItsActionRunsPastItsWindow() async throws {
        let timers = ToastTimers()
        let release = AsyncGate()
        var started = false
        let center = ShoppingToastCenter(sleeper: timers.sleep, announce: { _ in })
        center.show("Item removed", severity: .success, duration: .undo, action: ShoppingToastAction(
            title: "Undo", accessibilityIdentifier: "undo"
        ) {
            started = true
            await release.wait()
            return true
        })
        let toast = try XCTUnwrap(center.toasts.first)
        try await timers.waitForCount(1)

        let running = Task { await center.performAction(for: toast) }
        while !started { await Task.yield() }
        await timers.fire(0)
        XCTAssertEqual(center.toasts.count, 1, "The window ended while the action ran; the toast stays")

        await release.open()
        await running.value
        XCTAssertTrue(center.toasts.isEmpty)
    }

    /// SHOPPING-521: an action that keeps its toast starts a fresh window, so it can be retried and still ends.
    @MainActor
    func testToastKeptByItsActionGetsAFreshWindow() async throws {
        let timers = ToastTimers()
        let center = ShoppingToastCenter(sleeper: timers.sleep, announce: { _ in })
        center.show("Item removed", severity: .success, duration: .undo, action: ShoppingToastAction(
            title: "Undo", accessibilityIdentifier: "undo"
        ) { false })
        let toast = try XCTUnwrap(center.toasts.first)
        try await timers.waitForCount(1)

        await center.performAction(for: toast)
        try await timers.waitForCount(2)
        XCTAssertEqual(timers.delays, [ShoppingToastDuration.undo.rawValue, ShoppingToastDuration.undo.rawValue])
        await timers.fire(0)
        XCTAssertEqual(center.toasts.count, 1, "The first window no longer closes the toast")

        await timers.fire(1)
        XCTAssertTrue(center.toasts.isEmpty, "The fresh window still ends it")
    }

    @MainActor
    func testConsecutiveSameKindToastsCoalesceIntoOneCountedSummary() {
        let center = ShoppingToastCenter { _ in try await Task.sleep(for: .seconds(60)) }
        let moved = ShoppingToastCoalescing(key: "moved") { "\($0) items moved to In cart." }
        let first = center.show("Milk moved to In cart.", severity: .success, coalescing: moved)
        XCTAssertEqual(center.toasts.map(\.message), ["Milk moved to In cart."])

        XCTAssertEqual(center.show("Eggs moved to In cart.", severity: .success, coalescing: moved), first)
        XCTAssertEqual(center.show("Bread moved to In cart.", severity: .success, coalescing: moved), first)
        XCTAssertEqual(center.toasts.map(\.id), [first])
        XCTAssertEqual(center.toasts.map(\.message), ["3 items moved to In cart."])

        center.dismiss(first)
        center.show("Jam moved to In cart.", severity: .success, coalescing: moved)
        XCTAssertEqual(center.toasts.map(\.message), ["Jam moved to In cart."])
    }

    @MainActor
    func testToastCenterAnnouncesEachNewOrCoalescedMessageOnce() {
        var announced: [String] = []
        let center = ShoppingToastCenter(sleeper: { _ in try await Task.sleep(for: .seconds(60)) },
            announce: { announced.append($0) })
        let moved = ShoppingToastCoalescing(key: "moved") { "\($0) items moved to In cart." }
        center.show("Milk moved to In cart.", severity: .success, coalescing: moved)
        center.show("Eggs moved to In cart.", severity: .success, coalescing: moved)
        center.show("Item removed", severity: .success, duration: .undo)
        XCTAssertEqual(announced, ["Milk moved to In cart.", "2 items moved to In cart.", "Item removed"])
    }

    @MainActor
    func testCoalescingNeverMergesAcrossOtherToastsOrActions() {
        let center = ShoppingToastCenter { _ in try await Task.sleep(for: .seconds(60)) }
        let moved = ShoppingToastCoalescing(key: "moved") { "\($0) items moved to In cart." }
        let other = ShoppingToastCoalescing(key: "other") { "\($0) other" }
        center.show("Milk moved to In cart.", severity: .success, coalescing: moved)
        center.show("Item removed", severity: .success, duration: .undo, action: ShoppingToastAction(
            title: "Undo", accessibilityIdentifier: "undo"
        ) { true })
        center.show("Eggs moved to In cart.", severity: .success, coalescing: moved)
        center.show("Other", severity: .success, coalescing: other)
        center.show("Bread moved to In cart.", severity: .success, coalescing: moved)
        XCTAssertEqual(center.toasts.map(\.message), [
            "Milk moved to In cart.", "Item removed", "Eggs moved to In cart.", "Other", "Bread moved to In cart.",
        ])
    }

    @MainActor
    func testCoalescedToastRestartsItsDismissalWindow() async throws {
        var delays: [TimeInterval] = []
        let center = ShoppingToastCenter { delay in
            delays.append(delay)
            try await Task.sleep(for: .seconds(60))
        }
        let moved = ShoppingToastCoalescing(key: "moved") { "\($0) items moved to In cart." }
        let id = center.show("Milk moved to In cart.", severity: .success, coalescing: moved)
        center.show("Eggs moved to In cart.", severity: .success, coalescing: moved)
        try await waitForState("both dismissal windows scheduled") { delays.count == 2 }
        XCTAssertEqual(delays, [3, 3])
        // The superseded window was cancelled, not allowed to dismiss the coalesced toast.
        XCTAssertEqual(center.toasts.map(\.id), [id])
        center.dismiss(id)
        XCTAssertTrue(center.toasts.isEmpty)
    }

    @MainActor
    func testUITestLaunchCanHoldToastsUntilDismissed() async throws {
        let center = ShoppingToastCenter.forLaunch(environment: [
            "SHOPPING_UI_TEST_STORE_PATH": "/tmp/store.sqlite", "SHOPPING_UI_TEST_HOLD_TOASTS": "1",
        ])
        let id = center.show("Milk moved to In cart.", severity: .success)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(center.toasts.map(\.id), [id])
        center.dismiss(id)
        XCTAssertTrue(center.toasts.isEmpty)
    }

    @MainActor
    func testScreenHostClaimsAreBalanced() {
        let center = ShoppingToastCenter()
        let first = UUID(), second = UUID()
        center.claimScreenHost(first)
        center.claimScreenHost(second)
        center.releaseScreenHost(first)
        XCTAssertTrue(center.hasScreenHost)
        center.releaseScreenHost(second)
        center.releaseScreenHost(second)
        XCTAssertFalse(center.hasScreenHost)
    }

    /// SHOPPING-318: a host that appears twice without disappearing must not keep the app-wide host hidden.
    @MainActor
    func testRepeatedScreenHostClaimIsReleasedOnce() {
        let center = ShoppingToastCenter()
        let host = UUID()
        center.claimScreenHost(host)
        center.claimScreenHost(host)
        center.releaseScreenHost(host)
        XCTAssertFalse(center.hasScreenHost)
    }

    /// SHOPPING-318: severity is its own field; duration follows it unless overridden.
    @MainActor
    func testToastSeverityIsIndependentOfDuration() throws {
        let center = ShoppingToastCenter { _ in try await Task.sleep(for: .seconds(60)) }
        center.show("Checked out 2 items.", severity: .success)
        center.show("Checked out 1 item. Kept 1 changed item.", severity: .notice)
        center.show("Couldn’t remove Milk.", severity: .failure)
        center.show("Item removed", severity: .success, duration: .undo)
        XCTAssertEqual(center.toasts.map(\.severity), [.success, .notice, .failure, .success])
        XCTAssertEqual(center.toasts.map(\.duration), [.short, .long, .long, .undo])
    }

    /// SHOPPING-391: every Undo of a clear, including Groceries' single-item Undo, reports what came back.
    func testClearRestoreNoticeReportsWhatWasRestored() {
        let cases: [(restored: Int, expected: Int, message: String, severity: ShoppingToastSeverity)] = [
            (1, 1, "Restored 1 item", .success),
            (3, 3, "Restored 3 items", .success),
            (1, 2, "Restored 1; skipped 1 with newer changes.", .notice),
            (0, 1, "Nothing restored. These groceries were already restored or have newer changes.", .notice),
        ]
        for item in cases {
            let notice = ClearRestoreNotice(restored: item.restored, expected: item.expected)
            XCTAssertEqual(notice.message, item.message)
            XCTAssertEqual(notice.severity, item.severity, item.message)
        }
    }

    @MainActor
    func testRestoreNoticeIsShownAsAToast() {
        let center = ShoppingToastCenter { _ in try await Task.sleep(for: .seconds(60)) }
        center.showRestoreNotice(restored: 0, expected: 1)
        XCTAssertEqual(center.toasts.map(\.message),
                       ["Nothing restored. These groceries were already restored or have newer changes."])
        XCTAssertEqual(center.toasts.map(\.severity), [.notice])
    }

    /// SHOPPING-414: save feedback is decided from the read requested after the save, not an earlier one.
    func testAwaitingReadReleasesOnlyAtOrAfterItsRead() {
        var gate = AwaitingRead<String>()
        XCTAssertNil(gate.take(published: 1))
        gate.hold("Milk", untilRead: 3)
        XCTAssertNil(gate.take(published: 2), "an earlier read must not decide")
        XCTAssertEqual(gate.take(published: 3), "Milk")
        XCTAssertNil(gate.take(published: 3), "released once")
        gate.hold("Eggs", untilRead: 4)
        XCTAssertEqual(gate.take(published: 6), "Eggs", "a later read includes the save too")
        gate.hold("Soap", untilRead: 7)
        gate.drop()
        XCTAssertNil(gate.take(published: 7))
    }

    func testCategoryFillNoticeTitlesMatchOutcome() {
        XCTAssertEqual(CategoryFillNotice.loadFailed.title, "Couldn’t Load Suggestions")
        XCTAssertEqual(CategoryFillNotice.addFailed("Nothing was added.").title, "Couldn’t Add Items")
        let partial = CategoryFillNotice.partiallyAdded(added: 2, skipped: 1)
        XCTAssertEqual(partial.title, "Some Items Weren’t Added")
        XCTAssertEqual(partial.message, "Added 2. Skipped 1 because they changed or were already on the list.")
    }
}

private struct TimerNotScheduled: Error {}

/// A toast sleeper whose timers end only when a test fires them.
@MainActor
private final class ToastTimers {
    private(set) var delays: [TimeInterval] = []
    private var gates: [AsyncGate] = []

    var sleep: ShoppingToastCenter.Sleeper {
        { [self] delay in
            let gate = await MainActor.run { () -> AsyncGate in
                let gate = AsyncGate()
                delays.append(delay)
                gates.append(gate)
                return gate
            }
            await gate.wait()
        }
    }

    func waitForCount(_ count: Int) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while gates.count < count {
            guard ContinuousClock.now < deadline else { throw TimerNotScheduled() }
            await Task.yield()
        }
    }

    /// Ends timer `index` and lets the toast center act on it.
    func fire(_ index: Int) async {
        await gates[index].open()
        for _ in 0..<20 { await Task.yield() }
    }
}

private actor AsyncGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var opened = false
    func wait() async {
        guard !opened else { return }
        await withCheckedContinuation { continuation = $0 }
    }
    func open() {
        opened = true
        continuation?.resume()
        continuation = nil
    }
}
