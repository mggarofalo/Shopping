import ShoppingStore
import SwiftUI

extension View {
    /// Says that a change could not be saved and was undone. The root view calls this.
    func saveErrorAlert() -> some View {
        modifier(SaveErrorAlert(inSheet: false))
    }

    /// The same alert for the content of a sheet. An alert cannot show from a view a sheet
    /// covers, so every sheet attaches its own and the root's stands down while one is up.
    func saveErrorAlertInSheet() -> some View {
        modifier(SaveErrorAlert(inSheet: true))
    }
}

/// How many sheets are up. Two alerts presented for the same error at once crash UIKit, so
/// only the top one may show it.
@MainActor @Observable
private final class OpenSheets {
    static let shared = OpenSheets()
    var count = 0
}

private struct SaveErrorAlert: ViewModifier {
    let inSheet: Bool

    @Environment(HomeState.self) private var state

    func body(content: Content) -> some View {
        let sheets = OpenSheets.shared
        let isPresented = Binding {
            state.saveError != nil && (inSheet || sheets.count == 0)
        } set: { shown in
            if !shown { state.saveError = nil }
        }
        content
            .alert("That change could not be saved", isPresented: isPresented) {
                Button("OK") {}
            } message: {
                Text(state.saveError ?? "")
            }
            .onAppear { if inSheet { sheets.count += 1 } }
            .onDisappear { if inSheet { sheets.count -= 1 } }
    }
}
