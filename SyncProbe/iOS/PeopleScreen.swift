import SwiftUI

/// Invite, see who is on the share, remove someone, leave, and the two test resets.
struct PeopleScreen: View {
    @Environment(Model.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var people: [Person] = []
    @State private var link: URL?

    var body: some View {
        NavigationStack {
            Form {
                if model.file.role == .owner {
                    Section("Invite") {
                        Button("Make a one-time link") {
                            model.run("INVITE: make a one-time link") { store in
                                let url = try await store.invite()
                                await MainActor.run { link = url }
                            }
                        }
                        if let link {
                            ShareLink("Send the link", item: link)
                            Text(link.absoluteString).font(.caption2).textSelection(.enabled)
                        }
                    }
                }
                Section("On the share") {
                    Button("Refresh people") { refresh() }
                    ForEach(people) { person in
                        VStack(alignment: .leading) {
                            Text(person.summary).font(.caption2)
                            if model.file.role == .owner, !person.isOwner {
                                Button("Remove this person", role: .destructive) {
                                    model.run("REMOVE participant \(person.id)") { try await $0.remove(participantID: person.id) }
                                }
                            }
                        }
                    }
                }
                if model.file.role == .member {
                    Section {
                        Button("Leave this Home", role: .destructive) { model.run("LEAVE") { try await $0.leave() } }
                    }
                }
                Section("Test resets") {
                    Button("Forget this device's copy") { model.run("RESET: forget local copy") { await $0.forgetLocal() } }
                    if model.file.role == .owner {
                        Button("Delete the Home from iCloud", role: .destructive) {
                            model.run("RESET: delete Home") { try await $0.deleteHome() }
                        }
                    }
                }
                StatusSection()
            }
            .navigationTitle("People")
            .toolbar { Button("Done") { dismiss() } }
            .onAppear { refresh() }
        }
    }

    private func refresh() {
        model.run("list people") { store in
            let found = try await store.people()
            await MainActor.run { people = found }
        }
    }
}

#Preview {
    PeopleScreen().environment(Model.shared)
}
