/// Holds a value until a list read requested at or after a given revision publishes, so a
/// decision about what that read shows is never made from an earlier read (SHOPPING-414).
struct AwaitingRead<Value> {
    private var held: (revision: Int, value: Value)?

    /// Replaces any value already held.
    mutating func hold(_ value: Value, untilRead revision: Int) {
        held = (revision, value)
    }

    /// The held value once `revision` is the awaited read or a later one; it is released once.
    mutating func take(published revision: Int) -> Value? {
        guard let held, revision >= held.revision else { return nil }
        self.held = nil
        return held.value
    }

    mutating func drop() {
        held = nil
    }
}
