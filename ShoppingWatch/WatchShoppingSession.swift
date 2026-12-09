import Foundation
import Observation

@MainActor
@Observable
final class WatchShoppingSession {
    private var savedSnapshot = WatchShoppingSnapshot()
    private var pending: [WatchCartIntent] = []
    private var uncertain: [WatchCartIntent] = []
    // Tokens this session's own receipts superseded, keyed by the token each command carried.
    private var acknowledgedSuccessors: [String: String] = [:]
    private struct QuantityDraft { let quantity: Int? }
    private var failedAddDrafts: [String: QuantityDraft] = [:]
    private struct CanceledEditNotice {
        let authorityID: String?
        let storeID: UUID?
        let generation: Int
    }
    // A canceled accepted edit is distinct from uncertainty about its predecessor.
    // Successful reads can resolve uncertainty without having saved that edit.
    private var canceledEditNotice: CanceledEditNotice?
    private var cancellationNotice: WatchNotice? {
        guard let notice = canceledEditNotice,
              notice.generation == authorityGeneration,
              notice.authorityID == savedSnapshot.authorityID,
              notice.storeID == savedSnapshot.selectedStoreID else { return nil }
        return .uncertain("Later changes to this item were not applied. Check your cart before trying again.")
    }
    var hasUnconfirmedAdd: Bool { !uncertain.isEmpty }
    var snapshot: WatchShoppingSnapshot {
        var value = savedSnapshot
        for intent in uncertain { value = intent.project(onto: value, uncertain: true) }
        for intent in pending { value = intent.project(onto: value, uncertain: false) }
        if !pending.isEmpty || !uncertain.isEmpty { value.canCheckout = false }
        return value
    }
    // Only scope changes, checkout and recovery reserve the whole session.
    private(set) var isBusy = false
    /// Checkout and restore wait for every cart edit to finish saving or be resolved.
    var commandAvailability: WatchCommandAvailability {
        if !pending.isEmpty || isDraining { return .savingEdits }
        if !uncertain.isEmpty { return .unconfirmedEdits }
        return isBusy ? .busy : .available
    }
    var canRunCommand: Bool { commandAvailability == .available }
    /// Cart edits are still saving. Unconfirmed edits instead wait for a read (`hasUnconfirmedAdd`).
    var isSavingCartEdits: Bool { commandAvailability == .savingEdits }
    private(set) var notice: WatchNotice?
    var sheet: WatchShoppingSheet?
    var checkoutPreview: WatchCheckoutPreview? {
        guard case .checkout(let preview) = sheet else { return nil }
        return preview
    }
    var result: WatchActionResult? {
        guard case .result(let result) = sheet else { return nil }
        return result
    }
    private let service: any WatchShoppingService
    private var reloadRequested = false
    private var isRefreshing = false
    private var refreshWaiter: CheckedContinuation<Void, Never>?
    private var authorityGeneration = 0
    private var isDraining = false
    private var completions: [UUID: CheckedContinuation<Bool, Never>] = [:]
    private var refreshTask: Task<Void, Never>?
    private let incomingRefreshInterval: Duration
    private var lastSnapshotRead = ContinuousClock().now
    // Counts applied local receipts. A read that overlaps one may predate it.
    private var receiptRevision = 0

    init(service: any WatchShoppingService, initialSnapshot: WatchShoppingSnapshot = WatchShoppingSnapshot(),
         incomingRefreshInterval: Duration = .seconds(2)) {
        self.incomingRefreshInterval = incomingRefreshInterval
        savedSnapshot = initialSnapshot
        self.service = service
        service.onChange = { [weak self] change in
            guard let self else { return }
            switch change {
            case .authorityInvalidated:
                self.authorityGeneration += 1
                self.discardIntents()
                self.savedSnapshot = WatchShoppingSnapshot()
                self.sheet = nil
                self.notice = nil
                self.requestReload()
            case .dataChanged:
                self.requestReload()
            case .syncChanged(let status):
                guard self.savedSnapshot.syncStatus != status else { return }
                self.savedSnapshot.syncStatus = status
            }
        }
    }

