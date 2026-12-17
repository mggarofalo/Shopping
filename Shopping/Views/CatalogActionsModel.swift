import Foundation

/// What one Catalog command needs from the screen that runs it. The screen builds it from
/// its environment for each command, so the model never stores an environment value.
struct CatalogCommandContext {
    let service: NeedService?
    let presentation: PersistenceBootstrap.Presentation?
    let selection: PersistenceSelection
    /// The shown list's household, nil when the screen has no canonical list.
    let householdID: UUID?
    /// The shown list, nil when the screen has none.
    let listID: UUID?

    /// A retired presentation belongs to a screen that has been replaced; it must not write
    /// or show anything more. Previews have no presentation and stay active.
    var isActive: Bool { presentation?.isActive != false }

    /// An add to the shown list, nil when the screen has no service or list.
    var addCommand: CatalogAddCommand? {
        guard let service, let householdID, let listID else { return nil }
        return CatalogAddCommand(service: service, householdID: householdID, listID: listID)
    }

    /// Whether the screen still shows the household and list a command was captured for.
    func shows(householdID: UUID, listID: UUID) -> Bool {
        selection.householdID == householdID && selection.listID == listID && self.listID != nil
    }
}

/// A grocery removed from Catalog that its toast can restore.
struct CatalogRemovalUndo: Equatable {
    let operationID: UUID
    let target: CatalogNeedRemovalTarget
}

/// What tapping a removal's Undo did.
struct CatalogUndoOutcome: Equatable {
    /// True once the restore returned; false when Undo was refused or the restore threw.
    let closesToast: Bool
    let feedback: CatalogActionFeedback
}

/// Items one add put on a list, which the screen donates by name to Siri.
struct CatalogAddDonation: Equatable {
    let itemIDs: Set<UUID>
    let householdID: UUID
    let listID: UUID
}

/// What an individual Catalog add did. The caller shows a refusal or failure where the shopper
/// started the add: the row as a notice or alert, the open editor inline.
enum CatalogAddOutcome: Equatable {
    /// The add ran, or opened the existing grocery.
    case handled(CatalogActionFeedback)
    /// The item is in the cart; the shopper must confirm needing it again.
    case needsConfirmation(CatalogAddConfirmation)
    /// The add was not attempted.
    case refused(String, CatalogActionFeedback)
    /// The screen's household or list changed around the add, or the screen retired after it
    /// wrote; the feedback says what to show, which is nothing on a retired screen.
    case interrupted(String, CatalogActionFeedback)
    /// The add failed with an error.
    case failed(String)
}

/// What applying a reviewed add did.
enum CatalogAddApplication: Equatable {
    case applied(CatalogAddResult, CatalogActionFeedback)
    /// The household or list changed and nothing was written, or the screen retired, before
    /// or after the write.
    case interrupted(CatalogActionFeedback)
    case failed(String)
}

/// What the screen does after a Catalog command. The model decides; the view, which owns the
/// toast center, haptics, the list read and the selection, carries it out.
struct CatalogActionFeedback: Equatable {
    struct Toast: Equatable {
        enum Action: Equatable {
            case viewNeed(UUID)
            case undoRemoval(CatalogRemovalUndo)
        }

        let message: String
        let severity: ShoppingToastSeverity
        var duration: ShoppingToastDuration?
        var action: Action?
    }

    var clearsSelection = false
    var refreshes = false
    var toast: Toast?
    var haptic: HapticEvent?
    /// Catalog items the shopper added, for the screen to donate by name.
    var donation: CatalogAddDonation?
    /// A grocery to open in Groceries.
    var viewsNeedID: UUID?

    static let none = CatalogActionFeedback()
}

/// Catalog's commands and the dialogs and messages they raise (SHOPPING-436). Commands
/// receive IDs and the screen's context, write through `BlockingWriterWork`, and return
/// `CatalogActionFeedback` for the screen to apply.
@MainActor @Observable
final class CatalogActionsModel {
    var errorMessage: String?
    var removalTarget: CatalogRemovalTarget?
    var removalNotice: String?
    var batchPreview: ManagementBatchPreview?
    var addConfirmation: CatalogAddConfirmation?

    static let returnToHousehold = "Return to the household where you started this change."

    // MARK: Archive

    func setArchived(itemID: UUID, archived: Bool, context: CatalogCommandContext) async -> CatalogActionFeedback {
        guard context.isActive, let service = context.service, let householdID = context.householdID,
              let listID = context.listID else { return .none }
        guard context.shows(householdID: householdID, listID: listID) else {
            errorMessage = Self.returnToHousehold
            return .none
        }
        do {
            try await BlockingWriterWork.run {
                _ = try service.setCatalogItemArchived(itemID: itemID,
                    householdID: householdID, listID: listID, archived: archived)
            }
            guard context.isActive else { return .none }
            return CatalogActionFeedback(refreshes: true)
        } catch {
            errorMessage = CatalogErrorCopy.actionMessage(error)
            return .none
        }
    }

    // MARK: Delete

