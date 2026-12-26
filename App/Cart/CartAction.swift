import ShoppingCore
import SwiftUI

extension View {
    /// The grocery list calls this on every row, so carting can be added here without
    /// touching the list. The leading swipe edge is kept for it. Does nothing yet.
    func cartAction(for row: Row) -> some View {
        self
    }
}
