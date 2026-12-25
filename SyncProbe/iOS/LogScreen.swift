import SwiftUI

/// Every engine event and local action, newest at the bottom, and a button to send the file.
struct LogScreen: View {
    @State private var marker = ""
    private var log: LogStore { LogStore.shared }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    TextField("Marker, e.g. M3 start", text: $marker)
                        .textFieldStyle(.roundedBorder)
                    Button("Mark") {
                        Log.add("MARK", "======== \(marker) ========")
                        marker = ""
                    }
                }
                .padding(8)
                if let median = log.medianLag {
                    Text("Received \(log.lags.count) timed edits · median lag \(median) ms")
                        .font(.footnote.monospacedDigit())
                }
                ScrollViewReader { proxy in
                    List(Array(log.lines.enumerated()), id: \.offset) { index, line in
                        Text(line).font(.system(size: 10, design: .monospaced)).id(index)
                    }
                    .listStyle(.plain)
                    .onChange(of: log.lines.count) { _, count in proxy.scrollTo(count - 1) }
                }
            }
            .navigationTitle("Log · \(log.lines.count) lines")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Clear", role: .destructive) { log.clear() } }
                ToolbarItem(placement: .topBarTrailing) { ShareLink("Share log", item: Log.url) }
            }
        }
    }
}

#Preview {
    LogScreen()
}
