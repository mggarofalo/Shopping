import SwiftUI

/// An independent Watch app with its own engine and file. It finds the Home through this iCloud
/// account (it never talks to the phone), shows the items, carts one, and logs engine events.
@main
struct SyncProbeWatchApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        _ = Model.shared
    }

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                WatchListScreen()
            }
            .environment(Model.shared)
        }
        .onChange(of: scenePhase) { _, phase in
            Log.add("app", "scenePhase \(phase)")
            if phase == .active { Model.shared.becameActive() }
        }
    }
}

struct WatchListScreen: View {
    @Environment(Model.self) private var model

    var body: some View {
        List {
            NavigationLink("Log · \(LogStore.shared.lines.count)") { WatchLogScreen() }
            if let busy = model.busy { Text(busy).font(.caption2) }
            if let error = model.lastError { Text(error).font(.caption2).foregroundStyle(.red) }
            if model.file.role == nil {
                Text("No Home yet. Set one up on the iPhone, then tap below.")
                Button("Look for a Home") { model.run("look for a Home") { try await $0.discover() } }
            } else {
                Button("Fetch now") { Task { await model.fetch("watch button") } }
                ForEach(model.rows.filter(\.onList)) { row in
                    Button { model.toggleCart(row) } label: {
                        HStack {
                            Image(systemName: row.inMyCart ? "cart.fill" : "circle")
                            Text(row.name)
                            Spacer()
                            Text("×\(row.quantity)")
                        }
                    }
                }
            }
        }
        .navigationTitle(model.file.role?.rawValue ?? "No Home")
    }
}

struct WatchLogScreen: View {
    private var log: LogStore { LogStore.shared }

    var body: some View {
        List {
            if let median = log.medianLag {
                Text("Received \(log.lags.count) · median lag \(median) ms").font(.caption2)
            }
            ShareLink("Share log", item: log.lines.suffix(400).joined(separator: "\n"))
            Button("Clear", role: .destructive) { log.clear() }
            ForEach(Array(log.lines.enumerated().reversed()), id: \.offset) { _, line in
                Text(line).font(.system(size: 9, design: .monospaced))
            }
        }
        .navigationTitle("Log")
    }
}

#Preview {
    NavigationStack { WatchListScreen() }.environment(Model.shared)
}
