import CoreData
import Observation
import SwiftUI

/// What a management command needs from the screen's environment. The screen builds
/// it for each command; the model never keeps it.
@MainActor
struct ManagementCommandContext {
    let service: NeedService
    let presentation: PersistenceBootstrap.Presentation?
    let haptics: HapticFeedback
    let drafts: HomeEditorDraftStore?
    let draftScope: (any EditorDraftScope)?

    /// False once the screen's home presentation retired; a retired screen shows nothing more.
    var isActive: Bool { presentation?.isActive != false }
}

/// The open Add or Rename editor of a management screen.
struct ManagementEditorSession: Identifiable {
    let id = UUID()
    /// The record being renamed; nil for Add.
    let targetID: UUID?
    let targetObjectID: NSManagedObjectID?
    let scope: ManagementCommandScope

    var isCreating: Bool { targetID == nil }
}

/// A single Delete waiting for confirmation, with what it will do.
struct ManagementRemoval {
    let targetID: UUID
    let targetObjectID: NSManagedObjectID
    let name: String
    let scope: ManagementCommandScope
    let action: StoreRemovalAction
}

/// The state and commands a management list (People, Stores, Categories) shares:
/// the editor, selection, batches, single delete and errors. It receives identifiers
/// and scopes from the screen, never records, and checks after every await that the
/// screen's presentation is still active.
@MainActor @Observable
final class ManagementListModel {
    let entity: ManagementEntity

    var editor: ManagementEditorSession?
    var editorName = ""
    private(set) var isSaving = false
    var editorError: Error?

    var selectedIDs: Set<UUID> = []
    var editMode: EditMode = .inactive

    var batchPreview: ManagementBatchPreview?
    private(set) var batchPending = false
    var batchNotice: String?

    var removal: ManagementRemoval?
    var removalNotice: String?

    var error: Error?

    init(entity: ManagementEntity) {
        self.entity = entity
    }

    // MARK: Selection

    func beginSelection(with id: UUID) {
        selectedIDs = [id]
        editMode = .active
    }

    func toggleAll(visible: Set<UUID>) {
        selectedIDs = selectedIDs == visible ? [] : visible
    }

    func keepSelection(in ids: [UUID]) {
        selectedIDs.formIntersection(Set(ids))
    }

    func clearSelection() {
        selectedIDs = []
        editMode = .inactive
    }

    // MARK: Editor

    func beginCreate(scope: ManagementCommandScope) {
        editorName = ""
        editor = ManagementEditorSession(targetID: nil, targetObjectID: nil, scope: scope)
    }

    func beginRename(id: UUID, objectID: NSManagedObjectID, name: String, scope: ManagementCommandScope) {
        editorName = name
        error = nil
        editor = ManagementEditorSession(targetID: id, targetObjectID: objectID, scope: scope)
    }

    /// Saves the editor's name. `isCurrent` says the session's scope still matches the screen.
    @discardableResult
    func save(_ session: ManagementEditorSession, isCurrent: Bool,
              context: ManagementCommandContext) -> Task<Void, Never>? {
        guard !isSaving, isCurrent else { return nil }
        let entity = entity, service = context.service
        let draftLease = context.drafts?.currentLease(scope: context.draftScope,
            editor: entity.draftIdentity(session.targetID))
        isSaving = true
        editorError = nil
        let name = editorName, targetID = session.targetID
        let householdID = session.scope.householdID, listID = session.scope.listID
        return Task {
            defer { isSaving = false }
            do {
                try await BlockingWriterWork.run {
                    if let targetID {
                        try entity.rename(service, name, (targetID, householdID, listID))
                    } else {
                        try entity.create(service, name, householdID, listID)
                    }
                }
                if let draftLease { context.drafts?.finish(draftLease) }
                guard context.isActive else { return }
                context.haptics.play(.success)
                editor = nil
            } catch { editorError = error }
        }
    }

    /// Settles an Add draft on a record the home already has instead of creating a duplicate,
    /// restoring it first if it is archived. `isCurrent` says the session's scope and the record still match.
    @discardableResult
    func useExisting(id: UUID, archived: Bool, session: ManagementEditorSession, isCurrent: Bool,
                     context: ManagementCommandContext) -> Task<Void, Never>? {
        guard !isSaving, session.isCreating, isCurrent else { return nil }
        let entity = entity, service = context.service
        let draftLease = context.drafts?.currentLease(scope: context.draftScope,
            editor: entity.draftIdentity(nil))
        let target = (id: id, householdID: session.scope.householdID, listID: session.scope.listID)
        isSaving = true
        editorError = nil
        return Task {
            defer { isSaving = false }
            do {
                if archived {
                    try await BlockingWriterWork.run {
                        try entity.setArchived(service, false, target)
                    }
                }
                if let draftLease { context.drafts?.finish(draftLease) }
                guard context.isActive else { return }
                if archived { context.haptics.play(.success) }
                editor = nil
            } catch { editorError = error }
        }
    }

