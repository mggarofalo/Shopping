import SwiftUI

/// The Home: its items when there is one, the ways to get one when there is not.
struct ListScreen: View {
    @Environment(Model.self) private var model
    @State private var newName = ""
    @State private var pastedLink = ""
    @State private var showingPeople = false

    var body: some View {
        NavigationStack {
            Group {
                if model.file.role == nil {
                    noHome
                } else {
                    items
                }
            }
            .navigationTitle(model.file.role.map { "Home · \($0.rawValue) (\(model.side))" } ?? "No Home")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingPeople) { PeopleScreen() }
        }
    }

    private var noHome: some View {
        Form {
            Section("Phone A only") {
                Button("Create Home") { model.run("CREATE HOME") { try await $0.createHome() } }
            }
            Section("Phone B: paste the invitation link if tapping it did not open this app") {
                TextField("https://www.icloud.com/share/…", text: $pastedLink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Join with pasted link") {
                    guard let url = URL(string: pastedLink.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
                    model.run("JOIN with pasted link") { try await $0.accept(url: url) }
                }
            }
            Section("Either phone") {
                Button("Look for a Home on this iCloud account") { model.run("look for a Home") { try await $0.discover() } }
            }
            StatusSection()
        }
    }

    private var items: some View {
        List {
            Section {
                TextField("Add item", text: $newName)
                    .onSubmit {
                        guard !newName.isEmpty else { return }
                        model.add(newName)
                        newName = ""
                    }
            }
            StatusSection()
            Section("\(model.rows.count) items · tap to cart") {
                ForEach(model.rows) { row in
                    Button { model.toggleCart(row) } label: { ItemRowView(row: row) }
                        .swipeActions(edge: .leading) { Button("+1") { model.bump(row) }.tint(.blue) }
                        .swipeActions(edge: .trailing) { Button("Delete", role: .destructive) { model.delete(row) } }
                }
            }
            .onAppear { Launch.rowsAppeared(count: model.rows.count) }
        }
        .refreshable { await model.fetch("pull-to-refresh") }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { Button("Check out") { model.checkout() } }
            ToolbarItem(placement: .topBarTrailing) { Button("People") { showingPeople = true } }
        }
    }
}

struct ItemRowView: View {
    let row: ItemRow

    var body: some View {
        HStack {
            Image(systemName: row.inMyCart ? "cart.fill" : row.onList ? "circle" : "checkmark.circle")
            VStack(alignment: .leading) {
                Text(row.name).strikethrough(!row.onList)
                Text(row.id + (row.note.isEmpty ? "" : " · note: \(row.note)"))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            if row.cartedBy.count > (row.inMyCart ? 1 : 0) { Image(systemName: "person.fill") }
            Text("×\(row.quantity)").monospacedDigit()
        }
        .foregroundStyle(.primary)
    }
}

/// Shows what is running and the last error, so a silent failure is never mistaken for a pass.
struct StatusSection: View {
    @Environment(Model.self) private var model

    var body: some View {
        if model.busy != nil || model.lastError != nil {
            Section {
                if let busy = model.busy { Label(busy, systemImage: "hourglass") }
                if let error = model.lastError {
                    Text(error).font(.caption).foregroundStyle(.red)
                    Button("Dismiss error") { model.lastError = nil }
                }
            }
        }
    }
}

#Preview {
    ListScreen().environment(Model.shared)
}
