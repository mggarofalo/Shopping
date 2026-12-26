import ShoppingCore
import ShoppingStore
import SwiftUI

/// The one surface for changing a listed item: quantity, note, urgency, person, and taking
/// it off the list. Nothing is presented from it; a quantity that cannot be saved is said
/// under the field and Done stays off.
struct ListingEditor: View {
    let row: Row

    @Environment(HomeState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var quantity: String
    @State private var edit: ListingEdit
    @State private var failure: Refusal?

    init(row: Row, listing: ListingEdit) {
        self.row = row
        _quantity = State(initialValue: listing.quantity.map(String.init) ?? "")
        _edit = State(initialValue: listing)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Quantity") {
                        TextField("None", text: $quantity)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    TextField("Note for this trip", text: $edit.note)
                    Toggle("Urgent", isOn: $edit.urgent)
                    if !state.people.isEmpty {
                        Picker("Person", selection: $edit.person) {
                            Text("Nobody").tag(String?.none)
                            ForEach(state.people) { Text($0.name).tag(String?.some($0.id)) }
                        }
                    }
                } footer: {
                    if let message = (failure ?? quantityRefusal)?.message {
                        Text(message).foregroundStyle(.red)
                    }
                }
                Section {
                    if row.oneTime {
                        Button("Keep in the catalog") { run(.promote(item: row.id)) }
                    }
                    Button("Remove from the list", role: .destructive) { run(.unlist(item: row.id)) }
                }
            }
            .navigationTitle(row.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: save).disabled(quantityRefusal != nil)
                }
            }
        }
    }

    /// Why the typed quantity cannot be saved, or `nil` when it can.
    private var quantityRefusal: Refusal? {
        do {
            _ = try Listing.quantity(fromText: quantity)
            return nil
        } catch {
            return error
        }
    }

    private func save() {
        do {
            var edit = edit
            edit.quantity = try Listing.quantity(fromText: quantity)
            try state.run(.editListing(item: row.id, edit))
            dismiss()
        } catch {
            failure = error
        }
    }

    private func run(_ command: Command) {
        do {
            try state.run(command)
            dismiss()
        } catch {
            failure = error
        }
    }
}

/// The editor for the preview Home's first listed row.
private struct EditorPreview: View {
    @Environment(HomeState.self) private var state

    var body: some View {
        if let row = state.list.sections.first?.rows.first, let listing = state.home.items[row.id]?.listing {
            ListingEditor(row: row, listing: ListingEdit(listing))
        }
    }
}

#Preview {
    EditorPreview().previewHome()
}
