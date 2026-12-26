import ShoppingStore
import SwiftUI

/// Settings. A placeholder until the settings and import work lands.
struct SettingsView: View {
    var body: some View {
        ContentUnavailableView("Settings", systemImage: "gearshape", description: Text("Not built yet."))
            .navigationTitle("Settings")
            .undoToolbar()
    }
}

#Preview {
    NavigationStack { SettingsView() }.previewHome()
}
