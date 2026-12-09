/// What an Undo of a clear reports, from how many groceries it expected to restore and how many it did.
struct ClearRestoreNotice: Equatable {
    let message: String
    let severity: ShoppingToastSeverity

    init(restored: Int, expected: Int) {
        let skipped = max(0, expected - restored)
        if restored == 0 {
            message = "Nothing restored. These groceries were already restored or have newer changes."
            severity = .notice
        } else if skipped > 0 {
            message = "Restored \(restored); skipped \(skipped) with newer changes."
            severity = .notice
        } else {
            message = "Restored \(CountCopy.items(restored))"
            severity = .success
        }
    }
}

extension ShoppingToastCenter {
    func showRestoreNotice(restored: Int, expected: Int) {
        let notice = ClearRestoreNotice(restored: restored, expected: expected)
        show(notice.message, severity: notice.severity)
    }
}
