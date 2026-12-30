import SwiftUI

/// Follows the pointer over a sidebar row.
///
/// SwiftUI's `.onHover` gives the hosting view a tracking area, and every
/// cell of the native sidebar list is a hosting view, which then lays itself
/// out on each frame the list scrolls. A small view behind the row tracks the
/// pointer instead and leaves the hosting view alone.
struct BrowserPlatformRowHoverModifier: ViewModifier {
    @Binding var isHovering: Bool

    /// The layout editor's picture of the sidebar answers no pointer.
    @Environment(\.browserLayoutIsPicture) private var isPicture

    func body(content: Content) -> some View {
        content.background {
            if !isPicture { BrowserRowHoverTracker(isHovering: $isHovering) }
        }
    }
}

private struct BrowserRowHoverTracker: NSViewRepresentable {
    let isHovering: Binding<Bool>

    func makeNSView(context: Context) -> BrowserRowHoverTrackingView {
        BrowserRowHoverTrackingView(isHovering: isHovering)
    }

    func updateNSView(_ nsView: BrowserRowHoverTrackingView, context: Context) {
        nsView.rowDidUpdate(isHovering: isHovering)
    }
}
