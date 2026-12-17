import SwiftUI

/// The grocery editor's Catalog suggestions for a new item's name.
///
/// Choosing a suggestion adds or edits that item's current need; an item already in the
/// cart also offers `Need again`. Shows nothing when there are no suggestions.
struct GrocerySuggestionSection: View {
    /// A suggested Catalog item, as the section shows it.
    struct Suggestion: Identifiable, Equatable {
        /// The Catalog item's ID.
        let id: UUID
        let name: String
        let status: CatalogNeedStatus
        let details: String
        let accessibilityIdentifier: String
    }

    let suggestions: [Suggestion]
    /// The Groceries store the suggestions are limited to, if any.
    let selectedStoreName: String?
    let canNeedAgain: Bool
    let onSelect: (UUID) -> Void
    let onNeedAgain: (UUID) -> Void

    var body: some View {
        if !suggestions.isEmpty {
            Section {
                ForEach(suggestions) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        Button { onSelect(item.id) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                ShoppingStatusRowLabel(name: item.name, status: item.status.label)
                                Text(item.details)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                        .accessibilityLabel(
                            item.status == .notNeeded
                                ? "Need again \(item.name)"
                                : "Edit current \(item.name)"
                        )
                        .accessibilityValue(item.status.accessibilityValue(details: item.details))
                        .accessibilityIdentifier(item.accessibilityIdentifier)
                        if item.status == .inCart {
                            needAgainButton(item)
                        }
                    }
                }
            } header: {
                Text("Suggestions")
            } footer: {
                if let selectedStoreName {
                    Text("Showing saved items available for \(selectedStoreName). Clear the store on Groceries to reuse other Catalog items.")
                } else {
                    Text("Choosing a suggestion is explicit. Typing does not change your Catalog or grocery list.")
                }
            }
        }
    }

    private func needAgainButton(_ item: Suggestion) -> some View {
        Button("Need again \(item.name)") { onNeedAgain(item.id) }
            .buttonStyle(.borderless)
            .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
            .disabled(!canNeedAgain)
            .accessibilityIdentifier("shopping.grocery.needAgain.\(item.id.uuidString)")
    }
}

private let grocerySuggestionPreviewItems: [GrocerySuggestionSection.Suggestion] = [
    (CatalogNeedStatus.notNeeded, "Milk", "Dairy · Any store"),
    (.onList, "Milk chocolate", "Snacks · Any store"),
    (.inCart, "Oat milk", "Dairy · Costco"),
].map { status, name, details in
    let id = UUID()
    return .init(id: id, name: name, status: status, details: details,
        accessibilityIdentifier: "shopping.grocery.suggestion.\(id.uuidString)")
}

#Preview("Suggestions") {
    Form {
        GrocerySuggestionSection(suggestions: grocerySuggestionPreviewItems, selectedStoreName: nil,
            canNeedAgain: true, onSelect: { _ in }, onNeedAgain: { _ in })
    }
}

#Preview("Selected store") {
    Form {
        GrocerySuggestionSection(suggestions: grocerySuggestionPreviewItems, selectedStoreName: "Costco",
            canNeedAgain: true, onSelect: { _ in }, onNeedAgain: { _ in })
    }
}
