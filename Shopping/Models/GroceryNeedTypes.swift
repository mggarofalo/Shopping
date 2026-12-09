import Foundation

enum NeedUrgency: String, Codable, CaseIterable, Sendable {
    case normal
    case urgent
}

enum NeedKind: String, Codable {
    case remembered
    case oneTime

    /// A stored kind, or for a blank or unknown one (older data) the kind its catalog
    /// link implies: remembered when it names an item, one-time otherwise.
    init(stored: String, hasItem: Bool) {
        self = NeedKind(rawValue: stored) ?? (hasItem ? .remembered : .oneTime)
    }
}

extension Need {
    /// A one-time need that has not been promoted to a catalog item, so it still owns its
    /// title, category and store rules.
    var isUnpromotedOneTime: Bool {
        kind == NeedKind.oneTime.rawValue && item == nil
    }
}
