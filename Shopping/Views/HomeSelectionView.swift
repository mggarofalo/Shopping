import SwiftUI

struct HomeSelectionView: View {
    @ObservedObject var bootstrap: PersistenceBootstrap
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isSelecting = false
    @State private var showingNewHome = false
    @State private var error: String?

    private var entry: HomeEntrySnapshot { bootstrap.homeEntry }
    private var localName: String? {
        entry.retainedLocalHomeName ?? (entry.root == .localHome ? (entry.currentHomeName ?? "Home") : nil)
    }
    private var localSelected: Bool { entry.root == .localHome || entry.isShowingRetainedLocalHome }
    private var visibleInvitations: [HomeEntrySnapshot.Invitation] {
        entry.invitations.filter {
            if case .dismissed = $0.state { return false }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            homesList
        }
    }

    private var homesList: some View {
        List {
            homesSection
            invitationsSection
            actionsSection
            unavailableSection
            leaveStatusSection
            deletionStatusSection
            if let record = bootstrap.replacementStatus {
                HomeReplacementStatusSection(bootstrap: bootstrap, record: record)
            }
            if let error { Text(error).foregroundStyle(.red) }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Homes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
        .sheet(isPresented: $showingNewHome) {
            NewHomeView(bootstrap: bootstrap) { selected in
                showingNewHome = false
                if selected { dismiss() }
                else { Task { await refresh() } }
            }
        }
        .task { await refresh() }
    }

    private var homesSection: some View {
        Section("Your homes") {
            ForEach(entry.homes) { home in homeRow(home) }
            if let localName {
                localRow(localName)
                if let failure = bootstrap.retainedCopyFailure {
                    Text(failure)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("shopping.home.copyError")
                }
            }
        }
    }

    private var homeRowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
    }

