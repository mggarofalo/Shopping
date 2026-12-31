import SwiftUI

extension EnvironmentValues {
    /// Whether the window has room to spare both ways, as an iPad's does unless it is made
    /// narrow. An iPhone never does, on its side included, so what this turns on leaves every
    /// iPhone as it was.
    var isWide: Bool {
        horizontalSizeClass == .regular && verticalSizeClass == .regular
    }
}

extension View {
    /// Keeps a list's or a form's rows in one centred column once a wide window is wider than
    /// a row reads well. The view still fills the window, so a scroll or a swipe that starts
    /// beside the column works and the scroll indicator stays at the window's edge.
    func readableColumn() -> some View {
        modifier(ReadableColumn())
    }

    /// The same column for a bar pinned under such a list.
    func readableWidth() -> some View {
        modifier(ReadableWidth())
    }
}

/// About the width UIKit's readable content guide gives at the default text size.
private let readableWidth: CGFloat = 700

private struct ReadableColumn: ViewModifier {
    @Environment(\.isWide) private var isWide
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        // No margin of ours unless there is one to add: `nil` leaves the system's own.
        let margin = isWide && width > readableWidth ? ((width - readableWidth) / 2).rounded() : nil
        content
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }
}

private struct ReadableWidth: ViewModifier {
    @Environment(\.isWide) private var isWide

    func body(content: Content) -> some View {
        content.frame(maxWidth: isWide ? readableWidth : nil)
    }
}

#Preview {
    List { ItemRow.previewRows }.itemListStyle().previewHome()
}
