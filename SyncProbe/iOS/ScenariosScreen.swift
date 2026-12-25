import SwiftUI

/// One button per scripted step in the run sheet.
struct ScenariosScreen: View {
    @Environment(Model.self) private var model
    @State private var sendImmediately = false

    var body: some View {
        NavigationStack {
            Form {
                Section("This phone is side \(model.side) (\(model.file.role?.rawValue ?? "no Home"))") {
                    StatusSection()
                }
                Section("Offline conflicts (measurement 3)") {
                    Button("Reset scenario items (phone A, online)") { model.resetScenarios() }
                    ForEach(Scenario.allCases) { scenario in
                        Button {
                            model.runScenario(scenario)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(scenario.title)
                                Text("This phone \(scenario.plan(side: model.side))").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Button("Log scenario results") { model.logScenarioResults() }
                }
                Section("Propagation (measurement 4)") {
                    Toggle("Send each edit immediately", isOn: $sendImmediately)
                    Button("Run 20 edits (takes 1 minute)") { model.runPropagation(sendImmediately: sendImmediately) }
                }
                Section("500 items (measurement 7)") {
                    Button("Seed 500 items") { model.seed(500) }
                    Button("Delete seed items", role: .destructive) { model.deleteSeed() }
                }
            }
            .navigationTitle("Scenarios")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

#Preview {
    ScenariosScreen().environment(Model.shared)
}
