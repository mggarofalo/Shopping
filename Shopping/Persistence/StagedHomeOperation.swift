import Foundation

/// The one lifecycle shared by participant leave and home deletion:
/// `retained` (confirmed, durable, nothing destructive issued) →
/// `submitted` (the destructive call may have happened; outcome uncertain) →
/// `completed` (the exact postcondition was verified).
///
/// `retained` is represented by the command row itself, so only `submitted`
/// and `completed` are ever stored as checkpoints. Their raw values are the
/// persisted checkpoint stage strings and must not change.
enum StagedHomeOperation: String, Codable, Comparable, CaseIterable, Sendable {
    case retained, submitted, completed

    struct OutOfOrder: Error, Equatable {
        let from: StagedHomeOperation
        let to: StagedHomeOperation
    }

    /// The stage reached by a command and the checkpoints imported so far.
    /// Private imports can arrive reordered (a completion before its submission),
    /// so reading takes the furthest stage present; only writes enforce order.
    init(checkpoints: some Sequence<StagedHomeOperation>) {
        self = checkpoints.max() ?? .retained
    }

    var isCheckpoint: Bool { self != .retained }

    /// Validates a write. Returns `false` when `next` is already recorded (an
    /// idempotent replay) and `true` when it is the immediate next stage.
    /// Skipping a stage or moving backwards throws.
    func advance(to next: StagedHomeOperation) throws -> Bool {
        if next == self { return false }
        guard next.order == order + 1 else { throw OutOfOrder(from: self, to: next) }
        return true
    }

    private var order: Int { Self.allCases.firstIndex(of: self)! }

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.order < rhs.order }
}
