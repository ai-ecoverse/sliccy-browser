import SwiftUI

/// Keeps what stands over a tab list between a finger and the rows that scroll
/// on beneath it, where nothing of its own takes the touch.
struct MobileListCover: ViewModifier {
    func body(content: Content) -> some View {
        content.background {
            Color.clear
                .contentShape(.rect)
                .onTapGesture { BrowserAddressFocusDismissal.dismiss() }
                .accessibilityHidden(true)
        }
    }
}
