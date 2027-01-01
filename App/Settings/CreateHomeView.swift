import ShoppingStore
import SwiftUI

/// Puts the Home on this iPhone in iCloud: its name, and the name the other members will
/// see for me. The list, the catalog and my cart come with it.
struct CreateHomeView: View {
    @Environment(HomeState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var homeName = ""
    @State private var myName = ""
    @State private var isCreating = false
    @State private var failure: SharingFailure?

    var body: some View {
        Form {
            TextField("Home name", text: $homeName)
            TextField("Your name", text: $myName)
                .textContentType(.givenName)
                .onSubmit(create)
        }
        .readableColumn()
        .navigationTitle("Create Home")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if isCreating {
                    ProgressView()
                } else {
                    Button(role: .confirm, action: create).disabled(!canCreate).accessibilityLabel("Create")
                }
            }
        }
        .sharingFailureAlert($failure)
        .onAppear { homeName = state.home.name }
    }

    private var canCreate: Bool {
        ![homeName, myName].contains { $0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private func create() {
        guard canCreate, !isCreating else { return }
        isCreating = true
        Task {
            do {
                try await state.createHome(named: homeName, creator: myName)
                dismiss()
            } catch {
                failure = SharingFailure("The Home could not be created", error)
            }
            isCreating = false
        }
    }
}

#Preview {
    NavigationStack { CreateHomeView() }.previewHome()
}
