import SwiftUI

/// The bottom bar of a management list in selection mode: the screen's delete control,
/// Archive, Restore and Edit, then any extra controls, shown as icons.
struct ManagementSelectionBar<DeleteControl: View, Extras: View>: View {
    /// Prefix of the controls' accessibility identifiers, such as `shopping.stores`.
    let identifierPrefix: String
    let archiveAvailable: Bool
    let restoreAvailable: Bool
    let editAvailable: Bool
    /// Disables every control, for example while a batch runs.
    var locked = false
    let archive: () -> Void
    let restore: () -> Void
    let edit: () -> Void
    @ViewBuilder let deleteControl: () -> DeleteControl
    @ViewBuilder let extras: () -> Extras

    var body: some View {
        Divider()
        HStack(spacing: 4) {
            deleteControl()
            Button("Archive", systemImage: "archivebox", action: archive)
                .disabled(!archiveAvailable)
                .accessibilityIdentifier("\(identifierPrefix).batchArchive")
                .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
            Button("Restore", systemImage: "arrow.uturn.backward", action: restore)
                .disabled(!restoreAvailable)
                .accessibilityIdentifier("\(identifierPrefix).batchRestore")
                .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
            Button("Edit", systemImage: "pencil", action: edit)
                .disabled(!editAvailable)
                .accessibilityIdentifier("\(identifierPrefix).batchEdit")
                .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
            extras()
        }
        .labelStyle(.iconOnly)
        .disabled(locked)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.bar)
    }
}

extension ManagementSelectionBar where Extras == EmptyView {
    init(identifierPrefix: String, archiveAvailable: Bool, restoreAvailable: Bool, editAvailable: Bool,
         locked: Bool = false, archive: @escaping () -> Void, restore: @escaping () -> Void,
         edit: @escaping () -> Void, @ViewBuilder deleteControl: @escaping () -> DeleteControl) {
        self.init(identifierPrefix: identifierPrefix, archiveAvailable: archiveAvailable,
                  restoreAvailable: restoreAvailable, editAvailable: editAvailable, locked: locked,
                  archive: archive, restore: restore, edit: edit,
                  deleteControl: deleteControl, extras: { EmptyView() })
    }
}

#Preview("Selection bar") {
    VStack(spacing: 0) {
        Spacer()
        ManagementSelectionBar(
            identifierPrefix: "preview", archiveAvailable: true, restoreAvailable: false, editAvailable: true,
            archive: {}, restore: {}, edit: {}
        ) {
            Button("Delete", systemImage: "trash", role: .destructive) {}
                .tint(.red)
                .frame(maxWidth: .infinity, minHeight: ShoppingListMetrics.minimumRowHeight)
        }
    }
}