    private var detailsLabel: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize { Label("Details", systemImage: "info.circle").labelStyle(.titleAndIcon) }
            else { Image(systemName: "info.circle") }
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }

    private func homeRow(_ home: HomeEntrySnapshot.Home) -> some View {
        homeRowLayout {
            Button { select(home) } label: {
                HStack(spacing: 12) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "house").foregroundStyle(Color.groceryAccent).frame(width: 24)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(home.name).foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let context = context(for: home) {
                            Text(context).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if home.isSelected { Image(systemName: "checkmark").foregroundStyle(Color.groceryAccent) }
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
            .layoutPriority(1)
            .disabled(isSelecting || home.access == .unresolved)
            .accessibilityLabel("Select " + home.presentation.title)
            .accessibilityValue(accessDescription(home.access) + ", " + (home.isSelected ? "Selected" : "Not selected"))
            .accessibilityIdentifier("shopping.home.choice." + home.id.storeIdentifier + "." + home.id.rootURI)
            if let scope = bootstrap.homeDetailsScope(for: home.id) {
                NavigationLink {
                    HomeDetailsView(scope: scope, name: home.name,
                        actions: bootstrap.homeDetailsActions(scope: scope), access: home.access)
                        .id(scope)
                } label: {
                    detailsLabel
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel("Details for " + home.presentation.title)
                .accessibilityIdentifier("shopping.home.details." + home.id.householdID.uuidString)
            }
        }
    }

    private func localRow(_ localName: String) -> some View {
        homeRowLayout {
            Button { openRetainedLocalHome() } label: {
                HStack(spacing: 12) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "iphone").foregroundStyle(Color.groceryAccent).frame(width: 24)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(localName).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                        Text("On This iPhone").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if localSelected { Image(systemName: "checkmark").foregroundStyle(Color.groceryAccent) }
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
            .layoutPriority(1)
            .disabled(isSelecting)
            .accessibilityLabel("Select " + (entry.retainedLocalPresentation?.title ?? localName))
            .accessibilityValue("On This iPhone" + (localSelected ? ", Selected" : ""))
            .accessibilityIdentifier("shopping.home.retainedLocal")
            NavigationLink {
                if localSelected { LocalHomeSettingsView(bootstrap: bootstrap) }
                else {
                    List {
                        LabeledContent("Name", value: localName)
                        LabeledContent("Storage", value: "On This iPhone")
                        Text("Select this Home to manage its local settings.").foregroundStyle(.secondary)
                    }
                    .navigationTitle(localName)
                }
            } label: { detailsLabel }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("Details for " + localName + ", On This iPhone")
            .accessibilityIdentifier("shopping.home.details.local")
        }
    }

    @ViewBuilder private var invitationsSection: some View {
        if !visibleInvitations.isEmpty {
            Section("Invitations") {
                ForEach(visibleInvitations) { invitation in
                    Button(invitation.displayName ?? "Open Invitation", systemImage: "envelope") {
                        resume(invitation.id)
                    }
                    .disabled(isSelecting)
                    .accessibilityIdentifier("shopping.home.openInvitation.\(invitation.id.uuidString)")
                }
            }
        }
    }

    private var actionsSection: some View {
        Section {
            createHomeAction
        }
    }

    @ViewBuilder private var createHomeAction: some View {
        if entry.root == .noHomes {
            Button("Create Home", systemImage: "plus") { createFirstHome() }
                .accessibilityIdentifier("shopping.home.create")
        } else if !entry.isLocalStore {
            Button { showingNewHome = true } label: {
                Label("Create Home", systemImage: "plus")
            }
            .accessibilityIdentifier("shopping.home.create")
        }
    }

    @ViewBuilder private var unavailableSection: some View {
        if entry.homeDiscoveryFailed || entry.root == .selectedHomeUnavailable {
            Section {
                Button("Check Again") { Task { await refresh() } }
            } footer: {
                Text("Home unavailable")
            }
        }
    }

    @ViewBuilder private var leaveStatusSection: some View {
        if bootstrap.homeLeaveStatuses.contains(where: \.requiresResolution) || bootstrap.homeLeaveStatusError != nil {
            HomeLeaveStatusSection(bootstrap: bootstrap)
        }
    }

    @ViewBuilder private var deletionStatusSection: some View {
        if bootstrap.homeDeletionStatuses.contains(where: \.requiresResolution) || bootstrap.homeDeletionStatusError != nil {
            HomeDeletionStatusSection(bootstrap: bootstrap)
        }
    }

    private func context(for home: HomeEntrySnapshot.Home) -> String? {
        home.presentation.context ?? (localName == home.name ? accessDescription(home.access) : nil)
    }

    private func accessDescription(_ access: HomeCandidate.Access) -> String {
        switch access {
        case .owner: "Owner"
        case .contributor: "Member"
        case .restricted: "Read-only"
        case .unresolved: "Checking access"
        }
    }

    private func select(_ home: HomeEntrySnapshot.Home) {
        guard !isSelecting else { return }
        isSelecting = true
        Task {
            defer { isSelecting = false }
            do {
                try await bootstrap.homeEntryCommands.select(home.id)
                dismiss()
            } catch {
                self.error = HomeSharingErrorPresentation.appMessage(error) ?? "Couldn’t open home. Try again."
            }
        }
    }

    private func createFirstHome() {
        guard !isSelecting else { return }
        isSelecting = true
        Task {
            defer { isSelecting = false }
            do {
                try await bootstrap.homeEntryCommands.createFirstHome()
                dismiss()
            } catch { self.error = "Couldn’t create home. Try again." }
        }
    }

    private func openRetainedLocalHome() {
        guard !isSelecting else { return }
        if localSelected { dismiss(); return }
        isSelecting = true
        Task {
            defer { isSelecting = false }
            do {
                try await bootstrap.homeEntryCommands.openRetainedLocalHome()
                dismiss()
            } catch { self.error = "Couldn’t open home. Try again." }
        }
    }

    private func resume(_ id: UUID) {
        guard !isSelecting else { return }
        isSelecting = true
        Task {
            defer { isSelecting = false }
            do {
                try await bootstrap.homeEntryCommands.joinInvitation(id)
            } catch { self.error = "Couldn’t open invitation. Try again." }
        }
    }

    private func refresh() async {
        guard !entry.isLocalStore else { return }
        do { try await bootstrap.homeEntryCommands.refreshHomes() }
        catch { self.error = "Couldn’t check homes. Try again." }
    }
}

private struct NewHomeView: View {
    @ObservedObject var bootstrap: PersistenceBootstrap
    let onCreated: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var name = ""
    @State private var isCreating = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                    .textInputAutocapitalization(.words)
                    .focused($nameFocused)
                    .accessibilityIdentifier("shopping.home.name")
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("New Home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isCreating)
                }
            }
            .onAppear { nameFocused = true }
        }
    }

    private func create() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isCreating else { return }
        isCreating = true
        Task {
            defer { isCreating = false }
            do {
                let commands = bootstrap.homeEntryCommands
                let created = try await commands.createNew(name: trimmed)
                try await commands.acknowledgeCreation(created)
                onCreated(created.selected)
            } catch {
                self.error = HomeSharingErrorPresentation.appMessage(error) ?? "Couldn’t create home. Try again."
            }
        }
    }
}

#Preview {
    let bootstrap = PersistenceBootstrap(preloadedPreviewEnvironment: try! ShoppingPreviewFixtures.make(.populated))
    HomeSelectionView(bootstrap: bootstrap).environmentObject(bootstrap)
}
