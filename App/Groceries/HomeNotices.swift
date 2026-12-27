import ShoppingStore
import SwiftUI

/// What the top of the list asks or says when the Home needs the shopper: which invited
/// member they are, and values of theirs that someone else's change replaced. Both stay
/// until answered. They are rows of the list, so nothing is presented.
struct HomeNotices: View {
    @Environment(HomeState.self) private var state

    var body: some View {
        if !state.unclaimed.isEmpty {
            Section("Which one are you?") {
                ForEach(state.unclaimed) { member in
                    Button(member.name) { state.claim(member: member.id) }
                }
            }
        }
        if !state.notices.isEmpty {
            Section {
                ForEach(state.notices) { RestoreNotice(notice: $0) }
            }
        }
    }
}

extension HomeState {
    /// Whether the top of the list has something to say, so an empty list does not cover it.
    var hasNotices: Bool { !unclaimed.isEmpty || !notices.isEmpty }
}