    /// Reads what deleting the item would do and presents the matching dialog.
    func prepareRemoval(itemID: UUID, itemName: String, context: CatalogCommandContext) async {
        guard let service = context.service, let householdID = context.householdID,
              let listID = context.listID, context.isActive else { return }
        do {
            let preview = try await BlockingWriterWork.run {
                try service.catalogItemRemovalPreview(itemID: itemID, householdID: householdID, listID: listID)
            }
            guard context.isActive else { return }
            removalTarget = CatalogRemovalTarget(itemID: itemID, householdID: householdID,
                listID: listID, name: itemName, preview: preview)
        } catch { errorMessage = CatalogErrorCopy.actionMessage(error) }
    }

    /// Applies the dialog's choice. The caller passes the target it presented, because
    /// SwiftUI may clear the dialog's state before the button's action runs.
    func applyRemoval(_ target: CatalogRemovalTarget, context: CatalogCommandContext) async -> CatalogActionFeedback {
        removalTarget = nil
        guard context.isActive else { return .none }
        guard let service = context.service,
              context.shows(householdID: target.householdID, listID: target.listID) else {
            errorMessage = Self.returnToHousehold
            return .none
        }
        guard target.preview.action != .keepArchived else { return .none }
        do {
            let appliedAction = try await BlockingWriterWork.run {
                try service.removeCatalogItem(itemID: target.itemID,
                    householdID: target.householdID, listID: target.listID, preview: target.preview)
            }
            guard context.isActive else { return .none }
            if target.preview.action == .delete, appliedAction == .archive {
                removalNotice = "A grocery began using this item, so it was archived instead of permanently deleted."
            }
            return CatalogActionFeedback(refreshes: true, haptic: .warning)
        } catch {
            errorMessage = CatalogErrorCopy.actionMessage(error)
            return .none
        }
    }

    // MARK: Batch archive, restore and delete

    /// Captures the selected items. Delete asks first; archive and restore apply at once.
    func prepareBatch(_ action: ManagementBatchAction, ids: Set<UUID>,
                      context: CatalogCommandContext) async -> CatalogActionFeedback {
        guard let service = context.service, let householdID = context.householdID,
              let listID = context.listID, context.isActive else { return .none }
        do {
            let preview = try await BlockingWriterWork.run {
                try service.captureManagementBatch(entity: .catalogItem, action: action,
                    ids: ids, householdID: householdID, listID: listID)
            }
            guard context.isActive else { return .none }
            if action == .delete {
                batchPreview = preview
                return .none
            }
            return await applyBatch(preview.token, context: context)
        } catch {
            errorMessage = CatalogErrorCopy.actionMessage(error)
            return .none
        }
    }

    func applyBatch(_ token: ManagementBatchToken, context: CatalogCommandContext) async -> CatalogActionFeedback {
        guard context.isActive else { return .none }
        guard let service = context.service,
              context.selection.householdID == token.householdID,
              context.selection.listID == token.listID else {
            batchPreview = nil
            return CatalogActionFeedback(clearsSelection: true)
        }
        do {
            let result = try await BlockingWriterWork.run { try service.applyManagementBatch(token) }
            guard context.isActive else { return .none }
            batchPreview = nil
            let partial = result.retainedCount > 0 || result.changedCount > 0 || result.missingCount > 0
            return CatalogActionFeedback(
                clearsSelection: true, refreshes: true,
                toast: .init(message: ManagementBatchCopy.result(result), severity: partial ? .notice : .success),
                haptic: token.action == .delete ? .warning : .success)
        } catch {
            batchPreview = nil
            errorMessage = CatalogErrorCopy.actionMessage(error)
            return .none
        }
    }

    // MARK: Remove from list and undo

    func removeFromList(_ target: CatalogNeedRemovalTarget, context: CatalogCommandContext) async -> CatalogActionFeedback {
        guard context.isActive else { return .none }
        guard let service = context.service,
              context.shows(householdID: target.householdID, listID: target.listID) else {
            errorMessage = "The household changed. Select the item again."
            return .none
        }
        do {
            let operationID = try await BlockingWriterWork.run {
                try service.removeNeed(needID: target.needID, householdID: target.householdID,
                    listID: target.listID, expectedRevision: target.revision)
            }
            guard context.isActive else { return .none }
            return CatalogActionFeedback(
                refreshes: true,
                toast: .init(message: "Removed from grocery list", severity: .success, duration: .undo,
                             action: .undoRemoval(CatalogRemovalUndo(operationID: operationID, target: target))),
                haptic: .warning)
        } catch {
            errorMessage = CatalogErrorCopy.actionMessage(error)
            return CatalogActionFeedback(refreshes: true)
        }
    }

