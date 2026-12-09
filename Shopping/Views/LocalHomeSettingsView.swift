import SwiftUI

/// Deliberately outside `HomeActivity` (SHOPPING-439): a device-local home has no
/// membership or invitation commands to share a presentation with. Its two surfaces
/// cannot overlap: Rename is disabled while a deletion is being prepared, and the
/// deletion confirmation covers the screen until it is answered.
struct LocalHomeSettingsView: View {
    @ObservedObject var bootstrap: PersistenceBootstrap
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = LocalHomeSettingsModel()
    @State private var presentedLocalStoreIdentifier: String?
    @State private var presentedLocalPresentationID: UUID?
    @State private var showingNameEditor = false
    @State private var name = ""

    private var isRetained: Bool { bootstrap.homeEntry.isShowingRetainedLocalHome }
    private var retainedCopyState: HomeEntrySnapshot.RetainedLocalCopyState {
        bootstrap.homeEntry.retainedLocalCopyState
    }
    private var opensICloudHomes: Bool {
        guard isRetained else { return false }
        switch retainedCopyState {
        case .copied, .unavailable: return true
        case .available, .copying: return false
        }
    }
    private var isCopyingRetainedHome: Bool {
        if case .copying = retainedCopyState { true } else { false }
    }
    private var openedAccountPresentationID: UUID? {
        guard let presentedLocalStoreIdentifier,
              case .ready(let ready) = bootstrap.state,
              ready.persistence.personalCartsEnabled,
              ready.persistence.primaryStore?.identifier != presentedLocalStoreIdentifier else { return nil }
        return ready.presentation.id
    }
    private var canRename: Bool {
        guard let presentedLocalPresentationID,
              case .ready(let ready) = bootstrap.state else { return false }
        return ready.presentation.id == presentedLocalPresentationID
            && ready.presentation.isActive && bootstrap.homeEntry.isLocalStore
    }