    // MARK: Row commands

    @discardableResult
    func reorder(_ ids: [UUID], scope: ManagementCommandScope,
                 context: ManagementCommandContext) -> Task<Void, Never> {
        let entity = entity, service = context.service
        let householdID = scope.householdID, listID = scope.listID
        return Task {
            do {
                try await BlockingWriterWork.run {
                    try entity.reorder(service, ids, householdID, listID)
                }
            } catch { self.error = error }
        }
    }

    @discardableResult
    func setArchived(_ archived: Bool, id: UUID, scope: ManagementCommandScope,
                     context: ManagementCommandContext) -> Task<Void, Never> {
        let entity = entity, service = context.service
        let target = (id: id, householdID: scope.householdID, listID: scope.listID)
        return Task {
            do {
                try await BlockingWriterWork.run {
                    try entity.setArchived(service, archived, target)
                }
                guard context.isActive else { return }
                context.haptics.play(.success)
            } catch { self.error = error }
        }
    }

    // MARK: Single delete

    /// Asks what Delete would do now, then holds it for the screen to confirm.
    @discardableResult
    func beginRemoval(id: UUID, objectID: NSManagedObjectID, name: String, scope: ManagementCommandScope,
                      context: ManagementCommandContext) -> Task<Void, Never>? {
        guard let removal = entity.removal else { return nil }
        let service = context.service
        let target = (id: id, householdID: scope.householdID, listID: scope.listID)
        return Task {
            do {
                let action = try await BlockingWriterWork.run {
                    try removal.action(service, target)
                }
                guard context.isActive else { return }
                self.removal = ManagementRemoval(
                    targetID: id, targetObjectID: objectID, name: name, scope: scope, action: action)
            } catch { self.error = error }
        }
    }

    /// Runs a confirmed Delete. `isCurrent` says the record and its scope still match the screen.
    @discardableResult
    func remove(_ pending: ManagementRemoval, isCurrent: Bool,
                context: ManagementCommandContext) -> Task<Void, Never>? {
        guard isCurrent, let removal = entity.removal else { return nil }
        let entity = entity, service = context.service
        let target = (id: pending.targetID, householdID: pending.scope.householdID, listID: pending.scope.listID)
        let confirmed = pending.action
        return Task {
            do {
                let applied = try await BlockingWriterWork.run {
                    try removal.remove(service, target, confirmed)
                }
                guard context.isActive else { return }
                context.haptics.play(.warning)
                self.removal = nil
                if confirmed == .delete, applied == .archive {
                    let message = removal.archivedInsteadMessage(pending.name)
                    if entity.settings.archivedInsteadUsesBatchNotice { batchNotice = message }
                    else { removalNotice = message }
                }
            } catch {
                self.removal = nil
                self.error = error
            }
        }
    }

    // MARK: Batches

    /// Captures a batch over the selection. Delete waits for confirmation; the others apply at once.
    @discardableResult
    func prepareBatch(_ action: ManagementBatchAction, scope: ManagementCommandScope?,
                      context: ManagementCommandContext) -> Task<Void, Never>? {
        let locks = entity.settings.locksBatch
        guard !(locks && batchPending), let scope else { return nil }
        let entity = entity, service = context.service
        let ids = selectedIDs, householdID = scope.householdID, listID = scope.listID
        if locks { batchPending = true }
        return Task {
            defer { if locks { batchPending = false } }
            do {
                let preview = try await BlockingWriterWork.run {
                    try service.captureManagementBatch(entity: entity.kind, action: action,
                        ids: ids, householdID: householdID, listID: listID)
                }
                guard context.isActive else { return }
                if locks { guard editMode.isEditing, selectedIDs == ids else { return } }
                if action == .delete { batchPreview = preview }
                else { await performBatch(preview.token, context: context) }
            } catch {
                guard context.isActive else { return }
                self.error = error
            }
        }
    }

    /// Applies a confirmed batch.
    @discardableResult
    func applyBatch(_ token: ManagementBatchToken, context: ManagementCommandContext) -> Task<Void, Never>? {
        let locks = entity.settings.locksBatch
        guard !(locks && batchPending) else { return nil }
        if locks { batchPending = true }
        return Task {
            defer { if locks { batchPending = false } }
            await performBatch(token, context: context)
        }
    }

    private func performBatch(_ token: ManagementBatchToken, context: ManagementCommandContext) async {
        guard context.isActive else {
            batchPreview = nil
            clearSelection()
            return
        }
        let service = context.service
        do {
            let result = try await BlockingWriterWork.run {
                try service.applyManagementBatch(token)
            }
            guard context.isActive else { return }
            batchPreview = nil
            clearSelection()
            batchNotice = ManagementBatchCopy.result(result)
            context.haptics.play(token.action == .delete ? .warning : .success)
        } catch {
            guard context.isActive else { return }
            batchPreview = nil
            self.error = error
        }
    }
}
