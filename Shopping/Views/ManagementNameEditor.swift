import CoreData
import SwiftUI

struct StoreEditorSession: Identifiable {
    let id = UUID()
    let store: Store?
    let scope: StoreManagementCommandScope
}

struct ManagementNameSuggestion: Identifiable {
    let id: NSManagedObjectID
    let title: String
    let action: () -> Void
}

struct ManagementNameEditor: View {
    let title: String
    @Binding var name: String
    let fieldTitle: String
    let fieldIdentifier: String
    let saveLabel: String
    let initiallyFocused: Bool
    let unavailableMessage: String
    @FocusState private var nameFocused: Bool
    let available: Bool
    let busy: Bool
    let onSave: () -> Void
    let onCancel: () -> Void
    var draftIdentity: String? = nil
    var suggestionsTitle = ""
    var suggestions: [ManagementNameSuggestion] = []
    /// A failed save, shown in the sheet: an alert on the screen behind an open sheet may not appear.
    var errorMessage: String? = nil

    private var canSave: Bool {
        available && !busy && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField(fieldTitle, text: $name)
                    .disabled(busy)
                    .accessibilityIdentifier(fieldIdentifier)
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .onSubmit { if canSave { onSave() } }
                if !suggestions.isEmpty {
                    Section(suggestionsTitle) {
                        ForEach(suggestions) { suggestion in
                            Button(suggestion.title, action: suggestion.action).disabled(busy)
                        }
                    }
                }
                if !available {
                    Text(unavailableMessage)
                        .foregroundStyle(.secondary)
                }
                if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }
            .onAppear {
                guard initiallyFocused else { return }
                DispatchQueue.main.async { nameFocused = true }
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel).disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: onSave) { Image(systemName: "checkmark") }
                        .accessibilityLabel(saveLabel)
                        .disabled(!canSave)
                }
            }
            .interactiveDismissDisabled(busy)
        }
        .retainedHomeNameDraft($name, editor: draftIdentity)
    }
}
