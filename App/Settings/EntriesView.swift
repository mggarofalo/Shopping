import ShoppingCore
import ShoppingStore
import SwiftUI

/// The Home's stores, categories or people: add at the bottom, tap to rename, drag to
/// reorder, swipe to delete. Every change goes through a command, so Undo reverses it.
struct EntriesView: View {
    let kind: SettingsKind

    @Environment(HomeState.self) private var state
    @State private var newName = ""
    @State private var renaming: SettingsRow?
    @State private var renameText = ""
    @State private var refusal: Refusal?
    @FocusState private var addFocused: Bool

    var body: some View {
        List {
            Section {
                ForEach(state[keyPath: kind.rows]) { row in
                    Button {
                        renameText = row.name
                        renaming = row
                    } label: {
                        LabeledContent(row.name, value: uses(row.itemCount))
                    }
                    .tint(.primary)
                    .accessibilityLabel(row.name)
                    .accessibilityValue(uses(row.itemCount))
                    .accessibilityHint("Renames it")
                }
                .onMove { offsets, destination in
                    var ids = state[keyPath: kind.rows].map(\.id)
                    ids.move(fromOffsets: offsets, toOffset: destination)
                    run(.reorder(kind, ids: ids))
                }
                .onDelete { offsets in
                    let rows = state[keyPath: kind.rows]
                    for offset in offsets { run(.deleteEntry(kind, id: rows[offset].id)) }
                }
                TextField(kind.addPrompt, text: $newName)
                    .focused($addFocused)
                    .submitLabel(.done)
                    .onSubmit(add)
            } footer: {
                if kind == .category {
                    Text("Items with no category are shown last, under \(RowSection.uncategorizedTitle).")
                }
            }
        }
        .navigationTitle(kind.title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
        }
        .undoToolbar()
        .alert("Rename \(renaming?.name ?? "")", isPresented: $renaming.isPresent(), presenting: renaming) { row in
            TextField("Name", text: $renameText)
            Button("Save") { run(.renameEntry(kind, id: row.id, name: renameText)) }
            Button("Cancel", role: .cancel) {}
        }
        .refusalAlert($refusal)
    }

    private func uses(_ itemCount: Int) -> String {
        itemCount == 1 ? "1 item" : "\(itemCount) items"
    }

    /// Return in the add field. An empty field only puts the keyboard away.
    private func add() {
        guard !newName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        if run(.addEntry(kind, name: newName)) { newName = "" }
        addFocused = true
    }

    @discardableResult
    private func run(_ command: Command) -> Bool {
        do {
            try state.run(command)
            return true
        } catch {
            refusal = error
            return false
        }
    }
}

#Preview("Stores") {
    NavigationStack { EntriesView(kind: .store) }.previewHome()
}

#Preview("Categories") {
    NavigationStack { EntriesView(kind: .category) }.previewHome()
}
