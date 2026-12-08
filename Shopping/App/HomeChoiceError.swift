import Foundation

/// Why a home choice was refused before any selection changed.
enum HomeChoiceError: LocalizedError, Equatable {
    /// An invitation still holds this home's automatic selection.
    case invitationPending

    var errorDescription: String? {
        switch self {
        case .invitationPending: "Finish loading and choosing this home in Home invitations before opening it."
        }
    }
}
