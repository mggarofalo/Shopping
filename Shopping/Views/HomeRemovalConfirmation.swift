import SwiftUI

private struct HomeRemovalConfirmation: ViewModifier {
    @ObservedObject var model: HomeDetailsModel
    var invitedName: String?
    var enabled: Bool

    func body(content: Content) -> some View {
        let prompt = model.removalConfirmation.map { MembershipRemovalPrompt(confirmation: $0,
            members: model.snapshot?.members ?? [], invitedName: invitedName) }
        content.alert(prompt?.title ?? "", isPresented: Binding(
            get: { enabled && model.removalConfirmation != nil }, set: { _ in }
        )) {
            if let confirmation = model.removalConfirmation, let prompt {
                Button(prompt.action, role: .destructive) { Task { await model.confirmRemoval(confirmation) } }
                    .disabled(!model.canManageMembers)
                    .accessibilityIdentifier("shopping.home.confirmRemoval")
            }
            Button(prompt?.dismissAction ?? "Cancel", role: .cancel) { model.cancelRemoval() }
                .accessibilityIdentifier("shopping.home.cancelRemoval")
        } message: {
            if let message = prompt?.message { Text(message) }
        }
    }
}

extension View {
    /// The one Home share sheet. Each source reports its outcome to the model that opened it.
    func homeDeliverySheet(_ item: Binding<HomeActivity.DeliveryItem?>, details: HomeDetailsModel,
                           invitations: HomeNamedInvitationsModel, onDismiss: (() -> Void)? = nil) -> some View {
        sheet(item: item, onDismiss: onDismiss) { item in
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
    }

    func homeRemovalConfirmation(model: HomeDetailsModel, invitedName: String? = nil, enabled: Bool = true) -> some View {
        modifier(HomeRemovalConfirmation(model: model, invitedName: invitedName, enabled: enabled))
    }
}

enum HomeInvitationPreview {
    static var scope: ActiveHomeScope {
        let session = try! ShopperSession.authenticated(containerIdentifier: "iCloud.preview", environment: "Development", accountRecordName: "preview")
        return ActiveHomeScope(session: session, graph: HomeGraphIdentity(storeIdentifier: "preview", rootURI: "preview", householdID: UUID(), listID: UUID()))
    }
    static var actions: HomeDetailsActions {
        HomeDetailsActions(refresh: { throw HomeMembershipError.shareUnavailable }, pending: { nil },
            invite: { _ in throw HomeMembershipError.shareUnavailable }, resend: { _ in throw HomeMembershipError.shareUnavailable },
            acknowledge: { _ in }, rename: { _ in })
    }
}
