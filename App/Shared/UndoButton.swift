import ShoppingStore
import SwiftUI

/// Undoes the most recent change still in the undo list. Disabled when there is none.
struct UndoButton: View {
    @Environment(HomeState.self) private var state

    var body: some View {
        Button(state.undoTitle.map { "Undo \($0)" } ?? "Undo", systemImage: "arrow.uturn.backward") {
            state.undo()
        }
        .disabled(state.undoTitle == nil)
    }
}

extension View {
    /// Puts Undo in the navigation bar. Every screen that can change the Home calls this once.
    func undoToolbar() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarLeading) { UndoButton() }
        }
    }
}

#Preview {
    NavigationStack { Text("Undo").undoToolbar() }.previewHome()
}