    var body: some View {
        List {
            Section("Home") {
                Button {
                    name = bootstrap.homeEntry.currentHomeName ?? ""
                    model.clearFailure(.homeName)
                    showingNameEditor = true
                } label: {
                    LabeledContent("Name", value: bootstrap.homeEntry.currentHomeName ?? "Home")
                }
                .disabled(!canRename || model.busy)
                .accessibilityIdentifier("shopping.home.rename")
                LabeledContent("Storage", value: "On This iPhone")
            }
            Section {
                Button(opensICloudHomes ? "Open iCloud Homes" : "Use iCloud",
                       systemImage: "icloud.and.arrow.up") {
                    if isRetained {
                        if opensICloudHomes { openICloudHomes() }
                        else { useICloudForRetainedHome() }
                    }
                    else { useICloudForLocalHome() }
                }
                .disabled(model.busy || isCopyingRetainedHome)
                .accessibilityIdentifier(opensICloudHomes
                    ? "shopping.home.openICloud" : "shopping.home.useICloud")
                if model.operation == .connecting || isCopyingRetainedHome {
                    ProgressView(opensICloudHomes && !isCopyingRetainedHome ? "Opening iCloud Homes…" : "Copying home…")
                        .accessibilityIdentifier("shopping.home.copyingToICloud")
                }
            } footer: {
                Text(opensICloudHomes ? "Your home stays on this iPhone."
                    : "Copies this home to iCloud without In cart status. Your local home stays saved.")
            }
            if let connectionError = model.message(.connection) {
                Section { Text(connectionError).foregroundStyle(.red) }
            }
            if let failure = bootstrap.retainedCopyFailure {
                Section {
                    Text(failure).foregroundStyle(.red)
                        .accessibilityIdentifier("shopping.home.copyError")
                }
            } else if let error = bootstrap.homeSetupError {
                Section { Text(error.localizedDescription).foregroundStyle(.red) }
            }
            if model.hasDeletionAction {
                Section {
                    Button("Delete Home", role: .destructive) { Task { await model.prepareDeletion() } }
                        .disabled(!model.canDelete)
                        .accessibilityIdentifier("shopping.home.delete")
                }
            }
            if let deletionStatus = model.deletionStatus,
               !deletionStatus.completed || StagedHomeOperationText.deletion(deletionStatus.stage) != nil {
                Section {
                    if let text = StagedHomeOperationText.deletion(deletionStatus.stage) {
                        Text(text)
                            .accessibilityIdentifier("shopping.home.deletionStatus")
                    }
                    Button("Check Deletion") { Task { await model.checkDeletion() } }
                        .disabled(model.busy)
                        .accessibilityIdentifier("shopping.home.checkDeletion")
                }
            }
            if let deletionError = model.message(.deletion) {
                Section {
                    Text(deletionError).foregroundStyle(.red)
                        .accessibilityIdentifier("shopping.home.deletionError")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Home Settings")
        .task {
            if presentedLocalStoreIdentifier == nil, case .ready(let ready) = bootstrap.state,
               bootstrap.homeEntry.isLocalStore {
                presentedLocalStoreIdentifier = ready.persistence.primaryStore?.identifier
                presentedLocalPresentationID = ready.presentation.id
            }
            model.attach(bootstrap.localHomeDeletionActions(), unfinished: unfinishedDeletion)
        }
        .onChange(of: openedAccountPresentationID) { _, id in
            if id != nil { dismiss() }
        }
        .sheet(isPresented: $showingNameEditor) {
            VStack(spacing: 0) {
                ManagementNameEditor(title: "Rename home", name: $name, fieldTitle: "Home name",
                    fieldIdentifier: "shopping.home.nameEditor", saveLabel: "Save home name",
                    initiallyFocused: true,
                    unavailableMessage: "This home is not currently writable. Your draft is retained.",
                    available: canRename, busy: model.busy,
                    onSave: { Task { await renameLocalHome() } },
                    onCancel: { showingNameEditor = false }, draftIdentity: "local-home-name")
                if let renameError = model.message(.homeName) { Text(renameError).foregroundStyle(.red).padding() }
            }
        }
        .alert("Delete “\(model.confirmation?.homeName ?? bootstrap.homeEntry.currentHomeName ?? "Home")”?",
               isPresented: Binding(
                get: { model.confirmation != nil },
                // Confirmation owns a captured command until the button consumes it.
                set: { _ in }
               )) {
            if let command = model.confirmation {
                Button("Delete Home", role: .destructive) { Task { await model.confirmDeletion(command) } }
                    .accessibilityIdentifier("shopping.home.confirmDelete")
            }
            Button("Cancel", role: .cancel) { model.cancelDeletion() }
                .accessibilityIdentifier("shopping.home.cancelDelete")
        } message: {
            Text("Deletes its list, catalog, and settings. This can’t be undone.")
        }
    }

    /// The durable record outlives this screen, so a pending check survives navigation.
    private var unfinishedDeletion: HomeDeletionStatus? {
        guard case .ready(let ready) = bootstrap.state, let householdID = ready.householdID,
              let listID = ready.listID, let store = ready.persistence.primaryStore?.identifier else { return nil }
        return HomeDeletionFlow.unfinished(in: bootstrap.homeDeletionStatuses, storeIdentifier: store,
            householdID: householdID, listID: listID)
    }

    private func openICloudHomes() {
        Task { await model.connect { try await bootstrap.homeEntryCommands.connectBackToAccount() } }
    }

    private func useICloudForRetainedHome() {
        guard !isCopyingRetainedHome else { return }
        Task { await model.connect { try await bootstrap.homeEntryCommands.useICloudForRetainedLocalHome() } }
    }

    private func useICloudForLocalHome() {
        Task { await model.connect { try await bootstrap.homeEntryCommands.useICloudForLocalHome() } }
    }

    private func renameLocalHome() async {
        guard canRename, let presentedLocalPresentationID else { return }
        let saved = await model.rename {
            try await bootstrap.renameLocalHome(name: name, presentedBy: presentedLocalPresentationID)
        }
        if saved { showingNameEditor = false }
    }
}

#Preview {
    let bootstrap = PersistenceBootstrap(preloadedPreviewEnvironment: try! ShoppingPreviewFixtures.make(.populated))
    NavigationStack { LocalHomeSettingsView(bootstrap: bootstrap) }
        .environmentObject(bootstrap)
}
