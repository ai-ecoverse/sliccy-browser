import SwiftUI

/// Follows a pointer, such as a trackpad's, over a sidebar row, and lights the
/// row where the person looks on visionOS.
struct BrowserPlatformRowHoverModifier: ViewModifier {
    @Binding var isHovering: Bool

    func body(content: Content) -> some View {
        content
            .onHover { isHovering = $0 }
            .crestGazeHover(in: .rect(cornerRadius: BrowserSidebarMetrics.layerCornerRadius(), style: .continuous))
    }
}
