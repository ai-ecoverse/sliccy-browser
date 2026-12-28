import SwiftUI

/// A bar that hides until the pointer reaches its edge of the window, then
/// slides in over the page (``BrowserLayoutHidingSurface``). A site's request
/// brings it out too, as it may hold where the site asks, and keeps it until
/// it is answered, as the command palette open at its address field does.
struct BrowserLayoutHidingBar: View {
    // MARK: - Variables

    let bar: BrowserLayoutPlan.Bar
    let context: BrowserLayoutPieceContext

    private var reveal: BrowserLayoutEdgeReveal { context.model.chrome.reveal(along: bar.region.edge) }

    /// Whether a site's request waits on the window's chrome, not on its own
    /// page, or the command palette stands at the bar's address field.
    private var isNeeded: Bool {
        !context.plan.pagesAskForThemselves && context.model.pages.pendingPermissionRequestID != nil
            || context.model.chrome.holdsPalette(along: bar.region.edge)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserLayoutBarView(bar: bar, context: context)
            .frame(height: bar.height)
            .modifier(
                BrowserLayoutHidingSurface(
                    reveal: reveal, edge: bar.region.edge, depth: bar.height,
                    space: context.model.browser.shownSpace, spaces: context.sidebar.availableSpaces)
            )
            .onChange(of: isNeeded, initial: true) { _, isNeeded in reveal.need(isNeeded) }
            // A bar that holds the window's buttons takes them along while it
            // hides, and they show again with it.
            .onChange(of: reveal.isRevealed, initial: true) { _, isRevealed in
                if bar.holdsWindowButtons { context.windowControls.tuck(!isRevealed) }
            }
            .onDisappear { context.windowControls.tuck(false) }
    }
}
