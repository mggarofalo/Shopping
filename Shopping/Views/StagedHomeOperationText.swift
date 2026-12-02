import Foundation

/// The one place leave and deletion stage text is decided. Each switch is
/// exhaustive, so a new stage cannot silently reuse another stage's wording.
enum StagedHomeOperationText {
    /// Status for an unfinished deletion; nil once completed.
    static func deletion(_ stage: StagedHomeOperation) -> String? {
        switch stage {
        case .retained: "Deletion needs attention."
        case .submitted: "Deleting home…"
        case .completed: nil
        }
    }

    /// Status for an unfinished leave; nil once completed.
    static func leave(_ stage: StagedHomeOperation) -> String? {
        switch stage {
        case .retained: "Leaving this home is not finished."
        case .submitted: "Leaving this home is still being confirmed."
        case .completed: nil
        }
    }

    /// Why a leave cannot be finished from here. Only a `retained` leave is ever
    /// resumed, and only on the device whose store it names.
    static func leaveResumeHint(_ stage: StagedHomeOperation, onThisDevice: Bool) -> String? {
        switch stage {
        case .retained:
            onThisDevice ? "Connect to iCloud to finish leaving on this device."
                : "Finish the confirmed leave on the device where you started it."
        case .submitted, .completed: nil
        }
    }
}
