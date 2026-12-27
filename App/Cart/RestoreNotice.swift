import ShoppingCore
#if DEBUG
import ShoppingFixtures
#endif
import ShoppingStore
import SwiftUI

/// Says that another member's change replaced a value I set, and offers to put mine back.
/// It stays until `Restore` or `Dismiss`.
struct RestoreNotice: View {
    let notice: Notice

    @Environment(HomeState.self) private var state
    @State private var refusal: Refusal?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("\(changedBy) changed \(subject); your \(detail) wasn’t kept", systemImage: "arrow.triangle.2.circlepath")
            HStack(spacing: 12) {
                Button("Restore", action: restore)
                Button("Dismiss") { state.dismiss(notice) }
            }
            .buttonStyle(.bordered)
        }
        .refusalAlert($refusal)
    }

    private func restore() {
        do {
            try state.restore(notice)
        } catch {
            refusal = error
        }
    }

    private var overwrite: Overwrite { notice.overwrite }

    /// The typed name of the member whose change won, when iCloud said who it was.
    private var changedBy: String {
        notice.by.flatMap { state.home.members[$0]?.name } ?? "Someone"
    }

    /// The name of the record the change was to, as it is now.
    private var subject: String {
        let home = state.home
        let id = overwrite.recordID
        let name: String? = switch overwrite.kind {
        case .item: home.items[id]?.name
        case .store: home.stores[id]?.name
        case .category: home.categories[id]?.name
        case .person: home.people[id]?.name
        case .member: home.members[id]?.name
        case .cart, .home: nil
        }
        return name ?? "an item"
    }

    /// What was not kept, from the field's name in the record.
    private var detail: String {
        switch overwrite.path.last {
        case "quantity": "quantity"
        case "note": "note"
        case "personRef": "person"
        case "name": "name"
        case "categoryRef": "category"
        case "storeRefs": "stores"
        case "order": "order"
        default: "change"
        }
    }
}

#if DEBUG
#Preview {
    List {
        ForEach(CartPreview.overwrites, id: \.path) { overwrite in
            RestoreNotice(notice: Notice(overwrite: overwrite, by: Fixture.alexID))
        }
    }
    .environment(CartPreview.overwritten)
}
#endif
