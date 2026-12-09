import Foundation

/// The root screen's starter-replacement bar, which points to Homes. An
/// unfinished replacement needs it even after a relaunch, when no failure
/// from this run exists; running work never shows it.
struct HomeReplacementNotice: Equatable {
    let text: String

    init?(stage: HomeReplacementRecord.Stage?, sourceName: String,
          failedThisRun: Bool, running: Bool) {
        guard let stage, !running else { return nil }
        let unfinished = stage != .completed && stage != .sourceKept
        guard failedThisRun || unfinished else { return nil }
        text = stage == .sourceKept ? "\(sourceName) was kept." : "Replacement needs attention."
    }
}
