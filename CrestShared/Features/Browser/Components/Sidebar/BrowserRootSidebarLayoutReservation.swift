import SwiftUI

struct BrowserRootSidebarLayoutReservation: View {
    let presentation: BrowserSidebarPresentation
    let width: CGFloat

    var body: some View {
        Color.clear
            .frame(width: presentation.reservedWidth(for: width), alignment: .leading)
            // Snap the sidebar reservation toggle once underneath the floating
            // sidebar rather than reflowing live web pages and split columns on
            // every animation frame; interactive width drags still track live.
            .transaction(value: presentation.reservesSidebarWidth) { transaction in
                transaction.animation = nil
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
