import SwiftUI

/// Follows a pointer, such as a trackpad's, over a sidebar row.
struct BrowserPlatformRowHoverModifier: ViewModifier {
    @Binding var isHovering: Bool

    func body(content: Content) -> some View {
        content.onHover { isHovering = $0 }
    }
}
