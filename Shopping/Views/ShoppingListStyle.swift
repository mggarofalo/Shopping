import CoreData
import SwiftUI

enum ShoppingListMetrics {
    /// A 44-point control inside small, symmetric list insets is the standard row.
    /// Text can grow beyond this minimum at larger Dynamic Type sizes.
    static let minimumRowHeight: CGFloat = 44
    static let rowInsets = EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16)
    static let contentVerticalPadding: CGFloat = 4
    /// Item text keeps this space inside the 44-point minimum, so multiline rows grow
    /// with their content while text stays clear of the rounded section corners.
    static let itemTextVerticalPadding: CGFloat = 8
    /// Grocery, cart and Catalog item lists share this gap between category sections.
    static let sectionSpacing: CGFloat = 8
    /// Native forms use the same floor as a padded item row, while growing for content.
    static let minimumListRowHeight = minimumRowHeight + 2 * contentVerticalPadding
        + rowInsets.top + rowInsets.bottom
}

extension View {
    /// Catalog is the row reference: the 44-point content minimum precedes padding.
    func shoppingItemRow() -> some View {
        frame(minHeight: ShoppingListMetrics.minimumRowHeight)
            .padding(.vertical, ShoppingListMetrics.contentVerticalPadding)
    }

    /// Grocery, cart and Catalog item lists use this style so equivalent sections align.
    func shoppingItemList() -> some View {
        listStyle(.insetGrouped)
            .listSectionSpacing(.custom(ShoppingListMetrics.sectionSpacing))
    }

    /// The one search presentation: every searched list pins its field in the navigation
    /// drawer. The automatic drawer collapses on scroll, on a pushed list and when a tab's
    /// scrolled list reappears, which made the Catalog field vanish after a tab switch.
    func shoppingSearchable(
        text: Binding<String>,
        isPresented: Binding<Bool>? = nil,
        prompt: LocalizedStringKey
    ) -> some View {
        modifier(ShoppingSearchPresentation(text: text, isPresented: isPresented, prompt: prompt))
    }

    /// Keeps the navigation bar's title and buttons, such as Add, while search is active (SHOPPING-491).
    @ViewBuilder
    func shoppingSearchKeepsToolbar() -> some View {
        if #available(iOS 17.1, *) {
            searchPresentationToolbarBehavior(.avoidHidingContent)
        } else {
            self
        }
    }

    func shoppingListRowInsets() -> some View {
        listRowInsets(ShoppingListMetrics.rowInsets)
    }

    func shoppingMultilineText() -> some View {
        lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 2)
    }
}

private struct ShoppingSearchPresentation: ViewModifier {
    let text: Binding<String>
    let isPresented: Binding<Bool>?
    let prompt: LocalizedStringKey

    func body(content: Content) -> some View {
        if let isPresented {
            content.searchable(text: text, isPresented: isPresented, placement: placement, prompt: prompt)
        } else {
            content.searchable(text: text, placement: placement, prompt: prompt)
        }
    }

    private var placement: SearchFieldPlacement { .navigationBarDrawer(displayMode: .always) }
}

struct ShoppingFeedbackBar<Action: View>: View {
    let message: String
    private let systemImage: String?
    private let imageStyle: Color
    private let dismiss: (() -> Void)?
    private let action: Action

    init(message: String, systemImage: String? = nil, imageStyle: Color = .secondary,
         dismiss: (() -> Void)? = nil, @ViewBuilder action: () -> Action) {
        self.message = message
        self.systemImage = systemImage
        self.imageStyle = imageStyle
        self.dismiss = dismiss
        self.action = action()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                messageText
                Spacer(minLength: 8)
                action
            }
            VStack(alignment: .leading, spacing: 8) {
                messageText
                action.frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        // A floating card reads as transient feedback, distinct from a bottom toolbar beneath it.
        .background(.bar, in: .rect(cornerRadius: 14))
        .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
        .accessibilityElement(children: .contain)
    }

