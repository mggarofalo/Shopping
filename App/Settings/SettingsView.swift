import ShoppingCore
import ShoppingStore
import SwiftUI

/// Settings: the Home's stores, categories and people, the import from the old app, and
/// Send diagnostics.
struct SettingsView: View {
    @Environment(HomeState.self) private var state

    var body: some View {
        Form {
            Section(state.home.name) {
                ForEach(SettingsKind.allCases, id: \.self) { kind in
                    NavigationLink {
                        EntriesView(kind: kind)
                    } label: {
                        LabeledContent(kind.title, value: state[keyPath: kind.rows].count, format: .number)
                    }
                    .accessibilityLabel(kind.title)
                    .accessibilityValue(Text(state[keyPath: kind.rows].count, format: .number))
                }
            }
            Section {
                ImportButton()
            } footer: {
                Text("Replaces this Home’s stores, categories, people, catalog and list with the old app’s export file.")
            }
            Section {
                ShareLink(item: DiagnosticsLog(), preview: SharePreview(DiagnosticsLog.fileName)) {
                    Label("Send diagnostics", systemImage: "stethoscope")
                }
            } footer: {
                Text("Shares this run’s log. Nothing is sent unless you share it.")
            }
        }
        .navigationTitle("Settings")
        .undoToolbar()
    }
}

extension SettingsKind {
    var title: String {
        switch self {
        case .store: "Stores"
        case .category: "Categories"
        case .person: "People"
        }
    }

    var addPrompt: String {
        switch self {
        case .store: "Add store"
        case .category: "Add category"
        case .person: "Add person"
        }
    }

    /// The Home's entries of this kind, in Settings order.
    var rows: KeyPath<HomeState, [SettingsRow]> {
        switch self {
        case .store: \.stores
        case .category: \.categories
        case .person: \.people
        }
    }
}

#Preview {
    NavigationStack { SettingsView() }.previewHome()
}
