import SwiftUI

struct HomeInvitationDetailView: View {
    let route: HomeInvitationRoute
    @ObservedObject var invitations: HomeNamedInvitationsModel
    @ObservedObject var details: HomeDetailsModel
    @Environment(\.dismiss) private var dismiss

    private var record: HomeInvitationRecord? {
        switch route {
        case .named(let id): return invitations.records.first { $0.id == id }
        case .legacy(let id): return invitations.records.first { $0.participantIDs.contains(id) }
        }
    }
    private var legacyID: String? { if case .legacy(let id) = route { return id }; return nil }
    /// One lock covers both models' commands.
    private var busy: Bool { details.busy }
    private var activity: HomeActivity { details.activity }
    private var nameEditor: HomeActivity.Presentation { .invitationName(route) }
    private var supportsLinks: Bool { if #available(iOS 18.0, *) { return true }; return false }

    var body: some View {
        List {
            if let record {
                namedContent(record)
            } else if let legacyID {
                Section {
                    Text("This invitation hasn’t been named.")
                    Button("Name invitation") { activity.request(nameEditor) }
                        .accessibilityIdentifier("shopping.home.invitation.nameLegacy")
                    if supportsLinks {
                        Button("Share invitation again") { Task { await details.resend(legacyID) } }
                            .disabled(!details.canInvite)
                    }
                    Button("Cancel invitation", role: .destructive) {
                        Task { await details.prepareRemoval(.removeMember, participantID: legacyID) }
                    }
                    .disabled(!details.canManageMembers)
                }
            } else {
                Text("This invitation is no longer available.")
            }
            if details.isRefreshing { ProgressView("Checking members…") }
            if let operation = activity.operation {
                ProgressView(operation.label).accessibilityIdentifier("shopping.home.invitation.progress")
            }
            if let error = activity.message(in: HomeActivity.FailureScope.outsideHomeName) {
                Text(error).foregroundStyle(.red)
                    .accessibilityIdentifier("shopping.home.invitation.error.\(record?.id.uuidString ?? route.id)")
            }
            if let error = invitations.refreshError ?? details.refreshError {
                Section {
                    Text(error).foregroundStyle(.secondary)
                    Button("Check again") { Task { await details.refresh(); await invitations.refresh() } }
                }
            }
        }
        .navigationTitle(record?.name ?? "Invitation")
        .sheet(isPresented: activity.isPresenting(nameEditor)) {
            HomeInvitationNameView(invitations: invitations, details: details, record: record, participantID: legacyID) { _ in
                activity.dismiss(nameEditor)
            }
        }
        .homeRemovalConfirmation(model: details, invitedName: record?.name)
        // One share sheet, whichever model opened it.
        .sheet(item: activity.delivery { _ in true }) { item in
            switch item.source {
            case .namedInvitation:
                HomeInvitationActivityView(delivery: item.delivery, onPresented: {}, onFinished: { completed, error in
                    Task { await invitations.finishedSharing(item.delivery, completed: completed, failure: error) }
                })
            case .membership:
                HomeInvitationActivityView(delivery: item.delivery,
                    onPresented: { Task { await details.presented(item.delivery) } },
                    onFinished: { _, _ in details.dismissDelivery(item.delivery) })
            }
        }
        .task { await invitations.refresh() }
        .onChange(of: details.snapshot) { _, _ in Task { await invitations.refresh() } }
    }

    @ViewBuilder private func namedContent(_ record: HomeInvitationRecord) -> some View {
        let presentation = HomeInvitationPresentation(record: record, snapshot: details.snapshot)
        Section {
            Text(presentation.status).accessibilityIdentifier("shopping.home.invitation.status.\(record.id)")
            if let member = presentation.acceptedMember {
                LabeledContent("Joined as", value: member.label)
            }
            if let date = record.lastHandoffAt {
                LabeledContent("Last share activity") { Text(date, style: .date) }
                Text("Sharing activity doesn’t confirm delivery or that someone read the invitation.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if record.hasConflictingName || record.hasConflictingParticipants {
                Text("More than one invitation was prepared with this name. Review each link and use distinct names.")
                    .foregroundStyle(.secondary)
            }
            Button("Edit invitation name") { activity.request(nameEditor) }
        }
        if presentation.acceptedMember == nil && !record.isTerminal {
            Section {
                if supportsLinks {
                    if presentation.canShare {
                        Button(record.lastHandoffAt == nil ? "Share invitation" : "Share again", systemImage: "square.and.arrow.up") {
                            Task { await invitations.createOrShare(record, share: true); await details.refresh() }
                        }
                        .disabled(busy)
                        .accessibilityIdentifier("shopping.home.invitation.share.\(record.id)")
                    } else if !presentation.cancelling && !record.hasConflictingParticipants {
                        Button(invitations.needsPreparationRetry ? "Retry sharing preparation" : record.participantIDs.isEmpty ? "Create invitation" : "Check invitation") {
                            Task { await invitations.createOrShare(record, share: false); await details.refresh() }
                        }
                        .disabled(busy)
                        .accessibilityIdentifier("shopping.home.invitation.retry.\(record.id)")
                    }
                } else { Text("Sharing invitation links requires iOS 18 or later.") }
            } footer: {
                Text("Anyone with this link can join. One person per link.")
            }
            if record.hasConflictingParticipants {
                conflictingLinks(record)
            } else if !record.participantIDs.isEmpty && !presentation.cancelling {
                Section {
                    Button("Cancel invitation", role: .destructive) {
                        Task { await invitations.prepareCancellation(record) }
                    }
                    .disabled(busy || !details.canManageMembers)
                    .accessibilityIdentifier("shopping.home.invitation.cancel.\(record.id)")
                }
            } else if record.participantIDs.isEmpty {
                Button("Remove draft", role: .destructive) {
                    Task { if await invitations.discard(record) { dismiss() } }
                }
                .disabled(busy)
                .accessibilityIdentifier("shopping.home.invitation.discard.\(record.id)")
            }
        }
    }
    @ViewBuilder private func conflictingLinks(_ record: HomeInvitationRecord) -> some View {
        ForEach(Array(record.participantIDs.sorted().enumerated()), id: \.element) { index, participantID in
            let member = details.snapshot?.members.first { $0.id == participantID }
            let removal = details.snapshot?.removals.first { $0.removal.participantIDs.contains(participantID) }
            Section("Link \(index + 1)") {
                if member?.acceptance == .accepted {
                    Text("Joined as \(member!.label)")
                } else if let removal {
                    Text(!removal.isComplete ? "Cancelling invitation…" : "Invitation cancelled")
                } else {
                    Text(member?.acceptance == .pending ? "Ready to share" : "Awaiting confirmation")
                    if supportsLinks && member?.acceptance == .pending {
                        Button("Share this link") { Task { await details.resend(participantID) } }
                            .disabled(busy)
                    }
                    Button("Cancel this link", role: .destructive) {
                        Task { await invitations.prepareCancellation(record, participantID: participantID) }
                    }
                    .disabled(busy || !details.canManageMembers)
                }
            }
        }
    }

}

#Preview {
    NavigationStack {
        HomeInvitationDetailView(route: .legacy("preview"),
            invitations: HomeNamedInvitationsModel(scope: HomeInvitationPreview.scope, actions: nil),
            details: HomeDetailsModel(scope: HomeInvitationPreview.scope, actions: HomeInvitationPreview.actions))
    }
}
