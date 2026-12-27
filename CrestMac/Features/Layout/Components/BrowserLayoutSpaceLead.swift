import SwiftUI

/// The Space pager of a layout with no wide side to show it: it draws
/// nothing and takes no presses, but slides from Space to Space as a shown
/// pager does, so the page and the pieces that page with the Spaces slide
/// with it, and a swipe over the window's blank chrome moves it. It stands
/// as wide as the standard sidebar, so a swipe carries a Space as far as it
/// does over a sidebar.
struct BrowserLayoutSpaceLead: View {
    // MARK: - Variables

    let context: BrowserSidebarContext

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserSpacePager(
            spaces: context.availableSpaces,
            selectedSpaceID: context.browser.selectedSpaceID,
            isInteractionLocked: context.sidebarInteraction.ownsHorizontalAxis,
            spaceStep: context.browser.spaceStep,
            selectSpace: { spaceID in
                context.selectSpace(spaceID)
                return context.browser.selectedSpaceID
            },
            content: { _, _ in Color.clear }
        )
        .frame(width: CGFloat(LayoutEdge.standardSideWidth))
        .environment(\.spacePagerLeadsOnly, true)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
