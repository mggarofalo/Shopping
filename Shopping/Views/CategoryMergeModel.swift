import Foundation
import Observation

/// Category merge, delete of an unused category, and their undo. It reports into the
/// Categories list model: a merge clears the selection, and a failure shows its error.
@MainActor @Observable
final class CategoryMergeModel {
    let list: ManagementListModel

    init(list: ManagementListModel) {
        self.list = list
    }

    /// Moves `sourceID`'s items into `destinationID`, or to Uncategorized when nil, and deletes the source.
    /// `canUndo` is asked when Undo is tapped, whether the screen still shows the merge's list.
    @discardableResult
    func merge(sourceID: UUID, into destinationID: UUID?, destinationName: String?,
               scope: ManagementCommandScope, context: ManagementCommandContext,
               toasts: ShoppingToastCenter?, canUndo: @escaping @MainActor () -> Bool) -> Task<Void, Never> {
        let service = context.service
        let householdID = scope.householdID, listID = scope.listID
        return Task {
            do {
                let preview = try await BlockingWriterWork.run {
                    try service.captureCategoryMerge(sourceCategoryID: sourceID,
                        destinationCategoryID: destinationID, householdID: householdID, listID: listID)
                }
                _ = try await BlockingWriterWork.run {
                    try service.applyCategoryMerge(preview.token)
                }
                guard context.isActive else { return }
                list.clearSelection()
                context.haptics.play(.warning)
                showUndo(Self.mergeMessage(preview, destinationName: destinationName), token: preview.token,
                         context: context, toasts: toasts, canUndo: canUndo)
            } catch { list.error = error }
        }
    }

    /// Deletes a category that has no items. If it gained items meanwhile, asks the user to delete again.
    @discardableResult
    func deleteUnused(sourceID: UUID, scope: ManagementCommandScope, context: ManagementCommandContext,
                      toasts: ShoppingToastCenter?, canUndo: @escaping @MainActor () -> Bool) -> Task<Void, Never> {
        let service = context.service
        let householdID = scope.householdID, listID = scope.listID
        return Task {
            do {
                let preview = try await BlockingWriterWork.run {
                    try service.captureCategoryMerge(sourceCategoryID: sourceID,
                        destinationCategoryID: nil, householdID: householdID, listID: listID)
                }
                guard preview.referenceCount == 0 else {
                    toasts?.show(
                        "\(preview.token.sourceName) now has items. Delete again to choose where to move them.",
                        severity: .notice
                    )
                    return
                }
                _ = try await BlockingWriterWork.run {
                    try service.applyCategoryMerge(preview.token)
                }
                guard context.isActive else { return }
                list.clearSelection()
                context.haptics.play(.warning)
                showUndo("\(preview.token.sourceName) deleted", token: preview.token,
                         context: context, toasts: toasts, canUndo: canUndo)
            } catch NeedServiceError.scopeChanged {
                toasts?.show(
                    "Category changed. Delete again to choose what happens to its items.",
                    severity: .notice
                )
            } catch { list.error = error }
        }
    }

    /// Restores a merged or deleted category and waits for it, so the toast closes only once the
    /// restore returns (SHOPPING-436). Returns false, keeping the toast, when the screen no longer
    /// shows the list or the restore throws, so Undo can be tried again.
    func undo(_ token: CategoryMergeToken, isCurrent: Bool, context: ManagementCommandContext,
              toasts: ShoppingToastCenter?) async -> Bool {
        guard isCurrent, context.isActive else { return false }
        let service = context.service
        do {
            let result = try await BlockingWriterWork.run {
                try service.undoCategoryMerge(token)
            }
            if result.changedCount > 0 || result.missingCount > 0 {
                toasts?.show("Category restored. Some newer item changes were kept.", severity: .notice)
            }
            context.haptics.play(.success)
            return true
        } catch NeedServiceError.scopeChanged {
            // A newer change was kept; trying again cannot change that.
            toasts?.show("Couldn’t undo. A newer category change was kept.", severity: .failure)
            context.haptics.play(.warning)
            return true
        } catch {
            list.error = error
            return false
        }
    }

    static func mergeMessage(_ preview: CategoryMergePreview, destinationName: String?) -> String {
        if preview.referenceCount == 0 {
            "\(preview.token.sourceName) deleted"
        } else if let destinationName {
            "\(preview.token.sourceName) merged into \(destinationName)"
        } else {
            "\(preview.token.sourceName) deleted; items moved to Uncategorized"
        }
    }

    private func showUndo(_ message: String, token: CategoryMergeToken, context: ManagementCommandContext,
                          toasts: ShoppingToastCenter?, canUndo: @escaping @MainActor () -> Bool) {
        toasts?.show(message, severity: .success, duration: .undo, action: ShoppingToastAction(
            title: "Undo", accessibilityIdentifier: "shopping.categories.undoDelete"
        ) {
            // Holds the model: Undo still works from the app-wide toast after the screen closes.
            await self.undo(token, isCurrent: canUndo(), context: context, toasts: toasts)
        })
    }
}