    private func requestReload() {
        reloadRequested = true
        guard !isBusy, !isRefreshing, !isDraining else { return }
        scheduleRefresh()
    }

    // This only coalesces local projection reads. Durability starts immediately;
    // CloudKit owns export timing and has no application-controlled interval.
    private func scheduleRefresh() {
        guard refreshTask == nil else { return }
        refreshTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled, let self else { return }
            self.refreshTask = nil
            await self.reload()
        }
    }

    func refreshHomeAccess() { service.refreshHomeAccess() }

    /// `Try again`: an account problem may have passed, so ask iCloud before rereading.
    func retry() async {
        await service.recheckAccount()
        await reload()
    }

    // Explicit OK acknowledges the canceled edits.
    func acknowledgeNotice() {
        canceledEditNotice = nil
        notice = nil
    }

    // The alert binding also resets for Check cart, which must preserve the
    // canceled-edit record until recovery completes.
    func dismissNotice() { notice = nil }

    func quantityDraft(for item: WatchShoppingItem) -> Int? {
        if let draft = failedAddDrafts[item.occurrenceID] { return draft.quantity }
        return item.quantity
    }

    func reload(storeID: UUID? = nil) async {
        if let storeID {
            await run { .snapshot(try await self.service.load(storeID: storeID)) }
            return
        }
        guard !isBusy, !isRefreshing, !isDraining else {
            reloadRequested = true
            return
        }
        await readSnapshot()
        if reloadRequested, !isBusy, !isDraining { scheduleRefresh() }
    }

    private func readSnapshot() async {
        isRefreshing = true
        reloadRequested = false
        let generation = authorityGeneration
        let revision = receiptRevision
        do {
            let value = try await service.load(storeID: savedSnapshot.selectedStoreID)
            if generation == authorityGeneration, revision != receiptRevision {
                // Local edits never wait for a read. One that finished meanwhile is
                // already shown from its receipt; read again rather than undo it.
                reloadRequested = true
            } else if generation == authorityGeneration {
                let hadUncertainty = !uncertain.isEmpty
                uncertain.removeAll()
                applySnapshot(value)
                // Resolved uncertainty replaces its own notice, never an unrelated failure.
                if hadUncertainty, notice?.isScoped ?? true { notice = cancellationNotice }
            }
        } catch {
            if generation == authorityGeneration, savedSnapshot.availability == .loading {
                // Nothing to keep on screen yet: offer the error with Try again, not a spinner.
                savedSnapshot.availability = .unavailable(error.localizedDescription)
            } else if generation == authorityGeneration, notice == nil || notice?.isTransient == true {
                // A read error never hides an uncertain edit or an earlier failure.
                notice = .failure(error.localizedDescription)
            }
        }
        lastSnapshotRead = ContinuousClock().now
        isRefreshing = false
        let waiter = refreshWaiter
        refreshWaiter = nil
        waiter?.resume()
    }

    // UI acceptance is separate from the durable result. Navigation can finish
    // while the writer works; subsequent independent taps remain available.
    @discardableResult
    func submit(_ command: WatchShoppingCommand) -> Bool {
        guard case .buyAnyway = command else { return enqueue(command) != nil }
        Task { await perform(command) }
        return false
    }

    // Reads mint new tokens for unchanged rows, so a tap rendered before one is stale.
    // Within the current scope an Add token names no membership; use the current row.
    @discardableResult
    func add(_ row: WatchShoppingItem, quantity: Int?) -> Bool {
        // A row already in this cart, pending or saved, makes a repeat tap a no-op.
        guard let current = snapshot.item(id: row.occurrenceID), !current.isInOwnCart, current.canAdd else { return false }
        return submit(.add(token: current.commandToken, quantity: quantity))
    }

    // A row rendered before its add's receipt carries the add token, which names no
    // membership. Keyed by occurrence, membership edits resolve it through this session's
    // own receipts only; the service still rejects a membership another device changed.
    @discardableResult
    func remove(_ row: WatchShoppingItem) -> Bool {
        // A row already removed, pending or saved, makes a repeat tap a no-op.
        guard let current = snapshot.item(id: row.occurrenceID), current.isInOwnCart, current.canRemove else { return false }
        return enqueue(.remove(token: row.commandToken), row: current) != nil
    }

    @discardableResult
    func setQuantity(_ row: WatchShoppingItem, quantity: Int?) -> Bool {
        guard let current = snapshot.item(id: row.occurrenceID), current.isInOwnCart, current.canChangeQuantity else { return false }
        return enqueue(.setQuantity(token: row.commandToken, quantity: quantity), row: current) != nil
    }

    @discardableResult
    func perform(_ command: WatchShoppingCommand) async -> Bool {
        if case .buyAnyway = command {
            let authorityID = snapshot.authorityID
            let applied = await run { .receipt(try await self.service.execute(command)) }
            // A failed Buy anyway replays its operation; a reread mints a fresh one.
            if !applied { await reload() }
            return applied && snapshot.availability == .ready && snapshot.authorityID == authorityID
        }
        guard let id = enqueue(command) else { return false }
        return await withCheckedContinuation { completions[id] = $0 }
    }

    private func enqueue(_ command: WatchShoppingCommand, row: WatchShoppingItem? = nil) -> UUID? {
        guard !isBusy else {
            notice = .busy("Another cart action is still finishing. Try again when it completes.")
            return nil
        }
        // An Add token names no membership, so only membership edits follow receipts.
        let command = command.isAdd ? command : command.replacingToken(acknowledgedToken(command.token))
        let intent = WatchCartIntent(command: command, snapshot: snapshot, generation: authorityGeneration, row: row)
        let duplicate: Bool
        if case .setQuantity = command {
            // A reversal (2 → 3 → 2) is a new intent even while the first 2 is
            // still saving. Only the latest desired state can suppress a repeat.
            duplicate = pending.last(where: { $0.occurrenceID == intent.occurrenceID })?.command == command
        } else {
            duplicate = pending.contains(where: { $0.command == command })
        }
        guard !duplicate else { return nil }
        guard !uncertain.contains(where: { $0.occurrenceID == intent.occurrenceID }) else {
            notice = .uncertain("This item’s update could not be confirmed. Check the cart before changing it again.")
            return nil
        }
        if uncertain.isEmpty {
            canceledEditNotice = nil
            notice = nil
        }
        pending.append(intent)
        if !isDraining {
            isDraining = true
            Task { await drain() }
        }
        return intent.id
    }

    // Commits never wait for a read: each receipt is shown from the Watch's own store.
    private func drain() async {
        var failed: [(WatchCartIntent, String)] = []
        while !pending.isEmpty {
            // A continuous stream of local edits must not starve incoming state.
            // This is a local read checkpoint, not a CloudKit fetch or write delay.
            if reloadRequested, !isRefreshing, lastSnapshotRead.duration(to: ContinuousClock().now) >= incomingRefreshInterval {
                await readSnapshot()
            }
            guard let intent = pending.first else { break }
            guard intent.generation == authorityGeneration,
                  intent.authorityID == savedSnapshot.authorityID,
                  intent.storeID == savedSnapshot.selectedStoreID else {
                pending.removeFirst()
                notice = .failure(PersonalCartError.scopeChanged.localizedDescription)
                complete(intent.id, success: false)
                continue
            }
            do {
                let receipt = try await service.commit(intent.command)
                guard intent.generation == authorityGeneration,
                      pending.first?.id == intent.id else { continue }
                pending.removeFirst()
                failedAddDrafts.removeValue(forKey: intent.occurrenceID)
                receiptRevision += 1
                switch receipt {
                case .snapshot(let value):
                    applySnapshot(value)
                    // Legacy/preview full snapshots are not causal receipts.
                    // Keep captured descendant tokens for service revalidation.
                case .item(let occurrenceID, let item, let mayRebase):
                    if occurrenceID == intent.occurrenceID {
                        savedSnapshot.replaceItem(occurrenceID: occurrenceID, with: item, section: intent.section)
                        // A grocery row after removal names no membership to chain onto.
                        if mayRebase, let item, item.isInOwnCart, item.commandToken != intent.command.token {
                            acknowledgedSuccessors[intent.command.token] = item.commandToken
                            rebaseFollowing(intent, item: item)
                        } else {
                            retireAcknowledgedChain(endingAt: intent.command.token)
                            cancelDescendants(of: intent)
                        }
                    }
                    reloadRequested = true
                }
                complete(intent.id, success: savedSnapshot.availability == .ready
                    && savedSnapshot.authorityID == intent.authorityID)
            } catch {
                guard intent.generation == authorityGeneration,
                      pending.first?.id == intent.id else { continue }
                pending.removeFirst()
                retireAcknowledgedChain(endingAt: intent.command.token)
                // Do not dispatch descendants through an uncertain causal token.
                let descendants = pending.filter { $0.occurrenceID == intent.occurrenceID }
                pending.removeAll { $0.occurrenceID == intent.occurrenceID }
                for descendant in descendants { complete(descendant.id, success: false) }
                if !descendants.isEmpty { recordCanceledEdits(following: intent) }
                if case .add(_, let quantity) = intent.command {
                    failedAddDrafts[intent.occurrenceID] = QuantityDraft(quantity: quantity)
                }
                if intent.item != nil { uncertain.append(intent) }
                failed.append((intent, error.localizedDescription))
                // The call may nevertheless have committed. The read below decides
                // whether this becomes a failure, stays uncertain, or clears.
                notice = .uncertain(error.localizedDescription)
            }
        }
        // Independent local commits precede reconciliation of uncertain writes.
        // The read can establish whether the failed call nevertheless committed.
        if !failed.isEmpty {
            if isRefreshing { await withCheckedContinuation { refreshWaiter = $0 } }
            await readSnapshot()
            for (intent, message) in failed where intent.generation == authorityGeneration {
                let unresolved = uncertain.contains { $0.id == intent.id }
                let applied = !unresolved && intent.matches(savedSnapshot)
                if unresolved {
                    let uncertaintyMessage = "Your cart update could not be confirmed. It may already be saved. Check the cart before trying again."
                    notice = .uncertain([uncertaintyMessage, cancellationNotice?.message].compactMap { $0 }.joined(separator: " "))
                } else if !applied {
                    notice = .failure([message, cancellationNotice?.message].compactMap { $0 }.joined(separator: " "))
                } else if let cancellationNotice {
                    notice = cancellationNotice
                }
                complete(intent.id, success: applied)
            }
        }
        isDraining = false
        if !pending.isEmpty {
            isDraining = true
            Task { await drain() }
        } else if reloadRequested { scheduleRefresh() }
    }

    private func rebaseFollowing(_ finished: WatchCartIntent, item: WatchShoppingItem?) {
        guard let item, item.occurrenceID == finished.occurrenceID else { return }
        for index in pending.indices where pending[index].occurrenceID == finished.occurrenceID
            && pending[index].command.token == finished.command.token {
            pending[index].command = pending[index].command.replacingToken(item.commandToken)
            pending[index].item = item
        }
    }

    private func acknowledgedToken(_ token: String) -> String {
        var token = token
        while let next = acknowledgedSuccessors[token] { token = next }
        return token
    }

    // A spent or uncertain token must not be reused: its operation ID would replay.
    private func retireAcknowledgedChain(endingAt token: String) {
        acknowledgedSuccessors = acknowledgedSuccessors.filter { acknowledgedToken($0.value) != token }
    }

    private func cancelDescendants(of intent: WatchCartIntent) {
        let descendants = pending.filter { $0.occurrenceID == intent.occurrenceID }
        pending.removeAll { $0.occurrenceID == intent.occurrenceID }
        for descendant in descendants { complete(descendant.id, success: false) }
        if !descendants.isEmpty { recordCanceledEdits(following: intent) }
    }

    private func recordCanceledEdits(following intent: WatchCartIntent) {
        canceledEditNotice = CanceledEditNotice(authorityID: intent.authorityID,
            storeID: intent.storeID, generation: intent.generation)
        notice = cancellationNotice
    }

    private func complete(_ id: UUID, success: Bool) { completions.removeValue(forKey: id)?.resume(returning: success) }

    private func discardIntents() {
        refreshTask?.cancel()
        refreshTask = nil
        pending.removeAll()
        uncertain.removeAll()
        failedAddDrafts.removeAll()
        acknowledgedSuccessors.removeAll()
        canceledEditNotice = nil
        let waiting = completions.values
        completions.removeAll()
        for completion in waiting { completion.resume(returning: false) }
    }

    func prepareCheckout() async {
        guard snapshot.canCheckout, let storeID = snapshot.selectedStore?.id else { return }
        await run {
            let preview = try await self.service.captureCheckout(storeID: storeID)
            guard !preview.rows.isEmpty else { return .emptyCapture(try await self.service.load(storeID: storeID)) }
            return .checkout(preview)
        }
    }

    func confirmCheckout(_ preview: WatchCheckoutPreview) async {
        guard checkoutPreview?.id == preview.id else { return }
        await run { .result(try await self.service.checkout(token: preview.token)) }
    }

    func restore(_ operation: WatchRecoveryOperation) async {
        guard operation.canRestore else { return }
        await run { .result(try await self.service.restore(token: operation.token)) }
    }

    private enum Update {
        case snapshot(WatchShoppingSnapshot)
        /// A local result patched from its own outcome. A later read confirms it.
        case receipt(WatchShoppingSnapshot)
        case emptyCapture(WatchShoppingSnapshot)
        case checkout(WatchCheckoutPreview)
        case result(WatchActionResult)
    }

    @discardableResult
    private func run(_ operation: () async throws -> Update) async -> Bool {
        switch commandAvailability {
        case .available: break
        case .savingEdits:
            notice = .busy("Your cart updates are still finishing. Try again when they complete.")
            return false
        case .unconfirmedEdits:
            notice = .uncertain("A cart update could not be confirmed. Check the cart before trying this action.")
            return false
        case .busy:
            notice = .busy("Another cart action is still finishing. Try again when it completes.")
            return false
        }
        isBusy = true
        canceledEditNotice = nil
        notice = nil
        let generation = authorityGeneration
        // Never waits for an in-flight read: the operation reads only local durable
        // state. That read is discarded below, because it may predate this result.
        var applied = false
        do {
            try Task.checkCancellation()
            let update = try await operation()
            if generation == authorityGeneration {
                receiptRevision += 1
                apply(update)
                applied = true
            }
        } catch {
            if generation == authorityGeneration { notice = .failure(error.localizedDescription) }
        }
        isBusy = false
        if reloadRequested { await reload() }
        return applied && generation == authorityGeneration
    }

    private func apply(_ update: Update) {
        switch update {
        case .snapshot(let value): applySnapshot(value)
        case .receipt(let value):
            applySnapshot(value)
            reloadRequested = true
        case .emptyCapture(let value):
            applySnapshot(value)
            notice = .info("Your cart changed. There are no eligible items to check out.")
        case .checkout(let preview): sheet = .checkout(preview)
        case .result(let result):
            let sameAuthority = snapshot.authorityID == result.snapshot.authorityID
            applySnapshot(result.snapshot)
            reloadRequested = true
            if sameAuthority && snapshot.availability == .ready { sheet = .result(result) }
        }
    }

    private func applySnapshot(_ value: WatchShoppingSnapshot) {
        let authorityChanged = value.authorityID != savedSnapshot.authorityID
        let scopeChanged = authorityChanged || value.selectedStoreID != savedSnapshot.selectedStoreID
        if scopeChanged {
            canceledEditNotice = nil
            acknowledgedSuccessors.removeAll()
        }
        // Feedback from another account never carries over. Within one account, a
        // store change or unavailable snapshot clears only scoped feedback; a failure
        // stays until the shopper dismisses it.
        if authorityChanged || ((scopeChanged || value.availability != .ready) && notice?.isScoped == true) {
            notice = nil
        }
        if value.availability != .ready || authorityChanged {
            sheet = nil
            failedAddDrafts.removeAll()
        }
        // A refresh never rebases queued tokens onto a remote membership. Only
        // the acknowledgement of their own preceding local command can do so.
        savedSnapshot = value
    }
}

