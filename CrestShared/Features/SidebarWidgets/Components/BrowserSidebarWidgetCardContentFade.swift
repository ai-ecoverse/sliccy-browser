import SwiftUI

/// Fades what a card or a compact face behind the front one holds before it
/// reaches the clipping edge.
struct BrowserSidebarWidgetCardContentFade: ViewModifier {
    // MARK: - Variables

    let depth: Int

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        if BrowserSidebarWidgetDeckStyle.masksContent(forDepth: depth) {
            content.mask { BrowserSidebarWidgetDeckStyle.contentMask }
        } else {
            content
        }
    }
}
