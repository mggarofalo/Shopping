import SwiftUI

struct HomeDetailsView: View {
    @StateObject private var model: HomeDetailsModel
    @StateObject private var invitations: HomeNamedInvitationsModel
    @State private var selectedInvitation: HomeInvitationRoute?
    @State private var preparedInvitation: UUID?
    @State private var showingSharingStatus = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var bootstrap: PersistenceBootstrap
    @State private var name = ""
    let initialName: String
    let initialAccess: HomeCandidate.Access?

    init(scope: ActiveHomeScope, name: String, actions: HomeDetailsActions, access: HomeCandidate.Access? = nil) {
        initialName = name
        initialAccess = access
        // Both models share one command lock, presentation and visible failure.
        let activity = HomeActivity()
        _model = StateObject(wrappedValue: HomeDetailsModel(scope: scope, actions: actions, initialAccess: access,
            activity: activity))
        _invitations = StateObject(wrappedValue: HomeNamedInvitationsModel(scope: scope,
            actions: actions.namedInvitations, activity: activity))
    }

    private var homeName: String { model.snapshot?.homeName ?? initialName }
    /// The Homes list's label for this home, so same-named homes stay distinct
    /// in the title and confirmations. The rename field keeps the plain name.
    private func labelled(_ name: String) -> String {
        bootstrap.homeEntry.labelledName(name, for: model.scope.graph)
    }
    private var canEditName: Bool {
        model.snapshot?.canEditName ?? (initialAccess == .owner || initialAccess == .contributor)
    }
    private var cloudNeedsAttention: Bool {
        bootstrap.homeSharingStatus(for: model.scope).activity.needsAttention
    }
    private var cloudIsWorking: Bool {
        bootstrap.cloudStatus.isWorking || bootstrap.homeSharingStatus(for: model.scope).activity.showsProgress
    }
    private var supportsLinks: Bool { if #available(iOS 18.0, *) { true } else { false } }
    private var activity: HomeActivity { model.activity }
    private var showsInvitations: Bool {
        guard model.showsMembers else { return false }
        guard let snapshot = model.snapshot else { return initialAccess == .owner }
        return snapshot.canInvite
    }
    private var showsLeave: Bool {
        guard let snapshot = model.snapshot else { return false }
        return snapshot.access != .owner && snapshot.source == .server
    }
    private var deletionStageText: String? {
        model.deletionStatus.flatMap { StagedHomeOperationText.deletion($0.stage) }
    }
    private var showsDelete: Bool { model.snapshot?.access == .owner && model.hasDeletionAction }
    /// Sections shown now; feedback for a hidden section falls back to Members.
    private var shownSections: Set<HomeActivity.DetailsSection> {
        var shown: Set<HomeActivity.DetailsSection> = [.members]
        if showsInvitations { shown.insert(.invitations) }
        if showsLeave { shown.insert(.leave) }
        if deletionStageText != nil || showsDelete { shown.insert(.deletion) }
        return shown
    }

    var body: some View {
        List {
            Section {
                if let snapshot = model.snapshot {
                    if model.showsMembers {
                        if snapshot.source == .localUnshared {
                            HomeMemberRow(member: HomeMember(id: "local-owner", name: nil, role: .owner,
                                acceptance: .accepted, isCurrentUser: true, canResend: false)) { EmptyView() }
                        }
                        ForEach(snapshot.members.filter { $0.acceptance != .pending }) { member in
                            HomeMemberRow(member: member, hasActions: hasActions(member, in: snapshot)) {
                                memberActions(member, in: snapshot)
                            }
                            if let record = invitations.records.first(where: { $0.participantIDs.contains(member.id) }),
                               member.name != record.name && member.email != record.name {
                                Text("Invited as \(record.name)").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if !model.isCurrent && !model.busy && !snapshot.removals.contains(where: { !$0.isComplete }) {
                        Button("Check members again") { Task { await model.refresh() } }
                    }
                }
                commandFeedback(in: .members)
            } header: {
                Text("Members").accessibilityIdentifier("shopping.home.membersHeading")
            }
            // Invitations name the home's invitees; a revoked or retired presentation hides them with its members.
            if showsInvitations { invitationSection }
            if let snapshot = model.snapshot {
                if snapshot.access == .owner && snapshot.source == .server {
                    let pendingRemovals = snapshot.removals.filter { !$0.isComplete }
                    if !pendingRemovals.isEmpty {
                        Section {
                            Text("Sharing changes pending")
                            if pendingRemovals.contains(where: \.needsRetry) {
                                Button("Retry recorded removals") { Task { await model.retryRemovals() } }
                                    .disabled(!model.canManageMembers)
                                    .accessibilityIdentifier("shopping.home.retryRemovals")
                            } else {
                                Button("Check members again") { Task { await model.refresh() } }
                                    .disabled(model.busy)
                            }
                        }
                    }
                }

            }
            if let status = model.leaveStatus, let text = StagedHomeOperationText.leave(status.stage) {
                Text(text)
                    .accessibilityIdentifier("shopping.home.leaveStatus")
            }
            if let text = deletionStageText {
                Section {
                    Text(text)
                        .accessibilityIdentifier("shopping.home.deletionStatus")
                    Button("Check Deletion") { Task { await model.retryDeletion() } }
                        .disabled(model.busy)
                        .accessibilityIdentifier("shopping.home.checkDeletion")
                    commandFeedback(in: .deletion)
                }
            }
            sharingSection
            if showsLeave {
                Section {
                    Button("Leave Home", role: .destructive) {
                        Task { await model.prepareLeave() }
                    }
                    .disabled(!model.canLeave)
                    .accessibilityIdentifier("shopping.home.leave")
                    commandFeedback(in: .leave)
                }
            }
            if showsDelete {
                Section {
                    Button("Delete Home", role: .destructive) {
                        Task { await model.prepareDeletion() }
                    }
                    .disabled(!model.canDelete)
                    .accessibilityIdentifier("shopping.home.delete")
                    if deletionStageText == nil { commandFeedback(in: .deletion) }
                }
            }
        }
        .navigationTitle(labelled(homeName))
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if canEditName {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        name = homeName
                        activity.clearFailure(in: [.homeName])
                        activity.request(.homeNameEditor)
                    } label: {
                        Label("Rename home", systemImage: "pencil")
                    }
                    .accessibilityLabel("Rename \(homeName)")
                    .accessibilityIdentifier("shopping.home.rename")
                }
            }
        }
        .refreshable { await refresh() }
        .task { model.activate(); invitations.activate(); await refresh() }
        .onDisappear {
            if selectedInvitation == nil && !showingSharingStatus {
                model.retire()
                invitations.retire()
            }
        }
        .onChange(of: bootstrap.homeDeletionStatuses.contains(where: {
            $0.completed && $0.command.graph == model.scope.graph
        })) { _, deleted in
            if deleted && bootstrap.homeEntry.root != .noHomes { dismiss() }
        }
        .onChange(of: bootstrap.homeEntry.root) { _, root in
            if root != .activeHome(model.scope) { model.retire(); invitations.retire() }
        }
        .navigationDestination(item: $selectedInvitation) { route in
            HomeInvitationDetailView(route: route, invitations: invitations, details: model)
        }
        .navigationDestination(isPresented: $showingSharingStatus) { HomeSharingStatusView(scope: model.scope) }
        .sheet(isPresented: activity.isPresenting(.invitationName(nil)), onDismiss: {
            if let id = preparedInvitation, model.showsMembers { selectedInvitation = .named(id) }
            preparedInvitation = nil
        }) {
            HomeInvitationNameView(invitations: invitations, details: model) { record in
                preparedInvitation = record.id
                activity.dismiss(.invitationName(nil))
                Task { await model.refresh() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refresh() } }
        }
        .alert("Inviting requires iOS 18 or later.", isPresented: activity.isPresenting(.inviteRequirement)) {
            Button("OK", role: .cancel) {}
        }
        // Any source: a named share that finishes after its detail view was popped
        // still presents here instead of being left with no sheet bound to it.
        .homeDeliverySheet(selectedInvitation == nil ? activity.delivery { _ in true } : .constant(nil),
            details: model, invitations: invitations, onDismiss: { Task { await model.refresh() } })
        .homeRemovalConfirmation(model: model, enabled: selectedInvitation == nil)
        .alert("Leave “\(labelled(model.leaveConfirmation?.homeName ?? homeName))”?", isPresented: Binding(
            get: { model.leaveConfirmation != nil },
            // The confirm task consumes the captured command before suspending.
            // Automatic alert dismissal must not clear it first.
            set: { _ in }
        )) {
            if let command = model.leaveConfirmation {
                Button("Leave Home", role: .destructive) { Task { await model.confirmLeave(command) } }
                    .disabled(!model.canLeave)
                    .accessibilityIdentifier("shopping.home.confirmLeave")
            }
            Button("Cancel", role: .cancel) { model.cancelLeave() }
                .accessibilityIdentifier("shopping.home.cancelLeave")
        } message: {
            Text(HomeDetailsModel.leaveMessage(for: model.leaveConfirmation))
        }
        .alert("Delete “\(labelled(model.deletionConfirmation?.homeName ?? homeName))”?", isPresented: Binding(
            get: { model.deletionConfirmation != nil },
            // The prepared command stays captured until confirmation consumes it.
            set: { _ in }
        )) {
            if let command = model.deletionConfirmation {
                Button("Delete Home", role: .destructive) { Task { await model.confirmDeletion(command) } }
                    .disabled(!model.canDelete)
                    .accessibilityIdentifier("shopping.home.confirmDelete")
            }
            Button("Cancel", role: .cancel) { model.cancelDeletion() }
                .accessibilityIdentifier("shopping.home.cancelDelete")
        } message: {
            Text("Deletes its list, catalog, and settings for everyone. This can’t be undone.")
        }
        .sheet(isPresented: activity.isPresenting(.homeNameEditor)) {
            VStack(spacing: 0) {
                ManagementNameEditor(title: "Rename home", name: $name, fieldTitle: "Home name",
                    fieldIdentifier: "shopping.home.nameEditor", saveLabel: "Save home name",
                    initiallyFocused: true, unavailableMessage: "This home is not currently writable. Your draft is retained.",
                    available: canEditName, busy: model.busy,
                    onSave: { Task { if await model.rename(name) { activity.dismiss(.homeNameEditor) } } },
                    onCancel: { activity.dismiss(.homeNameEditor) }, draftIdentity: "home-name")
                if let error = activity.message(in: [.homeName]) { Text(error).foregroundStyle(.red).padding() }
            }
        }
    }

    private var sharingSection: some View {
        Section("Sharing") {
            Label {
                Text(cloudNeedsAttention ? "Sharing needs attention" : cloudIsWorking ? "iCloud activity" : "iCloud")
            } icon: {
                Image(systemName: cloudNeedsAttention ? "exclamationmark.icloud" : "icloud")
                    .foregroundStyle(cloudNeedsAttention ? Color.orange : Color.accentColor)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("shopping.home.cloudStatus")

            Button { showingSharingStatus = true } label: {
                HStack {
                    Text("Sharing details").foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
            }
            .accessibilityIdentifier("shopping.home.sharingStatus")

            if let error = model.refreshError {
                Text(error).foregroundStyle(.secondary)
                Button("Check again") { Task { await refresh() } }
            }
        }
    }

    /// A command's progress and failure, in the section holding its button (SHOPPING-417).
    @ViewBuilder
    private func commandFeedback(in section: HomeActivity.DetailsSection) -> some View {
        let shown = shownSections
        let belongs = { (scope: HomeActivity.FailureScope) in
            scope.detailsSection == section || (section == .members && !shown.contains(scope.detailsSection))
        }
        if let operation = model.operation, belongs(operation.failureScope) {
            ProgressView(operation.label).accessibilityIdentifier("shopping.home.progress")
        }
        if let operation = invitations.operation, belongs(operation.failureScope) {
            ProgressView(operation.label).accessibilityIdentifier("shopping.home.invitation.progress")
        }
        // The rename sheet shows its own failure.
        if let failure = activity.failure, failure.scope != .homeName,
           HomeDetailsModel.failureScopes.contains(failure.scope), belongs(failure.scope) {
            Text(failure.message).foregroundStyle(.red).accessibilityIdentifier("shopping.home.error")
            if model.snapshot == nil {
                Button("Check members again") { Task { await model.refresh() } }.disabled(model.busy)
            }
        }
    }

    private func refresh() async {
        async let members: Void = model.refresh()
        if model.snapshot?.canInvite ?? (initialAccess == .owner) { await invitations.refresh() }
        await members
        if model.snapshot?.canInvite == true { await invitations.refresh() }
    }

    private var invitationSection: some View {
        Section {
            ForEach(invitations.records.filter { !$0.isTerminal }) { record in
                Button { selectedInvitation = .named(record.id) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(record.name).foregroundStyle(.primary)
                            Text(HomeInvitationPresentation(record: record, snapshot: model.snapshot).status)
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                    }
                }
                .accessibilityIdentifier("shopping.home.invitation.row.\(record.id)")
            }
            ForEach((model.snapshot?.members ?? []).filter { member in
                member.acceptance == .pending && !invitations.records.contains { $0.participantIDs.contains(member.id) }
            }) { member in
                Button { selectedInvitation = .legacy(member.id) } label: {
                    LabeledContent("Unnamed invitation", value: "Review")
                }
                .accessibilityIdentifier("shopping.home.invitation.legacy.\(member.id)")
            }
            if let pending = model.pending,
               !invitations.records.contains(where: { $0.participantIDs.contains(pending.participantID) }),
               model.snapshot?.members.contains(where: { $0.id == pending.participantID }) != true {
                pendingInvitationRow(participantID: pending.participantID)
            } else if model.needsPreparationRetry && invitations.records.isEmpty {
                pendingInvitationRow(participantID: "preparing")
            }
            if supportsLinks {
                Button("Invite someone", systemImage: "person.badge.plus") { invite() }
                    .accessibilityIdentifier("shopping.home.invite")
            } else { Text("Inviting someone requires iOS 18 or later.").foregroundStyle(.secondary) }
            if let error = invitations.refreshError { Text(error).foregroundStyle(.secondary) }
            commandFeedback(in: .invitations)
        } header: { Text("Invitations") } footer: { Text("Each invitation is for one person.") }
    }

    private func invite() {
        guard supportsLinks else {
            activity.request(.inviteRequirement)
            return
        }
        if invitations.available { activity.request(.invitationName(nil)) }
        else { Task { await model.invite() } }
    }

    private func hasActions(_ member: HomeMember, in snapshot: HomeMembershipSnapshot) -> Bool {
        snapshot.access == .owner && !member.isCurrentUser && member.role != .owner
    }

    @ViewBuilder
    private func memberActions(_ member: HomeMember, in snapshot: HomeMembershipSnapshot) -> some View {
        if model.pending?.participantID == member.id {
            continueInvitationButton
            cancelInvitationButton
        } else {
            if snapshot.canResend(member) && supportsLinks {
                Button("Share invitation again") { Task { await model.resend(member.id) } }
                    .disabled(!model.canInvite)
                    .accessibilityIdentifier("shopping.home.resend.\(member.id)")
            }
            if hasActions(member, in: snapshot) {
                Button(member.acceptance == .pending ? "Cancel invitation" : "Remove contributor", role: .destructive) {
                    Task { await model.prepareRemoval(.removeMember, participantID: member.id) }
                }
                .disabled(!model.canManageMembers)
                .accessibilityIdentifier("shopping.home.remove.\(member.id)")
            }
        }
    }

    private func pendingInvitationRow(participantID: String) -> some View {
        HStack {
            Text(model.needsPreparationRetry ? "Sharing preparation interrupted" : "Invitation pending")
                .accessibilityIdentifier("shopping.home.pendingInvitation")
            Spacer()
            Menu {
                continueInvitationButton
                if model.pending != nil { cancelInvitationButton }
            } label: {
                Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Invitation actions")
            .accessibilityIdentifier("shopping.home.memberActions.\(participantID)")
        }
    }

    private var continueInvitationButton: some View {
        Button(!model.isCurrent ? "Check members again" : model.needsPreparationRetry ? "Retry sharing preparation" : "Continue invitation") {
            guard supportsLinks else {
                activity.request(.inviteRequirement)
                return
            }
            Task {
                if model.isCurrent { await model.invite(retryPreparation: model.needsPreparationRetry) }
                else { await model.refresh() }
            }
        }
        .disabled(model.busy)
        .accessibilityIdentifier("shopping.home.continueInvitation")
    }

    private var cancelInvitationButton: some View {
        Button("Cancel invitation", role: .destructive) {
            Task { await model.prepareRemoval(.cancelInvitation) }
        }
        .disabled(!model.canManageMembers)
        .accessibilityIdentifier("shopping.home.cancelInvitation")
    }

    private var removalPrompt: MembershipRemovalPrompt? {
        guard let confirmation = model.removalConfirmation else { return nil }
        return MembershipRemovalPrompt(confirmation: confirmation, members: model.snapshot?.members ?? [])
    }
}

struct MembershipRemovalPrompt {
    let title: String
    let action: String
    let dismissAction: String
    let message: String?

    init(confirmation: HomeMembershipRemovalConfirmation, members: [HomeMember], invitedName: String? = nil) {
        let isPending = confirmation.removal.purpose == .cancelInvitation ||
            (confirmation.removal.purpose == .removeMember && members.contains {
                confirmation.removal.participantIDs.contains($0.id) && $0.acceptance == .pending
            })
        if isPending {
            let invitedPerson = members.first { confirmation.removal.participantIDs.contains($0.id) }
            let name = [invitedName, invitedPerson?.name, invitedPerson?.email]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty }
            title = name.map { "Cancel invitation to “\($0)”?" } ?? "Cancel invitation?"
            action = "Cancel Invitation"
            dismissAction = "Keep Invitation"
            message = "This link will no longer let someone join."
        } else if confirmation.removal.purpose == .removeMember {
            let name = confirmation.memberNames.first
            title = name.map { "Remove “\($0)”?" } ?? "Remove member?"
            action = "Remove Member"
            dismissAction = "Cancel"
            message = "They’ll lose access to “\(confirmation.homeName)”."
        } else {
            title = "Remove access?"
            action = "Remove Access"
            dismissAction = "Cancel"
            message = "Other people will lose access to “\(confirmation.homeName)”."
        }
    }
}

#Preview {
    let bootstrap = PersistenceBootstrap(preloadedPreviewEnvironment: try! ShoppingPreviewFixtures.make(.populated))
    let session = try! ShopperSession.authenticated(containerIdentifier: "iCloud.preview", environment: "Development", accountRecordName: "preview")
    let scope = ActiveHomeScope(session: session, graph: HomeGraphIdentity(storeIdentifier: "preview", rootURI: "preview", householdID: UUID(), listID: UUID()))
    let snapshot = HomeMembershipSnapshot(scope: scope, share: nil, homeName: "Our home", access: .owner,
        currentParticipantID: nil, members: [], changeTag: nil, observedAt: Date(), source: .localUnshared)
    NavigationStack {
        HomeDetailsView(scope: scope, name: "Our home", actions: HomeDetailsActions(
            refresh: { snapshot }, pending: { nil }, invite: { _ in throw HomeMembershipError.shareUnavailable },
            resend: { _ in throw HomeMembershipError.shareUnavailable }, acknowledge: { _ in }, rename: { _ in }))
    }.environmentObject(bootstrap)
}
