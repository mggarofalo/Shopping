import SwiftUI

struct WatchShoppingView: View {
    @Bindable var session: WatchShoppingSession
    @Environment(\.scenePhase) private var scenePhase
    @State private var initialLoadCompleted = false
    private let activeRefresh = WatchActiveRefreshCoordinator()

    var body: some View {
        NavigationStack {
            content
                .sheet(item: $session.sheet) { sheet in
                    NavigationStack {
                        switch sheet {
                        case .stores: WatchStoreChooser(session: session)
                        case .checkout(let preview): WatchCheckoutView(session: session, preview: preview)
                        case .result(let result): WatchResultView(result: result)
                        }
                    }
                    .modifier(WatchShoppingNoticePresenter(session: session, inSheet: true))
                }
        }
        .modifier(WatchShoppingNoticePresenter(session: session, inSheet: false))
        .task {
            await session.reload()
            initialLoadCompleted = true
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await activeRefresh.run { await session.reload() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && initialLoadCompleted {
                session.refreshHomeAccess()
                Task { await session.reload() }
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch session.snapshot.availability {
        case .loading:
            ProgressView("Loading groceries")
        case .setupRequired(let message):
            unavailable(title: "Set up Shopping", message: message, symbol: "iphone.and.arrow.forward")
        case .unavailable(let message):
            unavailable(title: "Groceries unavailable", message: message, symbol: "exclamationmark.icloud")
        case .ready:
            if let store = session.snapshot.selectedStore {
                groceries(store: store)
            } else {
                WatchStoreChooser(session: session)
            }
        }
    }

    private func unavailable(title: String, message: String, symbol: String) -> some View {
        List {
            Label(title, systemImage: symbol).font(.headline)
            Text(message).font(.footnote)
            Button("Try again") { Task { await session.retry() } }
                .disabled(session.isBusy)
        }
        .listStyle(.plain)
    }

    private func groceries(store: WatchStore) -> some View {
        List {
            WatchHomeScopeLabel(name: session.snapshot.homeName, identifier: "watch.home.groceries")
            HStack(spacing: 4) {
                Button { session.sheet = .stores } label: {
                    HStack(spacing: 4) {
                        Text(store.name).font(.headline).lineLimit(1)
                        Image(systemName: "arrow.triangle.2.circlepath").font(.caption)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityLabel("Change store, \(store.name)")
                .accessibilityIdentifier("watch.store.switch")
                WatchSyncStatusButton(session: session)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8))
            .listRowBackground(Color.clear)
            if session.snapshot.grocerySections.isEmpty {
                Text(session.snapshot.groceriesUnavailableReason ?? "Nothing to get here").foregroundStyle(.secondary)
            }
            WatchItemSections(session: session, sections: session.snapshot.grocerySections)
        }
        .listStyle(.plain)
        .listSectionSpacing(0)
        .environment(\.defaultMinListRowHeight, 44)
        .safeAreaInset(edge: .bottom, spacing: 4) {
            HStack(spacing: 6) {
                cartLink
                WatchCheckoutButton(session: session)
            }
            .buttonStyle(WatchCompactButtonStyle())
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
            .background(.background)
        }
        // Extend the inset to the screen edge; watchOS otherwise places it above
        // the curved-screen content safe area. The inset still reserves row space.
        .ignoresSafeArea(.container, edges: .bottom)
    }

    private var cartLink: some View {
        NavigationLink { WatchCartView(session: session) } label: {
            Text("View cart").font(.caption2).frame(maxWidth: .infinity)
        }
        .accessibilityLabel("View cart, \(session.snapshot.cartCountText)")
        .accessibilityIdentifier("watch.cart.open")
    }

}

private struct WatchShoppingNoticePresenter: ViewModifier {
    let session: WatchShoppingSession
    let inSheet: Bool

    func body(content: Content) -> some View {
        content.alert(session.notice?.title ?? "", isPresented: Binding(
            get: { session.notice != nil && (session.sheet != nil) == inSheet },
            set: { if !$0 { session.dismissNotice() } }
        )) {
            if session.hasUnconfirmedEdits {
                Button("Check cart") { Task { await session.reload() } }
            }
            Button("OK", role: .cancel) { session.acknowledgeNotice() }
        } message: { Text(session.notice?.message ?? "") }
    }
}

#if DEBUG
#Preview("Shopping") { WatchShoppingView(session: WatchShoppingSession(service: WatchPreviewService())) }
#Preview("Large text") {
    WatchShoppingView(session: WatchShoppingSession(service: WatchPreviewService(scenario: "longNames")))
        .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Not set up") { WatchShoppingView(session: WatchShoppingSession(service: UnavailableWatchShoppingService())) }
#Preview("Empty") { WatchShoppingView(session: WatchShoppingSession(service: WatchPreviewService(scenario: "empty"))) }
#Preview("Loading") { ProgressView("Loading groceries") }
#Preview("Unavailable") { WatchShoppingView(session: WatchShoppingSession(service: WatchPreviewService(scenario: "unavailable"))) }
#endif
