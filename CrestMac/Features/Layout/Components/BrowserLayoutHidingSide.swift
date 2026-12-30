import SwiftUI

/// The side across the window from the sidebar while it hides: it waits off
/// the window's edge until the pointer reaches it, then slides in over the
/// page (``BrowserLayoutHidingSurface``).
struct BrowserLayoutHidingSide<Content: View>: View {
    // MARK: - Variables

    let edge: LayoutEdge
    let width: CGFloat
    let model: BrowserRootModel
    @ViewBuilder let content: Content

    private var reveal: BrowserLayoutEdgeReveal { model.chrome.reveal(along: edge) }

    // MARK: - Actions - Presentation

    var body: some View {
        content
            .frame(width: width)
            .modifier(
                BrowserLayoutHidingSurface(
                    reveal: reveal, edge: edge, depth: width, space: model.browser.shownSpace,
                    spaces: model.browser.availableSpaces)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: edge.alignment)
            .background { BrowserLayoutEdgeReach(reveal: reveal, edge: edge) }
    }
}
