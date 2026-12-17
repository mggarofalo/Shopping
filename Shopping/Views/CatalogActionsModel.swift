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

/// What the screen does after a Catalog command. The model decides; the view, which owns the
/// toast center, haptics, the list read and the selection, carries it out.
struct CatalogActionFeedback: Equatable {
    struct Toast: Equatable {
        enum Action: Equatable {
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

    static let returnToHousehold = "Return to the household where you started this change."

    // MARK: Archive

    func setArchived(itemID: UUID, archived: Bool, context: CatalogCommandContext) async -> CatalogActionFeedback {
        guard context.isActive, let householdID = context.householdID, let listID = context.listID,
              context.service != nil else { return .none }
        let target = CatalogArchiveTarget(itemID: itemID, householdID: householdID, listID: listID, archived: archived)
        guard let service = context.service,
              context.shows(householdID: target.householdID, listID: target.listID) else {
            errorMessage = Self.returnToHousehold
            return .none
        }
        do {
            try await BlockingWriterWork.run {
                _ = try service.setCatalogItemArchived(itemID: target.itemID,
                    householdID: target.householdID, listID: target.listID, archived: target.archived)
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

    /// Whether Undo may run where the screen is now. Explains a refusal and returns false.
    func canUndo(_ undo: CatalogRemovalUndo, context: CatalogCommandContext) -> Bool {
        guard context.selection.householdID == undo.target.householdID,
              context.selection.listID == undo.target.listID else {
            errorMessage = "Return to the household where you removed the item to undo it."
            return false
        }
        return true
    }

    func restore(_ undo: CatalogRemovalUndo, context: CatalogCommandContext) async -> CatalogActionFeedback {
        guard let service = context.service, context.isActive else { return .none }
        do {
            let restored = try await BlockingWriterWork.run {
                try service.undoClear(operationID: undo.operationID,
                    expectedHouseholdID: undo.target.householdID, expectedListID: undo.target.listID)
            }
            guard context.isActive else { return .none }
            if restored == 0 {
                errorMessage = "The grocery changed after removal and could not be restored. Review the current list."
            }
            return CatalogActionFeedback(refreshes: true)
        } catch {
            errorMessage = CatalogErrorCopy.actionMessage(error)
            return .none
        }
    }
}