    private var messageText: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let systemImage {
                // The message states the outcome; the symbol only reinforces it visually.
                Image(systemName: systemImage)
                    .foregroundStyle(imageStyle)
                    .accessibilityHidden(true)
            }
            messageLabel
        }
    }

    private var messageLabel: some View {
        Text(message)
            .font(.subheadline)
            .shoppingMultilineText()
            .accessibilityIdentifier("shopping.feedback.message")
            .accessibilityActions {
                if let dismiss { Button("Dismiss", action: dismiss) }
            }
    }
}

extension ShoppingFeedbackBar where Action == EmptyView {
    init(message: String, dismiss: (() -> Void)? = nil) {
        self.init(message: message, dismiss: dismiss) { EmptyView() }
    }
}

/// Count phrases for checkout and undo copy, so a count of one reads in the singular.
enum CountCopy {
    static func items(_ count: Int) -> String { count == 1 ? "1 item" : "\(count) items" }

    static func changedItems(_ count: Int) -> String {
        count == 1 ? "1 changed item" : "\(count) changed items"
    }

    static func personalCheckout(purchased: Int, skipped: Int, pendingPublication: Bool) -> String {
        var message = "Checked out \(items(purchased))."
        if skipped > 0 { message += " Kept \(changedItems(skipped))." }
        if pendingPublication { message += " Household sync pending." }
        return message
    }

    static func personalRestore(restored: Int, unchanged: Int, pendingPublication: Bool) -> String {
        var message = "Restored \(items(restored)); left \(unchanged) unchanged. "
            + "Other shoppers’ purchases and newer requests are retained."
        if pendingPublication { message += " Saved undo awaiting home processing." }
        return message
    }

    static func legacyCheckout(cleared: Int, skipped: Int) -> String {
        skipped == 0
            ? "Checked out \(items(cleared))"
            : "Checked out \(cleared); skipped \(changedItems(skipped))"
    }
}

enum ManagementBatchCopy {
    static func title(_ preview: ManagementBatchPreview) -> String {
        let noun: String
        switch preview.token.entity {
        case .store: noun = "stores"
        case .person: noun = "people"
        case .category: noun = "categories"
        case .catalogItem: noun = "catalog items"
        }
        switch preview.token.action {
        case .archive: return "Archive selected \(noun)?"
        case .restore: return "Restore selected \(noun)?"
        case .delete: return "Delete selected \(noun)?"
        }
    }

    static func message(_ preview: ManagementBatchPreview) -> String {
        var parts: [String] = []
        if preview.deleteCount > 0 { parts.append("\(preview.deleteCount) will be permanently deleted") }
        if preview.archiveCount > 0 { parts.append("\(preview.archiveCount) will be archived") }
        if preview.restoreCount > 0 { parts.append("\(preview.restoreCount) will be restored") }
        if preview.retainedCount > 0 {
            let verb = preview.retainedCount == 1 ? "it is" : "they are"
            parts.append("\(preview.retainedCount) will be retained because \(verb) already in that state or must remain recoverable")
        }
        let summary = parts.isEmpty ? "No selected records are still available" : parts.joined(separator: ". ")
        return summary + ". Changes made after this review will be skipped."
    }

    static func result(_ result: ManagementBatchResult) -> String {
        var parts: [String] = []
        if result.deletedCount > 0 { parts.append("Deleted \(result.deletedCount)") }
        if result.archivedCount > 0 { parts.append("Archived \(result.archivedCount)") }
        if result.archivedInsteadOfDeletionCount > 0 {
            parts.append("Archived \(result.archivedInsteadOfDeletionCount) still in use instead of deleting")
        }
        if result.restoredCount > 0 { parts.append("Restored \(result.restoredCount)") }
        if result.retainedCount > 0 { parts.append("Retained \(result.retainedCount)") }
        if result.changedCount > 0 { parts.append("Skipped \(result.changedCount) changed") }
        if result.missingCount > 0 { parts.append("Skipped \(result.missingCount) unavailable") }
        return parts.isEmpty ? "No items needed changes." : parts.joined(separator: ". ") + "."
    }
}