private struct WatchCartIntent {
    let id = UUID()
    var command: WatchShoppingCommand
    let generation: Int
    let authorityID: String?
    let storeID: UUID?
    let occurrenceID: String
    let section: WatchItemSection?
    var item: WatchShoppingItem?

    init(command: WatchShoppingCommand, snapshot: WatchShoppingSnapshot, generation: Int, row: WatchShoppingItem? = nil) {
        self.command = command
        self.generation = generation
        authorityID = snapshot.authorityID
        storeID = snapshot.selectedStoreID
        let rowMatches: (WatchShoppingItem) -> Bool = { candidate in
            row.map { candidate.occurrenceID == $0.occurrenceID } ?? (candidate.commandToken == command.token)
        }
        section = (snapshot.cartSections + snapshot.grocerySections).first { $0.items.contains(where: rowMatches) }
        item = section?.items.first(where: rowMatches)
        occurrenceID = item?.occurrenceID ?? command.token
    }

    func project(onto saved: WatchShoppingSnapshot, uncertain: Bool) -> WatchShoppingSnapshot {
        guard saved.availability == .ready, saved.authorityID == authorityID,
              saved.selectedStoreID == storeID, let original = item else { return saved }
        var value = saved
        var row = saved.item(id: occurrenceID) ?? original
        switch command {
        case .add(_, let quantity):
            if !row.isInOwnCart {
                // A grocery row returns to groceries if this add is then removed.
                row.listReturn = WatchListReturn(quantity: row.quantity)
                row.quantity = quantity
            }
            row.isInOwnCart = true
        case .setQuantity(_, let quantity): row.quantity = quantity
        case .remove:
            // The row moves to groceries now, never after its save or a read.
            value.replaceItem(occurrenceID: occurrenceID, with: row.returnedToList(unconfirmed: uncertain), section: section)
            return value
        case .buyAnyway: return saved
        }
        row.commandToken = command.token
        row.isSavePending = true
        row.isAddUnconfirmed = uncertain
        row.canAdd = false
        row.canRemove = !uncertain
        row.canChangeQuantity = !uncertain
        row.canBuyAnyway = false
        value.replaceItem(occurrenceID: occurrenceID, with: row, section: section)
        return value
    }

    func matches(_ snapshot: WatchShoppingSnapshot) -> Bool {
        guard snapshot.availability == .ready, snapshot.authorityID == authorityID, item != nil else { return false }
        let row = snapshot.cartSections.flatMap(\.items).first { $0.occurrenceID == occurrenceID }
        switch command {
        case .add: return row != nil
        case .remove: return row == nil
        case .setQuantity(_, let quantity): return row != nil && row?.quantity == quantity
        case .buyAnyway: return false
        }
    }
}

private extension WatchShoppingCommand {
    var isAdd: Bool {
        guard case .add = self else { return false }
        return true
    }
    var token: String {
        switch self {
        case .add(let token, _), .remove(let token), .setQuantity(let token, _), .buyAnyway(let token): token
        }
    }
    func replacingToken(_ token: String) -> Self {
        switch self {
        case .add(_, let quantity): .add(token: token, quantity: quantity)
        case .remove: .remove(token: token)
        case .setQuantity(_, let quantity): .setQuantity(token: token, quantity: quantity)
        case .buyAnyway: .buyAnyway(token: token)
        }
    }
}
