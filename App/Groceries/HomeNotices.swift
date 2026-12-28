import ShoppingCore
import ShoppingStore
import SwiftUI

/// What the top of the list asks or says when the Home needs the shopper: which invited
/// member they are, values of theirs that someone else's change replaced, and the
/// categories their joining added to the Home. Each stays until answered or dismissed.
/// They are rows of the list, so nothing is presented.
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
                ForEach(state.notices) { notice in
                    if let overwrite = notice.overwrite {
                        RestoreNotice(notice: notice, overwrite: overwrite)
                    } else if let names = notice.addedCategories {
                        LabeledContent("Added categories: \(names.formatted(.list(type: .and, width: .narrow)))") {
                            Button("Dismiss", systemImage: "xmark") { state.dismiss(notice) }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
    }
}

extension HomeState {
    /// Whether the top of the list has something to say, so an empty list does not cover it.
    var hasNotices: Bool { !unclaimed.isEmpty || !notices.isEmpty }
}

#Preview {
    List { HomeNotices() }
        .environment(HomeState(home: Home(name: "Home"), notices: [Notice(addedCategories: ["Bakery", "Pets"])]))
}