    /// Restores a removed grocery and waits for the restore, so its toast closes only once the
    /// restore returns and stays when it throws, ready for another try (SHOPPING-436).
    func undoRemoval(_ undo: CatalogRemovalUndo, context: CatalogCommandContext) async -> CatalogUndoOutcome {
        guard context.selection.householdID == undo.target.householdID,
              context.selection.listID == undo.target.listID else {
            errorMessage = "Return to the household where you removed the item to undo it."
            return CatalogUndoOutcome(closesToast: false, feedback: .none)
        }
        // A screen that can no longer run the restore keeps the toast, as Categories does.
        guard let service = context.service, context.isActive else {
            return CatalogUndoOutcome(closesToast: false, feedback: .none)
        }
        do {
            let restored = try await BlockingWriterWork.run {
                try service.undoClear(operationID: undo.operationID,
                    expectedHouseholdID: undo.target.householdID, expectedListID: undo.target.listID)
            }
            guard context.isActive else { return CatalogUndoOutcome(closesToast: true, feedback: .none) }
            if restored == 0 {
                errorMessage = "The grocery changed after removal and could not be restored. Review the current list."
            }
            return CatalogUndoOutcome(closesToast: true, feedback: CatalogActionFeedback(refreshes: true))
        } catch {
            errorMessage = CatalogErrorCopy.actionMessage(error)
            return CatalogUndoOutcome(closesToast: false, feedback: .none)
        }
    }

    // MARK: Add to list

    /// Adds one item from its row (`opensExisting` false) or from the editor's Save and Add,
    /// which opens a grocery already on the list.
    func addItem(itemID: UUID, itemName: String, opensExisting: Bool,
                 context: CatalogCommandContext) async -> CatalogAddOutcome {
        let preview: CatalogAddPreview
        switch await capture(ids: [itemID], context: context) {
        case .captured(let captured): preview = captured
        case .unavailable: return .interrupted("The catalog item or household is no longer available.", .none)
        case .failed(let message): return .failed(message)
        }
        switch CatalogIndividualAddStep(entry: preview.token.entries.first, opensExisting: opensExisting) {
        case .apply:
            switch await applyAdd(preview.token, renewCarted: false, context: context) {
            case .applied(_, let feedback): return .handled(feedback)
            case .interrupted(let feedback): return .interrupted("The catalog item could not be added.", feedback)
            case .failed(let message): return .failed(message)
            }
        case .openExisting:
            switch await applyAdd(preview.token, renewCarted: false, context: context) {
            case .applied(let result, var feedback):
                feedback.viewsNeedID = result.existingNeedIDs.first
                return .handled(feedback)
            case .interrupted(let feedback): return .interrupted("The existing grocery could not be opened.", feedback)
            case .failed(let message): return .failed(message)
            }
        case .confirmNeedAgain:
            return .needsConfirmation(CatalogAddConfirmation(preview: preview, itemName: itemName))
        case .refuse(let reason):
            return .refused(reason, CatalogActionFeedback(refreshes: true))
        }
    }

    /// Captures the selected items and presents the batch review.
    func prepareBatchAdd(ids: Set<UUID>, context: CatalogCommandContext) async {
        switch await capture(ids: ids, context: context) {
        case .captured(let preview): addConfirmation = CatalogAddConfirmation(preview: preview, itemName: nil)
        case .unavailable: break
        case .failed(let message): errorMessage = message
        }
    }

    /// Applies a reviewed add. Every outcome on an active screen ends the review; a retired
    /// screen is left as it is.
    func applyAdd(_ token: CatalogAddToken, renewCarted: Bool,
                  context: CatalogCommandContext) async -> CatalogAddApplication {
        guard context.isActive else { return .interrupted(.none) }
        guard let command = context.addCommand,
              context.selection.householdID == token.householdID,
              context.selection.listID == token.listID else {
            addConfirmation = nil
            return .interrupted(CatalogActionFeedback(
                clearsSelection: true,
                toast: .init(message: "The household changed. Select the items again.", severity: .notice)))
        }
        do {
            let result = try await command.apply(token, renewCarted: renewCarted)
            guard context.isActive else { return .interrupted(.none) }
            addConfirmation = nil
            let partial = result.archivedCount > 0 || result.ineligibleCount > 0
                || result.changedCount > 0 || result.missingCount > 0
            let visibleNeedID = result.addedNeedIDs.first ?? result.renewedNeedIDs.first
            let feedback = CatalogActionFeedback(
                clearsSelection: true,
                toast: .init(message: CatalogAddCopy.result(result), severity: partial ? .notice : .success,
                             action: visibleNeedID.map { .viewNeed($0) }),
                haptic: result.addedNeedIDs.isEmpty && result.renewedNeedIDs.isEmpty ? .lightImpact : .success,
                donation: CatalogAddDonation(itemIDs: Set(result.addedItemIDs(from: token)),
                    householdID: token.householdID, listID: token.listID))
            return .applied(result, feedback)
        } catch {
            addConfirmation = nil
            return .failed(CatalogErrorCopy.actionMessage(error))
        }
    }

    private enum Capture {
        case captured(CatalogAddPreview)
        /// The screen has no list, or changed while the capture ran.
        case unavailable
        case failed(String)
    }

    private func capture(ids: Set<UUID>, context: CatalogCommandContext) async -> Capture {
        guard context.isActive, let command = context.addCommand else { return .unavailable }
        do {
            let preview = try await command.capture(itemIDs: ids)
            guard context.isActive else { return .unavailable }
            return .captured(preview)
        } catch {
            return .failed(CatalogErrorCopy.actionMessage(error))
        }
    }
}
