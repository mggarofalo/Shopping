import ShoppingStore
import SwiftUI

/// Undoes the most recent change still in the undo list, and names it: `Add Milk`. Disabled
/// when there is none. The arrow stands for the word Undo, which VoiceOver gets in full.
struct UndoButton: View {
    @Environment(HomeState.self) private var state

    var body: some View {
        Button {
            state.undo()
        } label: {
            // A toolbar shows a Label as its icon alone, so the title is laid out by hand.
            HStack(spacing: 4) {
                Image(systemName: "arrow.uturn.backward")
                if let title = state.undoTitle {
                    Text(title).lineLimit(1)
                }
            }
            .frame(maxWidth: 140)
        }
        .disabled(state.undoTitle == nil)
        .accessibilityLabel(state.undoTitle.map { "Undo \($0)" } ?? "Undo")
        .accessibilityIdentifier("Undo")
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
