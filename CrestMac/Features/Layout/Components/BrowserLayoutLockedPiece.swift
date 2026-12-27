import SwiftUI

/// Hides what a piece says of a locked Space, as the sidebar hides the rest
/// of it: blurred and masked, taking no pointer, and out of reach of
/// assistive technology.
struct BrowserLayoutLockedPiece: ViewModifier {
    // MARK: - Variables

    let isLocked: Bool

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .blur(radius: isLocked ? BrowserSidebarMetrics.lockedSpaceBlurRadius : 0)
            .redacted(reason: isLocked ? .placeholder : [])
            .allowsHitTesting(!isLocked)
            .accessibilityHidden(isLocked)
    }
}
