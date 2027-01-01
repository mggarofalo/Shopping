import ShoppingCore
import ShoppingStore
import SwiftUI

/// Settings' rows for the Home in iCloud. With none: create one, or join one from a copied
/// link. With one: its members, and inviting, removing and leaving.
struct SharingSection: View {
    @Environment(HomeState.self) private var state
    @Environment(Invitations.self) private var invitations

    var body: some View {
        Section(state.role == nil ? "" : "Members") {
            if let trouble = state.syncStatus.trouble {
                Label(trouble, systemImage: "exclamationmark.icloud").foregroundStyle(.secondary)
            }
            switch state.role {
            case nil:
                NavigationLink {
                    CreateHomeView()
                } label: {
                    Label("Create Home", systemImage: "house")
                }
                .disabled(invitations.isJoining)
                LabeledContent {
                    if invitations.isJoining {
                        ProgressView()
                    } else {
                        // A copied link is a URL from some apps and plain text from others.
                        PasteButton(supportedContentTypes: [.url, .plainText]) { items in
                            guard let item = items.first else { return }
                            _ = item.loadObject(ofClass: String.self) { text, _ in
                                guard let link = text.flatMap({ URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }) else { return }
                                Task { @MainActor in invitations.open(.link(link)) }
                            }
                        }
                        .labelStyle(.iconOnly)
                        .buttonBorderShape(.capsule)
                    }
                } label: {
                    Label("Join with a link", systemImage: "link")
                }
            case .owner:
                ForEach(state.members) { MemberRowView(member: $0, canRemove: !$0.isMe) }
                InviteRow()
            case .member:
                ForEach(state.members) { MemberRowView(member: $0, canRemove: false) }
                LeaveRow()
            }
        }
    }
}

/// One member: the typed name, then whether it is me, the owner, or still only invited.
/// The owner swipes to cancel an invitation, which nobody has taken up, at once, or to
/// remove a member, and confirms that.
private struct MemberRowView: View {
    let member: MemberRow
    let canRemove: Bool

    @Environment(HomeState.self) private var state
    @State private var isConfirming = false
    @State private var failure: SharingFailure?

    var body: some View {
        LabeledContent(member.name, value: marks)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(member.name)
            .accessibilityValue(marks)
            .swipeActions(edge: .trailing, allowsFullSwipe: !member.joined) {
                if canRemove, member.joined {
                    Button("Remove \(member.name)", systemImage: "person.badge.minus") { isConfirming = true }.tint(.red)
                } else if canRemove {
                    Button("Cancel the invitation for \(member.name)", systemImage: "xmark", role: .destructive, action: remove)
                }
            }
            .confirmationDialog("", isPresented: $isConfirming) {
                Button("Remove \(member.name)", role: .destructive, action: remove)
            }
            .sharingFailureAlert($failure)
    }

    private var marks: String {
        [member.isMe ? "Me" : nil, member.isOwner ? "Owner" : nil, member.joined ? nil : "Invited"]
            .compactMap(\.self).joined(separator: " · ")
    }

    private func remove() {
        let trouble = member.joined
            ? "\(member.name) could not be removed"
            : "The invitation for \(member.name) could not be cancelled"
        Task {
            do {
                try await state.remove(member: member.id)
            } catch {
                failure = SharingFailure(trouble, error)
            }
        }
    }
}

/// The owner types a name and presses Return; when iCloud has made the link, the share
/// sheet opens with it.
private struct InviteRow: View {
    @Environment(HomeState.self) private var state
    @State private var name = ""
    @State private var isInviting = false
    @State private var link: URL?
    @State private var failure: SharingFailure?

    var body: some View {
        HStack {
            AddField(placeholder: "Invite by name", text: $name, borderStyle: .none, submit: invite)
            if isInviting { ProgressView() }
        }
        .sheet(isPresented: $link.isPresent()) {
            if let link { ShareSheet(url: link) { self.link = nil }.presentationDetents([.medium, .large]) }
        }
        .sharingFailureAlert($failure)
    }

    /// Return in the field. The keyboard goes away either way: the share sheet is next.
    private func invite() -> Bool {
        guard !isInviting, !name.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        isInviting = true
        Task {
            do {
                link = try await state.invite(name: name)
                name = ""
            } catch {
                failure = SharingFailure("The invitation could not be made", error)
            }
            isInviting = false
        }
        return false
    }
}

/// A member who is not the owner leaves, after confirming.
private struct LeaveRow: View {
    @Environment(HomeState.self) private var state
    @State private var isConfirming = false
    @State private var failure: SharingFailure?

    var body: some View {
        Button("Leave Home", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { isConfirming = true }
            .confirmationDialog("", isPresented: $isConfirming) {
                Button("Leave Home", role: .destructive, action: leave)
            }
            .sharingFailureAlert($failure)
    }

    private func leave() {
        Task {
            do {
                try await state.leave()
            } catch {
                failure = SharingFailure("Could not leave the Home", error)
            }
        }
    }
}

#Preview("No Home in iCloud") {
    NavigationStack { Form { SharingSection() } }.previewHome().environment(Invitations())
}
