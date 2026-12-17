import SwiftUI

/// The grocery editor's section for remembering a one-time item in Catalog.
///
/// Before promotion starts it offers `Remember this item`; while promoting it offers
/// creating a new Catalog item or choosing an existing one.
struct GroceryPromotionSection: View {
    /// A Catalog item the search lists. Its summary is asked for only when its row is built.
    struct CatalogMatch: Identifiable, Equatable {
        let id: UUID
        let name: String
    }

    /// The chosen Catalog item, with the saved details the section shows.
    struct CatalogChoice: Identifiable, Equatable {
        let id: UUID
        let name: String
        let summary: String
        let notes: String
    }

    let promotion: GroceryPromotionChoice?
    @Binding var choice: GroceryPromotionChoice
    @Binding var catalogSearch: String
    /// Read only while choosing an existing item; empty otherwise.
    let matches: [CatalogMatch]
    let summary: (UUID) -> String
    let selectedItemID: UUID?
    let selectedItem: CatalogChoice?
    let onSelect: (UUID) -> Void
    let onStart: () -> Void
    let onKeepOneTime: () -> Void

    var body: some View {
        if let promotion {
            Section("Remember this item") {
                Picker("Save to Catalog", selection: $choice) {
                    Text("Create new").tag(GroceryPromotionChoice.create)
                        .accessibilityIdentifier("shopping.grocery.promotion.choice.create")
                    Text("Use existing").tag(GroceryPromotionChoice.existing)
                        .accessibilityIdentifier("shopping.grocery.promotion.choice.existing")
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("shopping.grocery.promotion.choice")

                if promotion == .create {
                    Text("The item name, category, and purchase rules in this editor will become a new Catalog item. Notes, quantity, and urgency stay with this item.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    TextField("Search Catalog", text: $catalogSearch)
                        .accessibilityIdentifier("shopping.grocery.promotion.search")
                    if matches.isEmpty {
                        Text("No active Catalog items match your search.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(matches) { item in
                        Button { onSelect(item.id) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.name)
                                    Text(summary(item.id))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if selectedItemID == item.id {
                                    Image(systemName: "checkmark.circle.fill")
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                        .accessibilityIdentifier("shopping.grocery.promotion.item.\(item.id.uuidString)")
                    }
                    if let item = selectedItem {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Saved Catalog details").font(.headline)
                            Text(item.summary)
                            if !item.notes.isEmpty { Text(item.notes).foregroundStyle(.secondary) }
                            Text("These saved details won’t be changed.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        .accessibilityIdentifier("shopping.grocery.promotion.selectedMetadata")
                    }
                }
                Button("Keep as one-time") { onKeepOneTime() }
                    .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                    .accessibilityIdentifier("shopping.grocery.promotion.keepOneTime")
            }
        } else {
            Section {
                Button("Remember this item") { onStart() }
                    .frame(minHeight: ShoppingListMetrics.minimumRowHeight)
                    .accessibilityIdentifier("shopping.grocery.promotion.start")
            } footer: {
                Text("Review Catalog details before saving. Nothing changes until you tap Remember.")
            }
        }
    }
}

private struct GroceryPromotionSectionPreview: View {
    let promotion: GroceryPromotionChoice?
    @State private var choice: GroceryPromotionChoice
    @State private var search = ""
    @State private var selectedID: UUID?
    private let items = [
        GroceryPromotionSection.CatalogChoice(id: UUID(), name: "Paper cups", summary: "Party · Any store",
            notes: "Red, 16 oz"),
        GroceryPromotionSection.CatalogChoice(id: UUID(), name: "Paper plates", summary: "Party · Costco",
            notes: ""),
    ]

    init(promotion: GroceryPromotionChoice?) {
        self.promotion = promotion
        _choice = State(initialValue: promotion ?? .create)
    }

    var body: some View {
        Form {
            GroceryPromotionSection(
                promotion: promotion == nil ? nil : choice, choice: $choice, catalogSearch: $search,
                matches: items.map { .init(id: $0.id, name: $0.name) },
                summary: { id in items.first { $0.id == id }?.summary ?? "" },
                selectedItemID: selectedID,
                selectedItem: items.first { $0.id == selectedID },
                onSelect: { selectedID = $0 }, onStart: {}, onKeepOneTime: {})
        }
    }
}

#Preview("Not promoting") { GroceryPromotionSectionPreview(promotion: nil) }
#Preview("Use existing") { GroceryPromotionSectionPreview(promotion: .existing) }
